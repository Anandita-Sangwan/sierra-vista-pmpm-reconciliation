-- 1. Staging Claims: deduplicate at the WHOLE claim_id level by latest received_date
CREATE OR REPLACE TABLE stg_claims_deduped AS
WITH raw_claims AS (
    SELECT
        TRIM(CAST(claim_id AS VARCHAR)) AS claim_id,
        CAST(line_no AS INTEGER) AS line_no,
        TRIM(CAST(member_id AS VARCHAR)) AS member_id,
        TRIM(UPPER(lob)) AS lob,
        CAST(service_date AS DATE) AS service_date,
        CAST(received_date AS DATE) AS received_date,
        NULLIF(TRIM(CAST(rendering_npi AS VARCHAR)), '') AS rendering_npi,
        TRIM(icd10_primary) AS icd10_primary,
        TRIM(cpt) AS cpt,
        CAST(billed_amt AS DECIMAL(12,2)) AS billed_amt,
        CAST(paid_amt AS DECIMAL(12,2)) AS raw_paid_amt,
        CAST(bill_freq AS INTEGER) AS bill_freq
    FROM read_csv_auto('data/claims.csv')
),
claim_versions AS (
    SELECT
        claim_id,
        received_date,
        DENSE_RANK() OVER (
            PARTITION BY claim_id
            ORDER BY received_date DESC, bill_freq DESC
        ) AS version_rn
    FROM raw_claims
)
SELECT
    c.*,
    STRFTIME(c.service_date, '%Y-%m') AS service_month,
    -- Rule: bill_freq = 8 (void) counts as $0
    CASE WHEN c.bill_freq = 8 THEN 0.00 ELSE c.raw_paid_amt END AS net_paid_amt
FROM raw_claims c
INNER JOIN (SELECT DISTINCT claim_id, received_date FROM claim_versions WHERE version_rn = 1) v
    ON c.claim_id = v.claim_id
   AND c.received_date = v.received_date;

-- 2. Staging Providers: handle open-ended eff_to
CREATE OR REPLACE TABLE stg_providers AS
SELECT
    TRIM(CAST(rendering_npi AS VARCHAR)) AS rendering_npi,
    TRIM(provider_name) AS provider_name,
    COALESCE(NULLIF(TRIM(CAST(group_id AS VARCHAR)), ''), 'Unassigned') AS group_id,
    CAST(eff_from AS DATE) AS eff_from,
    COALESCE(CAST(eff_to AS DATE), DATE '2099-12-31') AS eff_to
FROM read_csv_auto('data/providers.csv');

-- 3. Staging Eligibility: expand spans to Q2 2026 calendar months (any active day = 1 MM)
CREATE OR REPLACE TABLE stg_member_months AS
WITH q2_months AS (
    SELECT DATE '2026-04-01' AS month_start, DATE '2026-04-30' AS month_end, '2026-04' AS year_month
    UNION ALL
    SELECT DATE '2026-05-01', DATE '2026-05-31', '2026-05'
    UNION ALL
    SELECT DATE '2026-06-01', DATE '2026-06-30', '2026-06'
),
raw_elig AS (
    SELECT
        TRIM(CAST(member_id AS VARCHAR)) AS member_id,
        TRIM(UPPER(lob)) AS lob,
        CAST(eff_date AS DATE) AS eff_date,
        COALESCE(CAST(term_date AS DATE), DATE '2099-12-31') AS term_date
    FROM read_csv_auto('data/eligibility.csv')
)
SELECT DISTINCT
    e.member_id,
    e.lob,
    m.year_month,
    m.month_start,
    m.month_end
FROM raw_elig e
INNER JOIN q2_months m
    ON e.eff_date <= m.month_end
   AND e.term_date >= m.month_start;
