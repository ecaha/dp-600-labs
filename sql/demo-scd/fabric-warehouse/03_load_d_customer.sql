-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 03 Load d_customer
-- Where: warehouse scd_demo > New SQL query. Re-runnable: the same snapshot again = no changes.
--
-- Pattern (Fabric Warehouse MERGE has no OUTPUT clause and no hints, so the work is split in two):
--   1. MERGE over ALL versions, update only
--        SCD1 hash differs                      -> overwrite SCD1 columns in every version
--        current version and SCD2 hash differs  -> expire it (ValidTo = day before, IsCurrent = 0)
--   2. INSERT every snapshot customer that has NO current version after step 1
--        = brand-new customers + customers whose version was just expired
--      (self-healing: a customer that somehow lost its current row gets one again)
-- Both steps run in one transaction: if any statement fails, Fabric rolls the whole transaction back.
-- Keys are NOT ENFORCED in Fabric, so the script checks uniqueness of the snapshot itself.
-- Preview what will happen: explain_d_customer_load.sql

DECLARE @startedAt datetime2(0) = SYSDATETIME(),
        @batchId   int,
        @rowsRead  int,
        @newCust   int,
        @updated   int,
        @inserted  int;

SELECT @batchId = MAX(BatchId), @rowsRead = COUNT(*)
FROM   dbo.stg_customer;

-- guard 1: one row per customer (MERGE must not match a target row twice)
IF EXISTS (SELECT CustomerCode FROM dbo.stg_customer GROUP BY CustomerCode HAVING COUNT(*) > 1)
    THROW 50002, 'Duplicate CustomerCode in stg_customer. Nothing was loaded.', 1;

-- guard 2: new versions must start after the version they close (out-of-order batch)
IF EXISTS (SELECT 1
           FROM   dbo.stg_customer_v AS s
           JOIN   dbo.d_customer     AS d
                  ON  d.CustomerCode = s.CustomerCode
                  AND d.IsCurrent    = 1
           WHERE  d.Scd2Hash   <> s.Scd2Hash
             AND  s.ExtractDate <= d.ValidFrom)
    THROW 50001, 'Snapshot is not newer than the current versions (out-of-order or same-day batch). Nothing was loaded.', 1;

SELECT @newCust = COUNT(*)
FROM   dbo.stg_customer AS s
WHERE  NOT EXISTS (SELECT 1 FROM dbo.d_customer AS d WHERE d.CustomerCode = s.CustomerCode);

BEGIN TRANSACTION;

    -- 1 - SCD1 overwrite + SCD2 expire: one pass over all versions
    MERGE INTO dbo.d_customer AS tgt
    USING dbo.stg_customer_v AS src
       ON tgt.CustomerCode = src.CustomerCode            -- matches ALL versions of the customer
    WHEN MATCHED AND (    tgt.Scd1Hash <> src.Scd1Hash
                      OR (tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash)) THEN
        UPDATE SET
            CustomerName   = src.CustomerName,
            Email          = src.Email,
            CurrentAddress = src.CurrentAddress,
            City           = src.City,
            Scd1Hash       = src.Scd1Hash,
            ValidTo        = CASE WHEN tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash
                                  THEN DATEADD(DAY, -1, src.ExtractDate)
                                  ELSE tgt.ValidTo END,
            IsCurrent      = CASE WHEN tgt.IsCurrent = 1 AND tgt.Scd2Hash <> src.Scd2Hash
                                  THEN 0
                                  ELSE tgt.IsCurrent END,
            UpdateBatchId  = src.BatchId,
            UpdatedAt      = @startedAt;

    SET @updated = @@ROWCOUNT;

    -- 2 - new customers + new SCD2 versions: every snapshot customer without a current version
    INSERT INTO dbo.d_customer
           (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel,
            ValidFrom, ValidTo, IsCurrent, Scd1Hash, Scd2Hash, InsertBatchId, UpdateBatchId, InsertedAt, UpdatedAt)
    SELECT  s.CustomerCode, s.CustomerName, s.Email, s.CurrentAddress, s.City, s.MembershipLevel,
            s.ExtractDate, '9999-12-31', 1, s.Scd1Hash, s.Scd2Hash, s.BatchId, NULL, @startedAt, NULL
    FROM    dbo.stg_customer_v AS s
    WHERE   NOT EXISTS (SELECT 1
                        FROM   dbo.d_customer AS d
                        WHERE  d.CustomerCode = s.CustomerCode
                          AND  d.IsCurrent    = 1);

    SET @inserted = @@ROWCOUNT;

    -- 3 - log
    INSERT INTO dbo.etl_load_log
           (BatchId, TableName, RowsRead, RowsInserted, RowsUpdated, Detail, StartedAt, FinishedAt)
    VALUES (@batchId, 'd_customer', @rowsRead, @inserted, @updated,
            CONCAT('new customers ', @newCust, ', new SCD2 versions ', @inserted - @newCust,
                   ', rows updated (SCD1 and/or expired) ', @updated),
            @startedAt, SYSDATETIME());

COMMIT TRANSACTION;

SELECT @batchId            AS BatchId,
       'd_customer'        AS TableName,
       @rowsRead           AS RowsRead,
       @newCust            AS NewCustomers,
       @inserted - @newCust AS NewScd2Versions,
       @updated            AS RowsUpdated;
