/* =====================================================================
   SCD1 / SCD2 demo  |  03 - load d_customer
   ---------------------------------------------------------------------
   Source : dbo.stg_customer = full snapshot of the source, one row per customer
   Pattern: hash-based change detection + one MERGE over all versions
              WHEN MATCHED and SCD1 hash differs              -> overwrite SCD1 columns (every version)
              WHEN MATCHED, current version, SCD2 hash differs -> expire current version
              WHEN NOT MATCHED BY TARGET                       -> insert new customer
            OUTPUT (expired versions) -> INSERT new SCD2 versions
   Notes
     - HOLDLOCK: makes MERGE's match + modify safe against concurrent writers
     - customers missing from the snapshot are left untouched
       (no WHEN NOT MATCHED BY SOURCE - an empty snapshot would otherwise "delete" everything)
     - one transaction, row counts written to dbo.etl_load_log
     - re-runnable: the same snapshot again = no changes
   Preview what will happen: explain_d_customer_load.sql (run before this script)
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @startedAt datetime2(0) = SYSDATETIME(),
        @batchId   int,
        @rowsRead  int,
        @newCust   int,
        @updated   int,
        @expired   int,
        @scd1Rows  int,
        @newVers   int,
        @detail    nvarchar(400);

SELECT @batchId = MAX(BatchId), @rowsRead = COUNT(*)
FROM   dbo.stg_customer;

/* ---------- guard: new versions must start after the version they close ---------- */
IF EXISTS (SELECT 1
           FROM   dbo.stg_customer AS s
           JOIN   dbo.d_customer   AS d
                  ON  d.CustomerCode = s.CustomerCode
                  AND d.IsCurrent    = 1
           WHERE  d.Scd2Hash   <> s.Scd2Hash
             AND  s.ExtractDate <= d.ValidFrom)
    THROW 50001, N'Snapshot is not newer than the current versions (out-of-order or same-day batch). Nothing was loaded.', 1;

/* ---------- rows produced by the MERGE ---------- */
DROP TABLE IF EXISTS #merge_out;   -- same SSMS session may run this script repeatedly

CREATE TABLE #merge_out
(
    MergeAction     nvarchar(10)  NOT NULL,
    ExpiredVersion  bit           NOT NULL,
    Scd1Changed     bit           NOT NULL,
    CustomerCode    varchar(10)   NOT NULL,
    CustomerName    nvarchar(100) NOT NULL,
    Email           nvarchar(200) NULL,
    CurrentAddress  nvarchar(200) NULL,
    City            nvarchar(100) NULL,
    MembershipLevel varchar(10)   NOT NULL,
    ExtractDate     date          NOT NULL,
    BatchId         int           NOT NULL
);

BEGIN TRANSACTION;

    /* ---------- 1. SCD1 overwrite + SCD2 expire + new customers: one pass ---------- */
    MERGE dbo.d_customer WITH (HOLDLOCK) AS tgt
    USING dbo.stg_customer AS src
       ON tgt.CustomerCode = src.CustomerCode            -- matches ALL versions of the customer
    WHEN MATCHED AND (    tgt.Scd1Hash <> src.Scd1Hash
                      OR (tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash)) THEN
        UPDATE SET
            tgt.CustomerName   = src.CustomerName,
            tgt.Email          = src.Email,
            tgt.CurrentAddress = src.CurrentAddress,
            tgt.City           = src.City,
            tgt.ValidTo        = CASE WHEN tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash
                                      THEN DATEADD(DAY, -1, src.ExtractDate)
                                      ELSE tgt.ValidTo END,
            tgt.IsCurrent      = CASE WHEN tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash
                                      THEN 0
                                      ELSE tgt.IsCurrent END,
            tgt.UpdateBatchId  = src.BatchId,
            tgt.UpdatedAt      = @startedAt
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel,
                ValidFrom, ValidTo, IsCurrent, InsertBatchId, InsertedAt)
        VALUES (src.CustomerCode, src.CustomerName, src.Email, src.CurrentAddress, src.City, src.MembershipLevel,
                src.ExtractDate, '9999-12-31', 1, src.BatchId, @startedAt)
    OUTPUT $action,
           CASE WHEN deleted.IsCurrent = 1 AND inserted.IsCurrent = 0 THEN 1 ELSE 0 END,
           CASE WHEN deleted.Scd1Hash <> src.Scd1Hash                 THEN 1 ELSE 0 END,
           src.CustomerCode, src.CustomerName, src.Email, src.CurrentAddress, src.City,
           src.MembershipLevel, src.ExtractDate, src.BatchId
    INTO #merge_out
           (MergeAction, ExpiredVersion, Scd1Changed,
            CustomerCode, CustomerName, Email, CurrentAddress, City,
            MembershipLevel, ExtractDate, BatchId);

    /* ---------- 2. new SCD2 versions for the expired ones ---------- */
    INSERT INTO dbo.d_customer
           (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel,
            ValidFrom, ValidTo, IsCurrent, InsertBatchId, InsertedAt)
    SELECT  CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel,
            ExtractDate, '9999-12-31', 1, BatchId, @startedAt
    FROM    #merge_out
    WHERE   ExpiredVersion = 1;

    SET @newVers = @@ROWCOUNT;

    /* ---------- 3. log ---------- */
    SELECT @newCust  = ISNULL(SUM(CASE WHEN MergeAction = N'INSERT' THEN 1 ELSE 0 END), 0),
           @updated  = ISNULL(SUM(CASE WHEN MergeAction = N'UPDATE' THEN 1 ELSE 0 END), 0),
           @expired  = ISNULL(SUM(CAST(ExpiredVersion AS int)), 0),
           @scd1Rows = ISNULL(SUM(CAST(Scd1Changed    AS int)), 0)
    FROM   #merge_out;

    SET @detail = CONCAT(N'new customers ', @newCust,
                         N', SCD2 expired ', @expired,
                         N', SCD2 new versions ', @newVers,
                         N', SCD1 rows overwritten ', @scd1Rows);

    INSERT INTO dbo.etl_load_log
           (BatchId, TableName, RowsRead, RowsInserted, RowsUpdated, Detail, StartedAt, FinishedAt)
    VALUES (@batchId, N'd_customer', @rowsRead, @newCust + @newVers, @updated, @detail, @startedAt, SYSDATETIME());

COMMIT TRANSACTION;

PRINT CONCAT(N'd_customer batch ', @batchId, N': read ', @rowsRead, N', inserted ', @newCust + @newVers,
             N', updated ', @updated, N' (', @detail, N')');
GO
