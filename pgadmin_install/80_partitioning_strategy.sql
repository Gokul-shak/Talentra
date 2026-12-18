-- Talentra Partitioning Strategy
-- Requires: CREATE EXTENSION pg_partman;
-- Run after base schema install, before data load.
-- Compatible with PostgreSQL 16+

-- ============================================================
-- 1. EXTENSION SETUP
-- ============================================================
CREATE EXTENSION IF NOT EXISTS pg_partman;

-- ============================================================
-- 2. AUDIT LOG - Monthly Range Partitioning
-- ============================================================
-- High write volume, time-based queries, 7-year retention
CREATE TABLE IF NOT EXISTS administration.audit_log_partitioned (
    LIKE administration.audit_log INCLUDING ALL
) PARTITION BY RANGE (occurred_at);

-- Create initial partitions (current month + 12 future + 12 past)
SELECT partman.create_parent(
    p_parent_table := 'administration.audit_log_partitioned',
    p_control := 'occurred_at',
    p_type := 'range',
    p_interval := '1 month',
    p_premake := 24,
    p_start_partition := date_trunc('month', now()) - interval '12 months',
    p_default_table := true
);

-- Migrate existing data (run during maintenance window)
-- INSERT INTO administration.audit_log_partitioned SELECT * FROM administration.audit_log;
-- ALTER TABLE administration.audit_log RENAME TO audit_log_old;
-- ALTER TABLE administration.audit_log_partitioned RENAME TO audit_log;
-- DROP TABLE administration.audit_log_old;

-- ============================================================
-- 3. WALLET LEDGER - Monthly Range Partitioning
-- ============================================================
-- Append-only, financial audit, 7-year retention
CREATE TABLE IF NOT EXISTS subscriptions_payments.wallet_ledger_partitioned (
    LIKE subscriptions_payments.wallet_ledger INCLUDING ALL
) PARTITION BY RANGE (created_at);

SELECT partman.create_parent(
    p_parent_table := 'subscriptions_payments.wallet_ledger_partitioned',
    p_control := 'created_at',
    p_type := 'range',
    p_interval := '1 month',
    p_premake := 24,
    p_start_partition := date_trunc('month', now()) - interval '12 months',
    p_default_table := true
);

-- ============================================================
-- 4. FACT APPLICATION - Monthly Range Partitioning
-- ============================================================
-- Analytics fact table, time-series queries, 5-year rolling
CREATE TABLE IF NOT EXISTS analytics.fact_application_partitioned (
    LIKE analytics.fact_application INCLUDING ALL
) PARTITION BY RANGE (applied_date);

SELECT partman.create_parent(
    p_parent_table := 'analytics.fact_application_partitioned',
    p_control := 'applied_date',
    p_type := 'range',
    p_interval := '1 month',
    p_premake := 60,  -- 5 years
    p_start_partition := date_trunc('month', now()) - interval '12 months',
    p_default_table := true
);

-- ============================================================
-- 5. FACT GIG - Monthly Range Partitioning
-- ============================================================
CREATE TABLE IF NOT EXISTS analytics.fact_gig_partitioned (
    LIKE analytics.fact_gig INCLUDING ALL
) PARTITION BY RANGE (started_date);

SELECT partman.create_parent(
    p_parent_table := 'analytics.fact_gig_partitioned',
    p_control := 'started_date',
    p_type := 'range',
    p_interval := '1 month',
    p_premake := 60,
    p_start_partition := date_trunc('month', now()) - interval '12 months',
    p_default_table := true
);

-- ============================================================
-- 6. CANDIDATE SKILL - Hash Partitioning (High Cardinality)
-- ============================================================
-- 1M candidates × ~10 skills = 10M rows, distributed joins
CREATE TABLE IF NOT EXISTS profile.candidate_skill_partitioned (
    LIKE profile.candidate_skill INCLUDING ALL
) PARTITION BY HASH (candidate_id);

-- Create 32 hash partitions (power of 2 for even distribution)
DO $$
DECLARE
    i int;
BEGIN
    FOR i IN 0..31 LOOP
        EXECUTE format(
            'CREATE TABLE profile.candidate_skill_p%02d PARTITION OF profile.candidate_skill_partitioned
             FOR VALUES WITH (MODULUS 32, REMAINDER %s)',
            i
        );
    END LOOP;
END $$;

-- ============================================================
-- 7. JOB POSTING SKILL - Hash Partitioning
-- ============================================================
CREATE TABLE IF NOT EXISTS jobs_applications.job_posting_skill_partitioned (
    LIKE jobs_applications.job_posting_skill INCLUDING ALL
) PARTITION BY HASH (job_posting_id);

