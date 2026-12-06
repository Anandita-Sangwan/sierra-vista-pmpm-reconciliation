"""Run DuckDB PMPM pipeline. Requires data/claims.csv, eligibility.csv, providers.csv."""
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent
SCRIPTS = [
    "sql/00_profile.sql",
    "sql/01_staging.sql",
    "sql/02_intermediate.sql",
    "sql/03_mart_pmpm.sql",
]


def run_sql_file(con: duckdb.DuckDBPyConnection, rel_path: str) -> None:
    text = (ROOT / rel_path).read_text()
    # DuckDB executes multi-statement scripts; print each result set when present
    for statement in duckdb.split_sql(text) if hasattr(duckdb, "split_sql") else [text]:
        stmt = statement.strip() if isinstance(statement, str) else str(statement).strip()
        if not stmt:
            continue
        res = con.execute(stmt)
        try:
            df = res.df()
            if df is not None and not df.empty:
                print(df.to_string(index=False))
                print()
        except Exception:
            pass


def main() -> None:
    missing = [
        p
        for p in ("data/claims.csv", "data/eligibility.csv", "data/providers.csv")
        if not (ROOT / p).exists()
    ]
    if missing:
        raise SystemExit(
            f"Missing {missing}. Drop Stage 2 CSVs into data/ then re-run."
        )

    con = duckdb.connect(":memory:")
    # Prefer single-shot execute per file (DuckDB runs all statements)
    for script in SCRIPTS:
        print(f"\n--- Executing {script} ---")
        sql = (ROOT / script).read_text()
        try:
            # Run whole script; DuckDB accepts multiple statements
            con.execute(sql)
            # For profile, re-run selects individually for visibility
            if script.endswith("00_profile.sql"):
                for part in sql.split(";"):
                    part = part.strip()
                    if part.upper().startswith("SELECT"):
                        print(con.execute(part).df().to_string(index=False))
                        print()
        except Exception as exc:
            # Fallback: statement-by-statement
            print(f"(retrying statements after: {exc})")
            for part in sql.split(";"):
                part = part.strip()
                if not part:
                    continue
                res = con.execute(part)
                try:
                    df = res.df()
                    if df is not None and len(df):
                        print(df.to_string(index=False))
                        print()
                except Exception:
                    pass

    out = ROOT / "outputs"
    out.mkdir(exist_ok=True)
    con.execute(
        "COPY mart_pmpm_lob_month TO 'outputs/reconciled_pmpm_lob_month.csv' (HEADER, DELIMITER ',')"
    )
    con.execute(
        "COPY mart_pmpm_group_month TO 'outputs/reconciled_pmpm_group_month.csv' (HEADER, DELIMITER ',')"
    )
    con.execute(
        "COPY reconciliation_bridge TO 'outputs/reconciliation_bridge.csv' (HEADER, DELIMITER ',')"
    )

    print("\n=== LOB x MONTH PMPM ===")
    print(con.execute("SELECT * FROM mart_pmpm_lob_month").df())
    print("\n=== GROUP x MONTH PMPM ===")
    print(con.execute("SELECT * FROM mart_pmpm_group_month").df())
    print("\n=== RECONCILIATION BRIDGE ===")
    print(con.execute("SELECT * FROM reconciliation_bridge").df())


if __name__ == "__main__":
    main()
