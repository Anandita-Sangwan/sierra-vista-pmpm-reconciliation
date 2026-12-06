-- 1. Primary Output: LOB x Month PMPM (Q2 service months only)
CREATE OR REPLACE TABLE mart_pmpm_lob_month AS
WITH mm_agg AS (
    SELECT lob, year_month, month_end, COUNT(*) AS member_months
    FROM int_attributed_member_months
    GROUP BY 1, 2, 3
),
claims_agg AS (
    SELECT lob, service_month AS year_month, SUM(net_paid_amt) AS total_paid_amt
    FROM int_claims_enriched
    WHERE is_q2_service
    GROUP BY 1, 2
)
SELECT
    COALESCE(m.lob, c.lob) AS lob,
    COALESCE(m.year_month, c.year_month) AS year_month,
    COALESCE(m.member_months, 0) AS member_months,
    ROUND(COALESCE(c.total_paid_amt, 0.00), 2) AS total_paid_amt,
    ROUND(COALESCE(c.total_paid_amt, 0.00) / NULLIF(m.member_months, 0), 2) AS pmpm,
    CASE
        WHEN m.month_end IS NOT NULL
         AND DATE_DIFF('day', m.month_end, DATE '2026-12-04') <= 120 THEN TRUE
        ELSE FALSE
    END AS is_incomplete_month
FROM mm_agg m
FULL OUTER JOIN claims_agg c
    ON m.lob = c.lob AND m.year_month = c.year_month
ORDER BY 1, 2;

-- LOB totals across Q2
CREATE OR REPLACE TABLE mart_pmpm_lob_total AS
SELECT
    lob,
    'Q2-2026' AS period,
    SUM(member_months) AS member_months,
    ROUND(SUM(total_paid_amt), 2) AS total_paid_amt,
    ROUND(SUM(total_paid_amt) / NULLIF(SUM(member_months), 0), 2) AS pmpm
FROM mart_pmpm_lob_month
GROUP BY 1
ORDER BY 1;

-- 2. Breakdown: LOB x Provider Group x Month
CREATE OR REPLACE TABLE mart_pmpm_group_month AS
WITH mm_grp AS (
    SELECT lob, attributed_group_id AS group_id, year_month, month_end, COUNT(*) AS member_months
    FROM int_attributed_member_months
    GROUP BY 1, 2, 3, 4
),
claims_grp AS (
    SELECT lob, group_id, service_month AS year_month, SUM(net_paid_amt) AS total_paid_amt
    FROM int_claims_enriched
    WHERE is_q2_service
    GROUP BY 1, 2, 3
)
SELECT
    COALESCE(m.lob, c.lob) AS lob,
    COALESCE(m.group_id, c.group_id) AS group_id,
    COALESCE(m.year_month, c.year_month) AS year_month,
    COALESCE(m.member_months, 0) AS member_months,
    ROUND(COALESCE(c.total_paid_amt, 0.00), 2) AS total_paid_amt,
    ROUND(COALESCE(c.total_paid_amt, 0.00) / NULLIF(m.member_months, 0), 2) AS pmpm,
    CASE
        WHEN m.month_end IS NOT NULL
         AND DATE_DIFF('day', m.month_end, DATE '2026-12-04') <= 120 THEN TRUE
        ELSE FALSE
    END AS is_incomplete_month
FROM mm_grp m
FULL OUTER JOIN claims_grp c
    ON m.lob = c.lob AND m.group_id = c.group_id AND m.year_month = c.year_month
ORDER BY 1, 2, 3;

-- 3. Reconciliation bridge vs Yuki Novak $35,567.54
-- Finance control = extract-wide net paid after versioning (includes two Mar-2026 service lines).
CREATE OR REPLACE TABLE reconciliation_bridge AS
SELECT 1 AS step_order,
       'Raw extract paid (all versions/voids, all service dates)' AS step_name,
       ROUND(SUM(CAST(paid_amt AS DECIMAL(12,2))), 2) AS amount
FROM read_csv_auto('data/claims.csv')
UNION ALL
SELECT 2,
       'After exact-row dedupe + whole-claim latest received_date (voids still signed)',
       ROUND(SUM(raw_paid_amt), 2)
FROM stg_claims_deduped
UNION ALL
SELECT 3,
       'Reconciled net paid (voids = $0) — finance control grain',
       ROUND(SUM(net_paid_amt), 2)
FROM stg_claims_deduped
UNION ALL
SELECT 4,
       'Of which Q2 service (2026-04-01..06-30)',
       ROUND(SUM(net_paid_amt), 2)
FROM int_claims_enriched WHERE is_q2_service
UNION ALL
SELECT 5,
       'Of which pre-Q2 service in extract (Mar 2026)',
       ROUND(SUM(net_paid_amt), 2)
FROM int_claims_enriched WHERE NOT is_q2_service
UNION ALL
SELECT 6, 'Finance control total (Yuki Novak)', 35567.54
UNION ALL
SELECT 7,
       'Variance vs finance (reconciled net − control)',
       ROUND((SELECT SUM(net_paid_amt) FROM stg_claims_deduped) - 35567.54, 2);
