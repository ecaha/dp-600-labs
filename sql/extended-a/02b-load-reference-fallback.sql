-- DP-600 Extended Lab A · Task A.3 · FALLBACK when COPY INTO / OPENROWSET from OneLake is not available
-- in your tenant (error mentioning the OneLake path or an unsupported source).
--
-- First, in the lakehouse fabrikam_lake: Files > raw > reference > stores.csv > ... > Load to Tables >
-- New table "ref_stores"; repeat for products.csv > "ref_products".
-- Then run this script in the warehouse: it copies the rows with a cross-database INSERT ... SELECT.

TRUNCATE TABLE dim.store;
INSERT INTO dim.store
    (store_id, store_name, city, country_code, store_format, opened_on, seats, open_hour, close_hour, latitude, longitude)
SELECT store_id, store_name, city, country_code, store_format,
       CAST(opened_on AS date), seats, open_hour, close_hour, latitude, longitude
FROM fabrikam_lake.dbo.ref_stores;

TRUNCATE TABLE dim.product;
INSERT INTO dim.product
    (product_id, product_name, category, serving, list_price_eur, unit_cost_eur, launched_on)
SELECT product_id, product_name, category, serving,
       list_price_eur, unit_cost_eur, CAST(launched_on AS date)
FROM fabrikam_lake.dbo.ref_products;

SELECT 'dim.store' AS table_name, COUNT(*) AS row_count FROM dim.store
UNION ALL
SELECT 'dim.product', COUNT(*) FROM dim.product;
