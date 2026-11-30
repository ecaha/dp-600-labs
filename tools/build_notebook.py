"""Build notebooks/extended-a/pos_simulator.ipynb from src/fabrikam/*.py.

The notebook must be self-contained (students import it into Fabric), so the demand
model, calibration and simulator are inlined into code cells.

Usage (from the repo root, after tools/generate_data.py):
  python tools/build_notebook.py
"""
from __future__ import annotations

import ast
import json
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SRC = REPO / "src" / "fabrikam"
OUT = REPO / "notebooks" / "extended-a" / "pos_simulator.ipynb"


def body_without_docstring(path: Path) -> str:
    """Module source minus the module docstring and `from __future__` imports."""
    src = path.read_text(encoding="utf-8")
    tree = ast.parse(src)
    lines = src.splitlines()
    drop = set()
    first = tree.body[0]
    if isinstance(first, ast.Expr) and isinstance(getattr(first, "value", None), ast.Constant):
        drop.update(range(first.lineno - 1, first.end_lineno))
    for node in tree.body:
        if isinstance(node, ast.ImportFrom) and node.module == "__future__":
            drop.update(range(node.lineno - 1, node.end_lineno))
    kept = [l for i, l in enumerate(lines) if i not in drop and not l.startswith("# from fabrikam")]
    return "\n".join(kept).strip() + "\n"


def code(src: str) -> dict:
    return {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [],
            "source": src.splitlines(keepends=True)}


def md(src: str) -> dict:
    return {"cell_type": "markdown", "metadata": {}, "source": src.splitlines(keepends=True)}


cells = [
    md("""# Fabrikam Roasters – POS simulator (DP-600 Extended Lab A)

Sends live **order lines** from the eight Fabrikam cafés to your eventstream's **custom endpoint**.
Traffic follows the same demand model as the sales history in OneLake, so a café that runs normally
lands close to 100 % of its usual pace.

1. Paste your **Connection string-primary key** into the settings cell.
2. Run the cells **one by one** down to **Warm-up** (it sends a trickle of sample orders for 5 minutes,
   so Fabric can detect the schema while you add the Eventhouse destination).
3. When the `orders_live` table exists, run **Open the cafés**. It sends the last 60 minutes of orders
   at once (backfill) and then new orders every 10 seconds for `RUN_MINUTES`. Leave it running.

> The connection string is a secret. Never commit a notebook that contains it to Git.
"""),
    code("%pip install azure-eventhub tzdata --quiet\n"),
    code("""# Settings
CONNECTION_STRING = ""        # paste "Connection string-primary key" from the custom endpoint (Event Hub > SAS Key Authentication)
RUN_MINUTES = 45              # how long to keep sending live orders after the backfill
BACKFILL_MINUTES = 60         # orders for the last N minutes are sent immediately
SEND_EVERY_SECONDS = 10
TIMEZONE = "Europe/Prague"    # all Fabrikam cafés (CZ, SK, AT) share this time zone
DEMO_HOUR = None              # None = real local time; outside 08:00-19:00 the simulator switches to 11 automatically
"""),
    md("### Demand model and engine\nNo need to read or change these two cells – just run them.\n"),
    code("# Fabrikam demand model (same as tools/generate_data.py in the lab repo)\n"
         + body_without_docstring(SRC / "model.py") + "\n"
         + body_without_docstring(SRC / "calibration.py")),
    code("# POS simulator engine\n" + body_without_docstring(SRC / "simulator.py")),
    md("### Warm-up\nSample orders dated 3 hours back (`channel = warmup`) - they never count in the live pulse.\n"
       "Stop the cell (■) once the `orders_live` table exists, or let it finish.\n"),
    code("warm_up(CONNECTION_STRING, minutes=5, timezone=TIMEZONE)\n"),
    md("### Open the cafés\nRe-run this cell whenever you need more live data.\n"),
    code("run(CONNECTION_STRING, run_minutes=RUN_MINUTES, backfill_minutes=BACKFILL_MINUTES,\n"
         "    every_seconds=SEND_EVERY_SECONDS, timezone=TIMEZONE, demo_hour=DEMO_HOUR)\n"),
]

notebook = {
    "cells": cells,
    "metadata": {
        "kernel_info": {"name": "jupyter", "jupyter_kernel_name": "python3.11"},
        "kernelspec": {"display_name": "Jupyter", "language": "Jupyter", "name": "jupyter"},
        "language_info": {"name": "python"},
        "microsoft": {"language": "python", "language_group": "jupyter_python"},
        "dependencies": {},
    },
    "nbformat": 4,
    "nbformat_minor": 5,
}

OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(json.dumps(notebook, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
print(f"wrote {OUT.relative_to(REPO)}")
