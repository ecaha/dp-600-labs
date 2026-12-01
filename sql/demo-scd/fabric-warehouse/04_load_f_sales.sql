-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 04 Load f_sales
-- Where: warehouse scd_demo > New SQL query. Run AFTER 03 (dimensions first, then facts).
--
-- Pattern: one set-based INSERT ... SELECT
--   DateKey     : d_date on OrderDate                          (-1 if outside the calendar)
--   CustomerKey : version valid on OrderDate (range lookup)    (-1 if the customer is unknown)
--                 -> late-arriving lines land on the historically correct version
--   anti-join on the business key -> re-runnable, lines already loaded are skipped
-- Keys are NOT ENFORCED in Fabric, so the script checks staging for duplicate lines itself.
-- Preview the key lookups: explain_f_sales_load.sql

DECLARE @startedAt datetime2(0) = SYSDATETIME(),
        @batchId   int,
        @rowsRead  int,
        @inserted  int,
        @unknown   int;

SELECT @batchId = MAX(BatchId), @rowsRead = COUNT(*)
FROM   dbo.stg_sales;

-- guard: one row per order line
IF EXISTS (SELECT 1 FROM dbo.stg_sales GROUP BY SalesOrderNumber, SalesOrderLine HAVING COUNT(*) > 1)
    THROW 50003, 'Duplicate order lines in stg_sales. Nothing was loaded.', 1;

BEGIN TRANSACTION;

    INSERT INTO dbo.f_sales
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

    INSERT INTO dbo.etl_load_log
           (BatchId, TableName, RowsRead, RowsInserted, RowsUpdated, Detail, StartedAt, FinishedAt)
    VALUES (@batchId, 'f_sales', @rowsRead, @inserted, 0,
            CONCAT('skipped (already loaded) ', @rowsRead - @inserted,
                   ', lines on unknown customer in batch ', @unknown),
            @startedAt, SYSDATETIME());

COMMIT TRANSACTION;

SELECT @batchId              AS BatchId,
       'f_sales'             AS TableName,
       @rowsRead             AS RowsRead,
       @inserted             AS RowsInserted,
       @rowsRead - @inserted AS RowsSkipped,
       @unknown              AS UnknownCustomerLines;
