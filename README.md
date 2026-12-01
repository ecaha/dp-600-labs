# DP-600 extended labs – Fabrikam Roasters

Lab files for the extended hands-on labs that accompany the Microsoft course **DP-600: Implementing Analytics Solutions Using Microsoft Fabric**.

**Instructions:** [training.caha.cloud → DP-600 → Labs](https://training.caha.cloud/en/dp-600/labs/)

Fabrikam Roasters is a fictional chain of eight specialty cafés in Czechia, Slovakia and Austria. All data in this repository is synthetic.

## Prerequisites

- A Microsoft Fabric trial (or any Fabric capacity) in your own tenant
- A browser – everything runs in the Fabric portal
- Optional, for the SQL Server variant of the SCD demo only: SQL Server 2016 SP1 or later

## Get the files

**Code** > **Download ZIP**, extract, and follow the lab instructions. Or clone:

```bash
git clone https://github.com/ecaha/dp-600-labs.git
```

## Content

| Path | Used in | What |
|---|---|---|
| `data/extended-a/sales_history/` | Extended Lab A | 12 monthly CSV files, hourly sales per café and product (Dec 2025 – Nov 2026, 744,371 rows) |
| `data/extended-a/reference/` | Extended Lab A | `stores.csv`, `products.csv` – master data |
| `sql/extended-a/` | Extended Lab A | Warehouse scripts: tables, `COPY INTO` from OneLake, views, baseline, verify |
| `kql/extended-a/` | Extended Lab A | KQL: explore, live pulse, product surges, unknown products, verify |
| `notebooks/extended-a/pos_simulator.ipynb` | Extended Lab A | Cloud POS simulator – sends live orders to an eventstream custom endpoint |
| `sql/demo-scd/fabric-warehouse/` | Demo SCD1/SCD2 | Fabric Warehouse: staging, `MERGE` + insert of new versions, fact load, explain and observe scripts |
| `sql/demo-scd/sql-server/` | Demo SCD1/SCD2 | Same demo for SQL Server 2016 SP1+: hash columns, `MERGE … OUTPUT`, columnstore fact, sqlcmd dry run |
| `src/fabrikam/` | – | Demand model and simulator source (the notebook is built from it) |
| `tools/` | – | `generate_data.py` (rebuilds `data/`), `build_notebook.py` (rebuilds the notebook) |

## Rebuild the data and the notebook

```bash
pip install numpy
python tools/generate_data.py     # deterministic (seed 600)
python tools/build_notebook.py
```

## Security note

The simulator needs the eventstream's connection string. Paste it only into your own copy of the notebook in Fabric – **never commit it** to this or any other repository.

## License

MIT – see [LICENSE](LICENSE).
