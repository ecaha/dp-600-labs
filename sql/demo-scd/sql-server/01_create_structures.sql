/* =====================================================================
   SCD1 / SCD2 demo  |  01 - create structures, fill d_date
   ---------------------------------------------------------------------
   Target : SQL Server 2016 SP1+ (columnstore in all editions, DROP IF EXISTS)
   Re-run : drops and recreates every demo object = full reset of the demo
   Azure SQL Database: create the database in the portal and remove the
                       CREATE DATABASE / USE lines in all scripts.

   Real-life DW choices used here
     - change detection by persisted SHA2_256 hashes (staging + dimension)
     - staging customer = full snapshot of the source, PK on business key
     - fact table = clustered columnstore, no enforced foreign keys
       (integrity is guaranteed by the load + unknown members)
     - load log table for row counts per batch
   ===================================================================== */
IF DB_ID(N'DWDemo') IS NULL
    CREATE DATABASE DWDemo;
GO
USE DWDemo;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required for filtered indexes / persisted computed columns (sqlcmd defaults to OFF)
GO

/* ---------- clean up ---------- */
DROP TABLE IF EXISTS dbo.f_sales;
DROP TABLE IF EXISTS dbo.d_customer;
DROP TABLE IF EXISTS dbo.d_date;
DROP TABLE IF EXISTS dbo.stg_sales;
DROP TABLE IF EXISTS dbo.stg_customer;
DROP TABLE IF EXISTS dbo.etl_load_log;
GO

/* =====================================================================
   STAGING
   ===================================================================== */

-- full copy (snapshot) of the source customer table, replaced on every extract
CREATE TABLE dbo.stg_customer
(
    CustomerCode     varchar(10)   NOT NULL,   -- business key
    CustomerName     nvarchar(100) NOT NULL,
    Email            nvarchar(200) NULL,
    CurrentAddress   nvarchar(200) NULL,
    City             nvarchar(100) NULL,
    MembershipLevel  varchar(10)   NOT NULL,   -- Bronze / Silver / Gold
    ExtractDate      date          NOT NULL,   -- snapshot date -> ValidFrom of new SCD2 versions
    BatchId          int           NOT NULL,
    -- change-detection hashes; MUST use the same expressions as in d_customer
    -- (CONCAT turns NULL into '' -> NULL and empty string are treated as equal)
    Scd1Hash AS CAST(HASHBYTES('SHA2_256',
                 CONCAT(CustomerName, N'|', Email, N'|', CurrentAddress, N'|', City)) AS binary(32)) PERSISTED,
    Scd2Hash AS CAST(HASHBYTES('SHA2_256',
                 CONCAT(MembershipLevel, N'|')) AS binary(32)) PERSISTED,   -- add further SCD2 columns here
    CONSTRAINT PK_stg_customer PRIMARY KEY CLUSTERED (CustomerCode)       -- snapshot = one row per customer (MERGE needs a unique source)
);

-- sales increment (new lines since the last extract)
CREATE TABLE dbo.stg_sales
(
    SalesOrderNumber varchar(20)   NOT NULL,
    SalesOrderLine   int           NOT NULL,
    OrderDate        date          NOT NULL,
    CustomerCode     varchar(10)   NOT NULL,
    Quantity         int           NOT NULL,
    UnitPrice        decimal(10,2) NOT NULL,
    BatchId          int           NOT NULL
);   -- heap: fastest bulk landing
GO

/* =====================================================================
   d_date
   ===================================================================== */
CREATE TABLE dbo.d_date
(
    DateKey      int         NOT NULL,   -- yyyymmdd
    [Date]       date        NOT NULL,
    [Year]       smallint    NOT NULL,
    [Quarter]    tinyint     NOT NULL,
    QuarterName  char(2)     NOT NULL,
    [Month]      tinyint     NOT NULL,
    [MonthName]  varchar(10) NOT NULL,
    YearMonth    char(7)     NOT NULL,   -- 2026-09
    DayOfMonth   tinyint     NOT NULL,
    [DayOfWeek]  tinyint     NOT NULL,   -- ISO: 1 = Monday ... 7 = Sunday
    [DayName]    varchar(10) NOT NULL,
    IsoWeek      tinyint     NOT NULL,
    IsWeekend    bit         NOT NULL,
    CONSTRAINT PK_d_date      PRIMARY KEY CLUSTERED (DateKey),
    CONSTRAINT UQ_d_date_Date UNIQUE ([Date])
);
GO

