-- =============================================================================
-- Talentra — Performance Benchmarking Queries
-- Run with EXPLAIN ANALYZE in PgAdmin to measure p50/p95/p99 latencies
-- Target: Laptop scale (1M candidates, 100K jobs, 5M applications)
-- Run each query 100 times, collect execution times
-- =============================================================================

-- ============================================================
-- QUERY 1: Candidate search by skills (high volume)
-- ============================================================
-- Expected: Index scan on candidate_skill(skill_id) + candidate(is_actively_looking)
-- Note: candidate_skill does NOT have deleted_at (junction table without soft delete)
EXPLAIN ANALYZE
SELECT c.id, c.headline, c.total_experience_years, c.current_salary_min,
       c.expected_salary_min, c.profile_completion_score, c.last_active_at,
       array_agg(s.name) as skills
FROM profile.candidate c
JOIN profile.candidate_skill cs ON cs.candidate_id = c.id
JOIN master_data.skill s ON s.id = cs.skill_id
WHERE s.name ILIKE ANY (ARRAY['%Python%', '%Java%', '%React%'])
  AND c.total_experience_years BETWEEN 2 AND 8
  AND c.is_actively_looking = true
  AND c.deleted_at IS NULL
GROUP BY c.id
ORDER BY c.profile_completion_score DESC, c.last_active_at DESC
LIMIT 50;

-- ============================================================
-- QUERY 2: Job search by location and salary
-- ============================================================
-- Expected: GIN index on job_posting.locations + btree on salary_min
EXPLAIN ANALYZE
SELECT jp.id, jp.title, jp.salary_min, jp.salary_max, jp.salary_currency,
       jp.min_experience_years, jp.max_experience_years, jp.work_type_id,
       o.display_name as company_name, o.logo_url
FROM jobs_applications.job_posting jp
JOIN organisation.organisation o ON o.id = jp.organisation_id
WHERE jp.publishing_status = 'PUBLISHED'
  AND jp.expires_at > CURRENT_DATE
  AND jp.locations @> '[{"city": "Bangalore", "type": "PRIMARY"}]'::jsonb
  AND jp.salary_min >= 800000
  AND jp.deleted_at IS NULL
ORDER BY jp.published_at DESC
LIMIT 50;

-- ============================================================
-- QUERY 3: Application status feed (candidate perspective)
-- ============================================================
-- Expected: Index scan on application(candidate_id, updated_at DESC)
EXPLAIN ANALYZE
SELECT a.id, a.current_status_code, a.applied_at, a.updated_at,
       jp.title as job_title, o.display_name as company_name,
       c.headline as candidate_headline
FROM jobs_applications.application a
JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
JOIN organisation.organisation o ON o.id = jp.organisation_id
JOIN profile.candidate c ON c.id = a.candidate_id
WHERE a.candidate_id = 1
  AND a.deleted_at IS NULL
ORDER BY a.updated_at DESC
LIMIT 20;

-- ============================================================
-- QUERY 4: Recruiter dashboard pipeline (organisation scope)
-- ============================================================
-- Expected: Index on job_posting(organisation_id) + application(job_posting_id)
EXPLAIN ANALYZE
SELECT jp.id, jp.title, jp.publishing_status, jp.published_at,
       COUNT(a.id) as total_applications,
       COUNT(a.id) FILTER (WHERE a.current_status_code IN ('SCREENING','SHORTLISTED')) as active_pipeline,
       COUNT(a.id) FILTER (WHERE a.current_status_code = 'OFFER_EXTENDED') as offers_out,
       COUNT(a.id) FILTER (WHERE a.current_status_code = 'OFFER_ACCEPTED') as accepted
FROM jobs_applications.job_posting jp
LEFT JOIN jobs_applications.application a ON a.job_posting_id = jp.id AND a.deleted_at IS NULL
WHERE jp.organisation_id = 1
  AND jp.deleted_at IS NULL
GROUP BY jp.id
ORDER BY jp.published_at DESC;

