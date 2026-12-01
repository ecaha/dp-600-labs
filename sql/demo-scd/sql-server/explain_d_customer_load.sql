/* =====================================================================
   SCD1 / SCD2 demo  |  explain_d_customer_load  (READ-ONLY)
   ---------------------------------------------------------------------
   Run AFTER staging an increment and BEFORE 03_load_d_customer.sql.
   Shows what the MERGE will do with the current snapshot. Changes nothing.
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;

/* 1. Planned action per customer in the snapshot (compared with the CURRENT version) */
SELECT s.CustomerCode,
       cur.MembershipLevel                          AS LevelInDW,
       s.MembershipLevel                            AS LevelInSource,
       cur.CurrentAddress                           AS AddressInDW,
       s.CurrentAddress                             AS AddressInSource,
       cur.City                                     AS CityInDW,
       s.City                                       AS CityInSource,
       LEFT(CONVERT(varchar(64), cur.Scd1Hash, 2), 12) AS Scd1HashDW,
       LEFT(CONVERT(varchar(64), s.Scd1Hash,   2), 12) AS Scd1HashSource,
       (SELECT COUNT(*) FROM dbo.d_customer AS v WHERE v.CustomerCode = s.CustomerCode) AS VersionsInDW,
       CASE
           WHEN cur.CustomerKey IS NULL                                     THEN 'NEW customer -> insert first version'
           WHEN cur.Scd2Hash <> s.Scd2Hash AND cur.Scd1Hash <> s.Scd1Hash   THEN 'SCD2 + SCD1  -> overwrite all versions, expire current, insert new version'
           WHEN cur.Scd2Hash <> s.Scd2Hash                                  THEN 'SCD2         -> expire current version, insert new version'
           WHEN cur.Scd1Hash <> s.Scd1Hash                                  THEN 'SCD1         -> overwrite attributes in all versions'
           ELSE                                                                  'no change    -> skip'
       END AS PlannedAction
FROM   dbo.stg_customer AS s
LEFT JOIN dbo.d_customer AS cur
       ON  cur.CustomerCode = s.CustomerCode
       AND cur.IsCurrent    = 1
ORDER BY s.CustomerCode;

/* 2. Customers in the DW but not in the snapshot (deleted in source) -> left untouched */
SELECT d.CustomerCode, d.CustomerName, d.MembershipLevel,
       'not in source snapshot -> left as is' AS PlannedAction
FROM   dbo.d_customer AS d
WHERE  d.IsCurrent = 1
  AND  d.CustomerKey > 0
  AND  NOT EXISTS (SELECT 1 FROM dbo.stg_customer AS s WHERE s.CustomerCode = d.CustomerCode);

/* 3. Expected row counts of the load */
SELECT
    (SELECT COUNT(*) FROM dbo.stg_customer)                                   AS RowsRead,
    (SELECT COUNT(*)
     FROM   dbo.stg_customer AS s
     WHERE  NOT EXISTS (SELECT 1 FROM dbo.d_customer AS d
                        WHERE d.CustomerCode = s.CustomerCode))                AS NewCustomers,
    (SELECT COUNT(*)
     FROM   dbo.stg_customer AS s
     JOIN   dbo.d_customer   AS d ON d.CustomerCode = s.CustomerCode AND d.IsCurrent = 1
     WHERE  d.Scd2Hash <> s.Scd2Hash)                                          AS Scd2ExpiredAndNewVersions,
    (SELECT COUNT(*)
     FROM   dbo.stg_customer AS s
     JOIN   dbo.d_customer   AS d ON d.CustomerCode = s.CustomerCode
     WHERE  d.Scd1Hash <> s.Scd1Hash)                                          AS Scd1RowsOverwritten;

/* 4. Out-of-order check - rows listed here make 03 stop with error 50001 */
SELECT s.CustomerCode, s.ExtractDate AS SnapshotDate, d.ValidFrom AS CurrentVersionValidFrom
FROM   dbo.stg_customer AS s
JOIN   dbo.d_customer   AS d ON d.CustomerCode = s.CustomerCode AND d.IsCurrent = 1
WHERE  d.Scd2Hash    <> s.Scd2Hash
  AND  s.ExtractDate <= d.ValidFrom;
GO
