/* =====================================================================
   SCD1 / SCD2 demo  |  07 - stage INCREMENT 2
   ---------------------------------------------------------------------
   ExtractDate 2026-10-01, BatchId 2
   stg_customer = FULL snapshot of the source (6 customers)

     C001  address Vodickova 12 -> Dlouha 44            SCD1 only
     C002  Silver -> Gold                               SCD2 only
     C003  unchanged                                    no change
     C004  Plzen -> Brno (Kounicova 10), Bronze->Silver SCD1 + SCD2
     C005  unchanged                                    no change
     C006  Eva Kralova, Ostrava, Bronze                 NEW

   stg_sales = increment: 7 lines from October 2026
   Expected load result:
     d_customer: new customers 1, SCD2 expired 2, new versions 2, SCD1 rows overwritten 2
     f_sales   : +7 rows (935.00)
   ===================================================================== */
USE DWDemo;
GO
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

TRUNCATE TABLE dbo.stg_customer;
DELETE FROM dbo.stg_sales WHERE BatchId = 2;

INSERT INTO dbo.stg_customer
       (CustomerCode, CustomerName, Email, CurrentAddress, City, MembershipLevel, ExtractDate, BatchId)
VALUES ('C001', N'Jan Novak',       N'jan.novak@example.com',       N'Dlouha 44',       N'Praha',   'Bronze', '2026-10-01', 2),
       ('C002', N'Petra Svobodova', N'petra.svobodova@example.com', N'Masarykova 5',    N'Brno',    'Gold',   '2026-10-01', 2),
       ('C003', N'Martin Dvorak',   N'martin.dvorak@example.com',   N'Nadrazni 20',     N'Ostrava', 'Gold',   '2026-10-01', 2),
       ('C004', N'Lucie Cerna',     N'lucie.cerna@example.com',     N'Kounicova 10',    N'Brno',    'Silver', '2026-10-01', 2),
       ('C005', N'Tomas Prochazka', N'tomas.prochazka@example.com', N'Horni namesti 3', N'Olomouc', 'Silver', '2026-10-01', 2),
       ('C006', N'Eva Kralova',     N'eva.kralova@example.com',     N'Stodolni 7',      N'Ostrava', 'Bronze', '2026-10-01', 2);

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
GO