-- ============================================================
-- QUERY 5: Candidate profile with skills & experience (PK lookup)
-- ============================================================
-- Expected: PK lookup on candidate + index joins
-- Note: candidate_skill does NOT have deleted_at (junction table)
-- Note: work_experience DOES have deleted_at
EXPLAIN ANALYZE
SELECT c.*, u.first_name, u.last_name, u.email, u.phone_e164,
       array_agg(jsonb_build_object('skill', s.name, 'level', cs.proficiency_level, 'years', cs.years_experience)) as skills,
       array_agg(jsonb_build_object('company', we.company_name, 'role', we.role_title, 'start', we.start_date, 'end', we.end_date)) as experience
FROM profile.candidate c
JOIN administration.user_account u ON u.id = c.user_account_id
LEFT JOIN profile.candidate_skill cs ON cs.candidate_id = c.id
LEFT JOIN master_data.skill s ON s.id = cs.skill_id
LEFT JOIN profile.work_experience we ON we.candidate_id = c.id AND we.deleted_at IS NULL
WHERE c.id = 1
GROUP BY c.id, u.id;

-- ============================================================
-- QUERY 6: Skill gap analysis (analytical)
-- ============================================================
-- Expected: Seq scan on skill + index lookups on candidate_skill, job_posting_skill
-- Note: candidate_skill does NOT have deleted_at (junction table)
-- Note: job_posting_skill does NOT have deleted_at (junction table)
EXPLAIN ANALYZE
SELECT s.name as skill_name, s.category,
       COUNT(DISTINCT cs.candidate_id) as candidate_count,
       COUNT(DISTINCT js.job_posting_id) as job_demand
FROM master_data.skill s
LEFT JOIN profile.candidate_skill cs ON cs.skill_id = s.id
LEFT JOIN jobs_applications.job_posting_skill js ON js.skill_id = s.id
LEFT JOIN jobs_applications.job_posting jp ON jp.id = js.job_posting_id AND jp.publishing_status = 'PUBLISHED' AND jp.deleted_at IS NULL
WHERE s.deleted_at IS NULL
GROUP BY s.id
HAVING COUNT(DISTINCT js.job_posting_id) > COUNT(DISTINCT cs.candidate_id) * 0.5
ORDER BY job_demand DESC
LIMIT 50;

-- ============================================================
-- QUERY 7: Organisation hierarchy report (recursive CTE)
-- ============================================================
-- Expected: Uses organisation_hierarchy closure table
EXPLAIN ANALYZE
WITH RECURSIVE org_tree AS (
    SELECT o.id, o.display_name, o.parent_organisation_id, 1 as level, o.display_name::text as path
    FROM organisation.organisation o
    WHERE o.id = 1
    UNION ALL
    SELECT o.id, o.display_name, o.parent_organisation_id, ot.level + 1, ot.path || ' > ' || o.display_name
    FROM organisation.organisation o
    JOIN org_tree ot ON ot.id = o.parent_organisation_id
)
SELECT ot.*,
       COUNT(DISTINCT u.id) as user_count,
       COUNT(DISTINCT jp.id) as job_count
FROM org_tree ot
LEFT JOIN administration.user_account u ON u.organisation_id = ot.id AND u.deleted_at IS NULL
LEFT JOIN jobs_applications.job_posting jp ON jp.organisation_id = ot.id AND jp.deleted_at IS NULL
GROUP BY ot.id
ORDER BY ot.level, ot.path;

-- ============================================================
-- QUERY 8: Gig marketplace matching
-- ============================================================
-- Expected: GIN index on gig_worker_profile.skills_json
EXPLAIN ANALYZE
SELECT gr.id, gr.title, gr.budget_amount, gr.pricing_model, gr.start_window_at,
       gw.id as worker_id, gw.hourly_rate_min, gw.availability_status,
       array_agg(s.name) as worker_skills
FROM gig_marketplace.gig_request gr
JOIN gig_marketplace.gig_worker_profile gw ON gw.profile_completion_score >= 70
JOIN master_data.skill s ON s.id = ANY(gw.skills_json)
WHERE gr.status = 'OPEN'
  AND gr.deleted_at IS NULL
  AND gw.deleted_at IS NULL
  AND s.name ILIKE ANY (ARRAY['%Python%', '%AWS%'])
