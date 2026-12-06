# Sierra Vista Health Alliance — Q2 2026 PMPM Reconciliation

SQL-first DuckDB pipeline that rebuilds a board-ready PMPM table by LOB (and provider group) from synthetic claims, eligibility, and provider extracts, reconciled to Finance.

## One run command

```bash
cd sierra-vista-pmpm-reconciliation
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
# place claims.csv eligibility.csv providers.csv in data/
.venv/bin/python run_pipeline.py
```

## Outputs (no member identifiers)

| File | Grain |
|------|--------|
| `outputs/reconciled_pmpm_lob_month.csv` | LOB × month |
| `outputs/reconciled_pmpm_lob_total.csv` | LOB × Q2 total |
| `outputs/reconciled_pmpm_group_month.csv` | LOB × group × month |
| `outputs/reconciliation_bridge.csv` | Finance tie-out steps |
| `outputs/dq_report.csv` | Automated DQ checks |

## Locked rules & decided rules

| Topic | Rule |
|-------|------|
| Period / snapshot | Q2 service months 2026-04..06 for PMPM; snapshot 2026-12-04 |
| Finance control | **$35,567.54** (Yuki Novak); tie within 0.5% |
| Claim versions | Whole `claim_id`: keep all lines on latest `received_date` |
| Equal-date / dups | `SELECT DISTINCT` collapses exact duplicate rows; if same date has multiple freqs, lines on that winning date are retained |
| Voids (`bill_freq=8`) | Net paid = $0 |
| Claims outside eligibility | **Keep in paid, flag in DQ** if service date/LOB has no overlapping eligibility span (zero such rows in this extract) |
| Missing NPI | Keep; `group_id = Unassigned` |
| Member-months | Any active day in month = 1 MM; blank `term_date` = open; include zero-claim members |
| Group attribution | Highest Q2 spend `group_id` that month; else Unassigned (rolls up to LOB MM) |
| Providers | `service_date` between `eff_from` and `COALESCE(eff_to, 2099-12-31)` |
| Incomplete month | `DATE_DIFF(day, month_end, 2026-12-04) <= 120` |
| Finance grain note | Control total matches **extract-wide** versioned net paid (includes 2 Mar-2026 service lines = $1,030.63). Q2 PMPM numerators use Apr–Jun service only. |

## Lineage

```
data/claims.csv ─┐
data/eligibility.csv ─┼─ sql/01_staging.sql ─► stg_* ─ sql/02_intermediate.sql ─► int_*
data/providers.csv ─┘                                              │
                                                                   ▼
                                                    sql/03_mart_pmpm.sql ─► mart_* + bridge
                                                                   │
                                                    sql/04_dq_checks.sql ─► dq_results
                                                                   ▼
                                                              outputs/*.csv
```

## DQ report (what we check)

1. **Finance tie-out** — extract-wide reconciled net paid vs $35,567.54 within 0.5%  
2. **MM rollup** — group member-months sum to LOB member-months  
3. **No claim-line fan-out** — enriched rows unique on `(claim_id, line_no)`  
4. **Grain uniqueness** — one row per `(lob, year_month)` in the primary mart  

## Findings (≤150 words)

Medicaid is the larger Q2 cost pool versus MA on both paid dollars and PMPM in several months. Provider-group concentration (especially Summit / River / Coast) plus an `Unassigned` bucket for missing NPIs are the actionable slices—not member-level outliers. Prior Northstar breakages were structural: summing every claim version/void and dropping blank NPIs. This rebuild zeros voids, keeps one claim version, retains Unassigned spend, and ties to Yuki’s control total. Two March service claims sit in the finance book ($1,030.63); they are in the recon total but outside Apr–Jun PMPM numerators—call that out so the board does not confuse extract-wide paid with Q2-service PMPM. Next: monitor Unassigned NPI volume and Stage 3 capitation as a separate monthly grain before combining with FFS.

## PHI

Raw CSVs stay in local `data/` (gitignored). Shared outputs are aggregates only.
