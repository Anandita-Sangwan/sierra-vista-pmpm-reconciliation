# Submission copy-paste

## Repo URL (public)

https://github.com/Anandita-Sangwan/sierra-vista-pmpm-reconciliation

## One run command

```bash
.venv/bin/python run_pipeline.py
```

(from repo root, with CSVs in local `data/` — raw files gitignored, never pushed)

## Outputs

- `outputs/reconciled_pmpm_lob_month.csv` (claims / capitation / total)
- `outputs/reconciled_pmpm_lob_total.csv`
- `outputs/reconciliation_bridge.csv`
- `CHANGE_NOTE.md` (Stage 3)

## AI-usage note (≤150 words) — paste into text field

```text
I used Cursor (Composer) to scaffold the DuckDB pipeline, PHI .gitignore, and Stage 2–3 SQL. One AI error: tying finance to Q2 service-only paid ($34,536.91) instead of extract-wide net after DISTINCT + whole-claim latest received_date + voids=$0—I fixed that to hit $35,567.54, then added capitation by coverage_month (not paid month) for $39,743.54 ($0 variance). I verified myself: LOB labels are MA/MEDICAID not Commercial; LOB totals use Σpaid/ΣMM not AVG(monthly PMPM); DISTINCT collapsed four exact dups with no conflicting paid on the same claim/line/received_date; Unassigned Q2 $1,005.30 is all blank NPI (PG-RIVER 41%); raw data/ CSVs are gitignored and untracked; pipeline fails loudly if capitation is missing. I owned rule decisions, DQ checks, README/CHANGE_NOTE, and commits.
```