GROUP BY gr.id, gw.id
ORDER BY gr.published_at DESC
LIMIT 30;

-- ============================================================
-- QUERY 9: Application funnel analytics (per job)
-- ============================================================
-- Expected: Index on application(job_posting_id, current_status_code)
EXPLAIN ANALYZE
SELECT
    COUNT(*) FILTER (WHERE current_status_code = 'SUBMITTED') as submitted,
    COUNT(*) FILTER (WHERE current_status_code = 'SCREENING') as screening,
    COUNT(*) FILTER (WHERE current_status_code = 'SHORTLISTED') as shortlisted,
    COUNT(*) FILTER (WHERE current_status_code IN ('INTERVIEW_SCHEDULED','INTERVIEW_COMPLETED')) as interview,
    COUNT(*) FILTER (WHERE current_status_code = 'OFFER_EXTENDED') as offered,
    COUNT(*) FILTER (WHERE current_status_code = 'OFFER_ACCEPTED') as accepted,
    COUNT(*) FILTER (WHERE current_status_code = 'JOINED') as joined,
    COUNT(*) FILTER (WHERE current_status_code IN ('REJECTED','WITHDRAWN')) as rejected
FROM jobs_applications.application
WHERE job_posting_id = 1
  AND deleted_at IS NULL;

-- ============================================================
-- QUERY 10: Recruiter workload summary
-- ============================================================
-- Expected: Multiple joins with organisation boundary
EXPLAIN ANALYZE
SELECT u.id, u.first_name, u.last_name,
       COUNT(DISTINCT jp.id) as active_jobs,
       COUNT(DISTINCT a.id) as total_applications,
       COUNT(DISTINCT a.id) FILTER (WHERE a.current_status_code IN ('SCREENING','SHORTLISTED','INTERVIEW_SCHEDULED')) as active_reviews,
       AVG(a.matching_score) as avg_match_score
FROM administration.user_account u
JOIN organisation.recruiter r ON r.user_account_id = u.id
LEFT JOIN jobs_applications.job_posting jp ON jp.organisation_id = r.organisation_id AND jp.publishing_status = 'PUBLISHED' AND jp.deleted_at IS NULL
LEFT JOIN jobs_applications.application a ON a.job_posting_id = jp.id AND a.deleted_at IS NULL
WHERE r.organisation_id = 1
  AND u.deleted_at IS NULL
GROUP BY u.id
ORDER BY active_reviews DESC;

-- ============================================================
-- QUERY 11: Candidate recommendations (complex filter)
-- ============================================================
-- Expected: Index on candidate(total_experience_years, expected_salary_min, is_actively_looking)
EXPLAIN ANALYZE
SELECT c.id, c.headline, c.total_experience_years, c.current_salary_min,
       c.profile_completion_score,
       (SELECT COUNT(*) FROM profile.candidate_skill cs2 WHERE cs2.candidate_id = c.id AND cs2.skill_id = ANY(ARRAY[1,2,3])) as matching_skills,
       (SELECT COUNT(*) FROM profile.candidate_skill cs2 WHERE cs2.candidate_id = c.id) as total_skills
FROM profile.candidate c
WHERE c.total_experience_years BETWEEN 3 AND 10
  AND c.expected_salary_min <= 1500000
  AND c.is_actively_looking = true
  AND c.deleted_at IS NULL
  AND c.id != 1
ORDER BY matching_skills DESC, c.profile_completion_score DESC
LIMIT 20;

-- ============================================================
-- QUERY 12: Analytics warehouse refresh (materialized view)
-- ============================================================
-- Expected: Full scan of fact_application + joins
EXPLAIN ANALYZE
REFRESH MATERIALIZED VIEW CONCURRENTLY analytics.fact_application;

-- ============================================================
-- INSERT PERFORMANCE TESTS
-- ============================================================

