-- DP-600 Extended Lab A · Task A.4 · Materialize the "usual pace" baseline as a Delta table
-- Where: warehouse fabrikam_dw > New SQL query.
-- Why a table and not a view: other engines (the eventhouse in Task A.6) read warehouse data through
-- OneLake shortcuts, and a shortcut points to Delta tables - views exist only inside the SQL engine.

-- 1 - Average quantity per store, product, weekday and hour over the last 8 weeks of history
DROP TABLE IF EXISTS rpt.store_hour_baseline;

CREATE TABLE rpt.store_hour_baseline
AS
SELECT
    store_id,
    product_id,
    weekday_iso,
    sale_hour,
    CAST(SUM(quantity) / 8.0 AS float) AS expected_qty     -- 8 weeks = 8 occurrences of each weekday
FROM rpt.v_sales
WHERE sale_date > DATEADD(day, -56, (SELECT MAX(sale_date) FROM rpt.v_sales))
GROUP BY store_id, product_id, weekday_iso, sale_hour;

-- 2 - Check: a typical Monday per café (items per hour)
SELECT store_id, sale_hour, ROUND(SUM(expected_qty), 0) AS expected_items
FROM rpt.store_hour_baseline
WHERE weekday_iso = 1
GROUP BY store_id, sale_hour
ORDER BY store_id, sale_hour;
