/* =====================================================================
   SCD1 / SCD2 demo  |  02 - stage INCREMENT 1 (initial load)
   ---------------------------------------------------------------------
   ExtractDate 2026-09-01, BatchId 1
   stg_customer = FULL snapshot of the source (5 customers)
     C001 Jan Novak        Praha    Bronze
     C002 Petra Svobodova  Brno     Silver
     C003 Martin Dvorak    Ostrava  Gold
     C004 Lucie Cerna      Plzen    Bronze
     C005 Tomas Prochazka  Olomouc  Silver
   stg_sales = increment: 8 lines from September 2026
   Expected load result: 5 new customers, 8 fact rows (945.00)
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- stg_customer has persisted computed columns
GO

-- a snapshot replaces the previous snapshot
TRUNCATE TABLE dbo.stg_customer;

-- sales increment: re-runnable
DELETE FROM dbo.stg_sales WHERE BatchId = 1;

INSERT INTO dbo.stg_customer
       (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId)
VALUES ('C001', N'Jan Novak',       N'jan.novak@example.com',       N'Vodickova 12',    N'Praha',   'Bronze', '2026-09-01', 1),
       ('C002', N'Petra Svobodova', N'petra.svobodova@example.com', N'Masarykova 5',    N'Brno',    'Silver', '2026-09-01', 1),
       ('C003', N'Martin Dvorak',   N'martin.dvorak@example.com',   N'Nadrazni 20',     N'Ostrava', 'Gold',   '2026-09-01', 1),
       ('C004', N'Lucie Cerna',     N'lucie.cerna@example.com',     N'Americka 8',      N'Plzen',   'Bronze', '2026-09-01', 1),
       ('C005', N'Tomas Prochazka', N'tomas.prochazka@example.com', N'Horni namesti 3', N'Olomouc', 'Silver', '2026-09-01', 1);

INSERT INTO dbo.stg_sales
       (SalesOrderNumber, SalesOrderLine, OrderDate, CustomerCode, Quantity, UnitPrice, BatchId)
VALUES ('SO-1001', 1, '2026-09-03', 'C001', 2,  25.00, 1),
       ('SO-1002', 1, '2026-09-05', 'C002', 1, 120.00, 1),
       ('SO-1002', 2, '2026-09-05', 'C002', 3,  15.00, 1),
       ('SO-1003', 1, '2026-09-10', 'C003', 1, 300.00, 1),
       ('SO-1004', 1, '2026-09-14', 'C004', 4,  20.00, 1),
       ('SO-1005', 1, '2026-09-18', 'C005', 2,  60.00, 1),
       ('SO-1006', 1, '2026-09-22', 'C002', 1,  80.00, 1),
       ('SO-1007', 1, '2026-09-28', 'C004', 1, 150.00, 1);

SELECT CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId
FROM   dbo.stg_customer ORDER BY CustomerCode;
SELECT * FROM dbo.stg_sales ORDER BY BatchId, SalesOrderNumber, SalesOrderLine;
GO
