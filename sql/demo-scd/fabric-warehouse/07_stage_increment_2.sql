-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 07 Stage increment 2
-- Where: warehouse scd_demo > New SQL query.
-- ExtractDate 2026-10-01, BatchId 2
-- stg_customer = FULL snapshot of the source (6 customers)
--   C001  address Vodickova 12 -> Dlouha 44            SCD1 only
--   C002  Silver -> Gold                               SCD2 only
--   C003  unchanged                                    no change
--   C004  Plzen -> Brno (Kounicova 10), Bronze->Silver SCD1 + SCD2
--   C005  unchanged                                    no change
--   C006  Eva Kralova, Ostrava, Bronze                 NEW
-- stg_sales = increment: 7 lines from October 2026
-- Expected load result:
--   d_customer: NewCustomers 1, NewScd2Versions 2, RowsUpdated 3
--   f_sales   : +7 rows (935.00)

TRUNCATE TABLE dbo.stg_customer;
DELETE FROM dbo.stg_sales WHERE BatchId = 2;

INSERT INTO dbo.stg_customer
       (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId)
VALUES ('C001', 'Jan Novak',       'jan.novak@example.com',       'Dlouha 44',       'Praha',   'Bronze', '2026-10-01', 2),
       ('C002', 'Petra Svobodova', 'petra.svobodova@example.com', 'Masarykova 5',    'Brno',    'Gold',   '2026-10-01', 2),
       ('C003', 'Martin Dvorak',   'martin.dvorak@example.com',   'Nadrazni 20',     'Ostrava', 'Gold',   '2026-10-01', 2),
       ('C004', 'Lucie Cerna',     'lucie.cerna@example.com',     'Kounicova 10',    'Brno',    'Silver', '2026-10-01', 2),
       ('C005', 'Tomas Prochazka', 'tomas.prochazka@example.com', 'Horni namesti 3', 'Olomouc', 'Silver', '2026-10-01', 2),
       ('C006', 'Eva Kralova',     'eva.kralova@example.com',     'Stodolni 7',      'Ostrava', 'Bronze', '2026-10-01', 2);

INSERT INTO dbo.stg_sales
       (SalesOrderNumber, SalesOrderLine, OrderDate, CustomerCode, Quantity, UnitPrice, BatchId)
VALUES ('SO-1008', 1, '2026-10-02', 'C002', 2, 120.00, 2),   -- C002 already Gold
       ('SO-1009', 1, '2026-10-06', 'C004', 1, 150.00, 2),   -- C004 already Silver
       ('SO-1010', 1, '2026-10-09', 'C006', 3,  25.00, 2),   -- new customer
       ('SO-1011', 1, '2026-10-15', 'C001', 1,  60.00, 2),
       ('SO-1011', 2, '2026-10-15', 'C001', 2,  15.00, 2),
       ('SO-1012', 1, '2026-10-21', 'C003', 1, 300.00, 2),
       ('SO-1013', 1, '2026-10-27', 'C005', 1,  80.00, 2);

SELECT CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId
FROM   dbo.stg_customer ORDER BY CustomerCode;
SELECT * FROM dbo.stg_sales ORDER BY BatchId, SalesOrderNumber, SalesOrderLine;
