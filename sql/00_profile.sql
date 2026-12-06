-- Quick audit of raw extracts before transformation
SELECT 'claims_raw' AS table_name, COUNT(*) AS rows,
       COUNT(DISTINCT claim_id) AS distinct_claims,
       SUM(billed_amt) AS total_billed,
       SUM(paid_amt) AS total_paid
FROM read_csv_auto('data/claims.csv');

SELECT bill_freq, COUNT(*) AS line_cnt, COUNT(DISTINCT claim_id) AS claim_cnt,
       SUM(paid_amt) AS sum_paid
FROM read_csv_auto('data/claims.csv')
GROUP BY 1 ORDER BY 1;

SELECT * FROM read_csv_auto('data/providers.csv') ORDER BY rendering_npi, eff_from;

SELECT lob, COUNT(*) AS span_rows, COUNT(DISTINCT member_id) AS distinct_members
FROM read_csv_auto('data/eligibility.csv')
GROUP BY 1;
