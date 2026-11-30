-- DP-600 Extended Lab A · Task A.2 · Create the Fabrikam warehouse objects
-- Where: warehouse fabrikam_dw > New SQL query. Safe to re-run (data is loaded in Task A.3).

-- 1 - Schemas: dim = conformed master data, rpt = reporting objects
IF SCHEMA_ID(N'dim') IS NULL EXEC (N'CREATE SCHEMA dim');
IF SCHEMA_ID(N'rpt') IS NULL EXEC (N'CREATE SCHEMA rpt');
GO

-- 2 - Store master data
--     varchar (not nvarchar): Fabric Warehouse stores strings as UTF-8, so "Staroměstská" fits in varchar.
DROP TABLE IF EXISTS dim.store;
CREATE TABLE dim.store
(
    store_id      varchar(10)   NOT NULL,
    store_name    varchar(100)  NOT NULL,
    city          varchar(50)   NOT NULL,
    country_code  char(2)       NOT NULL,
    store_format  varchar(20)   NOT NULL,
    opened_on     date          NOT NULL,
    seats         smallint      NOT NULL,
    open_hour     smallint      NOT NULL,
    close_hour    smallint      NOT NULL,
    latitude      decimal(9, 6) NULL,
    longitude     decimal(9, 6) NULL
);

-- 3 - Product master data
DROP TABLE IF EXISTS dim.product;
CREATE TABLE dim.product
(
    product_id      varchar(10)   NOT NULL,
    product_name    varchar(100)  NOT NULL,
    category        varchar(50)   NOT NULL,
    serving         varchar(10)   NOT NULL,
    list_price_eur  decimal(6, 2) NOT NULL,
    unit_cost_eur   decimal(6, 2) NOT NULL,
    launched_on     date          NULL
);

-- 4 - Keys are metadata only in Fabric Warehouse (NOT ENFORCED): they document the model
--     and help tools and the optimizer, but duplicates are not rejected.
ALTER TABLE dim.store   ADD CONSTRAINT pk_store   PRIMARY KEY NONCLUSTERED (store_id)   NOT ENFORCED;
ALTER TABLE dim.product ADD CONSTRAINT pk_product PRIMARY KEY NONCLUSTERED (product_id) NOT ENFORCED;

-- 5 - Check: two empty tables in two schemas
SELECT s.name AS schema_name, t.name AS table_name
FROM sys.tables AS t
JOIN sys.schemas AS s ON s.schema_id = t.schema_id
WHERE s.name IN ('dim', 'rpt')
ORDER BY schema_name, table_name;
