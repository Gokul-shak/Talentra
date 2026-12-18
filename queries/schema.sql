-- Common Query Set for Talentra
-- Fixed query set covering functional, transactional, lookup and performance cases
-- Engine: PostgreSQL

-- ============================================================================
-- QUERY 1: CANDIDATE JOB SEARCH WITH FILTERS
-- ============================================================================
-- Description: Search jobs with multiple filters (category, role, location, salary, etc.)
-- Performance: Should use GIN index on search_vector and composite indexes
-- Expected: < 100ms at 100K jobs

\SET job_category_id = (SELECT id FROM master_data.job_category WHERE code = 'professional_staffing')
\SET job_role_id = (SELECT id FROM master_data.job_role WHERE code = 'FSD')
\SET city_id = (SELECT id FROM master_data.city WHERE name = 'Bangalore')
\SET salary_min = 2000000

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    jr.id, jr.title, jr.description, jr.salary_min, jr.salary_max, jr.currency_id,
    jr.employment_type_id, jr.work_type_id, jr.experience_years_min, jr.experience_years_max,
    jr.publish_status, jr.published_at, jr.view_count, jr.application_count,
    o.name AS organisation_name, o.logo_url,
    jc.name AS job_category_name, jr2.name AS job_role_name,
    et.name AS employment_type_name, wt.name AS work_type_name
FROM jobs_applications.job_requirement jr
JOIN organisation.organisation o ON o.id = jr.organisation_id
JOIN master_data.job_category jc ON jc.id = jr.job_category_id
JOIN master_data.job_role jr2 ON jr2.id = jr.job_role_id
JOIN master_data.employment_type et ON et.id = jr.employment_type_id
JOIN master_data.work_type wt ON wt.id = jr.work_type_id
WHERE jr.publish_status = 'published'
  AND jr.deleted_at IS NULL
  AND o.deleted_at IS NULL
  AND (:job_category_id IS NULL OR jr.job_category_id = :job_category_id)
  AND (:job_role_id IS NULL OR jr.job_role_id = :job_role_id)
  AND (:city_id IS NULL OR jr.locations @> jsonb_build_array(jsonb_build_object('city_id', :city_id)))
  AND (:salary_min IS NULL OR jr.salary_max >= :salary_min)
ORDER BY jr.published_at DESC
LIMIT 20;

-- ============================================================================
-- QUERY 2: CANDIDATE PROFILE SEARCH (Recruiter View)
-- ============================================================================
-- Description: Search candidate profiles with skills, experience, location filters
-- Performance: Uses GIN index on search vector, composite indexes
-- Expected: < 200ms at 1M candidates

\SET skill_codes = ARRAY['react', 'nodejs', 'typescript']
\SET min_experience = 3
\SET city_id = (SELECT id FROM master_data.city WHERE name = 'Bangalore')

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    cp.id, cp.user_id, cp.first_name, cp.last_name, cp.headline,
    cp.profile_completion_score, cp.experience_years_total,
    cp.current_salary_min, cp.current_salary_max, cp.currency_id,
    cp.is_actively_looking, cp.last_active_at,
    jsonb_agg(DISTINCT jsonb_build_object(
        'skill_id', cs.skill_id, 'proficiency', cs.proficiency_level,
        'years', cs.years_experience, 'skill_code', s.code, 'skill_name', s.name
    )) FILTER (WHERE cs.skill_id IS NOT NULL) AS skills,
    jsonb_agg(DISTINCT jsonb_build_object(
        'company', cwe.company_name, 'title', cwe.title,
        'start_date', cwe.start_date, 'end_date', cwe.end_date,
        'is_current', cwe.is_current
    )) FILTER (WHERE cwe.id IS NOT NULL) AS experience
