-- 1. Enrich Q2 deduplicated claims with provider group_id (date-bounded to prevent fan-out)
CREATE OR REPLACE TABLE int_claims_enriched AS
SELECT
    c.*,
    COALESCE(p.group_id, 'Unassigned') AS group_id
FROM stg_claims_deduped c
LEFT JOIN stg_providers p
    ON c.rendering_npi = p.rendering_npi
   AND c.service_date BETWEEN p.eff_from AND p.eff_to
WHERE c.service_date BETWEEN DATE '2026-04-01' AND DATE '2026-06-30';

-- 2. Attribute each eligible member-month to highest-spend group_id (Unassigned if zero-claim)
CREATE OR REPLACE TABLE int_attributed_member_months AS
WITH member_group_spend AS (
    SELECT
        member_id,
        lob,
        service_month AS year_month,
        group_id,
        SUM(net_paid_amt) AS grp_paid,
        MAX(service_date) AS latest_svc_date,
        ROW_NUMBER() OVER (
            PARTITION BY member_id, lob, service_month
            ORDER BY SUM(net_paid_amt) DESC, MAX(service_date) DESC, group_id ASC
        ) AS rn
    FROM int_claims_enriched
    WHERE group_id <> 'Unassigned'
    GROUP BY 1, 2, 3, 4
)
SELECT
    mm.member_id,
    mm.lob,
    mm.year_month,
    mm.month_end,
    COALESCE(s.group_id, 'Unassigned') AS attributed_group_id
FROM stg_member_months mm
LEFT JOIN member_group_spend s
    ON mm.member_id = s.member_id
   AND mm.lob = s.lob
   AND mm.year_month = s.year_month
   AND s.rn = 1;