DECLARE @StartDate date = '2024-01-01',
        @EndDate   date = '2027-12-31';

WITH n AS
(
    SELECT TOP (DATEDIFF(DAY, @StartDate, @EndDate) + 1)
           ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
    FROM   sys.all_objects AS a
    CROSS JOIN sys.all_objects AS b
),
d AS
(
    SELECT DATEADD(DAY, i, @StartDate)                                   AS [Date],
           DATEDIFF(DAY, '19000101', DATEADD(DAY, i, @StartDate)) % 7    AS DowIdx   -- 1900-01-01 = Monday
    FROM   n
)
INSERT INTO dbo.d_date WITH (TABLOCK)
       (DateKey, [Date], [Year], [Quarter], QuarterName, [Month], [MonthName], YearMonth,
        DayOfMonth, [DayOfWeek], [DayName], IsoWeek, IsWeekend)
SELECT YEAR([Date]) * 10000 + MONTH([Date]) * 100 + DAY([Date]),
       [Date],
       YEAR([Date]),
       DATEPART(QUARTER, [Date]),
       CONCAT('Q', DATEPART(QUARTER, [Date])),
       MONTH([Date]),
       CHOOSE(MONTH([Date]), 'January','February','March','April','May','June',
                             'July','August','September','October','November','December'),
       CONVERT(char(7), [Date], 23),
       DAY([Date]),
       DowIdx + 1,                                        -- independent of @@DATEFIRST / language
       CHOOSE(DowIdx + 1, 'Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'),
       DATEPART(ISO_WEEK, [Date]),
       CASE WHEN DowIdx >= 5 THEN 1 ELSE 0 END
FROM   d;

-- unknown member
INSERT INTO dbo.d_date
       (DateKey, [Date], [Year], [Quarter], QuarterName, [Month], [MonthName], YearMonth,
        DayOfMonth, [DayOfWeek], [DayName], IsoWeek, IsWeekend)
VALUES (-1, '1900-01-01', 1900, 0, 'NA', 0, 'Unknown', 'Unknown', 0, 0, 'Unknown', 0, 0);
GO

/* =====================================================================
   d_customer
     CustomerKey                                  surrogate key (one per VERSION)
     CustomerCode                                 business key  (one per CUSTOMER)
     CustomerName, Email, CurrentAddress, City    SCD1 - overwrite in all versions
     MembershipLevel                              SCD2 - new row per change
   ===================================================================== */
CREATE TABLE dbo.d_customer
(
    CustomerKey      int IDENTITY(1,1) NOT NULL,
    CustomerCode     varchar(10)   NOT NULL,
    -- SCD1
    CustomerName     nvarchar(100) NOT NULL,
    Email            nvarchar(200) NULL,
    CurrentAddress   nvarchar(200) NULL,
    City             nvarchar(100) NULL,
    -- SCD2
    MembershipLevel  varchar(10)   NOT NULL,
    -- SCD2 housekeeping
    ValidFrom        date          NOT NULL,
    ValidTo          date          NOT NULL CONSTRAINT DF_d_customer_ValidTo   DEFAULT ('9999-12-31'),
    IsCurrent        bit           NOT NULL CONSTRAINT DF_d_customer_IsCurrent DEFAULT (1),
    -- change-detection hashes (same expressions as stg_customer)
    Scd1Hash AS CAST(HASHBYTES('SHA2_256',
                 CONCAT(CustomerName, N'|', Email, N'|', CurrentAddress, N'|', City)) AS binary(32)) PERSISTED,
    Scd2Hash AS CAST(HASHBYTES('SHA2_256',
                 CONCAT(MembershipLevel, N'|')) AS binary(32)) PERSISTED,
    -- audit
    InsertBatchId    int           NULL,
    UpdateBatchId    int           NULL,
    InsertedAt       datetime2(0)  NOT NULL CONSTRAINT DF_d_customer_InsertedAt DEFAULT (SYSDATETIME()),
    UpdatedAt        datetime2(0)  NULL,
    CONSTRAINT PK_d_customer PRIMARY KEY CLUSTERED (CustomerKey),
    CONSTRAINT CK_d_customer_Level    CHECK (MembershipLevel IN ('Bronze','Silver','Gold','Unknown')),
    CONSTRAINT CK_d_customer_Validity CHECK (ValidTo >= ValidFrom)
);

