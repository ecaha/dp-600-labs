# Demo – SCD1 and SCD2 in the warehouse

Trainer demo for DP-600 day 2 (dimensional model). It loads a customer dimension with SCD1 attributes (`CustomerName`, `Email`, `CurrentAddress`, `City`) and an SCD2 attribute (`MembershipLevel`). It also loads a sales fact table and a date dimension from staging tables, across three increments.

**Instructions:** [training.caha.cloud → DP-600 → Demos → SCD1 and SCD2](https://training.caha.cloud/en/dp-600/demos/scd1-scd2/)

| Folder | Platform | Load technique |
|---|---|---|
| `sql-server/` | SQL Server 2016 SP1+ | Persisted hash columns, one `MERGE … OUTPUT` (SCD1 + SCD2 expiry + new customers), clustered columnstore fact, `99_run_all_sqlcmd.sql` for a dry run |
| `fabric-warehouse/` | Fabric Warehouse (trial) | Hashes in a staging view, `MERGE` (update only) + `INSERT` of missing current versions, `bigint IDENTITY`, `NOT ENFORCED` keys |

Both folders have the same script numbers and the same data, and give the same results:

| Script | Step |
|---|---|
| `01_create_structures.sql` | Tables, `d_date`, unknown members (re-run = reset) |
| `02_stage_increment_1.sql` | Increment 1: customer snapshot + sales |
| `explain_d_customer_load.sql` | *Read-only:* what the next customer load will do |
| `03_load_d_customer.sql` | Load the dimension |
| `explain_f_sales_load.sql` | *Read-only:* how staged sales resolve their keys |
| `04_load_f_sales.sql` | Load the fact table |
| `05_observe_changes.sql` | Observe history, as-was vs as-is, load log |
| `06_clear_staging.sql` | Clear staging |
| `07_stage_increment_2.sql` | Increment 2 |
| `08_stage_increment_3.sql` | Increment 3 |

Order: `01` → `02` → `03` → `04` → `05` → `06` → `07` → `03` → `04` → `06` → `05` → `08` → `03` → `04` → `06` → `05`