DO $$
DECLARE
    i int;
BEGIN
    FOR i IN 0..15 LOOP
        EXECUTE format(
            'CREATE TABLE jobs_applications.job_posting_skill_p%02d PARTITION OF jobs_applications.job_posting_skill_partitioned
             FOR VALUES WITH (MODULUS 16, REMAINDER %s)',
            i
        );
    END LOOP;
END $$;

-- ============================================================
-- 8. APPLICATION - Hash Partitioning (Co-located with Job Posting)
-- ============================================================
-- 5M applications, frequent org-scoped queries
CREATE TABLE IF NOT EXISTS jobs_applications.application_partitioned (
    LIKE jobs_applications.application INCLUDING ALL
) PARTITION BY HASH (job_posting_id);

DO $$
DECLARE
    i int;
BEGIN
    FOR i IN 0..63 LOOP
        EXECUTE format(
            'CREATE TABLE jobs_applications.application_p%02d PARTITION OF jobs_applications.application_partitioned
             FOR VALUES WITH (MODULUS 64, REMAINDER %s)',
            i
        );
    END LOOP;
END $$;

-- ============================================================
-- 9. GIG ASSIGNMENT - Hash Partitioning (Co-located with Gig Request)
-- ============================================================
CREATE TABLE IF NOT EXISTS gig_marketplace.gig_assignment_partitioned (
    LIKE gig_marketplace.gig_assignment INCLUDING ALL
) PARTITION BY HASH (gig_request_id);

DO $$
DECLARE
    i int;
BEGIN
    FOR i IN 0..15 LOOP
        EXECUTE format(
            'CREATE TABLE gig_marketplace.gig_assignment_p%02d PARTITION OF gig_marketplace.gig_assignment_partitioned
             FOR VALUES WITH (MODULUS 16, REMAINDER %s)',
            i
        );
    END LOOP;
END $$;

-- ============================================================
-- 10. NOTIFICATION LOG - Monthly Range (High Volume, 90-day Retention)
-- ============================================================
CREATE TABLE IF NOT EXISTS notifications.notification_log_partitioned (
    LIKE notifications.notification_log INCLUDING ALL
) PARTITION BY RANGE (created_at);

SELECT partman.create_parent(
    p_parent_table := 'notifications.notification_log_partitioned',
    p_control := 'created_at',
    p_type := 'range',
    p_interval := '1 month',
    p_premake := 6,
    p_start_partition := date_trunc('month', now()) - interval '3 months',
    p_default_table := true
);

-- ============================================================
-- 11. SOURCING CANDIDATE - Hash Partitioning
-- ============================================================
CREATE TABLE IF NOT EXISTS sourcing.sourcing_candidate_partitioned (
    LIKE sourcing.sourcing_candidate INCLUDING ALL
) PARTITION BY HASH (sourcing_list_id);

DO $$
DECLARE
    i int;
BEGIN
    FOR i IN 0..15 LOOP
        EXECUTE format(
            'CREATE TABLE sourcing.sourcing_candidate_p%02d PARTITION OF sourcing.sourcing_candidate_partitioned
             FOR VALUES WITH (MODULUS 16, REMAINDER %s)',
            i
        );
    END LOOP;
END $$;

-- ============================================================
-- 12. PARTMAN MAINTENANCE CONFIGURATION
-- ============================================================
-- Retention policies (run as partman maintenance job)

-- Audit log: 7 years (84 months)
UPDATE partman.part_config
SET retention = '84 months',
    retention_keep_table = false,
    retention_schema = 'partman_archive'
WHERE parent_table = 'administration.audit_log_partitioned';

-- Wallet ledger: 7 years (84 months) - KEEP for compliance
UPDATE partman.part_config
SET retention = '84 months',
    retention_keep_table = true,
    retention_schema = 'partman_archive'
WHERE parent_table = 'subscriptions_payments.wallet_ledger_partitioned';

-- Fact tables: 5 years (60 months)
UPDATE partman.part_config
SET retention = '60 months',
    retention_keep_table = false
WHERE parent_table IN (
    'analytics.fact_application_partitioned',
    'analytics.fact_gig_partitioned'
);

-- Notification log: 90 days (3 months)
UPDATE partman.part_config
SET retention = '3 months',
    retention_keep_table = false
WHERE parent_table = 'notifications.notification_log_partitioned';

-- ============================================================
-- 13. AUTOMATIC PARTITION MAINTENANCE (pg_cron)
-- ============================================================
-- Requires: CREATE EXTENSION pg_cron;
-- Run as superuser

