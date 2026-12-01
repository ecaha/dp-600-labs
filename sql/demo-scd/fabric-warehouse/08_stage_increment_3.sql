-- DP-600 Demo · SCD1 / SCD2 · Fabric Warehouse · 08 Stage increment 3
-- Where: warehouse scd_demo > New SQL query.
-- ExtractDate 2026-11-01, BatchId 3
-- stg_customer = FULL snapshot of the source (6 customers)
--   C001  Bronze -> Silver                       SCD2 (after the SCD1 change in increment 2)
--   C002  address Masarykova 5 -> Lidicka 30     SCD1 -> overwrites BOTH existing versions
--   C003  new e-mail                             SCD1
--   C004  Silver -> Gold                         SCD2 -> third version
--   C005  unchanged                              no change
--   C006  unchanged                              no change
-- stg_sales = increment: 7 lines, including
--   late-arriving lines : SO-1007/2 (Sep) and SO-1009/2 (Oct) for C004
--                         -> land on the Bronze and Silver versions
--   unknown customer    : SO-1018 for C099 (not in the source snapshot) -> CustomerKey -1
-- Expected load result:
--   d_customer: NewCustomers 0, NewScd2Versions 2, RowsUpdated 5
--   f_sales   : +7 rows (685.00), 1 line on the unknown customer

TRUNCATE TABLE dbo.stg_customer;
DELETE FROM dbo.stg_sales WHERE BatchId = 3;

INSERT INTO dbo.stg_customer
       (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId)
VALUES ('C001', 'Jan Novak',       'jan.novak@example.com',       'Dlouha 44',       'Praha',   'Silver', '2026-11-01', 3),
       ('C002', 'Petra Svobodova', 'petra.svobodova@example.com', 'Lidicka 30',      'Brno',    'Gold',   '2026-11-01', 3),
       ('C003', 'Martin Dvorak',   'm.dvorak@example.com',        'Nadrazni 20',     'Ostrava', 'Gold',   '2026-11-01', 3),
       ('C004', 'Lucie Cerna',     'lucie.cerna@example.com',     'Kounicova 10',    'Brno',    'Gold',   '2026-11-01', 3),
       ('C005', 'Tomas Prochazka', 'tomas.prochazka@example.com', 'Horni namesti 3', 'Olomouc', 'Silver', '2026-11-01', 3),
       ('C006', 'Eva Kralova',     'eva.kralova@example.com',     'Stodolni 7',      'Ostrava', 'Bronze', '2026-11-01', 3);

INSERT INTO dbo.stg_sales
       (SalesOrderNumber, SalesOrderLine, OrderDate, CustomerCode, Quantity, UnitPrice, BatchId)
VALUES ('SO-1007', 2, '2026-09-28', 'C004', 1,  20.00, 3),   -- late-arriving line, C004 was Bronze
       ('SO-1009', 2, '2026-10-06', 'C004', 1,  15.00, 3),   -- late-arriving line, C004 was Silver
       ('SO-1014', 1, '2026-11-03', 'C001', 2,  60.00, 3),   -- C001 now Silver
       ('SO-1015', 1, '2026-11-05', 'C004', 2, 150.00, 3),   -- C004 now Gold
       ('SO-1016', 1, '2026-11-12', 'C002', 1, 120.00, 3),
       ('SO-1017', 1, '2026-11-19', 'C006', 2,  25.00, 3),
       ('SO-1018', 1, '2026-11-20', 'C099', 1,  60.00, 3);   -- customer not in the dimension

SELECT CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId
FROM   dbo.stg_customer ORDER BY CustomerCode;
SELECT * FROM dbo.stg_sales ORDER BY BatchId, SalesOrderNumber, SalesOrderLine;
