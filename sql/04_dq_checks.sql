-- Data-quality assertions (fail loudly when violated)

CREATE OR REPLACE TABLE dq_results AS
WITH recon AS (
    SELECT
        (SELECT SUM(net_paid_amt) FROM stg_claims_deduped) AS claims_net,
        (SELECT SUM(cap_paid_amt) FROM stg_capitation) AS cap_net
)
SELECT
    'finance_tieout_0_5pct' AS check_name,
    ROUND(claims_net + cap_net, 2) AS observed,
    39743.54 AS expected,
    ROUND(claims_net + cap_net - 39743.54, 2) AS variance,
    ABS(claims_net + cap_net - 39743.54) <= 39743.54 * 0.005 AS passed
FROM recon;

INSERT INTO dq_results
SELECT
    'capitation_file_loaded' AS check_name,
    (SELECT COUNT(*) FROM stg_capitation),
    1,
    (SELECT COUNT(*) FROM stg_capitation),
    (SELECT COUNT(*) FROM stg_capitation) > 0;

INSERT INTO dq_results
SELECT
    'claims_component_present' AS check_name,
    (SELECT SUM(claims_paid_amt) FROM mart_pmpm_lob_month),
    1,
    (SELECT SUM(claims_paid_amt) FROM mart_pmpm_lob_month),
    (SELECT COALESCE(SUM(claims_paid_amt), 0) FROM mart_pmpm_lob_month) > 0;

INSERT INTO dq_results
SELECT
    'capitation_component_present' AS check_name,
    (SELECT SUM(capitation_paid_amt) FROM mart_pmpm_lob_month),
    1,
    (SELECT SUM(capitation_paid_amt) FROM mart_pmpm_lob_month),
    (SELECT COALESCE(SUM(capitation_paid_amt), 0) FROM mart_pmpm_lob_month) <> 0;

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
