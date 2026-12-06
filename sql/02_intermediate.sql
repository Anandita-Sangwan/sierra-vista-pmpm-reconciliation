-- 1. Enrich claims with provider group (date-bounded). Missing/unmatched NPI → Unassigned.
-- Keep ALL service dates for finance recon; PMPM marts filter to Q2.
CREATE OR REPLACE TABLE int_claims_enriched AS
WITH joined AS (
    SELECT
        c.*,
        COALESCE(p.group_id, 'Unassigned') AS group_id,
        CASE
            WHEN c.service_date BETWEEN DATE '2026-04-01' AND DATE '2026-06-30' THEN TRUE
            ELSE FALSE
        END AS is_q2_service
    FROM stg_claims_deduped c
    LEFT JOIN stg_providers p
        ON c.rendering_npi = p.rendering_npi
       AND c.service_date BETWEEN p.eff_from AND p.eff_to
)
SELECT *
FROM joined
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY claim_id, line_no
    ORDER BY group_id
) = 1;

-- 2. Attribute each eligible member-month to highest-spend Q2 group_id (else Unassigned)
CREATE OR REPLACE TABLE int_attributed_member_months AS
WITH member_group_spend AS (
    SELECT
        member_id,
        lob,
        service_month AS year_month,
        group_id,
        SUM(net_paid_amt) AS grp_paid,
        MAX(service_date) AS latest_svc_date
    FROM int_claims_enriched
    WHERE is_q2_service
      AND group_id <> 'Unassigned'
    GROUP BY 1, 2, 3, 4
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY member_id, lob, year_month
            ORDER BY grp_paid DESC, latest_svc_date DESC, group_id ASC
        ) AS rn
    FROM member_group_spend
)
SELECT
    mm.member_id,
    mm.lob,
    mm.year_month,
    mm.month_end,
    COALESCE(s.group_id, 'Unassigned') AS attributed_group_id
FROM stg_member_months mm
LEFT JOIN ranked s
    ON mm.member_id = s.member_id
   AND mm.lob = s.lob
   AND mm.year_month = s.year_month
   AND s.rn = 1;