FROM profile.candidate_profile cp
LEFT JOIN profile.candidate_skill cs ON cs.candidate_profile_id = cp.id AND cs.deleted_at IS NULL
LEFT JOIN master_data.skill s ON s.id = cs.skill_id
LEFT JOIN profile.candidate_work_experience cwe ON cwe.candidate_profile_id = cp.id AND cwe.deleted_at IS NULL
WHERE cp.deleted_at IS NULL
  AND cp.is_public = TRUE
  AND cp.profile_completion_score >= 50
  AND (:skill_codes IS NULL OR s.code = ANY(:skill_codes))
  AND (:min_experience IS NULL OR cp.experience_years_total >= :min_experience)
  AND (:city_id IS NULL OR EXISTS (
      SELECT 1 FROM profile.candidate_address ca
      WHERE ca.candidate_profile_id = cp.id AND ca.city_id = :city_id AND ca.deleted_at IS NULL
  ))
GROUP BY cp.id, cp.user_id, cp.first_name, cp.last_name, cp.headline,
    cp.profile_completion_score, cp.experience_years_total,
    cp.current_salary_min, cp.current_salary_max, cp.currency_id,
    cp.is_actively_looking, cp.last_active_at
ORDER BY cp.profile_completion_score DESC, cp.last_active_at DESC
LIMIT 20;

-- ============================================================================
-- QUERY 3: APPLICATION PIPELINE FOR RECRUITER
-- ============================================================================
-- Description: Get all applications for a job requirement with candidate details
-- Performance: Uses composite index on application(job_requirement_id, status)
-- Expected: < 50ms

\SET job_req_id = 1

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    a.id, a.status, a.applied_at, a.matching_score, a.source,
    cp.id AS candidate_id, cp.first_name, cp.last_name, cp.headline,
    cp.profile_completion_score, cp.current_salary_min, cp.current_salary_max,
    rv.id AS resume_id, rv.title AS resume_title,
    jsonb_agg(DISTINCT jsonb_build_object(
        'skill_code', s.code, 'skill_name', s.name,
        'proficiency', cs.proficiency_level, 'years', cs.years_experience
    )) FILTER (WHERE cs.skill_id IS NOT NULL) AS top_skills
FROM jobs_applications.application a
JOIN profile.candidate_profile cp ON cp.id = a.candidate_profile_id
LEFT JOIN profile.resume_version rv ON rv.id = a.resume_version_id AND rv.is_active AND rv.deleted_at IS NULL
LEFT JOIN profile.candidate_skill cs ON cs.candidate_profile_id = cp.id AND cs.is_primary AND cs.deleted_at IS NULL
LEFT JOIN master_data.skill s ON s.id = cs.skill_id
WHERE a.job_requirement_id = :job_req_id
  AND a.deleted_at IS NULL
  AND cp.deleted_at IS NULL
GROUP BY a.id, a.status, a.applied_at, a.matching_score, a.source,
    cp.id, cp.first_name, cp.last_name, cp.headline,
    cp.profile_completion_score, cp.current_salary_min, cp.current_salary_max,
    rv.id, rv.title
ORDER BY
    CASE a.status
        WHEN 'shortlisted' THEN 1
        WHEN 'interview_scheduled' THEN 2
        WHEN 'interviewed' THEN 3
        WHEN 'offer_extended' THEN 4
        WHEN 'offer_accepted' THEN 5
        WHEN 'applied' THEN 6
        WHEN 'under_review' THEN 7
        ELSE 8
    END,
    a.matching_score DESC NULLS LAST,
    a.applied_at ASC;

-- ============================================================================
-- QUERY 4: CANDIDATE APPLICATION HISTORY
-- ============================================================================
-- Description: Get all applications for a candidate with job details
-- Performance: Uses index on application(candidate_profile_id, status)
-- Expected: < 50ms

\SET candidate_profile_id = 1

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    a.id, a.status, a.applied_at, a.source, a.matching_score,
    jr.id AS job_id, jr.title, jr.description, jr.salary_min, jr.salary_max,
    jr.employment_type_id, jr.work_type_id, jr.locations,
    o.name AS organisation_name, o.logo_url,
    et.name AS employment_type_name, wt.name AS work_type_name,
    COUNT(DISTINCT i.id) AS interview_count,
    MAX(i.scheduled_at) AS latest_interview,
    MAX(ao.sent_at) AS latest_offer
