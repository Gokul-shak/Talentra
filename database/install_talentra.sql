-- =============================================================================
-- Talentra — Master Installation Script (install_talentra.sql)
-- Target RDBMS : PostgreSQL 19 (connected to database: talentra)
-- Usage        : psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f database/install_talentra.sql
-- Strategy     :
--   1. Create schemas, extensions, and shared functions.
--   2. Phase 1: Create all tables across all 11 modules in topological order.
--   3. Phase 2: Attach all constraints, cross-schema FKs, exclusion rules, and triggers.
--   4. Phase 3: Create all module indexes, views, and analytical materialized views.
--   5. Phase 4: Create cross-module composite indexes and load core seed data.
-- =============================================================================

\set ON_ERROR_STOP on
SET client_encoding = 'UTF8';
SET timezone = 'UTC';

\echo '--- Step 1: Schemas, Extensions, and Common Functions ---'
\i database/02_create_schemas.sql
\i database/03_extensions.sql
\i database/04_common_functions.sql

\echo '--- Step 2 (Phase 1): Creating Tables Across All 11 Modules ---'
\i modules/master_data/01_tables.sql
\i modules/administration/01_tables.sql
\i modules/organisation/01_tables.sql
\i modules/profile/01_tables.sql
\i modules/jobs_applications/01_tables.sql
\i modules/gig_marketplace/01_tables.sql
\i modules/subscriptions_payments/01_tables.sql
\i modules/licences/01_tables.sql
\i modules/sourcing/01_tables.sql
\i modules/notifications/01_tables.sql
\i modules/analytics/01_tables.sql

\echo '--- Step 3 (Phase 2): Applying Constraints, Cross-Schema FKs, and Triggers ---'
\i modules/master_data/02_constraints.sql
\i modules/administration/02_constraints.sql
\i modules/organisation/02_constraints.sql
\i modules/profile/02_constraints.sql
\i modules/jobs_applications/02_constraints.sql
\i modules/gig_marketplace/02_constraints.sql
\i modules/subscriptions_payments/02_constraints.sql
\i modules/licences/02_constraints.sql
\i modules/sourcing/02_constraints.sql
\i modules/notifications/02_constraints.sql
\i modules/analytics/02_constraints.sql

\echo '--- Step 4 (Phase 3): Creating Indexes, Views, and Materialized Views ---'
\i modules/master_data/03_indexes.sql
\i modules/administration/03_indexes.sql
\i modules/organisation/03_indexes.sql
\i modules/profile/03_indexes.sql
\i modules/jobs_applications/03_indexes.sql
\i modules/gig_marketplace/03_indexes.sql
\i modules/subscriptions_payments/03_indexes.sql
\i modules/licences/03_indexes.sql
\i modules/sourcing/03_indexes.sql
\i modules/notifications/03_indexes.sql
\i modules/analytics/03_indexes.sql
\i indexes/01_cross_module_indexes.sql

\echo '--- Step 5 (Phase 4): Loading Idempotent Reference Seed Data ---'
\i seed_data/01_seed_core.sql

\echo '--- Talentra Installation Completed Successfully ---'