-- MERGE join + point-in-time lookup from the fact load
CREATE UNIQUE NONCLUSTERED INDEX UX_d_customer_Code_ValidFrom
    ON dbo.d_customer (CustomerCode, ValidFrom)
    INCLUDE (ValidTo);

-- exactly one current version per customer; also serves the out-of-order guard
CREATE UNIQUE NONCLUSTERED INDEX UX_d_customer_Current
    ON dbo.d_customer (CustomerCode)
    INCLUDE (ValidFrom, Scd2Hash)
    WHERE IsCurrent = 1;
GO

-- unknown member
SET IDENTITY_INSERT dbo.d_customer ON;
INSERT INTO dbo.d_customer
       (CustomerKey, CustomerCode, CustomerName, Email, CurrentAddress, City,
        MembershipLevel, ValidFrom, ValidTo, IsCurrent, InsertBatchId)
VALUES (-1, 'N/A', N'Unknown customer', NULL, NULL, N'Unknown',
        'Unknown', '1900-01-01', '9999-12-31', 1, 0);
SET IDENTITY_INSERT dbo.d_customer OFF;
GO

/* =====================================================================
   f_sales - grain: one sales order line
   Clustered columnstore for scan/aggregation performance,
   nonclustered PK on the business key for idempotent loads.
   No enforced FKs (common DW practice - saves a lookup per inserted row).
   ===================================================================== */
CREATE TABLE dbo.f_sales
(
    DateKey          int           NOT NULL,
    CustomerKey      int           NOT NULL,   -- customer VERSION valid on the order date
    SalesOrderNumber varchar(20)   NOT NULL,   -- degenerate dimension
    SalesOrderLine   int           NOT NULL,
    Quantity         int           NOT NULL,
    UnitPrice        decimal(10,2) NOT NULL,
    SalesAmount      decimal(12,2) NOT NULL,
    LoadBatchId      int           NOT NULL,
    LoadedAt         datetime2(0)  NOT NULL CONSTRAINT DF_f_sales_LoadedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_f_sales PRIMARY KEY NONCLUSTERED (SalesOrderNumber, SalesOrderLine),
    INDEX CCI_f_sales CLUSTERED COLUMNSTORE
);
GO

/* =====================================================================
   etl_load_log - one row per table per load run
   ===================================================================== */
CREATE TABLE dbo.etl_load_log
(
    LogId        int IDENTITY(1,1) NOT NULL CONSTRAINT PK_etl_load_log PRIMARY KEY,
    BatchId      int            NULL,
    TableName    sysname        NOT NULL,
    RowsRead     int            NULL,
    RowsInserted int            NULL,
    RowsUpdated  int            NULL,
    Detail       nvarchar(400)  NULL,
    StartedAt    datetime2(0)   NOT NULL,
    FinishedAt   datetime2(0)   NOT NULL
);
GO

/* ---------- summary ---------- */
SELECT 'd_date' AS TableName, COUNT(*) AS RowCnt,
       MIN(CASE WHEN DateKey > 0 THEN [Date] END) AS FirstDate,
       MAX([Date]) AS LastDate
FROM   dbo.d_date;

SELECT CustomerKey, CustomerCode, CustomerName, MembershipLevel, ValidFrom, ValidTo, IsCurrent
FROM   dbo.d_customer;   -- only the unknown member (-1) so far
GO
