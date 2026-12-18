-- =============================================================================
-- Talentra — 01_create_database.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Initial database bootstrap for 'talentra' with UTF-8 & UTC.
-- Note         : Execute while connected to the 'postgres' maintenance database
--                if 'talentra' does not already exist. Do not run inside a
--                transaction block.
-- =============================================================================

SELECT 'CREATE DATABASE talentra WITH ENCODING = ''UTF8'' TEMPLATE = template0'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_database WHERE datname = 'talentra'
)\gexec

\c talentra

ALTER DATABASE talentra SET timezone TO 'UTC';
ALTER DATABASE talentra SET client_encoding TO 'UTF8';