FROM jobs_applications.application a
JOIN jobs_applications.job_requirement jr ON jr.id = a.job_requirement_id
JOIN organisation.organisation o ON o.id = jr.organisation_id
JOIN master_data.employment_type et ON et.id = jr.employment_type_id
JOIN master_data.work_type wt ON wt.id = jr.work_type_id
LEFT JOIN jobs_applications.interview i ON i.application_id = a.id AND i.deleted_at IS NULL
LEFT JOIN jobs_applications.application_offer ao ON ao.application_id = a.id AND ao.deleted_at IS NULL
WHERE a.candidate_profile_id = :candidate_profile_id
  AND a.deleted_at IS NULL
  AND jr.deleted_at IS NULL
  AND o.deleted_at IS NULL
GROUP BY a.id, a.status, a.applied_at, a.source, a.matching_score,
    jr.id, jr.title, jr.description, jr.salary_min, jr.salary_max,
    jr.employment_type_id, jr.work_type_id, jr.locations,
    o.name, o.logo_url, et.name, wt.name
ORDER BY a.applied_at DESC;

-- ============================================================================
-- QUERY 5: ORGANISATION DASHBOARD - HIRING METRICS
-- ============================================================================
-- Description: Aggregate hiring metrics for an organisation
-- Performance: Uses materialized view or aggregate tables
-- Expected: < 100ms

\SET organisation_id = 1
\SET date_from = CURRENT_DATE - INTERVAL '30 days'
\SET date_to = CURRENT_DATE

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    -- Job metrics
    COUNT(DISTINCT jr.id) AS total_jobs_posted,
    COUNT(DISTINCT jr.id) FILTER (WHERE jr.publish_status = 'published') AS active_jobs,
    COUNT(DISTINCT jr.id) FILTER (WHERE jr.publish_status = 'closed' AND jr.close_reason = 'filled') AS filled_jobs,
    -- Application metrics
    COUNT(DISTINCT a.id) AS total_applications,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'shortlisted') AS shortlisted,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status IN ('interview_scheduled', 'interviewed')) AS interviewed,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'offer_extended') AS offered,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'offer_accepted') AS accepted,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'joined') AS hired,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'rejected') AS rejected,
    COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'withdrawn') AS withdrawn,
    -- Conversion rates
    ROUND(
        COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'shortlisted')::NUMERIC /
        NULLIF(COUNT(DISTINCT a.id), 0) * 100, 2
    ) AS shortlist_rate,
    ROUND(
        COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'joined')::NUMERIC /
        NULLIF(COUNT(DISTINCT a.id) FILTER (WHERE a.status = 'offer_extended'), 0) * 100, 2
    ) AS offer_acceptance_rate,
    -- Time metrics (hours)
    ROUND(AVG(EXTRACT(EPOCH FROM (a.shortlisted_at - a.applied_at))/3600)::NUMERIC, 2) AS avg_time_to_shortlist_hours,
    ROUND(AVG(EXTRACT(EPOCH FROM (ao.sent_at - a.applied_at))/3600)::NUMERIC, 2) AS avg_time_to_offer_hours,
    ROUND(AVG(EXTRACT(EPOCH FROM (aj.actual_joining_date - a.applied_at))/86400)::NUMERIC, 2) AS avg_time_to_hire_days
FROM jobs_applications.job_requirement jr
LEFT JOIN jobs_applications.application a ON a.job_requirement_id = jr.id AND a.deleted_at IS NULL
LEFT JOIN jobs_applications.application_offer ao ON ao.application_id = a.id AND ao.deleted_at IS NULL
LEFT JOIN jobs_applications.application_joining aj ON aj.application_id = a.id AND aj.deleted_at IS NULL
WHERE jr.organisation_id = :organisation_id
  AND jr.deleted_at IS NULL
  AND (jr.created_at::DATE BETWEEN :date_from AND :date_to OR a.applied_at::DATE BETWEEN :date_from AND :date_to);

