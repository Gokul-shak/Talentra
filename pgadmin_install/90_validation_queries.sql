-- =============================================================================
-- Talentra — Verification & Analytical Reporting Queries
-- Location: queries/01_validation_and_reporting.sql
-- Purpose : Sample queries demonstrating soft-delete filtering, multilingual
--           lookup fallback, block filtering, recruiter isolation, and OLAP KPIs.
-- =============================================================================

-- 1. Multilingual lookup value retrieval with default-language fallback
SELECT
    lt.code AS lookup_type,
    lv.code AS lookup_code,
    COALESCE(lvt.translated_name, lv.display_name) AS localized_label
FROM master_data.lookup_value lv
JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
LEFT JOIN master_data.language lang ON lang.iso_code = 'hi' AND lang.deleted_at IS NULL
LEFT JOIN master_data.lookup_value_translation lvt
       ON lvt.lookup_value_id = lv.id
      AND lvt.language_id = lang.id
      AND lvt.is_active = TRUE
WHERE lt.code = 'APPLICATION_STATUS'
  AND lv.deleted_at IS NULL
  AND lv.is_active = TRUE
ORDER BY lv.sort_order;

-- 2. Candidate search excluding soft-deleted, deletion-requested, and blocking candidates
-- Parameters: :viewer_user_id, :viewer_org_id
SELECT
    c.id AS candidate_id,
    c.first_name,
    c.last_name,
    c.headline,
    c.total_experience_months,
    c.profile_completion_score
FROM profile.v_active_candidate c
WHERE c.is_open_to_work = TRUE
  AND NOT EXISTS (
      SELECT 1
      FROM administration.user_block ub
      WHERE ub.blocker_user_account_id = c.user_account_id
        AND ub.is_active = TRUE
        AND ub.deleted_at IS NULL
        AND (ub.expires_at IS NULL OR ub.expires_at > NOW())
        AND (
            ub.blocked_user_account_id = 1001
            OR ub.blocked_organisation_id = 2001
        )
  )
ORDER BY c.profile_completion_score DESC, c.last_active_at DESC;

-- 3. Recruiter-scoped active job pipeline summary (company-isolated via job_recruiter_assignment)
SELECT
    jp.id AS job_posting_id,
    jp.reference_code,
    jp.title,
    lv.display_name AS current_stage,
    COUNT(a.id) AS applicant_count
FROM jobs_applications.job_posting jp
JOIN jobs_applications.job_recruiter_assignment jra
  ON jra.job_posting_id = jp.id
 AND jra.organisation_id = jp.organisation_id
 AND jra.is_active = TRUE
JOIN organisation.organisation_member om
  ON om.id = jra.organisation_member_id
 AND om.organisation_id = jp.organisation_id
LEFT JOIN jobs_applications.application a
  ON a.job_posting_id = jp.id
 AND a.deleted_at IS NULL
LEFT JOIN master_data.lookup_value lv
  ON lv.id = a.current_status_lookup_value_id
WHERE om.user_account_id = 1001
  AND jp.deleted_at IS NULL
GROUP BY jp.id, jp.reference_code, jp.title, lv.display_name;

-- 4. Analytical Funnel Report (OLAP Star Schema)
SELECT
    year_number,
    month_number,
    industry_name,
    stage_order,
    stage_name,
    SUM(application_events_count) AS total_events,
    ROUND(AVG(avg_days_in_stage), 2) AS avg_stage_days,
    SUM(hires_count) AS total_hires
FROM analytics.mv_monthly_hiring_funnel
GROUP BY year_number, month_number, industry_name, stage_order, stage_name
ORDER BY year_number DESC, month_number DESC, industry_name, stage_order;
