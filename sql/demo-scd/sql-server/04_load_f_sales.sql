/* =====================================================================
   SCD1 / SCD2 demo  |  04 - load f_sales
   ---------------------------------------------------------------------
   Run AFTER 03_load_d_customer.sql (dimensions first, then facts).
   Pattern: one set-based INSERT ... SELECT into the columnstore fact
     - surrogate keys via hash-joinable lookups
         DateKey     : d_date on OrderDate                          (-1 if outside the calendar)
         CustomerKey : version valid on OrderDate (range lookup)    (-1 if customer unknown)
       -> late-arriving lines land on the historically correct version
     - anti-join on the business key (nonclustered PK) = idempotent, re-runnable
     - WITH (TABLOCK) lets SQL Server use bulk-load optimisations
       (parallel insert, direct-to-compressed rowgroups for large batches)
     - row counts written to dbo.etl_load_log
   Preview the key lookups: explain_f_sales_load.sql (run after 03, before this script)
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

DECLARE @startedAt datetime2(0) = SYSDATETIME(),
        @batchId   int,
        @rowsRead  int,
        @inserted  int,
        @unknown   int,
        @detail    nvarchar(400);

SELECT @batchId = MAX(BatchId), @rowsRead = COUNT(*)
FROM   dbo.stg_sales;

BEGIN TRANSACTION;

    INSERT INTO dbo.f_sales WITH (TABLOCK)
           (DateKey, CustomerKey, SalesOrderNumber, SalesOrderLine,
            Quantity, UnitPrice, SalesAmount, LoadBatchId, LoadedAt)
    SELECT  ISNULL(dd.DateKey, -1),
            ISNULL(c.CustomerKey, -1),
            s.SalesOrderNumber,
            s.SalesOrderLine,
            s.Quantity,
            s.UnitPrice,
            CAST(s.Quantity * s.UnitPrice AS decimal(12,2)),
            s.BatchId,
            @startedAt
    FROM    dbo.stg_sales AS s
    LEFT JOIN dbo.d_date AS dd
           ON dd.[Date] = s.OrderDate
    LEFT JOIN dbo.d_customer AS c
           ON  c.CustomerCode = s.CustomerCode
           AND s.OrderDate >= c.ValidFrom
           AND s.OrderDate <= c.ValidTo
    WHERE NOT EXISTS (SELECT 1
                      FROM   dbo.f_sales AS f
                      WHERE  f.SalesOrderNumber = s.SalesOrderNumber
                        AND  f.SalesOrderLine   = s.SalesOrderLine);

    SET @inserted = @@ROWCOUNT;

    SELECT @unknown = COUNT(*)
    FROM   dbo.f_sales
    WHERE  LoadBatchId = @batchId
      AND  CustomerKey = -1;

    SET @detail = CONCAT(N'skipped (already loaded) ', @rowsRead - @inserted,
                         N', lines on unknown customer in batch ', @unknown);

    INSERT INTO dbo.etl_load_log
           (BatchId, TableName, RowsRead, RowsInserted, RowsUpdated, Detail, StartedAt, FinishedAt)
    VALUES (@batchId, N'f_sales', @rowsRead, @inserted, 0, @detail, @startedAt, SYSDATETIME());

COMMIT TRANSACTION;

PRINT CONCAT(N'f_sales batch ', @batchId, N': read ', @rowsRead, N', inserted ', @inserted, N' (', @detail, N')');
GO