-- ============================================================================
-- QUERY 6: WALLET BALANCE AND RECENT TRANSACTIONS
-- ============================================================================
-- Description: Get wallet balance and recent ledger entries for an organisation
-- Performance: Uses index on wallet_ledger(organisation_id, created_at)
-- Expected: < 20ms

\SET organisation_id = 1

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
-- Current balance
SELECT w.balance, w.currency_id, w.reserved_balance, w.status
FROM subscriptions_payments.wallet w
WHERE w.organisation_id = :organisation_id AND w.deleted_at IS NULL

UNION ALL

-- Recent transactions
SELECT * FROM (
    SELECT
        wl.id, wl.entry_type, wl.amount, wl.balance_after, wl.currency_id,
        wl.reference_type, wl.reference_id, wl.reference_number,
        wl.description, wl.created_at
    FROM subscriptions_payments.wallet_ledger wl
    JOIN subscriptions_payments.wallet w ON w.id = wl.wallet_id
    WHERE w.organisation_id = :organisation_id
      AND wl.deleted_at IS NULL
    ORDER BY wl.created_at DESC
    LIMIT 20
) t;

-- ============================================================================
-- QUERY 7: GIG MARKETPLACE - AVAILABLE GIGS FOR WORKER
-- ============================================================================
-- Description: Find gigs matching worker's skills and availability
-- Performance: Uses GIN index on skills_required, composite indexes
-- Expected: < 100ms

\SET gig_worker_id = 1
\SET skill_codes = ARRAY['react', 'nodejs', 'typescript']
\SET available_from = CURRENT_DATE
\SET available_to = CURRENT_DATE + INTERVAL '30 days'

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    gr.id, gr.title, gr.description, gr.price_amount, gr.price_type, gr.currency_id,
    gr.start_window_start, gr.start_window_end, gr.duration_days,
    gr.work_type_id, gr.is_remote, gr.location_city_id,
    o.name AS organisation_name, o.logo_url,
    jr.name AS job_role_name,
    wt.name AS work_type_name,
    c.name AS currency_code
FROM gig_marketplace.gig_request gr
JOIN organisation.organisation o ON o.id = gr.organisation_id
JOIN master_data.job_role jr ON jr.id = gr.job_role_id
JOIN master_data.work_type wt ON wt.id = gr.work_type_id
JOIN master_data.currency c ON c.id = gr.currency_id
WHERE gr.publish_status = 'published'
  AND gr.deleted_at IS NULL
  AND o.deleted_at IS NULL
  AND gr.start_window_start <= :available_to
  AND (gr.start_window_end IS NULL OR gr.start_window_end >= :available_from)
  AND (
      :skill_codes IS NULL
      OR gr.skills_required @> (
          SELECT jsonb_agg(jsonb_build_object('skill_id', id))
          FROM master_data.skill
          WHERE code = ANY(:skill_codes)
      )
  )
  AND NOT EXISTS (
      SELECT 1 FROM gig_marketplace.gig_application ga
      WHERE ga.gig_request_id = gr.id
        AND ga.gig_worker_profile_id = :gig_worker_id
        AND ga.deleted_at IS NULL
  )
  AND NOT EXISTS (
      SELECT 1 FROM gig_marketplace.gig_worker_blacklist gb
      WHERE gb.gig_worker_profile_id = :gig_worker_id
        AND gb.organisation_id = gr.organisation_id
        AND gb.is_active
        AND gb.deleted_at IS NULL
  )
ORDER BY
    CASE WHEN gr.skills_required @> (
        SELECT jsonb_agg(jsonb_build_object('skill_id', id))
        FROM master_data.skill
        WHERE code = ANY(:skill_codes)
    ) THEN 0 ELSE 1 END,
    gr.published_at DESC
