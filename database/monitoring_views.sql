-- Talentra monitoring views
-- Dedicated operational observability using actual Talentra schemas.

CREATE SCHEMA IF NOT EXISTS monitoring;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

CREATE OR REPLACE VIEW monitoring.system_health AS
SELECT
    current_database() AS database_name,
    now() AS check_time,
    (SELECT count(*) FROM pg_stat_activity WHERE state = 'active') AS active_connections,
    (SELECT setting::int FROM pg_settings WHERE name = 'max_connections') AS max_connections,
    pg_size_pretty(pg_database_size(current_database())) AS database_size,
    (SELECT count(*) FROM pg_locks WHERE NOT granted) AS blocked_queries,
    (SELECT count(*) FROM pg_stat_activity
     WHERE state = 'active'
       AND query_start IS NOT NULL
       AND now() - query_start > interval '30 seconds') AS long_running_queries;

CREATE OR REPLACE VIEW monitoring.table_sizes AS
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) AS total_size,
    pg_size_pretty(pg_relation_size(c.oid)) AS table_size,
    pg_size_pretty(pg_total_relation_size(c.oid) - pg_relation_size(c.oid)) AS index_size,
    pg_total_relation_size(c.oid) AS total_bytes,
    c.reltuples::bigint AS estimated_rows
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN (
    'master_data','administration','organisation','profile',
    'jobs_applications','gig_marketplace','licences','sourcing',
    'subscriptions','notifications','analytics','monitoring'
)
  AND c.relkind IN ('r', 'p')
ORDER BY pg_total_relation_size(c.oid) DESC;

CREATE OR REPLACE VIEW monitoring.index_usage AS
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name,
    i.relname AS index_name,
    pg_size_pretty(pg_relation_size(i.oid)) AS index_size,
    coalesce(s.idx_scan, 0) AS scans,
    coalesce(s.idx_tup_read, 0) AS tuples_read,
    coalesce(s.idx_tup_fetch, 0) AS tuples_fetched,
    CASE
        WHEN coalesce(s.idx_scan, 0) = 0 AND pg_relation_size(i.oid) > 1024 * 1024 THEN 'UNUSED_LARGE'
        WHEN coalesce(s.idx_scan, 0) = 0 THEN 'UNUSED'
        WHEN coalesce(s.idx_scan, 0) < 100 AND pg_relation_size(i.oid) > 1024 * 1024 THEN 'LOW_USAGE_LARGE'
        ELSE 'OK'
    END AS status
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_index ix ON ix.indrelid = c.oid
JOIN pg_class i ON i.oid = ix.indexrelid
LEFT JOIN pg_stat_user_indexes s ON s.indexrelid = i.oid
WHERE n.nspname IN (
    'master_data','administration','organisation','profile',
    'jobs_applications','gig_marketplace','licences','sourcing',
    'subscriptions','notifications','analytics'
)
  AND c.relkind IN ('r', 'p')
  AND NOT ix.indisprimary
ORDER BY pg_relation_size(i.oid) DESC;

CREATE OR REPLACE VIEW monitoring.slow_queries AS
SELECT
    queryid,
    left(query, 200) AS query_preview,
    calls,
    round((total_exec_time / 1000)::numeric, 2) AS total_time_sec,
    round(mean_exec_time::numeric, 2) AS mean_time_ms,
    rows,
    round(
        100.0 * shared_blks_hit /
        NULLIF(shared_blks_hit + shared_blks_read, 0),
        1
    ) AS cache_hit_pct
FROM pg_stat_statements
WHERE calls > 10
  AND mean_exec_time > 100
ORDER BY mean_exec_time DESC
LIMIT 50;

CREATE OR REPLACE VIEW monitoring.partition_health AS
SELECT
    parent_ns.nspname AS parent_schema,
    parent.relname AS parent_table,
    partition_ns.nspname AS partition_schema,
    partition.relname AS partition_name,
    pg_size_pretty(pg_total_relation_size(partition.oid)) AS partition_size,
    partition.reltuples::bigint AS estimated_rows
FROM pg_inherits i
JOIN pg_class parent ON parent.oid = i.inhparent
JOIN pg_namespace parent_ns ON parent_ns.oid = parent.relnamespace
JOIN pg_class partition ON partition.oid = i.inhrelid
JOIN pg_namespace partition_ns ON partition_ns.oid = partition.relnamespace
WHERE parent.relname IN (
    'audit_log_partitioned',
    'wallet_ledger_partitioned',
    'candidate_skill_partitioned',
    'application_partitioned'
)
ORDER BY pg_total_relation_size(partition.oid) DESC;

CREATE OR REPLACE VIEW monitoring.business_metrics AS
SELECT
    now() AS snapshot_time,
    (SELECT count(*) FROM profile.candidate WHERE deleted_at IS NULL) AS active_candidates,
    (SELECT count(*) FROM profile.candidate
     WHERE deleted_at IS NULL AND is_open_to_work) AS actively_looking,
    (SELECT count(*) FROM jobs_applications.job_posting WHERE deleted_at IS NULL) AS active_job_postings,
    (SELECT count(*) FROM jobs_applications.application WHERE deleted_at IS NULL) AS active_applications,
    (SELECT count(*) FROM organisation.organisation WHERE deleted_at IS NULL) AS active_organisations,
    (SELECT count(*) FROM administration.user_account WHERE deleted_at IS NULL) AS active_users,
    (SELECT count(*) FROM gig_marketplace.gig_request WHERE deleted_at IS NULL) AS active_gig_requests,
    (SELECT count(*) FROM gig_marketplace.gig_assignment WHERE deleted_at IS NULL) AS active_gig_assignments;

CREATE OR REPLACE VIEW monitoring.wallet_integrity AS
SELECT
    w.id AS wallet_id,
    w.cached_balance AS current_balance,
    coalesce(
        sum(
            CASE l.direction
                WHEN 'C' THEN l.amount
                WHEN 'D' THEN -l.amount
                ELSE 0
            END
        ),
        0
    ) AS ledger_balance,
    w.cached_balance - coalesce(
        sum(
            CASE l.direction
                WHEN 'C' THEN l.amount
                WHEN 'D' THEN -l.amount
                ELSE 0
            END
        ),
        0
    ) AS discrepancy
FROM subscriptions.wallet w
LEFT JOIN subscriptions.wallet_ledger l ON l.wallet_id = w.id
WHERE w.deleted_at IS NULL
GROUP BY w.id, w.cached_balance
HAVING w.cached_balance != coalesce(
    sum(
        CASE l.direction
            WHEN 'C' THEN l.amount
            WHEN 'D' THEN -l.amount
            ELSE 0
        END
    ),
    0
);

CREATE OR REPLACE VIEW monitoring.audit_volume AS
SELECT
    date_trunc('hour', occurred_at) AS hour_bucket,
    action_lookup_value_id,
    target_table_name,
    count(*) AS event_count,
    count(DISTINCT actor_user_account_id) AS unique_users
FROM administration.audit_log
WHERE occurred_at > now() - interval '24 hours'
GROUP BY 1, 2, 3
ORDER BY 1 DESC;

CREATE OR REPLACE VIEW monitoring.mv_refresh_status AS
SELECT
    n.nspname AS schema_name,
    c.relname AS mv_name,
    pg_size_pretty(pg_total_relation_size(c.oid)) AS size,
    c.reltuples::bigint AS estimated_rows
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'analytics'
  AND c.relkind = 'm'
ORDER BY c.relname;
