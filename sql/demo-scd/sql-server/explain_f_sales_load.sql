/* =====================================================================
   SCD1 / SCD2 demo  |  explain_f_sales_load  (READ-ONLY)
   ---------------------------------------------------------------------
   Run AFTER 03_load_d_customer.sql and BEFORE 04_load_f_sales.sql.
   Shows how every staged sales line resolves its surrogate keys. Changes nothing.
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;

SELECT  s.SalesOrderNumber,
        s.SalesOrderLine,
        s.OrderDate,
        s.CustomerCode,
        ISNULL(c.CustomerKey, -1)  AS CustomerKey,
        c.MembershipLevel          AS LevelAtOrderDate,
        c.ValidFrom                AS VersionValidFrom,
        c.ValidTo                  AS VersionValidTo,
        c.IsCurrent                AS VersionIsCurrent,
        ISNULL(dd.DateKey, -1)     AS DateKey,
        CAST(s.Quantity * s.UnitPrice AS decimal(12,2)) AS SalesAmount,
        s.BatchId,
        CASE WHEN f.SalesOrderNumber IS NOT NULL THEN 'skip (already loaded)'
             WHEN c.CustomerKey IS NULL          THEN 'insert -> UNKNOWN customer (-1)'
             WHEN c.IsCurrent = 0                THEN 'insert -> historical version (late-arriving line)'
             ELSE                                     'insert'
        END AS PlannedAction
FROM    dbo.stg_sales AS s
LEFT JOIN dbo.d_date AS dd
       ON dd.[Date] = s.OrderDate
LEFT JOIN dbo.d_customer AS c
       ON  c.CustomerCode = s.CustomerCode
       AND s.OrderDate >= c.ValidFrom
       AND s.OrderDate <= c.ValidTo
LEFT JOIN dbo.f_sales AS f
       ON  f.SalesOrderNumber = s.SalesOrderNumber
       AND f.SalesOrderLine   = s.SalesOrderLine
ORDER BY s.OrderDate, s.SalesOrderNumber, s.SalesOrderLine;
GO
