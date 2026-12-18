-- =============================================================================
-- Talentra — 01_create_database.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Initial database bootstrap for 'talentra' with UTF-8 & UTC.
-- Note         : Execute while connected to the 'postgres' maintenance database
--                if 'talentra' does not already exist. Do not run inside a
--                transaction block.
--                Works in both psql and PgAdmin Query Tool.
-- =============================================================================

-- Create database if not exists (PostgreSQL doesn't support IF NOT EXISTS for CREATE DATABASE)
-- Use a DO block to handle this conditionally (compatible with psql and PgAdmin)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'talentra') THEN
        EXECUTE 'CREATE DATABASE talentra WITH ENCODING = ''UTF8'' TEMPLATE = template0';
    END IF;
END $$;

-- After running this, CONNECT TO 'talentra' DATABASE in your client (psql: \c talentra; PgAdmin: reconnect)
-- Then run these ALTER DATABASE commands:
-- ALTER DATABASE talentra SET timezone TO 'UTC';
-- ALTER DATABASE talentra SET client_encoding TO 'UTF8';