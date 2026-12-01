/* =====================================================================
   SCD1 / SCD2 demo  |  99 - run the whole demo unattended (dry run)
   ---------------------------------------------------------------------
   Set ScriptPath below to the folder with the scripts, then
   SSMS : Query > SQLCMD Mode, execute
   CLI  : sqlcmd -S <server> -E -I -i 99_run_all_sqlcmd.sql
          (-I = QUOTED_IDENTIFIER ON)
   ===================================================================== */
:setvar ScriptPath "C:\temp\dp-600-labs\sql\demo-scd\sql-server"
:on error exit

-- 1. structures + d_date
:r $(ScriptPath)\01_create_structures.sql

-- 2.-3. increment 1 -> load
:r $(ScriptPath)\02_stage_increment_1.sql
:r $(ScriptPath)\03_load_d_customer.sql
:r $(ScriptPath)\04_load_f_sales.sql

-- 4.-5. clear, increment 2 -> load -> clear
:r $(ScriptPath)\06_clear_staging.sql
:r $(ScriptPath)\07_stage_increment_2.sql
:r $(ScriptPath)\03_load_d_customer.sql
:r $(ScriptPath)\04_load_f_sales.sql
:r $(ScriptPath)\06_clear_staging.sql

-- 7.-8. increment 3 -> load -> clear
:r $(ScriptPath)\08_stage_increment_3.sql
:r $(ScriptPath)\03_load_d_customer.sql
:r $(ScriptPath)\04_load_f_sales.sql
:r $(ScriptPath)\06_clear_staging.sql

-- 6. observe the final state
:r $(ScriptPath)\05_observe_changes.sql
