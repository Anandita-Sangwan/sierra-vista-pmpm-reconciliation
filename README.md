# Sierra Vista Health Alliance — Q2 2026 PMPM Reconciliation

Synthetic analytics rebuild for board-ready PMPM by LOB (and provider group), reconciled to finance.

## Locked rules (Stage 1)

| Rule | Value |
|------|--------|
| Reporting period | Q2 2026 (`2026-04-01` … `2026-06-30`) |
| Snapshot | `2026-12-04` |
| Finance target (Yuki Novak) | **$35,567.54** Q2 net paid (ex-capitation); tie within **0.5%** (±$177.84) |
| Primary grain | `(lob, year_month)` |
| Breakdown grain | `(lob, group_id, year_month)` |
| Member-month | Any active day in month = 1 MM; blank `term_date` = open; include zero-claim members |
| Group attribution | Highest-spend `group_id` that month; else `Unassigned` |
| Claims | Whole-`claim_id` latest `received_date`; void (`bill_freq=8`) → $0 paid |
| Providers | `service_date` between `eff_from` and `COALESCE(eff_to, 2099-12-31)` |
| Incomplete flag | `DATE_DIFF('day', month_end, DATE '2026-12-04') <= 120` |
| PHI | Raw CSVs stay in local `data/` (gitignored); commit only code, docs, aggregate outputs |

## Setup

```bash
cd sierra-vista-pmpm-reconciliation
python3 -m pip install duckdb pandas
# Place claims.csv, eligibility.csv, providers.csv into data/
python3 run_pipeline.py
```

## Outputs (safe to share)

- `outputs/reconciled_pmpm_lob_month.csv`
- `outputs/reconciled_pmpm_group_month.csv`
- `outputs/reconciliation_bridge.csv`

## SQL layout

1. `sql/00_profile.sql` — raw audits  
2. `sql/01_staging.sql` — claim versions, providers, member-month spine  
3. `sql/02_intermediate.sql` — group map + highest-spend attribution  
4. `sql/03_mart_pmpm.sql` — PMPM marts + reconciliation bridge  
