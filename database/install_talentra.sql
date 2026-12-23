-- Talentra PostgreSQL installation entry point.
-- Run from the repository root, connected to an already-created 'talentra' DB:
--   psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f database/install_talentra.sql
--
-- PgAdmin users should execute the referenced files manually in this order;
-- psql meta-commands (\ir and \set) are not supported by PgAdmin.

\set ON_ERROR_STOP on

-- These files are UTF-8; psql otherwise assumes the Windows code page in a terminal.
SET client_encoding = 'UTF8';

\ir 02_create_schemas.sql
\ir 03_extensions.sql
\ir 04_common_functions.sql

-- Phase 1: module tables, in dependency order.
\ir ../modules/master_data/01_tables.sql
\ir ../modules/administration/01_tables.sql
\ir ../modules/organisation/01_tables.sql
\ir ../modules/profile/01_tables.sql
\ir ../modules/jobs_applications/01_tables.sql
\ir ../modules/gig_marketplace/01_tables.sql
\ir ../modules/subscriptions_payments/01_tables.sql
\ir ../modules/licences/01_tables.sql
\ir ../modules/sourcing/01_tables.sql
\ir ../modules/notifications/01_tables.sql
\ir ../modules/analytics/01_tables.sql

-- Phase 2: constraints and triggers.
\ir ../modules/master_data/02_constraints.sql
\ir ../modules/administration/02_constraints.sql
\ir ../modules/organisation/02_constraints.sql
\ir ../modules/profile/02_constraints.sql
\ir ../modules/jobs_applications/02_constraints.sql
\ir ../modules/gig_marketplace/02_constraints.sql
\ir ../modules/subscriptions_payments/02_constraints.sql
\ir ../modules/licences/02_constraints.sql
\ir ../modules/sourcing/02_constraints.sql
\ir ../modules/notifications/02_constraints.sql
\ir ../modules/analytics/02_constraints.sql

-- Phase 3: indexes, views, and cross-module indexes.
\ir ../modules/master_data/03_indexes.sql
\ir ../modules/administration/03_indexes.sql
\ir ../modules/organisation/03_indexes.sql
\ir ../modules/profile/03_indexes.sql
\ir ../modules/jobs_applications/03_indexes.sql
\ir ../modules/gig_marketplace/03_indexes.sql
\ir ../modules/subscriptions_payments/03_indexes.sql
\ir ../modules/licences/03_indexes.sql
\ir ../modules/sourcing/03_indexes.sql
\ir ../modules/notifications/03_indexes.sql
\ir ../modules/analytics/03_indexes.sql
\ir ../indexes/01_cross_module_indexes.sql
\ir ../indexes/02_foreign_key_indexes.sql

-- Phase 4: reference data and operational controls.
\ir ../seed_data/01_seed_core.sql
\ir data_rules.sql
\ir partitioning_strategy.sql
\ir monitoring_views.sql
\ir analytics_refresh.sql
\ir rls_policies.sql
\ir rls_policies_modules.sql
\ir audit_triggers.sql
\ir candidate_lifecycle.sql
