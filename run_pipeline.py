"""Rebuild Sierra Vista Q2 2026 PMPM marts from raw CSVs.

Usage:
    python run_pipeline.py
"""
from __future__ import annotations

from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent
SCRIPTS = [
    "sql/00_profile.sql",
    "sql/01_staging.sql",
    "sql/02_intermediate.sql",
    "sql/03_mart_pmpm.sql",
    "sql/04_dq_checks.sql",
]
REQUIRED = (
    "data/claims.csv",
    "data/eligibility.csv",
    "data/providers.csv",
    "data/capitation_q2_2026.csv",
)


def main() -> None:
    missing = [p for p in REQUIRED if not (ROOT / p).exists()]
    if missing:
        raise SystemExit(
            f"Missing required inputs {missing}. "
            "Place claims, eligibility, providers, and capitation CSVs in data/."
        )

    con = duckdb.connect(":memory:")
    for script in SCRIPTS:
        print(f"\n--- Executing {script} ---")
        con.execute((ROOT / script).read_text())
        if script.endswith("00_profile.sql"):
            sql = (ROOT / script).read_text()
            for part in sql.split(";"):
                part = part.strip()
                if part.upper().startswith("SELECT"):
                    print(con.execute(part).df().to_string(index=False))
                    print()

    dq = con.execute(
        "SELECT check_name, observed, expected, variance, passed FROM dq_results ORDER BY 1"
    ).df()
    print("\n=== DQ RESULTS ===")
    print(dq.to_string(index=False))
    if not bool(dq["passed"].all()):
        failed = dq.loc[~dq["passed"], "check_name"].tolist()
        raise SystemExit(f"DQ checks failed: {failed}")

    out = ROOT / "outputs"
    out.mkdir(exist_ok=True)
    exports = {
        "mart_pmpm_lob_month": "outputs/reconciled_pmpm_lob_month.csv",
        "mart_pmpm_lob_total": "outputs/reconciled_pmpm_lob_total.csv",
        "mart_pmpm_group_month": "outputs/reconciled_pmpm_group_month.csv",
        "reconciliation_bridge": "outputs/reconciliation_bridge.csv",
        "dq_results": "outputs/dq_report.csv",
    }
    for table, path in exports.items():
        con.execute(f"COPY {table} TO '{path}' (HEADER, DELIMITER ',')")

    print("\n=== LOB x MONTH (claims / cap / total) ===")
    print(con.execute("SELECT * FROM mart_pmpm_lob_month").df().to_string(index=False))
    print("\n=== LOB Q2 TOTALS ===")
    print(con.execute("SELECT * FROM mart_pmpm_lob_total").df().to_string(index=False))
    print("\n=== RECONCILIATION BRIDGE ===")
    print(
        con.execute("SELECT * FROM reconciliation_bridge ORDER BY step_order")
        .df()
        .to_string(index=False)
    )
    print("\nWrote:", ", ".join(exports.values()))


if __name__ == "__main__":
    main()
