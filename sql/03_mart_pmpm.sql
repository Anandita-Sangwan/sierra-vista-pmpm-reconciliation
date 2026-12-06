-- Capitation aggregated independently at (lob, year_month) / (lob, group_id, year_month)
CREATE OR REPLACE TABLE int_capitation_lob_month AS
SELECT
    lob,
    year_month,
    SUM(cap_paid_amt) AS capitation_paid_amt
FROM stg_capitation
GROUP BY 1, 2;

CREATE OR REPLACE TABLE int_capitation_group_month AS
SELECT
    lob,
    group_id,
    year_month,
    SUM(cap_paid_amt) AS capitation_paid_amt
FROM stg_capitation
GROUP BY 1, 2, 3;

-- 1. Primary: LOB × month with claims / capitation / total
CREATE OR REPLACE TABLE mart_pmpm_lob_month AS
WITH mm_agg AS (
    SELECT lob, year_month, month_end, COUNT(*) AS member_months
    FROM int_attributed_member_months
    GROUP BY 1, 2, 3
),
claims_agg AS (
    SELECT lob, service_month AS year_month, SUM(net_paid_amt) AS claims_paid_amt
    FROM int_claims_enriched
    WHERE is_q2_service
    GROUP BY 1, 2
)
SELECT
    COALESCE(m.lob, c.lob, k.lob) AS lob,
    COALESCE(m.year_month, c.year_month, k.year_month) AS year_month,
    COALESCE(m.member_months, 0) AS member_months,
    ROUND(COALESCE(c.claims_paid_amt, 0.00), 2) AS claims_paid_amt,
    ROUND(COALESCE(k.capitation_paid_amt, 0.00), 2) AS capitation_paid_amt,
    ROUND(COALESCE(c.claims_paid_amt, 0.00) + COALESCE(k.capitation_paid_amt, 0.00), 2) AS total_paid_amt,
    ROUND(COALESCE(c.claims_paid_amt, 0.00) / NULLIF(m.member_months, 0), 2) AS claims_pmpm,
    ROUND(COALESCE(k.capitation_paid_amt, 0.00) / NULLIF(m.member_months, 0), 2) AS capitation_pmpm,
    ROUND(
        (COALESCE(c.claims_paid_amt, 0.00) + COALESCE(k.capitation_paid_amt, 0.00))
        / NULLIF(m.member_months, 0),
        2
    ) AS total_pmpm,
    CASE
        WHEN m.month_end IS NOT NULL
         AND DATE_DIFF('day', m.month_end, DATE '2026-12-04') <= 120 THEN TRUE
        ELSE FALSE
    END AS is_incomplete_month
FROM mm_agg m
FULL OUTER JOIN claims_agg c
    ON m.lob = c.lob AND m.year_month = c.year_month
FULL OUTER JOIN int_capitation_lob_month k
    ON COALESCE(m.lob, c.lob) = k.lob
   AND COALESCE(m.year_month, c.year_month) = k.year_month
ORDER BY 1, 2;

-- LOB Q2 totals (Σ components / Σ MM)
CREATE OR REPLACE TABLE mart_pmpm_lob_total AS
SELECT
    lob,
    'Q2-2026' AS period,
    SUM(member_months) AS member_months,
    ROUND(SUM(claims_paid_amt), 2) AS claims_paid_amt,
    ROUND(SUM(capitation_paid_amt), 2) AS capitation_paid_amt,
    ROUND(SUM(total_paid_amt), 2) AS total_paid_amt,
    ROUND(SUM(claims_paid_amt) / NULLIF(SUM(member_months), 0), 2) AS claims_pmpm,
    ROUND(SUM(capitation_paid_amt) / NULLIF(SUM(member_months), 0), 2) AS capitation_pmpm,
    ROUND(SUM(total_paid_amt) / NULLIF(SUM(member_months), 0), 2) AS total_pmpm
FROM mart_pmpm_lob_month
GROUP BY 1
ORDER BY 1;

-- 2. Breakdown: LOB × group × month (claims + cap combined after separate aggs)
CREATE OR REPLACE TABLE mart_pmpm_group_month AS
WITH mm_grp AS (
    SELECT lob, attributed_group_id AS group_id, year_month, month_end, COUNT(*) AS member_months
    FROM int_attributed_member_months
    GROUP BY 1, 2, 3, 4
),
claims_grp AS (
    SELECT lob, group_id, service_month AS year_month, SUM(net_paid_amt) AS claims_paid_amt
    FROM int_claims_enriched
    WHERE is_q2_service
    GROUP BY 1, 2, 3
)
SELECT
    COALESCE(m.lob, c.lob, k.lob) AS lob,
    COALESCE(m.group_id, c.group_id, k.group_id) AS group_id,
    COALESCE(m.year_month, c.year_month, k.year_month) AS year_month,
    COALESCE(m.member_months, 0) AS member_months,
    ROUND(COALESCE(c.claims_paid_amt, 0.00), 2) AS claims_paid_amt,
    ROUND(COALESCE(k.capitation_paid_amt, 0.00), 2) AS capitation_paid_amt,
    ROUND(COALESCE(c.claims_paid_amt, 0.00) + COALESCE(k.capitation_paid_amt, 0.00), 2) AS total_paid_amt,
    ROUND(
        (COALESCE(c.claims_paid_amt, 0.00) + COALESCE(k.capitation_paid_amt, 0.00))
        / NULLIF(m.member_months, 0),
        2
    ) AS total_pmpm,
    CASE
        WHEN m.month_end IS NOT NULL
         AND DATE_DIFF('day', m.month_end, DATE '2026-12-04') <= 120 THEN TRUE
        ELSE FALSE
    END AS is_incomplete_month
FROM mm_grp m
FULL OUTER JOIN claims_grp c
    ON m.lob = c.lob AND m.group_id = c.group_id AND m.year_month = c.year_month
FULL OUTER JOIN int_capitation_group_month k
    ON COALESCE(m.lob, c.lob) = k.lob
   AND COALESCE(m.group_id, c.group_id) = k.group_id
   AND COALESCE(m.year_month, c.year_month) = k.year_month
ORDER BY 1, 2, 3;

-- 3. Reconciliation bridge vs corrected finance control $39,743.54
CREATE OR REPLACE TABLE reconciliation_bridge AS
SELECT 1 AS step_order,
       'Stage2 claims net paid (voids=$0, extract-wide)' AS step_name,
       ROUND(SUM(net_paid_amt), 2) AS amount
FROM stg_claims_deduped
UNION ALL
SELECT 2,
       'Q2 capitation (coverage_month, incl. adjustments)',
       ROUND(SUM(cap_paid_amt), 2)
FROM stg_capitation
UNION ALL
SELECT 3,
       'Combined medical cost (claims + capitation)',
       ROUND(
           (SELECT SUM(net_paid_amt) FROM stg_claims_deduped)
         + (SELECT SUM(cap_paid_amt) FROM stg_capitation),
           2
       )
UNION ALL
SELECT 4, 'Prior Stage2 finance control (claims only)', 35567.54
UNION ALL
SELECT 5, 'Corrected finance control (Yuki Novak, w/ capitation)', 39743.54
UNION ALL
SELECT 6,
       'Variance vs corrected control',
       ROUND(
           (SELECT SUM(net_paid_amt) FROM stg_claims_deduped)
         + (SELECT SUM(cap_paid_amt) FROM stg_capitation)
         - 39743.54,
           2
       )
UNION ALL
SELECT 7,
       'Delta vs prior Stage2 control (capitation add)',
       ROUND(39743.54 - 35567.54, 2);
