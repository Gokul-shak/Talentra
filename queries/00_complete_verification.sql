-- =============================================================================
-- Talentra — Complete Database Verification Suite
-- Run against the 'talentra' database.
-- =============================================================================

SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('pgcrypto', 'btree_gist', 'pg_trgm')
ORDER BY extname;

SELECT schema_name
FROM information_schema.schemata
WHERE schema_name IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
ORDER BY schema_name;

WITH expected_schemas AS (
    SELECT unnest(ARRAY[
        'master_data', 'administration', 'organisation', 'profile',
        'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
        'subscriptions', 'notifications', 'analytics'
    ]) AS schema_name
)
SELECT e.schema_name
FROM expected_schemas e
LEFT JOIN information_schema.schemata s ON s.schema_name = e.schema_name
WHERE s.schema_name IS NULL;

SELECT table_schema, count(*) AS table_count
FROM information_schema.tables
WHERE table_schema IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
AND table_type = 'BASE TABLE'
GROUP BY table_schema
ORDER BY table_schema;

SELECT count(*) AS total_tables
FROM information_schema.tables
WHERE table_schema IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
AND table_type = 'BASE TABLE';

SELECT table_schema, table_name
FROM information_schema.tables t
WHERE t.table_schema IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
AND t.table_type = 'BASE TABLE'
AND NOT EXISTS (
    SELECT 1
    FROM information_schema.table_constraints tc
    WHERE tc.table_schema = t.table_schema
      AND tc.table_name = t.table_name
      AND tc.constraint_type = 'PRIMARY KEY'
);

SELECT count(*) AS total_foreign_keys
FROM information_schema.table_constraints
WHERE constraint_type = 'FOREIGN KEY'
AND table_schema IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
);

SELECT schemaname, tablename, indexname
FROM pg_indexes
WHERE schemaname IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
ORDER BY schemaname, tablename, indexname;

SELECT schemaname, matviewname
FROM pg_matviews
WHERE schemaname = 'analytics'
ORDER BY matviewname;

SELECT n.nspname AS schema_name, c.relname AS table_name
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN (
    'master_data', 'administration', 'organisation', 'profile',
    'jobs_applications', 'gig_marketplace', 'licences', 'sourcing',
    'subscriptions', 'notifications', 'analytics'
)
AND c.relkind = 'r'
AND c.relrowsecurity
ORDER BY n.nspname, c.relname;

SELECT 'country' AS seed_name, count(*) AS row_count
FROM master_data.country WHERE deleted_at IS NULL
UNION ALL
SELECT 'state', count(*) FROM master_data.state WHERE deleted_at IS NULL
UNION ALL
SELECT 'city', count(*) FROM master_data.city WHERE deleted_at IS NULL
UNION ALL
SELECT 'skill_category', count(*) FROM master_data.skill_category WHERE deleted_at IS NULL
UNION ALL
SELECT 'skill', count(*) FROM master_data.skill WHERE deleted_at IS NULL
UNION ALL
SELECT 'qualification', count(*) FROM master_data.qualification WHERE deleted_at IS NULL
UNION ALL
SELECT 'industry', count(*) FROM master_data.industry WHERE deleted_at IS NULL
UNION ALL
SELECT 'job_role', count(*) FROM master_data.job_role WHERE deleted_at IS NULL
UNION ALL
SELECT 'employment_type', count(*) FROM master_data.employment_type WHERE deleted_at IS NULL
UNION ALL
SELECT 'work_type', count(*) FROM master_data.work_type WHERE deleted_at IS NULL
UNION ALL
SELECT 'language', count(*) FROM master_data.language WHERE deleted_at IS NULL
UNION ALL
SELECT 'lookup_type', count(*) FROM master_data.lookup_type WHERE deleted_at IS NULL
UNION ALL
SELECT 'lookup_value', count(*) FROM master_data.lookup_value WHERE deleted_at IS NULL
ORDER BY seed_name;

WITH RECURSIVE org_tree AS (
    SELECT id, display_name, parent_organisation_id, 0 AS depth
    FROM organisation.organisation
    WHERE parent_organisation_id IS NULL
    UNION ALL
    SELECT child.id, child.display_name, child.parent_organisation_id, parent.depth + 1
    FROM organisation.organisation child
    JOIN org_tree parent ON child.parent_organisation_id = parent.id
)
SELECT * FROM org_tree ORDER BY depth, display_name;

SELECT w.id,
       w.cached_balance,
       COALESCE(
           SUM(
               CASE l.direction
                   WHEN 'C' THEN l.amount
                   WHEN 'D' THEN -l.amount
                   ELSE 0
               END
           ),
           0
       ) AS ledger_balance
FROM subscriptions.wallet w
LEFT JOIN subscriptions.wallet_ledger l ON l.wallet_id = w.id
WHERE w.deleted_at IS NULL
GROUP BY w.id, w.cached_balance
HAVING w.cached_balance != COALESCE(
    SUM(
        CASE l.direction
            WHEN 'C' THEN l.amount
            WHEN 'D' THEN -l.amount
            ELSE 0
        END
    ),
    0
);
