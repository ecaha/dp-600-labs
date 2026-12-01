-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 01 Create structures, fill d_date
-- Where: warehouse scd_demo > New SQL query. Re-run = full reset of the demo.
--
-- What differs from the SQL Server version and why
--   nvarchar               -> varchar (Fabric Warehouse stores strings as UTF-8)
--   tinyint                -> smallint
--   int IDENTITY(1,1)      -> bigint IDENTITY (unique, NOT sequential - keys are large numbers)
--   persisted hash columns -> hashes computed in view stg_customer_v, stored in d_customer by the load
--   indexes, CHECK, DEFAULT, enforced keys -> none (keys are NOT ENFORCED metadata, the load guarantees integrity)
--   clustered columnstore  -> nothing to do: every Fabric Warehouse table is Delta/Parquet (columnar)

-- 1 - Clean up
DROP VIEW  IF EXISTS dbo.stg_customer_v;
DROP TABLE IF EXISTS dbo.f_sales;
DROP TABLE IF EXISTS dbo.d_customer;
DROP TABLE IF EXISTS dbo.d_date;
DROP TABLE IF EXISTS dbo.stg_sales;
DROP TABLE IF EXISTS dbo.stg_customer;
DROP TABLE IF EXISTS dbo.etl_load_log;
GO

-- 2 - Staging: customer = FULL snapshot of the source, sales = increment
CREATE TABLE dbo.stg_customer
(
    CustomerCode     varchar(10)   NOT NULL,   -- business key
    CustomerName     varchar(100)  NOT NULL,
    Email            varchar(200)  NULL,
    CurrentAddress   varchar(200)  NULL,
    City             varchar(100)  NULL,
    MembershipLevel  varchar(10)   NOT NULL,   -- Bronze / Silver / Gold
    ExtractDate      date          NOT NULL,   -- snapshot date -> ValidFrom of new SCD2 versions
    BatchId          int           NOT NULL
);

CREATE TABLE dbo.stg_sales
(
    SalesOrderNumber varchar(20)   NOT NULL,
    SalesOrderLine   int           NOT NULL,
    OrderDate        date          NOT NULL,
    CustomerCode     varchar(10)   NOT NULL,
    Quantity         int           NOT NULL,
    UnitPrice        decimal(10,2) NOT NULL,
    BatchId          int           NOT NULL
);
GO

-- 3 - Change-detection hashes: ONE definition, used by the load and the explain script
--     (CONCAT turns NULL into '' -> NULL and empty string count as equal)
CREATE VIEW dbo.stg_customer_v
AS
SELECT CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId,
       CAST(HASHBYTES('SHA2_256', CONCAT(CustomerName, '|', Email, '|', CurrentAddress, '|', City)) AS varbinary(32)) AS Scd1Hash,
       CAST(HASHBYTES('SHA2_256', CONCAT(MembershipLevel, '|')) AS varbinary(32))                                 AS Scd2Hash   -- add further SCD2 columns here
FROM   dbo.stg_customer;
GO

-- 4 - d_date
CREATE TABLE dbo.d_date
(
    DateKey      int         NOT NULL,   -- yyyymmdd
    [Date]       date        NOT NULL,
    [Year]       smallint    NOT NULL,
    [Quarter]    smallint    NOT NULL,
    QuarterName  char(2)     NOT NULL,
    [Month]      smallint    NOT NULL,
    [MonthName]  varchar(10) NOT NULL,
    YearMonth    char(7)     NOT NULL,   -- 2026-09
    DayOfMonth   smallint    NOT NULL,
    [DayOfWeek]  smallint    NOT NULL,   -- ISO: 1 = Monday ... 7 = Sunday
    [DayName]    varchar(10) NOT NULL,
    IsoWeek      smallint    NOT NULL,
    IsWeekend    bit         NOT NULL
);
GO

DECLARE @StartDate date = '2024-01-01',
        @EndDate   date = '2027-12-31';

-- numbers 0..9999 from four digit tables (no system tables, no recursion)
INSERT INTO dbo.d_date
       (DateKey, [Date], [Year], [Quarter], QuarterName, [Month], [MonthName], YearMonth,
        DayOfMonth, [DayOfWeek], [DayName], IsoWeek, IsWeekend)
SELECT YEAR(d.[Date]) * 10000 + MONTH(d.[Date]) * 100 + DAY(d.[Date]),
       d.[Date],
       YEAR(d.[Date]),
       DATEPART(QUARTER, d.[Date]),
       CONCAT('Q', DATEPART(QUARTER, d.[Date])),
       MONTH(d.[Date]),
       CHOOSE(MONTH(d.[Date]), 'January','February','March','April','May','June',
                               'July','August','September','October','November','December'),
       CONVERT(char(7), d.[Date], 23),
       DAY(d.[Date]),
       d.DowIdx + 1,
       CHOOSE(d.DowIdx + 1, 'Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'),
       DATEPART(ISO_WEEK, d.[Date]),
       CASE WHEN d.DowIdx >= 5 THEN 1 ELSE 0 END
