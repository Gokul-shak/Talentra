-- Talentra Monitoring Views
-- Dedicated schema for operational observability
-- Run after base schema install

CREATE SCHEMA IF NOT EXISTS monitoring;

-- ============================================================
-- 1. SYSTEM HEALTH
-- ============================================================

CREATE OR REPLACE VIEW monitoring.system_health AS
SELECT
    current_database() as database_name,
    now() as check_time,
    (SELECT count(*) FROM pg_stat_activity WHERE state = 'active') as active_connections,
    (SELECT setting::int FROM pg_settings WHERE name = 'max_connections') as max_connections,
    round(100.0 * (SELECT count(*) FROM pg_stat_activity WHERE state = 'active') /
          NULLIF((SELECT setting::int FROM pg_settings WHERE name = 'max_connections'), 0), 1) as connection_pct,
    pg_size_pretty(pg_database_size(current_database())) as database_size,
    (SELECT count(*) FROM pg_locks WHERE NOT granted) as blocked_queries,
    (SELECT count(*) FROM pg_stat_activity
     WHERE state = 'active' AND now() - query_start > interval '30 seconds') as long_running_queries;

-- ============================================================
-- 2. TABLE SIZE & BLOAT
-- ============================================================

CREATE OR REPLACE VIEW monitoring.table_sizes AS
SELECT
    n.nspname as schema_name,
    c.relname as table_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) as total_size,
    pg_size_pretty(pg_relation_size(c.oid)) as table_size,
    pg_size_pretty(pg_total_relation_size(c.oid) - pg_relation_size(c.oid)) as index_size,
    pg_total_relation_size(c.oid) as total_bytes,
    c.reltuples::bigint as estimated_rows,
    CASE
        WHEN c.relpages > 0 THEN
            round(100.0 * (c.relpages - (c.reltuples * (c.relpages / NULLIF(c.reltuples, 0)))) / c.relpages, 1)
        ELSE 0
    END as bloat_pct
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('master_data','administration','organisation','profile','jobs_applications','gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND c.relkind = 'r'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- ============================================================
-- 3. INDEX USAGE
-- ============================================================

CREATE OR REPLACE VIEW monitoring.index_usage AS
SELECT
    n.nspname as schema_name,
    c.relname as table_name,
    i.relname as index_name,
    pg_size_pretty(pg_relation_size(i.oid)) as index_size,
    s.idx_scan as scans,
    s.idx_tup_read as tuples_read,
    s.idx_tup_fetch as tuples_fetched,
    CASE WHEN s.idx_scan > 0 THEN round(s.idx_tup_fetch::numeric / s.idx_scan, 1) ELSE 0 END as tuples_per_scan,
    CASE
        WHEN s.idx_scan = 0 AND pg_relation_size(i.oid) > 1024*1024 THEN 'UNUSED_LARGE'
        WHEN s.idx_scan = 0 THEN 'UNUSED'
        WHEN s.idx_scan < 100 AND pg_relation_size(i.oid) > 1024*1024 THEN 'LOW_USAGE_LARGE'
        ELSE 'OK'
    END as status
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_index ix ON ix.indrelid = c.oid
JOIN pg_class i ON i.oid = ix.indexrelid
LEFT JOIN pg_stat_user_indexes s ON s.indexrelid = i.oid
WHERE n.nspname IN ('master_data','administration','organisation','profile','jobs_applications','gig_marketplace','licences','sourcing','subscriptions_payments','notifications','analytics')
  AND c.relkind = 'r'
  AND NOT ix.indisprimary
ORDER BY pg_relation_size(i.oid) DESC;

-- ============================================================
-- 4. SLOW QUERIES (requires pg_stat_statements)
-- ============================================================

CREATE OR REPLACE VIEW monitoring.slow_queries AS
SELECT
    queryid,
    left(query, 200) as query_preview,
    calls,
    round(total_exec_time / 1000, 2) as total_time_sec,
    round(mean_exec_time, 2) as mean_time_ms,
    round((total_exec_time / calls), 2) as avg_time_ms,
    rows,
    round(100.0 * shared_blks_hit / NULLIF(shared_blks_hit + shared_blks_read, 0), 1) as cache_hit_pct
FROM pg_stat_statements
WHERE calls > 10
  AND mean_exec_time > 100  -- >100ms average
ORDER BY mean_exec_time DESC
LIMIT 50;

-- ============================================================
-- 5. REPLICATION LAG (if replica)
-- ============================================================

CREATE OR REPLACE VIEW monitoring.replication_status AS
SELECT
    client_addr,
    state,
    sync_state,
    pg_size_pretty(pg_wal_lsn_diff(sent_lsn, write_lsn)) as send_lag,
    pg_size_pretty(pg_wal_lsn_diff(sent_lsn, flush_lsn)) as flush_lag,
    pg_size_pretty(pg_wal_lsn_diff(sent_lsn, replay_lsn)) as replay_lag,
    write_lag,
    flush_lag,
    replay_lag
FROM pg_stat_replication;

-- ============================================================
-- 6. BUSINESS METRICS
-- ============================================================

CREATE OR REPLACE VIEW monitoring.business_metrics AS
SELECT
    now() as snapshot_time,
    (SELECT count(*) FROM profile.candidate WHERE deleted_at IS NULL) as active_candidates,
    (SELECT count(*) FROM profile.candidate WHERE deleted_at IS NULL AND is_actively_looking) as actively_looking,
    (SELECT count(*) FROM jobs_applications.job_posting WHERE deleted_at IS NULL AND publishing_status = 'PUBLISHED' AND expires_at > now()) as open_jobs,
    (SELECT count(*) FROM jobs_applications.application WHERE deleted_at IS NULL AND applied_at > now() - interval '24 hours') as applications_24h,
    (SELECT count(*) FROM jobs_applications.application WHERE deleted_at IS NULL AND current_status_code IN ('OFFER_EXTENDED','OFFER_ACCEPTED') AND updated_at > now() - interval '24 hours') as offers_24h,
    (SELECT count(*) FROM organisation.organisation WHERE deleted_at IS NULL) as active_organisations,
    (SELECT count(*) FROM administration.user_account WHERE deleted_at IS NULL AND persona_type IN ('RECRUITER','HIRING_MANAGER')) as active_recruiters,
    (SELECT count(*) FROM gig_marketplace.gig_request WHERE deleted_at IS NULL AND status = 'OPEN') as open_gigs,
    (SELECT count(*) FROM gig_marketplace.gig_assignment WHERE deleted_at IS NULL AND status = 'IN_PROGRESS') as active_gig_assignments,
    (SELECT sum(balance) FROM subscriptions_payments.wallet WHERE deleted_at IS NULL) as total_wallet_balance;

-- ============================================================
-- 7. PARTITION HEALTH
-- ============================================================

CREATE OR REPLACE VIEW monitoring.partition_health AS
SELECT
    n.nspname as schema_name,
    p.relname as parent_table,
    c.relname as partition_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) as partition_size,
    c.reltuples::bigint as estimated_rows,
    pg_total_relation_size(c.oid) as size_bytes
