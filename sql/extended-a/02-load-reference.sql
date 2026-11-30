-- DP-600 Extended Lab A · Task A.3 · Load master data straight from OneLake files
-- Where: warehouse fabrikam_dw > New SQL query.
-- Before you run: replace <workspace-id> and <lakehouse-id> with the two GUIDs from the browser
-- address bar while the lakehouse is open:
--   https://app.fabric.microsoft.com/groups/<workspace-id>/lakehouses/<lakehouse-id>?...
-- (Edit > Replace in the editor replaces all occurrences at once.)
-- OneLake paths in COPY INTO and OPENROWSET use IDs - friendly names are not accepted.

-- 1 - Peek into the file before loading it (OPENROWSET over OneLake)
SELECT TOP 10 *
FROM OPENROWSET(
    BULK 'https://onelake.dfs.fabric.microsoft.com/<workspace-id>/<lakehouse-id>/Files/raw/reference/stores.csv',
    HEADER_ROW = TRUE
) AS stores;

-- 2 - Load stores (TRUNCATE first keeps the script re-runnable)
TRUNCATE TABLE dim.store;
COPY INTO dim.store
FROM 'https://onelake.dfs.fabric.microsoft.com/<workspace-id>/<lakehouse-id>/Files/raw/reference/stores.csv'
WITH (
    FILE_TYPE = 'CSV',
    FIRSTROW = 2            -- skip the header row
);

-- 3 - Load products
TRUNCATE TABLE dim.product;
COPY INTO dim.product
FROM 'https://onelake.dfs.fabric.microsoft.com/<workspace-id>/<lakehouse-id>/Files/raw/reference/products.csv'
WITH (
    FILE_TYPE = 'CSV',
    FIRSTROW = 2
);

-- 4 - Check: 8 stores, 26 products, diacritics intact
SELECT 'dim.store' AS table_name, COUNT(*) AS row_count FROM dim.store
UNION ALL
SELECT 'dim.product', COUNT(*) FROM dim.product;

SELECT store_id, store_name, city FROM dim.store ORDER BY store_id;
