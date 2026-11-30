-- DP-600 Extended Lab A · Verify the warehouse side of the lab
-- Where: warehouse fabrikam_dw > New SQL query. Every row should show status = OK.

WITH checks AS (
    SELECT 'lakehouse sales_history rows' AS check_name,
           (SELECT COUNT_BIG(*) FROM fabrikam_lake.dbo.sales_history) AS actual, CAST(744371 AS bigint) AS expected
    UNION ALL
    SELECT 'dim.store rows', (SELECT COUNT_BIG(*) FROM dim.store), 8
    UNION ALL
    SELECT 'dim.product rows (27 after the fix in Task A.6)', (SELECT COUNT_BIG(*) FROM dim.product), 27
    UNION ALL
    SELECT 'rpt.v_sales rows = history rows (no orphan keys)', (SELECT COUNT_BIG(*) FROM rpt.v_sales), 744371
    UNION ALL
    SELECT 'rpt.store_hour_baseline has rows for all 7 weekdays',
           (SELECT COUNT_BIG(DISTINCT weekday_iso) FROM rpt.store_hour_baseline), 7
)
SELECT check_name, actual, expected,
       CASE WHEN actual = expected THEN 'OK' ELSE 'CHECK' END AS status
FROM checks;