FROM pg_inherits i
JOIN pg_class p ON p.oid = i.inhparent
JOIN pg_class c ON c.oid = i.inhrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE p.relname LIKE '%partitioned' OR p.relname LIKE '%_p%'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- ============================================================
-- 8. AUDIT LOG VOLUME
-- ============================================================

CREATE OR REPLACE VIEW monitoring.audit_volume AS
SELECT
    date_trunc('hour', occurred_at) as hour_bucket,
    action,
    table_name,
    count(*) as event_count,
    count(DISTINCT user_account_id) as unique_users
FROM administration.audit_log
WHERE occurred_at > now() - interval '24 hours'
GROUP BY 1, 2, 3
ORDER BY 1 DESC, 5 DESC;

-- ============================================================
-- 9. SESSION & DEVICE METRICS
-- ============================================================

CREATE OR REPLACE VIEW monitoring.session_metrics AS
SELECT
    date_trunc('hour', created_at) as hour_bucket,
    count(*) as new_sessions,
    count(DISTINCT user_account_id) as unique_users,
    count(*) FILTER (WHERE expires_at < now()) as expired_sessions
FROM administration.user_session
WHERE created_at > now() - interval '24 hours'
GROUP BY 1
ORDER BY 1 DESC;

CREATE OR REPLACE VIEW monitoring.device_metrics AS
SELECT
    device_type,
    count(*) as device_count,
    count(DISTINCT user_account_id) as unique_users
FROM administration.user_device
WHERE deleted_at IS NULL
GROUP BY 1
ORDER BY 2 DESC;

-- ============================================================
-- 10. WALLET LEDGER INTEGRITY
-- ============================================================

CREATE OR REPLACE VIEW monitoring.wallet_integrity AS
SELECT
    w.id as wallet_id,
    w.owner_type,
    w.owner_id,
    w.balance as current_balance,
    coalesce(sum(l.amount), 0) as ledger_sum,
    w.balance - coalesce(sum(l.amount), 0) as discrepancy
FROM subscriptions_payments.wallet w
LEFT JOIN subscriptions_payments.wallet_ledger l ON l.wallet_id = w.id
WHERE w.deleted_at IS NULL
GROUP BY w.id, w.owner_type, w.owner_id, w.balance
HAVING w.balance != coalesce(sum(l.amount), 0);

-- ============================================================
-- 11. MV REFRESH STATUS
-- ============================================================