FROM  (SELECT DATEADD(DAY, n.i, @StartDate)                                AS [Date],
              DATEDIFF(DAY, '19000101', DATEADD(DAY, n.i, @StartDate)) % 7 AS DowIdx   -- 1900-01-01 = Monday
       FROM  (SELECT a.d + 10 * b.d + 100 * c.d + 1000 * e.d AS i
              FROM       (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS a(d)
              CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS b(d)
              CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS c(d)
              CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS e(d)) AS n
       WHERE n.i <= DATEDIFF(DAY, @StartDate, @EndDate)) AS d;

-- unknown member
INSERT INTO dbo.d_date
       (DateKey, [Date], [Year], [Quarter], QuarterName, [Month], [MonthName], YearMonth,
        DayOfMonth, [DayOfWeek], [DayName], IsoWeek, IsWeekend)
VALUES (-1, '1900-01-01', 1900, 0, 'NA', 0, 'Unknown', 'Unknown', 0, 0, 'Unknown', 0, 0);
GO

-- 5 - d_customer: SCD1 = CustomerName, Email, CurrentAddress, City; SCD2 = MembershipLevel
CREATE TABLE dbo.d_customer
(
    CustomerKey      bigint IDENTITY NOT NULL,  -- surrogate key, one per VERSION
    CustomerCode     varchar(10)   NOT NULL,     -- business key, one per CUSTOMER
    CustomerName     varchar(100)  NOT NULL,
    Email            varchar(200)  NULL,
    CurrentAddress   varchar(200)  NULL,
    City             varchar(100)  NULL,
    MembershipLevel  varchar(10)   NOT NULL,
    ValidFrom        date          NOT NULL,
    ValidTo          date          NOT NULL,     -- 9999-12-31 = open version
    IsCurrent        bit           NOT NULL,
    Scd1Hash         varbinary(32) NOT NULL,     -- stored copies of the staging hashes
    Scd2Hash         varbinary(32) NOT NULL,
    InsertBatchId    int           NULL,
    UpdateBatchId    int           NULL,
    InsertedAt       datetime2(0)  NOT NULL,
    UpdatedAt        datetime2(0)  NULL
);
GO

-- unknown member
SET IDENTITY_INSERT dbo.d_customer ON;
INSERT INTO dbo.d_customer
       (CustomerKey, CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel,
        ValidFrom, ValidTo, IsCurrent, Scd1Hash, Scd2Hash, InsertBatchId, UpdateBatchId, InsertedAt, UpdatedAt)
VALUES (-1, 'N/A', 'Unknown customer', NULL, NULL, 'Unknown', 'Unknown',
        '1900-01-01', '9999-12-31', 1, 0x00, 0x00, 0, NULL, SYSDATETIME(), NULL);
SET IDENTITY_INSERT dbo.d_customer OFF;
GO

-- 6 - f_sales: grain = one order line
CREATE TABLE dbo.f_sales
(
    DateKey          int           NOT NULL,
    CustomerKey      bigint        NOT NULL,   -- customer VERSION valid on the order date
    SalesOrderNumber varchar(20)   NOT NULL,   -- degenerate dimension
    SalesOrderLine   int           NOT NULL,
    Quantity         int           NOT NULL,
    UnitPrice        decimal(10,2) NOT NULL,
    SalesAmount      decimal(12,2) NOT NULL,
    LoadBatchId      int           NOT NULL,
    LoadedAt         datetime2(0)  NOT NULL
);

-- 7 - Load log
CREATE TABLE dbo.etl_load_log
(
    LogId        bigint IDENTITY NOT NULL,
    BatchId      int            NULL,
    TableName    varchar(128)   NOT NULL,
    RowsRead     int            NULL,
    RowsInserted int            NULL,
    RowsUpdated  int            NULL,
    Detail       varchar(400)   NULL,
    StartedAt    datetime2(0)   NOT NULL,
    FinishedAt   datetime2(0)   NOT NULL
);
GO

-- 8 - Keys are metadata only in Fabric Warehouse (NOT ENFORCED): they document the model
ALTER TABLE dbo.stg_customer ADD CONSTRAINT pk_stg_customer PRIMARY KEY NONCLUSTERED (CustomerCode) NOT ENFORCED;
ALTER TABLE dbo.d_date       ADD CONSTRAINT pk_d_date       PRIMARY KEY NONCLUSTERED (DateKey) NOT ENFORCED;
ALTER TABLE dbo.d_customer   ADD CONSTRAINT pk_d_customer   PRIMARY KEY NONCLUSTERED (CustomerKey) NOT ENFORCED;
ALTER TABLE dbo.f_sales      ADD CONSTRAINT pk_f_sales      PRIMARY KEY NONCLUSTERED (SalesOrderNumber, SalesOrderLine) NOT ENFORCED;
ALTER TABLE dbo.f_sales      ADD CONSTRAINT fk_f_sales_date     FOREIGN KEY (DateKey)     REFERENCES dbo.d_date (DateKey)         NOT ENFORCED;
ALTER TABLE dbo.f_sales      ADD CONSTRAINT fk_f_sales_customer FOREIGN KEY (CustomerKey) REFERENCES dbo.d_customer (CustomerKey) NOT ENFORCED;
GO

-- 9 - Check: 1,462 dates (incl. -1), one customer row (-1)
SELECT 'd_date' AS TableName, COUNT(*) AS RowCnt,
       MIN(CASE WHEN DateKey > 0 THEN [Date] END) AS FirstDate, MAX([Date]) AS LastDate
FROM   dbo.d_date;

SELECT CustomerKey, CustomerCode, CustomerName, MembershipLevel, ValidFrom, ValidTo, IsCurrent
FROM   dbo.d_customer;
