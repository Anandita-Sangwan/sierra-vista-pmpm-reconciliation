-- Data-quality assertions (fail loudly when violated)
-- Run after marts are built.

-- 1) Finance tie-out within 0.5%
CREATE OR REPLACE TABLE dq_results AS
WITH recon AS (
    SELECT SUM(net_paid_amt) AS ours FROM stg_claims_deduped
),
chk AS (
    SELECT
        'finance_tieout_0_5pct' AS check_name,
        ROUND(ours, 2) AS observed,
        35567.54 AS expected,
        ROUND(ours - 35567.54, 2) AS variance,
        ABS(ours - 35567.54) <= 35567.54 * 0.005 AS passed
    FROM recon
)
SELECT * FROM chk;

INSERT INTO dq_results
SELECT
    'mm_group_rolls_to_lob' AS check_name,
    (SELECT SUM(member_months) FROM mart_pmpm_group_month),
    (SELECT SUM(member_months) FROM mart_pmpm_lob_month),
    (SELECT SUM(member_months) FROM mart_pmpm_group_month)
      - (SELECT SUM(member_months) FROM mart_pmpm_lob_month),
    (SELECT SUM(member_months) FROM mart_pmpm_group_month)
      = (SELECT SUM(member_months) FROM mart_pmpm_lob_month);

INSERT INTO dq_results
SELECT
    'no_claim_line_fanout' AS check_name,
    (SELECT COUNT(*) FROM int_claims_enriched),
    (SELECT COUNT(DISTINCT claim_id || '-' || CAST(line_no AS VARCHAR)) FROM int_claims_enriched),
    (SELECT COUNT(*) FROM int_claims_enriched)
      - (SELECT COUNT(DISTINCT claim_id || '-' || CAST(line_no AS VARCHAR)) FROM int_claims_enriched),
    (SELECT COUNT(*) FROM int_claims_enriched)
      = (SELECT COUNT(DISTINCT claim_id || '-' || CAST(line_no AS VARCHAR)) FROM int_claims_enriched);

INSERT INTO dq_results
SELECT
    'unique_lob_month_grain' AS check_name,
    (SELECT COUNT(*) FROM mart_pmpm_lob_month),
    (SELECT COUNT(DISTINCT lob || year_month) FROM mart_pmpm_lob_month),
    (SELECT COUNT(*) FROM mart_pmpm_lob_month)
      - (SELECT COUNT(DISTINCT lob || year_month) FROM mart_pmpm_lob_month),
    (SELECT COUNT(*) FROM mart_pmpm_lob_month)
      = (SELECT COUNT(DISTINCT lob || year_month) FROM mart_pmpm_lob_month);

SELECT * FROM dq_results ORDER BY check_name;