CREATE OR REPLACE VIEW monitoring.mv_refresh_status AS
SELECT
    c.relname as mv_name,
    n.nspname as schema_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) as size,
    c.reltuples::bigint as row_count,
    (SELECT max(pg_stat_clear_snapshot()) FROM pg_stat_clear_snapshot()) as last_analyze,
    age(now(), (SELECT max(last_autovacuum) FROM pg_stat_all_tables WHERE relid = c.oid)) as time_since_vacuum
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'm'
  AND n.nspname = 'analytics'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- ============================================================
-- 12. COMPOSITE HEALTH SCORE
-- ============================================================

CREATE OR REPLACE VIEW monitoring.health_score AS
SELECT
    now() as check_time,
    -- Connection health (0-25)
    CASE
        WHEN (SELECT connection_pct FROM monitoring.system_health) < 50 THEN 25
        WHEN (SELECT connection_pct FROM monitoring.system_health) < 75 THEN 20
        WHEN (SELECT connection_pct FROM monitoring.system_health) < 90 THEN 15
        ELSE 5
    END as connection_score,
    -- Blocked queries (0-20)
    CASE
        WHEN (SELECT blocked_queries FROM monitoring.system_health) = 0 THEN 20
        WHEN (SELECT blocked_queries FROM monitoring.system_health) < 5 THEN 15
        WHEN (SELECT blocked_queries FROM monitoring.system_health) < 20 THEN 10
        ELSE 0
    END as blocking_score,
    -- Long running queries (0-20)
    CASE
        WHEN (SELECT long_running_queries FROM monitoring.system_health) = 0 THEN 20
        WHEN (SELECT long_running_queries FROM monitoring.system_health) < 5 THEN 15
        WHEN (SELECT long_running_queries FROM monitoring.system_health) < 20 THEN 10
        ELSE 0
    END as long_query_score,
    -- Unused large indexes (0-15)
    CASE
        WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') = 0 THEN 15
        WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') < 5 THEN 10
        ELSE 5
    END as index_score,
    -- Wallet integrity (0-20)
    CASE
        WHEN (SELECT count(*) FROM monitoring.wallet_integrity) = 0 THEN 20
        ELSE 0
    END as wallet_score,
    -- Total
    (
        CASE WHEN (SELECT connection_pct FROM monitoring.system_health) < 50 THEN 25
             WHEN (SELECT connection_pct FROM monitoring.system_health) < 75 THEN 20
             WHEN (SELECT connection_pct FROM monitoring.system_health) < 90 THEN 15 ELSE 5 END
      + CASE WHEN (SELECT blocked_queries FROM monitoring.system_health) = 0 THEN 20
             WHEN (SELECT blocked_queries FROM monitoring.system_health) < 5 THEN 15
             WHEN (SELECT blocked_queries FROM monitoring.system_health) < 20 THEN 10 ELSE 0 END
      + CASE WHEN (SELECT long_running_queries FROM monitoring.system_health) = 0 THEN 20
             WHEN (SELECT long_running_queries FROM monitoring.system_health) < 5 THEN 15
             WHEN (SELECT long_running_queries FROM monitoring.system_health) < 20 THEN 10 ELSE 0 END
      + CASE WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') = 0 THEN 15
             WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') < 5 THEN 10 ELSE 5 END
      + CASE WHEN (SELECT count(*) FROM monitoring.wallet_integrity) = 0 THEN 20 ELSE 0 END
    ) as total_score,
    -- Status label
    CASE
        WHEN (
            CASE WHEN (SELECT connection_pct FROM monitoring.system_health) < 50 THEN 25
                 WHEN (SELECT connection_pct FROM monitoring.system_health) < 75 THEN 20
                 WHEN (SELECT connection_pct FROM monitoring.system_health) < 90 THEN 15 ELSE 5 END
          + CASE WHEN (SELECT blocked_queries FROM monitoring.system_health) = 0 THEN 20
                 WHEN (SELECT blocked_queries FROM monitoring.system_health) < 5 THEN 15
                 WHEN (SELECT blocked_queries FROM monitoring.system_health) < 20 THEN 10 ELSE 0 END
          + CASE WHEN (SELECT long_running_queries FROM monitoring.system_health) = 0 THEN 20
                 WHEN (SELECT long_running_queries FROM monitoring.system_health) < 5 THEN 15
                 WHEN (SELECT long_running_queries FROM monitoring.system_health) < 20 THEN 10 ELSE 0 END
          + CASE WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') = 0 THEN 15
                 WHEN (SELECT count(*) FROM monitoring.index_usage WHERE status = 'UNUSED_LARGE') < 5 THEN 10 ELSE 5 END
          + CASE WHEN (SELECT count(*) FROM monitoring.wallet_integrity) = 0 THEN 20 ELSE 0 END
        ) >= 90 THEN 'HEALTHY'
        WHEN (...) >= 70 THEN 'DEGRADED'
        ELSE 'CRITICAL'
    END as health_status;