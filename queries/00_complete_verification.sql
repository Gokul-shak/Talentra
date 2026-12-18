-- =============================================================================
-- Talentra — Complete Database Verification Suite
-- Run in PgAdmin Query Tool connected to 'talentra' database
-- Execute section by section (F5) to verify all components
-- =============================================================================

-- ============================================================
-- SECTION 1: EXTENSIONS & COMMON FUNCTIONS
-- ============================================================

-- 1.1 Verify required extensions
SELECT extname, extversion FROM pg_extension WHERE extname IN ('pgcrypto', 'btree_gist', 'pg_trgm');

-- 1.2 Verify common functions exist
SELECT proname FROM pg_proc
WHERE pronamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'public')
  AND proname IN ('fn_set_updated_at', 'fn_ensure_constraint', 'fn_generate_audit_trigger',
                  'encrypt_pii', 'decrypt_pii', 'hash_government_id');

-- ============================================================
-- SECTION 2: SCHEMA VERIFICATION
-- ============================================================

-- 2.1 All 11 schemas exist
SELECT schema_name FROM information_schema.schemata
WHERE schema_name IN ('master_data','administration','organisation','profile','jobs_applications',
                      'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY schema_name;

-- ============================================================
-- SECTION 3: TABLE COUNTS (118 total expected)
-- ============================================================

-- 3.1 Tables by schema with row counts
SELECT
    n.nspname as schema_name,
    c.relname as table_name,
    c.reltuples::bigint as estimated_rows,
    pg_size_pretty(pg_total_relation_size(c.oid)) as total_size,
    pg_size_pretty(pg_relation_size(c.oid)) as table_size,
    pg_size_pretty(pg_total_relation_size(c.oid) - pg_relation_size(c.oid)) as index_size
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('master_data','administration','organisation','profile','jobs_applications',
                    'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND c.relkind = 'r'
ORDER BY n.nspname, pg_total_relation_size(c.oid) DESC;

-- 3.2 Total table count
SELECT count(*) as total_tables FROM information_schema.tables
WHERE table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                       'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND table_type = 'BASE TABLE';

-- ============================================================
-- SECTION 4: PRIMARY KEYS (all tables should have 'id' PK)
-- ============================================================

SELECT
    tc.table_schema,
    tc.table_name,
    tc.constraint_name,
    kcu.column_name
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON kcu.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'PRIMARY KEY'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY tc.table_schema, tc.table_name;

-- Tables missing PK (should return 0 rows)
SELECT table_schema, table_name
FROM information_schema.tables t
WHERE t.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                         'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND t.table_type = 'BASE TABLE'
  AND NOT EXISTS (
      SELECT 1 FROM information_schema.table_constraints tc
      WHERE tc.table_schema = t.table_schema
        AND tc.table_name = t.table_name
        AND tc.constraint_type = 'PRIMARY KEY'
  );

-- ============================================================
-- SECTION 5: FOREIGN KEYS (332 expected)
-- ============================================================

-- 5.1 All FKs
SELECT
    tc.table_schema,
    tc.table_name,
    tc.constraint_name,
    kcu.column_name,
    ccu.table_schema AS foreign_table_schema,
    ccu.table_name AS foreign_table_name,
    ccu.column_name AS foreign_column_name,
    rc.delete_rule
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON kcu.constraint_name = tc.constraint_name
JOIN information_schema.constraint_column_usage ccu
  ON ccu.constraint_name = tc.constraint_name
JOIN information_schema.referential_constraints rc
  ON rc.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY tc.table_schema, tc.table_name, tc.constraint_name;

-- 5.2 FK count by schema
SELECT tc.table_schema, count(*) as fk_count
FROM information_schema.table_constraints tc
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
GROUP BY tc.table_schema
ORDER BY tc.table_schema;

-- 5.3 Total FK count
SELECT count(*) as total_fks FROM information_schema.table_constraints
WHERE constraint_type = 'FOREIGN KEY'
  AND table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                       'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics');

-- 5.4 Composite FKs (company-scoped)
SELECT tc.table_schema, tc.table_name, tc.constraint_name,
       string_agg(kcu.column_name, ', ' ORDER BY kcu.ordinal_position) as fk_columns
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON kcu.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema IN ('administration','organisation','jobs_applications')
GROUP BY tc.table_schema, tc.table_name, tc.constraint_name
HAVING count(*) > 1
ORDER BY tc.table_schema, tc.table_name;

-- ============================================================
-- SECTION 6: CHECK CONSTRAINTS
-- ============================================================

SELECT
    tc.table_schema,
    tc.table_name,
    tc.constraint_name,
    cc.check_clause
FROM information_schema.table_constraints tc
JOIN information_schema.check_constraints cc
  ON cc.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'CHECK'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY tc.table_schema, tc.table_name, tc.constraint_name;

-- ============================================================
-- SECTION 7: UNIQUE CONSTRAINTS (including partial for soft delete)
-- ============================================================

SELECT
    tc.table_schema,
    tc.table_name,
    tc.constraint_name,
    string_agg(kcu.column_name, ', ' ORDER BY kcu.ordinal_position) as columns
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON kcu.constraint_name = tc.constraint_name
WHERE tc.constraint_type = 'UNIQUE'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
GROUP BY tc.table_schema, tc.table_name, tc.constraint_name
ORDER BY tc.table_schema, tc.table_name;

-- Partial unique indexes (WHERE deleted_at IS NULL)
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND indexdef LIKE '%WHERE deleted_at IS NULL%'
ORDER BY schemaname, tablename;

-- ============================================================
-- SECTION 8: INDEXES (including cross-module)
-- ============================================================

-- 8.1 All indexes by schema
SELECT
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND indexname NOT LIKE '%_pkey'
ORDER BY schemaname, tablename, indexname;

-- 8.2 Index count by type
SELECT
    schemaname,
    CASE
        WHEN indexdef LIKE '%USING btree%' THEN 'btree'
        WHEN indexdef LIKE '%USING gin%' THEN 'gin'
        WHEN indexdef LIKE '%USING gist%' THEN 'gist'
        WHEN indexdef LIKE '%USING brin%' THEN 'brin'
        ELSE 'other'
    END as index_type,
    count(*) as count
FROM pg_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND indexname NOT LIKE '%_pkey'
GROUP BY schemaname, index_type
ORDER BY schemaname, index_type;

-- 8.3 Cross-module indexes
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND (indexdef LIKE '%master_data.%'
       OR indexdef LIKE '%administration.%'
       OR indexdef LIKE '%organisation.%'
       OR indexdef LIKE '%profile.%'
       OR indexdef LIKE '%jobs_applications.%'
       OR indexdef LIKE '%gig_marketplace.%'
       OR indexdef LIKE '%licences.%'
       OR indexdef LIKE '%sourcing.%'
       OR indexdef LIKE '%subscriptions_payments.%'
       OR indexdef LIKE '%notifications.%'
       OR indexdef LIKE '%analytics.%')
  AND schemaname != split_part(indexdef, '.', 1)
ORDER BY schemaname, tablename;

-- ============================================================
-- SECTION 9: VIEWS & MATERIALIZED VIEWS
-- ============================================================

-- 9.1 Regular views
SELECT table_schema, table_name, view_definition
FROM information_schema.views
WHERE table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                       'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY table_schema, table_name;

-- 9.2 Materialized views
SELECT
    n.nspname as schema_name,
    c.relname as mv_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) as size,
    c.reltuples::bigint as rows,
    obj_description(c.oid, 'pg_class') as description
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'm'
  AND n.nspname = 'analytics'
