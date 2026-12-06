# Stage 2 submission copy-paste

## Repo URL (public)

https://github.com/Anandita-Sangwan/sierra-vista-pmpm-reconciliation

## One run command

```bash
.venv/bin/python run_pipeline.py
```

(from repo root, with CSVs in local `data/`)

## PMPM output

- `outputs/reconciled_pmpm_lob_month.csv`
- `outputs/reconciled_pmpm_lob_total.csv`

## AI-usage note (≤150 words) — paste into text field

I used Cursor (Composer) as a coding assistant to scaffold the DuckDB/SQL layout, draft `.gitignore` PHI guards, and iterate reconciliation SQL against Yuki’s $35,567.54 control. One query the AI got wrong first: filtering versioned paid to Q2 **service** dates for the finance tie-out, which understated the control by $1,030.63 (two March 2026 service lines still in the extract). I checked by summing extract-wide net paid after DISTINCT + whole-claim latest `received_date` + voids=$0 and matched $35,567.54 exactly. I owned the Stage 1 rule set (versioning, voids, Unassigned NPI, highest-spend MM attribution), the eligibility/equal-date decisions, DQ assertions that fail the run, README findings, and the commit cadence. Raw member-level CSVs were never committed.

## Decisions called out

1. **Claims outside eligibility:** keep in paid; DQ-flag if no overlapping elig span (none in extract).  
2. **Equal-date versions:** collapse exact duplicate rows with `SELECT DISTINCT`; winning claim version = latest `received_date` (all lines on that date).