-- Batch insert 1000 candidates (measure time)
-- Run: \timing on
/*
INSERT INTO administration.user_account (email, password_hash, first_name, last_name, persona_type)
SELECT 'candidate_' || g || '@test.com', 'hash', 'First' || g, 'Last' || g, 'CANDIDATE'
FROM generate_series(1, 1000) g
ON CONFLICT (email) DO NOTHING;

INSERT INTO profile.candidate (user_account_id, headline, total_experience_years, current_salary_min, expected_salary_min, salary_currency, is_actively_looking, profile_completion_score)
SELECT u.id, 'Test Candidate ' || u.id, (random() * 15)::int, (500000 + random() * 2000000)::int, (800000 + random() * 3000000)::int, 'INR', true, (50 + random() * 50)::int
FROM administration.user_account u
WHERE u.persona_type = 'CANDIDATE' AND u.email LIKE 'candidate_%@test.com'
ON CONFLICT (user_account_id) DO NOTHING;
*/

-- Batch insert 1000 applications
/*
INSERT INTO jobs_applications.application (job_posting_id, candidate_id, current_status_code, applied_at, source_channel)
SELECT (random() * 100000)::int + 1, (random() * 1000000)::int + 1,
       (ARRAY['SUBMITTED','SCREENING','SHORTLISTED','INTERVIEW_SCHEDULED','OFFER_EXTENDED','REJECTED'])[1 + floor(random() * 6)],
       NOW() - (random() * interval '365 days'),
       (ARRAY['DIRECT','REFERRAL','JOB_BOARD','LINKEDIN','COMPANY_SITE'])[1 + floor(random() * 5)]
FROM generate_series(1, 1000);
*/

-- ============================================================
-- INDEX USAGE VERIFICATION
-- ============================================================

-- After running queries, check which indexes were used
SELECT schemaname, relname as table_name, indexrelname as index_name,
       idx_scan, idx_tup_read, idx_tup_fetch,
       pg_size_pretty(pg_relation_size(indexrelid)) as index_size
FROM pg_stat_user_indexes
WHERE schemaname IN ('profile','jobs_applications','organisation','administration','gig_marketplace','analytics')
  AND idx_scan > 0
ORDER BY idx_scan DESC;

-- ============================================================
-- STORAGE ANALYSIS
-- ============================================================

-- Database size
SELECT pg_size_pretty(pg_database_size('talentra')) as database_size;

-- Table sizes
SELECT n.nspname as schema_name, c.relname as table_name,
       pg_size_pretty(pg_total_relation_size(c.oid)) as total_size,
       pg_size_pretty(pg_relation_size(c.oid)) as table_size,
       pg_size_pretty(pg_total_relation_size(c.oid) - pg_relation_size(c.oid)) as index_size,
       c.reltuples::bigint as estimated_rows
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('master_data','administration','organisation','profile','jobs_applications',
                    'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND c.relkind = 'r'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- ============================================================
-- BENCHMARK RESULTS TEMPLATE (fill in after running)
-- ============================================================
/*
QUERY BENCHMARK RESULTS - Laptop Scale (1M/100K/5M)

| Query | Description | p50 (ms) | p95 (ms) | p99 (ms) | Mean (ms) | Index Used |
|-------|-------------|----------|----------|----------|-----------|------------|
| Q01 | Candidate search by skills | | | | | |
| Q02 | Job search by location/salary | | | | | |
| Q03 | Application status feed | | | | | |
| Q04 | Recruiter dashboard pipeline | | | | | |
| Q05 | Candidate profile with skills | | | | | |
| Q06 | Skill gap analysis | | | | | |
| Q07 | Org hierarchy report | | | | | |
| Q08 | Gig marketplace matching | | | | | |
| Q09 | Application funnel analytics | | | | | |
| Q10 | Recruiter workload summary | | | | | |
| Q11 | Candidate recommendations | | | | | |
| Q12 | MV refresh | | | | | |

INSERT PERFORMANCE:
- 1000 candidates: ___ ms
- 1000 applications: ___ ms

STORAGE:
- Database total: ___ GB
- Largest table: ___ (___ GB)
- Index overhead: ___%
*/