/* =====================================================================
   SCD1 / SCD2 demo  |  05 - observe changes
   ---------------------------------------------------------------------
   Run after every load (baseline after increment 1, then after 2 and 3).
   Each numbered block can be highlighted and executed on its own.
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;

/* 1. Staging - anything waiting to be loaded? */
SELECT 'stg_customer' AS TableName, COUNT(*) AS RowCnt FROM dbo.stg_customer
UNION ALL
SELECT 'stg_sales',                 COUNT(*)           FROM dbo.stg_sales;

/* 2. d_customer - full history (all versions)
      SCD2: a new row per MembershipLevel change, old row closed (ValidTo, IsCurrent = 0)
      SCD1: CurrentAddress / City / Email identical in all versions of a customer */
SELECT CustomerKey, CustomerCode, CustomerName, Email, CurrentAddress, City,
       MembershipLevel, ValidFrom, ValidTo, IsCurrent, InsertBatchId, UpdateBatchId
FROM   dbo.d_customer
WHERE  CustomerKey > 0
ORDER BY CustomerCode, ValidFrom;

/* 3. Versions per customer */
SELECT CustomerCode, COUNT(*) AS Versions, MIN(ValidFrom) AS FirstValidFrom
FROM   dbo.d_customer
WHERE  CustomerKey > 0
GROUP BY CustomerCode
ORDER BY CustomerCode;

/* 4. Point in time - the customer dimension "as of" a date
      try 2026-09-15, 2026-10-15, 2026-11-15
      note: SCD1 columns always show the CURRENT value, even for a past date */
DECLARE @AsOf date = '2026-09-15';

SELECT @AsOf AS AsOf, CustomerKey, CustomerCode, CustomerName, City, MembershipLevel, ValidFrom, ValidTo
FROM   dbo.d_customer
WHERE  CustomerKey > 0
  AND  @AsOf BETWEEN ValidFrom AND ValidTo
ORDER BY CustomerCode;

/* 5. Fact lines and the customer version each one points to */
SELECT f.LoadBatchId, f.SalesOrderNumber, f.SalesOrderLine, d.[Date] AS OrderDate,
       c.CustomerCode, f.CustomerKey, c.MembershipLevel AS LevelAtOrderDate, c.City,
       f.SalesAmount
FROM   dbo.f_sales    AS f
JOIN   dbo.d_date     AS d ON d.DateKey     = f.DateKey
JOIN   dbo.d_customer AS c ON c.CustomerKey = f.CustomerKey
ORDER BY d.[Date], f.SalesOrderNumber, f.SalesOrderLine;

/* 6. Revenue by MembershipLevel
      AS WAS : level valid when the sale happened  (join on the surrogate key stored in the fact)
      AS IS  : restated to the customer's CURRENT level (surrogate -> business key -> current row) */
WITH s AS
(
    SELECT hist.MembershipLevel AS LevelAsWas,
           cur.MembershipLevel  AS LevelAsIs,
           f.SalesAmount
    FROM   dbo.f_sales    AS f
    JOIN   dbo.d_customer AS hist ON hist.CustomerKey  = f.CustomerKey
    JOIN   dbo.d_customer AS cur  ON cur.CustomerCode  = hist.CustomerCode
                                 AND cur.IsCurrent     = 1
)
SELECT l.MembershipLevel,
       SUM(CASE WHEN s.LevelAsWas = l.MembershipLevel THEN s.SalesAmount ELSE 0 END) AS RevenueAsWas,
       SUM(CASE WHEN s.LevelAsIs  = l.MembershipLevel THEN s.SalesAmount ELSE 0 END) AS RevenueAsIs
FROM   (VALUES (1, 'Bronze'), (2, 'Silver'), (3, 'Gold'), (4, 'Unknown')) AS l(SortOrder, MembershipLevel)
CROSS JOIN s
GROUP BY l.SortOrder, l.MembershipLevel
ORDER BY l.SortOrder;

/* 7. Revenue by month and level (as was) - customers move between levels over time */
SELECT d.YearMonth, c.MembershipLevel, COUNT(*) AS Lines, SUM(f.SalesAmount) AS Revenue
FROM   dbo.f_sales    AS f
JOIN   dbo.d_date     AS d ON d.DateKey     = f.DateKey
JOIN   dbo.d_customer AS c ON c.CustomerKey = f.CustomerKey
GROUP BY d.YearMonth, c.MembershipLevel
ORDER BY d.YearMonth,
         CASE c.MembershipLevel WHEN 'Bronze' THEN 1 WHEN 'Silver' THEN 2 WHEN 'Gold' THEN 3 ELSE 4 END;

/* 8. Revenue by City - SCD1: history is restated,
      old sales follow the customer's CURRENT city (watch Plzen disappear after increment 2) */
SELECT c.City, SUM(f.SalesAmount) AS Revenue
FROM   dbo.f_sales    AS f
JOIN   dbo.d_customer AS c ON c.CustomerKey = f.CustomerKey
GROUP BY c.City
ORDER BY c.City;

/* 9. One customer's story: versions and the sales attached to each version */
DECLARE @Customer varchar(10) = 'C004';

SELECT c.CustomerKey, c.CustomerCode, c.MembershipLevel, c.ValidFrom, c.ValidTo, c.IsCurrent, c.City,
       COUNT(f.SalesOrderNumber)     AS SalesLines,
       SUM(ISNULL(f.SalesAmount, 0)) AS Revenue
FROM   dbo.d_customer AS c
LEFT JOIN dbo.f_sales AS f ON f.CustomerKey = c.CustomerKey
WHERE  c.CustomerCode = @Customer
GROUP BY c.CustomerKey, c.CustomerCode, c.MembershipLevel, c.ValidFrom, c.ValidTo, c.IsCurrent, c.City
ORDER BY c.ValidFrom;

/* 10. Load log - one row per table per load run (written by 03 and 04) */
SELECT LogId, BatchId, TableName, RowsRead, RowsInserted, RowsUpdated, Detail, StartedAt, FinishedAt
FROM   dbo.etl_load_log
ORDER BY LogId;
GO
