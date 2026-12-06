# Sierra Vista Health Alliance — Q2 2026 PMPM Reconciliation

SQL-first DuckDB pipeline that rebuilds a board-ready PMPM table by LOB (and provider group) from synthetic claims, eligibility, and provider extracts, reconciled to Finance.

## One run command

```bash
cd sierra-vista-pmpm-reconciliation
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
# place claims.csv eligibility.csv providers.csv capitation_q2_2026.csv in data/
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
| LOB labels (exact from CSVs) | **`MA`** and **`MEDICAID`** in both `claims.csv` and `eligibility.csv` (no `COMMERCIAL` / `COMM` string in this extract) |
| Period / snapshot | Q2 service months 2026-04..06 for PMPM; snapshot 2026-12-04 |
| Finance control | **$39,743.54** (Yuki Novak, claims + capitation); prior Stage 2 claims-only was $35,567.54 |
| Capitation | Load `capitation_q2_2026.csv`; aggregate alone by coverage month then add to FFS (no claim-line join) |
| PMPM parts | LOB outputs show **claims / capitation / total** paid and PMPM |
| Claim versions | Whole claim versioning: keep all lines on latest `received_date` |
| Equal-date / dups | `SELECT DISTINCT *` collapsed **4** exact duplicate rows (same claim, line, received_date, paid, freq). Different `line_no` values stay separate. Audit: **0** rows share `(claim, line, received_date)` with conflicting `paid_amt` |
| Voids (`bill_freq=8`) | Net paid = $0 |
| Claims outside eligibility | **Keep in paid, flag in DQ** if service date/LOB has no overlapping eligibility span (zero such rows in this extract) |
| Missing NPI | Keep; `group_id = Unassigned` |
| Member-months | Any active day in month = 1 MM; blank `term_date` = open; include zero-claim members |
| Group attribution | Highest Q2 spend `group_id` that month; else Unassigned (rolls up to LOB MM) |
| Providers | `service_date` between `eff_from` and `COALESCE(eff_to, 2099-12-31)` |
| Incomplete month | `DATE_DIFF(day, month_end, 2026-12-04) <= 120` |
| LOB Q2 total PMPM | **Σ paid ÷ Σ member-months** over Apr–Jun (not `AVG` of monthly PMPMs) |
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

Using exact LOB labels from the extracts (`MA`, `MEDICAID`): **MEDICAID** is the larger Q2 pool ($21,486 / 53 MM → **$405.40** PMPM) vs **MA** ($13,051 / 40 MM → **$326.27** PMPM), with totals as Σpaid/ΣMM not an average of monthly rates. Of $34,536.91 Q2 service spend, **PG-RIVER** leads at $14,221 (41%), then PG-SUMMIT $9,793 (28%) and PG-COAST $9,517 (28%). **Unassigned is $1,005.30 (2.9%) — all from blank `rendering_npi`**, not unmatched roster NPIs. Northstar’s miss was structural (every version/void summed; blank NPIs dropped). This rebuild zeros voids, versions once, keeps Unassigned, and ties Yuki’s $35,567.54 at $0. March service dollars ($1,031) sit in finance but outside Apr–Jun PMPM numerators.

## PHI

Raw CSVs stay in local `data/` (gitignored). Shared outputs are aggregates only.
