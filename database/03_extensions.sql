-- =============================================================================
-- Talentra — 03_extensions.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Enable required PostgreSQL extensions safely.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