ORDER BY c.relname;

-- ============================================================
-- SECTION 10: RLS POLICIES (Row Level Security)
-- ============================================================

-- 10.1 Tables with RLS enabled
SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname IN ('administration','profile','jobs_applications','organisation',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications')
  AND rowsecurity = true
ORDER BY schemaname, tablename;

-- 10.2 RLS policies
SELECT
    n.nspname as schema_name,
    c.relname as table_name,
    pol.polname as policy_name,
    pol.polcmd as command,
    pol.polroles::regrole[] as roles,
    pg_get_expr(pol.polqual, pol.polrelid) as using_expr,
    pg_get_expr(pol.polwithcheck, pol.polrelid) as with_check_expr
FROM pg_policy pol
JOIN pg_class c ON c.oid = pol.polrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('administration','profile','jobs_applications','organisation',
                    'gig_marketplace','licences','sourcing','subscriptions_payments','notifications')
ORDER BY n.nspname, c.relname, pol.polname;

-- ============================================================
-- SECTION 11: TRIGGERS (updated_at, audit, constraints)
-- ============================================================

-- 11.1 All triggers
SELECT
    event_object_schema as schema_name,
    event_object_table as table_name,
    trigger_name,
    action_timing,
    event_manipulation,
    action_statement
FROM information_schema.triggers
WHERE event_object_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                              'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY event_object_schema, event_object_table, trigger_name;

-- 11.2 Audit triggers specifically
SELECT event_object_schema, event_object_table, trigger_name
FROM information_schema.triggers
WHERE trigger_name LIKE '%audit%'
ORDER BY event_object_schema, event_object_table;

-- 11.3 updated_at triggers
SELECT event_object_schema, event_object_table, trigger_name
FROM information_schema.triggers
WHERE trigger_name LIKE '%updated_at%'
ORDER BY event_object_schema, event_object_table;

-- ============================================================
-- SECTION 12: EXCLUSION CONSTRAINTS
-- ============================================================

SELECT
    tc.table_schema,
    tc.table_name,
    tc.constraint_name,
    pg_get_constraintdef(c.oid) as definition
FROM information_schema.table_constraints tc
JOIN pg_constraint c ON c.conname = tc.constraint_name
WHERE tc.constraint_type = 'EXCLUSION'
  AND tc.table_schema IN ('master_data','administration','organisation','profile','jobs_applications',
                          'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY tc.table_schema, tc.table_name;

-- ============================================================
-- SECTION 13: SEED DATA VERIFICATION
-- ============================================================

-- 13.1 Master data counts
SELECT 'country' as table_name, count(*) FROM master_data.country WHERE deleted_at IS NULL
UNION ALL SELECT 'state', count(*) FROM master_data.state WHERE deleted_at IS NULL
UNION ALL SELECT 'city', count(*) FROM master_data.city WHERE deleted_at IS NULL
UNION ALL SELECT 'skill_category', count(*) FROM master_data.skill_category WHERE deleted_at IS NULL
UNION ALL SELECT 'skill', count(*) FROM master_data.skill WHERE deleted_at IS NULL
UNION ALL SELECT 'qualification', count(*) FROM master_data.qualification WHERE deleted_at IS NULL
UNION ALL SELECT 'industry', count(*) FROM master_data.industry WHERE deleted_at IS NULL
UNION ALL SELECT 'job_role', count(*) FROM master_data.job_role WHERE deleted_at IS NULL
UNION ALL SELECT 'employment_type', count(*) FROM master_data.employment_type WHERE deleted_at IS NULL
UNION ALL SELECT 'work_type', count(*) FROM master_data.work_type WHERE deleted_at IS NULL
UNION ALL SELECT 'language', count(*) FROM master_data.language WHERE deleted_at IS NULL
UNION ALL SELECT 'currency', count(*) FROM master_data.currency WHERE deleted_at IS NULL
UNION ALL SELECT 'lookup_type', count(*) FROM master_data.lookup_type WHERE deleted_at IS NULL
UNION ALL SELECT 'lookup_value', count(*) FROM master_data.lookup_value WHERE deleted_at IS NULL
UNION ALL SELECT 'application_status', count(*) FROM master_data.application_status WHERE deleted_at IS NULL
ORDER BY table_name;

-- 13.2 Sample seed data
SELECT * FROM master_data.country WHERE is_active ORDER BY name LIMIT 10;
SELECT * FROM master_data.employment_type WHERE is_active ORDER BY code;
SELECT * FROM master_data.work_type WHERE is_active ORDER BY code;
SELECT * FROM master_data.skill_category ORDER BY name;
SELECT * FROM master_data.industry ORDER BY name LIMIT 15;

-- ============================================================
-- SECTION 14: ORGANISATION HIERARCHY (Closure Table)
-- ============================================================

SELECT * FROM organisation.organisation_hierarchy ORDER BY ancestor_id, depth, descendant_id;
SELECT * FROM organisation.organisation ORDER BY display_name;

-- ============================================================
-- SECTION 15: FUNCTIONAL TEST QUERIES
-- ============================================================

-- 15.1 Test INSERT with returning
INSERT INTO master_data.country (iso_alpha2, iso_alpha3, name, phone_dial_code, default_currency_code)
VALUES ('XX', 'XXX', 'Test Country', '+999', 'USD')
ON CONFLICT (iso_alpha2) DO UPDATE SET name = EXCLUDED.name
RETURNING id, name;

-- 15.2 Test FK restriction (should fail if uncommented)
-- INSERT INTO master_data.state (country_id, name) VALUES (99999, 'Invalid State');

-- 15.3 Test CHECK constraint (should fail if uncommented)
-- INSERT INTO profile.candidate (user_account_id, total_experience_years) VALUES (1, -5);

-- 15.4 Test UNIQUE constraint (should fail if uncommented)
-- INSERT INTO administration.user_account (email, password_hash) VALUES ('test@example.com', 'hash');

-- 15.5 Test soft delete pattern
UPDATE master_data.country SET deleted_at = NOW() WHERE iso_alpha2 = 'XX';
SELECT * FROM master_data.country WHERE iso_alpha2 = 'XX';
SELECT * FROM master_data.country WHERE deleted_at IS NULL AND iso_alpha2 = 'XX';

-- 15.6 Test updated_at trigger
UPDATE master_data.country SET name = 'Test Country Updated' WHERE iso_alpha2 = 'XX';
SELECT name, updated_at FROM master_data.country WHERE iso_alpha2 = 'XX';

-- Cleanup test
DELETE FROM master_data.country WHERE iso_alpha2 = 'XX';

-- ============================================================
-- SECTION 16: SAMPLE OPERATIONAL QUERIES
-- ============================================================

-- 16.1 Candidate search by skills
SELECT c.id, c.headline, c.total_experience_years, c.profile_completion_score,
       array_agg(s.name) as skills
FROM profile.candidate c
JOIN profile.candidate_skill cs ON cs.candidate_id = c.id AND cs.deleted_at IS NULL
JOIN master_data.skill s ON s.id = cs.skill_id
WHERE c.deleted_at IS NULL
  AND c.is_actively_looking = true
  AND s.name ILIKE ANY (ARRAY['%Python%', '%Java%', '%React%'])
GROUP BY c.id
ORDER BY c.profile_completion_score DESC, c.last_active_at DESC
LIMIT 10;

-- 16.2 Job search with filters
SELECT jp.id, jp.title, jp.salary_min, jp.salary_max, jp.work_type_id,
       o.display_name as company
FROM jobs_applications.job_posting jp
JOIN organisation.organisation o ON o.id = jp.organisation_id
WHERE jp.publishing_status = 'PUBLISHED'
  AND jp.expires_at > NOW()
  AND jp.deleted_at IS NULL
  AND jp.salary_min >= 800000
ORDER BY jp.published_at DESC
LIMIT 10;

-- 16.3 Application status feed
SELECT a.id, a.current_status_code, a.applied_at, jp.title, o.display_name
FROM jobs_applications.application a
JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
JOIN organisation.organisation o ON o.id = jp.organisation_id
WHERE a.candidate_id = 1 AND a.deleted_at IS NULL
ORDER BY a.updated_at DESC
LIMIT 20;

-- 16.4 Recruiter dashboard pipeline
SELECT jp.title, jp.publishing_status,
       COUNT(a.id) as total_apps,
       COUNT(a.id) FILTER (WHERE a.current_status_code IN ('SCREENING','SHORTLISTED')) as active,
       COUNT(a.id) FILTER (WHERE a.current_status_code = 'OFFER_EXTENDED') as offered
FROM jobs_applications.job_posting jp
LEFT JOIN jobs_applications.application a ON a.job_posting_id = jp.id AND a.deleted_at IS NULL
WHERE jp.organisation_id = 1 AND jp.deleted_at IS NULL
GROUP BY jp.id, jp.title, jp.publishing_status
ORDER BY jp.published_at DESC;

-- 16.5 Gig marketplace matching
SELECT gr.title, gr.budget_amount, gr.pricing_model,
       array_agg(s.name) as required_skills
FROM gig_marketplace.gig_request gr
LEFT JOIN master_data.skill s ON s.id = ANY(gr.required_skills)
WHERE gr.status = 'OPEN' AND gr.deleted_at IS NULL
GROUP BY gr.id
ORDER BY gr.published_at DESC
LIMIT 10;

-- ============================================================
-- SECTION 17: ANALYTICS WAREHOUSE QUERIES
-- ============================================================

-- 17.1 Fact application with dimensions
SELECT f.applied_date, d_c.experience_bucket, d_c.salary_bucket,
       d_j.job_category, d_o.industry, d_o.size_bucket,
       f.current_status, COUNT(*) as applications
FROM analytics.fact_application f
JOIN analytics.dim_candidate d_c ON d_c.candidate_key = f.candidate_key
JOIN analytics.dim_job d_j ON d_j.job_key = f.job_key
JOIN analytics.dim_organisation d_o ON d_o.org_key = f.org_key
WHERE f.applied_date >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY 1,2,3,4,5,6,7
ORDER BY f.applied_date DESC
LIMIT 20;

-- 17.2 Materialized views
SELECT * FROM analytics.mv_application_funnel_per_job LIMIT 10;
SELECT * FROM analytics.mv_recruiter_workload LIMIT 10;
SELECT * FROM analytics.mv_skill_gap LIMIT 10;

-- ============================================================
-- SECTION 18: SECURITY & AUDIT VERIFICATION
-- ============================================================

-- 18.1 Audit log recent entries
SELECT occurred_at, user_account_id, action, table_name,
       LEFT(old_values::text, 200) as old_vals,
       LEFT(new_values::text, 200) as new_vals
FROM administration.audit_log
WHERE occurred_at > NOW() - INTERVAL '1 hour'
ORDER BY occurred_at DESC
LIMIT 20;

-- 18.2 Wallet integrity
SELECT w.id, w.owner_type, w.owner_id, w.balance,
       COALESCE(SUM(l.amount), 0) as ledger_sum,
       w.balance - COALESCE(SUM(l.amount), 0) as discrepancy
FROM subscriptions_payments.wallet w
LEFT JOIN subscriptions_payments.wallet_ledger l ON l.wallet_id = w.id
WHERE w.deleted_at IS NULL
GROUP BY w.id, w.owner_type, w.owner_id, w.balance
HAVING w.balance != COALESCE(SUM(l.amount), 0);

-- 18.3 Session/device limits
SELECT user_account_id, count(*) as active_sessions
FROM administration.user_session
WHERE expires_at > NOW() AND deleted_at IS NULL
GROUP BY user_account_id
HAVING count(*) > 3;

SELECT user_account_id, count(*) as registered_devices
FROM administration.user_device
WHERE deleted_at IS NULL
GROUP BY user_account_id
HAVING count(*) > 5;

-- ============================================================
-- SECTION 19: PERFORMANCE BASELINE (EXPLAIN ANALYZE)
-- ============================================================

-- 19.1 Candidate search
EXPLAIN ANALYZE
SELECT c.id, c.headline, c.total_experience_years, c.profile_completion_score,
       array_agg(s.name) as skills
FROM profile.candidate c
JOIN profile.candidate_skill cs ON cs.candidate_id = c.id AND cs.deleted_at IS NULL
JOIN master_data.skill s ON s.id = cs.skill_id
WHERE c.deleted_at IS NULL
  AND c.is_actively_looking = true
  AND s.name ILIKE ANY (ARRAY['%Python%', '%Java%', '%React%'])
GROUP BY c.id
ORDER BY c.profile_completion_score DESC, c.last_active_at DESC
LIMIT 10;

-- 19.2 Job search
EXPLAIN ANALYZE
SELECT jp.id, jp.title, jp.salary_min, jp.salary_max, o.display_name
FROM jobs_applications.job_posting jp
JOIN organisation.organisation o ON o.id = jp.organisation_id
WHERE jp.publishing_status = 'PUBLISHED'
  AND jp.expires_at > NOW()
  AND jp.deleted_at IS NULL
  AND jp.salary_min >= 800000
ORDER BY jp.published_at DESC
LIMIT 10;

-- 19.3 Application feed
EXPLAIN ANALYZE
SELECT a.id, a.current_status_code, a.applied_at, jp.title, o.display_name
FROM jobs_applications.application a
JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
JOIN organisation.organisation o ON o.id = jp.organisation_id
WHERE a.candidate_id = 1 AND a.deleted_at IS NULL
ORDER BY a.updated_at DESC
LIMIT 20;

-- ============================================================
-- SECTION 20: STORAGE & INDEX USAGE
-- ============================================================

-- 20.1 Table sizes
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

-- 20.2 Unused indexes (large ones)
SELECT schemaname, relname as table_name, indexrelname as index_name,
       pg_size_pretty(pg_relation_size(indexrelid)) as index_size,
       idx_scan
FROM pg_stat_user_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND idx_scan = 0
  AND pg_relation_size(indexrelid) > 1024*1024
ORDER BY pg_relation_size(indexrelid) DESC;

-- 20.3 Most used indexes
SELECT schemaname, relname as table_name, indexrelname as index_name, idx_scan,
       pg_size_pretty(pg_relation_size(indexrelid)) as index_size
FROM pg_stat_user_indexes
WHERE schemaname IN ('master_data','administration','organisation','profile','jobs_applications',
                     'gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
ORDER BY idx_scan DESC
LIMIT 20;

-- ============================================================
-- END OF VERIFICATION SUITE
-- =============================================================