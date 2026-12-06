-- 1. Staging Claims
-- Decisions:
--   * Exact duplicate rows collapsed (SELECT DISTINCT) — equal-date identical submissions
--   * Whole claim_id versioning: keep all lines on the claim's latest received_date
--   * Equal-date different bill_freq: prefer higher freq when choosing the winning date's
--     representative freq only if we need a tie-break for ranking; lines on that date kept
--   * bill_freq = 8 (void) → net paid $0
CREATE OR REPLACE TABLE stg_claims_deduped AS
WITH raw_claims AS (
    SELECT DISTINCT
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
claim_win AS (
    SELECT claim_id, MAX(received_date) AS win_received_date
    FROM raw_claims
    GROUP BY claim_id
)
SELECT
    c.*,
    STRFTIME(c.service_date, '%Y-%m') AS service_month,
    CASE WHEN c.bill_freq = 8 THEN 0.00 ELSE c.raw_paid_amt END AS net_paid_amt
FROM raw_claims c
INNER JOIN claim_win w
    ON c.claim_id = w.claim_id
   AND c.received_date = w.win_received_date;

-- 2. Staging Providers
CREATE OR REPLACE TABLE stg_providers AS
SELECT
    TRIM(CAST(rendering_npi AS VARCHAR)) AS rendering_npi,
    TRIM(provider_name) AS provider_name,
    COALESCE(NULLIF(TRIM(CAST(group_id AS VARCHAR)), ''), 'Unassigned') AS group_id,
    CAST(eff_from AS DATE) AS eff_from,
    COALESCE(CAST(eff_to AS DATE), DATE '2099-12-31') AS eff_to
FROM read_csv_auto('data/providers.csv');

-- 3. Q2 2026 member-months (any active day = 1; blank term_date = open)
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

-- 4. Capitation (monthly/member grain — do NOT join to claim lines)
-- Attribute to coverage_month; include adj_flag adjustments as signed dollars.
CREATE OR REPLACE TABLE stg_capitation AS
SELECT
    TRIM(CAST(coverage_month AS VARCHAR)) AS year_month,
    TRIM(CAST(paid_month AS VARCHAR)) AS paid_month,
    TRIM(UPPER(lob)) AS lob,
    COALESCE(NULLIF(TRIM(CAST(provider_group AS VARCHAR)), ''), 'Unassigned') AS group_id,
    CAST(capitated_members AS INTEGER) AS capitated_members,
    CAST(cap_rate AS DECIMAL(12,2)) AS cap_rate,
    CAST(cap_paid_amt AS DECIMAL(12,2)) AS cap_paid_amt,
    TRIM(UPPER(adj_flag)) AS adj_flag
FROM read_csv_auto('data/capitation_q2_2026.csv');

