-- DP-600 Extended Lab A · Task A.4 · One view over two engines: lakehouse history + warehouse master data
-- Where: warehouse fabrikam_dw > New SQL query.
-- fabrikam_lake.dbo.sales_history is read in place through the lakehouse SQL analytics endpoint
-- (cross-database query, three-part name) - no copy of the 744k rows.

-- 1 - Sales history enriched with store and product attributes
CREATE OR ALTER VIEW rpt.v_sales
AS
SELECT
    CAST(f.sale_date AS date)                                                    AS sale_date,
    CAST(f.sale_hour AS smallint)                                                AS sale_hour,
    -- ISO weekday 1 = Monday ... 7 = Sunday; 2000-01-03 was a Monday, so this does not depend on DATEFIRST
    CAST(DATEDIFF(day, '2000-01-03', CAST(f.sale_date AS date)) % 7 + 1 AS smallint) AS weekday_iso,
    f.store_id,
    s.store_name,
    s.city,
    s.country_code,
    s.store_format,
    f.product_id,
    p.product_name,
    p.category,
    p.serving,
    CAST(f.quantity AS int)                                                      AS quantity,
    CAST(f.net_amount_eur AS decimal(12, 2))                                     AS net_amount_eur,
    CAST(f.quantity * p.unit_cost_eur AS decimal(12, 2))                         AS cost_eur
FROM fabrikam_lake.dbo.sales_history AS f
JOIN dim.store   AS s ON s.store_id   = f.store_id
JOIN dim.product AS p ON p.product_id = f.product_id;
GO

-- 2 - Check: every history row finds its store and product (expect the same count as the lakehouse table)
SELECT
    (SELECT COUNT_BIG(*) FROM fabrikam_lake.dbo.sales_history) AS rows_in_lakehouse,
    (SELECT COUNT_BIG(*) FROM rpt.v_sales)                     AS rows_in_view;

-- 3 - First insight: revenue and gross margin by country and month
SELECT
    country_code,
    DATEFROMPARTS(YEAR(sale_date), MONTH(sale_date), 1) AS sales_month,
    SUM(net_amount_eur)                                 AS revenue_eur,
    SUM(net_amount_eur - cost_eur)                      AS gross_margin_eur
FROM rpt.v_sales
GROUP BY country_code, DATEFROMPARTS(YEAR(sale_date), MONTH(sale_date), 1)
ORDER BY sales_month, country_code;