LIMIT 20;

-- ============================================================================
-- QUERY 8: NOTIFICATION DELIVERY STATUS
-- ============================================================================
-- Description: Get notification delivery status for monitoring
-- Performance: Uses index on notification_delivery(status, next_retry_at)
-- Expected: < 50ms

\SET date_from = NOW() - INTERVAL '1 hour'

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    nd.status, nd.channel, nd.provider,
    COUNT(*) AS count,
    AVG(EXTRACT(EPOCH FROM (nd.delivered_at - nd.sent_at))) AS avg_delivery_seconds,
    COUNT(*) FILTER (WHERE nd.status = 'failed') AS failed_count,
    COUNT(*) FILTER (WHERE nd.status = 'bounced') AS bounced_count
FROM notifications.notification_delivery nd
WHERE nd.created_at >= :date_from
GROUP BY nd.status, nd.channel, nd.provider
ORDER BY count DESC;

-- ============================================================================
-- QUERY 9: SUBSCRIPTION RENEWAL DUE
-- ============================================================================
-- Description: Find subscriptions due for renewal in next 7 days
-- Performance: Uses index on subscription(current_period_end_at)
-- Expected: < 50ms

\SET days_ahead = 7

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    s.id, s.organisation_id, s.plan_id, s.status,
    s.current_period_end_at, s.price_amount, s.currency_id, s.quantity,
    s.auto_renew, s.payment_method_id,
    o.name AS organisation_name, o.billing_email,
    p.name AS plan_name, p.billing_cycle
FROM subscriptions_payments.subscription s
JOIN organisation.organisation o ON o.id = s.organisation_id
JOIN subscriptions_payments.plan p ON p.id = s.plan_id
WHERE s.status IN ('active', 'trial', 'past_due')
  AND s.deleted_at IS NULL
  AND o.deleted_at IS NULL
  AND s.current_period_end_at BETWEEN NOW() AND NOW() + INTERVAL ':days_ahead days'
  AND s.auto_renew = TRUE
ORDER BY s.current_period_end_at ASC;

-- ============================================================================
-- QUERY 10: AUDIT TRAIL - SECURITY EVENTS
-- ============================================================================
-- Description: Get recent security-related audit events
-- Performance: Uses index on audit_trail(event_type, created_at)
-- Expected: < 100ms at 10M rows

\SET hours_back = 24

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    at.id, at.event_type, at.event_category, at.actor_user_id,
    u.email AS actor_email, at.target_type, at.target_id,
    at.action, at.description, at.risk_level,
    at.created_at
FROM administration.audit_trail at
LEFT JOIN administration."user" u ON u.id = at.actor_user_id
WHERE at.created_at >= NOW() - INTERVAL ':hours_back hours'
  AND at.event_category IN ('security', 'auth', 'admin')
  AND at.risk_level IN ('high', 'critical')
ORDER BY at.created_at DESC
LIMIT 100;

-- ============================================================================
-- QUERY 11: CANDIDATE PROFILE VIEW HISTORY (for billing)
-- ============================================================================
-- Description: Get profile views for an organisation for billing
-- Performance: Uses index on candidate_profile_view_history(organisation_id, viewed_at)
-- Expected: < 50ms

\SET organisation_id = 1
\SET date_from = DATE_TRUNC('month', CURRENT_DATE)
\SET date_to = DATE_TRUNC('month', CURRENT_DATE) + INTERVAL '1 month' - INTERVAL '1 day'

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    cpvh.id, cpvh.candidate_profile_id, cpvh.viewed_at,
    cpvh.view_duration_seconds, cpvh.credit_deducted,
    cpvh.sections_viewed,
    cp.first_name, cp.last_name, cp.headline,
    u.email AS viewer_email, u.first_name AS viewer_first_name, u.last_name AS viewer_last_name
