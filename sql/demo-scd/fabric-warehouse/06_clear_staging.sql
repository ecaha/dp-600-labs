-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 06 Clear staging
-- Where: warehouse scd_demo > New SQL query.
-- Run after a successful load of d_customer and f_sales.

TRUNCATE TABLE dbo.stg_customer;
TRUNCATE TABLE dbo.stg_sales;

SELECT 'stg_customer' AS TableName, COUNT(*) AS RowCnt FROM dbo.stg_customer
UNION ALL
SELECT 'stg_sales',                 COUNT(*)           FROM dbo.stg_sales;
