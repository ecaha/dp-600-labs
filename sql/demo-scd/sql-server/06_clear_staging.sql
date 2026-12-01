/* =====================================================================
   SCD1 / SCD2 demo  |  06 - clear staging tables
   ---------------------------------------------------------------------
   Run after a successful load of d_customer and f_sales.
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;

TRUNCATE TABLE dbo.stg_customer;
TRUNCATE TABLE dbo.stg_sales;

SELECT 'stg_customer' AS TableName, COUNT(*) AS RowCnt FROM dbo.stg_customer
UNION ALL
SELECT 'stg_sales',                 COUNT(*)           FROM dbo.stg_sales;
GO