FROM profile.candidate_profile_view_history cpvh
JOIN profile.candidate_profile cp ON cp.id = cpvh.candidate_profile_id
JOIN administration."user" u ON u.id = cpvh.viewer_user_id
WHERE cpvh.viewer_organisation_id = :organisation_id
  AND cpvh.viewed_at::DATE BETWEEN :date_from AND :date_to
  AND cpvh.deleted_at IS NULL
  AND cp.deleted_at IS NULL
ORDER BY cpvh.viewed_at DESC;

-- ============================================================================
-- QUERY 12: ANALYTICS - DAILY KPI SNAPSHOT
-- ============================================================================
-- Description: Get pre-aggregated daily KPIs for dashboard
-- Performance: Uses materialized view
-- Expected: < 10ms

\SET days_back = 30

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    date_key,
    new_candidates, active_candidates,
    new_job_postings, active_job_postings, filled_job_postings,
    total_applications, applications_shortlisted, applications_interviewed,
    applications_offered, applications_hired, applications_rejected,
    shortlist_rate, interview_rate, offer_rate, hire_rate,
    avg_time_to_review_hours, avg_time_to_shortlist_hours,
    avg_time_to_offer_hours, avg_time_to_hire_days,
    new_subscriptions, cancelled_subscriptions, mrr, arr,
    wallet_recharges, wallet_consumption,
    new_gig_requests, active_gig_assignments, completed_gig_assignments,
    gig_earnings,
    notifications_sent, notifications_delivered, notifications_opened, notifications_clicked,
    active_users, active_organisations
FROM analytics.agg_daily_kpi_summary
WHERE date_key >= CURRENT_DATE - INTERVAL ':days_back days'
ORDER BY date_key DESC;

-- ============================================================================
-- PERFORMANCE BASELINE QUERIES (Run with EXPLAIN ANALYZE)
-- ============================================================================
-- These queries should be run after seeding data at laptop scale (1M candidates, 100K jobs, 5M applications)
-- Measure p50, p95, p99 latencies over 10 runs each

-- Baseline 1: Job search (Query 1)
-- Baseline 2: Candidate search (Query 2)
-- Baseline 3: Application pipeline (Query 3)
-- Baseline 4: Candidate applications (Query 4)
-- Baseline 5: Organisation dashboard (Query 5)
-- Baseline 6: Wallet transactions (Query 6)
-- Baseline 7: Gig search (Query 7)
-- Baseline 8: Notification delivery (Query 8)
-- Baseline 9: Subscription renewal (Query 9)
-- Baseline 10: Audit trail (Query 10)

-- ============================================================================
-- INDEX JUSTIFICATION QUERIES (Before/After)
-- ============================================================================
-- For each module, identify one critical index and measure before/after

-- Administration: idx_session_active_user_device
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM administration.session WHERE user_id = 1 AND status = 'active';

-- Profile: idx_candidate_skill_composite
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM profile.candidate_skill WHERE candidate_profile_id = 1 AND proficiency_level = 'expert';

-- Jobs: idx_application_recruiter_status
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM jobs_applications.application WHERE job_requirement_id = 1 AND status = 'shortlisted';

-- Organisation: idx_recruiter_mapping_active_org
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM organisation.recruiter_mapping WHERE organisation_id = 1 AND status = 'active';

-- Gig: idx_gig_request_search_composite
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM gig_marketplace.gig_request WHERE publish_status = 'published' AND job_role_id = 1;

-- Subscriptions: idx_wallet_ledger_reconciliation
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM subscriptions_payments.wallet_ledger WHERE organisation_id = 1 ORDER BY created_at DESC LIMIT 20;

-- Notifications: idx_notif_delivery_retry_queue
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM notifications.notification_delivery WHERE status = 'pending' AND retry_count < max_retries ORDER BY next_retry_at LIMIT 100;

-- Analytics: idx_fact_application_monthly
EXPLAIN (ANALYZE, BUFFERS) SELECT COUNT(*) FROM analytics.fact_application WHERE date_trunc('month', applied_at) = date_trunc('month', CURRENT_DATE);