-- Daily partition maintenance (create new, drop old)
SELECT cron.schedule(
    'partman-maintenance-daily',
    '0 2 * * *',  -- 2 AM daily
    $$
    SELECT partman.run_maintenance_proc(
        p_batch_size := 10,
        p_analyze := true,
        p_jobmon := false
    );
    $$
);

-- Weekly analyze on all partitions
SELECT cron.schedule(
    'partman-analyze-weekly',
    '0 3 * * 0',  -- 3 AM Sunday
    $$
    DO $$
    DECLARE
        r record;
    BEGIN
        FOR r IN SELECT schemaname, tablename FROM pg_tables
            WHERE schemaname IN ('administration', 'subscriptions_payments', 'analytics', 'notifications', 'profile', 'jobs_applications', 'gig_marketplace', 'sourcing')
            AND tablename LIKE '%_p%'
        LOOP
            EXECUTE format('ANALYZE %I.%I', r.schemaname, r.tablename);
        END LOOP;
    END $$;
    $$
);

-- ============================================================
-- 14. INDEXES ON PARTITIONED TABLES
-- ============================================================
-- Partman automatically creates indexes on partitions if defined on parent
-- These must be created BEFORE data migration

-- Audit log indexes
CREATE INDEX IF NOT EXISTS idx_audit_log_user_time
    ON administration.audit_log_partitioned (user_account_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_log_table_time
    ON administration.audit_log_partitioned (table_name, occurred_at DESC);

-- Wallet ledger indexes
CREATE INDEX IF NOT EXISTS idx_wallet_ledger_wallet_time
    ON subscriptions_payments.wallet_ledger_partitioned (wallet_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_ledger_idempotency
    ON subscriptions_payments.wallet_ledger_partitioned (idempotency_key)
    WHERE idempotency_key IS NOT NULL;

-- Fact application indexes
CREATE INDEX IF NOT EXISTS idx_fact_app_candidate_date
    ON analytics.fact_application_partitioned (candidate_key, applied_date DESC);
CREATE INDEX IF NOT EXISTS idx_fact_app_job_date
    ON analytics.fact_application_partitioned (job_key, applied_date DESC);
CREATE INDEX IF NOT EXISTS idx_fact_app_recruiter_date
    ON analytics.fact_application_partitioned (recruiter_key, applied_date DESC);

-- Candidate skill indexes (hash partitioned - local indexes)
CREATE INDEX IF NOT EXISTS idx_cand_skill_skill
    ON profile.candidate_skill_partitioned (skill_id);
CREATE INDEX IF NOT EXISTS idx_cand_skill_candidate
    ON profile.candidate_skill_partitioned (candidate_id);

-- Application indexes (hash partitioned)
CREATE INDEX IF NOT EXISTS idx_app_candidate_status
    ON jobs_applications.application_partitioned (candidate_id, current_status_code);
CREATE INDEX IF NOT EXISTS idx_app_job_status
    ON jobs_applications.application_partitioned (job_posting_id, current_status_code);

-- ============================================================
-- 15. MIGRATION PROCEDURE (Run During Maintenance Window)
-- ============================================================
/*
-- Step 1: Create partitioned tables (this script)
-- Step 2: Stop application writes (read-only mode)
-- Step 3: Migrate data in batches

-- Example for audit_log (largest table):
INSERT INTO administration.audit_log_partitioned
SELECT * FROM administration.audit_log
WHERE occurred_at >= '2020-01-01';  -- Batch by year

-- Step 4: Swap tables
BEGIN;
ALTER TABLE administration.audit_log RENAME TO audit_log_legacy;
ALTER TABLE administration.audit_log_partitioned RENAME TO audit_log;
COMMIT;

-- Step 5: Restart application
-- Step 6: Verify, then drop legacy table after confirmation
-- DROP TABLE administration.audit_log_legacy;
*/

-- ============================================================
-- 16. VERIFICATION QUERIES
-- ============================================================
-- Check partition configuration
SELECT parent_table, partition_type, partition_interval, retention, premake
FROM partman.part_config
WHERE parent_table LIKE '%partitioned';

-- Check partition counts
SELECT parent_table, count(*) as partition_count
FROM pg_inherits i
JOIN pg_class c ON c.oid = i.inhrelid
JOIN pg_class p ON p.oid = i.inhparent
WHERE p.relname LIKE '%partitioned'
GROUP BY parent_table;

-- Check partition sizes
SELECT
    nspname as schema,
    relname as partition,
    pg_size_pretty(pg_total_relation_size(inhrelid)) as size
FROM pg_inherits i
JOIN pg_class c ON c.oid = i.inhrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_class p ON p.oid = i.inhparent
WHERE p.relname LIKE '%partitioned'
ORDER BY pg_total_relation_size(inhrelid) DESC;