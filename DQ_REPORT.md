# DQ report & reconciliation

## Checks run

| Check | Result |
|-------|--------|
| Finance tie-out (≤0.5% of $35,567.54) | **PASS** — variance **$0.00** |
| Group MM sum = LOB MM | **PASS** — 93 = 93 |
| No `(claim_id, line_no)` fan-out after provider join | **PASS** |
| Unique `(lob, year_month)` grain | **PASS** — 6 rows |

See `outputs/dq_report.csv` for machine-readable results (pipeline fails if any check fails).

## Reconciliation to control total (line by line)

| Step | Amount |
|------|--------|
| Raw extract paid (all versions/voids, all service dates) | $77,608.66 |
| After exact-row dedupe + whole-claim latest `received_date` (voids still signed) | $33,406.71 |
| Reconciled net paid (**voids = $0**) = finance grain | **$35,567.54** |
| — of which Q2 service (Apr–Jun 2026) | $34,536.91 |
| — of which pre-Q2 service in extract (Mar 2026) | $1,030.63 |
| Finance control (Yuki Novak) | **$35,567.54** |
| **Variance** | **$0.00** |

Notes:
- Moving voids from signed negatives to $0 *increases* net paid (winning void rows carry negative `paid_amt`).
- Exact duplicate claim lines were collapsed before versioning (**4** rows; no conflicting `paid_amt` on the same claim/line/received_date).
- Two March 2026 service lines remain in the finance book; they are included in the control tie-out but excluded from Apr–Jun PMPM numerators.
- LOB strings in data: **`MA`**, **`MEDICAID`** (claims + eligibility aligned).
- LOB Q2 PMPM = Σ paid / Σ MM (verified against monthly rollup; `AVG(monthly pmpm)` would understate).
- Q2 Unassigned = **$1,005.30**, 100% blank NPI; top group **PG-RIVER** $14,221.47.
