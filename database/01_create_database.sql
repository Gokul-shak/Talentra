-- =============================================================================
-- Talentra — 01_create_database.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Initial database bootstrap for 'talentra' with UTF-8 & UTC.
-- Note         : Run with psql while connected to the 'postgres' maintenance
--                database. The \gexec command requires psql. In PgAdmin, run
--                CREATE DATABASE manually through the UI or a separate query.
-- =============================================================================

-- PostgreSQL does not allow CREATE DATABASE inside a DO block or transaction.
-- This psql conditional emits CREATE DATABASE only when it is missing.
SELECT 'CREATE DATABASE talentra WITH ENCODING = ''UTF8'' TEMPLATE = template0'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'talentra')
\gexec

-- After running this, CONNECT TO 'talentra' DATABASE in your client (psql: \c talentra; PgAdmin: reconnect)
-- Then run these ALTER DATABASE commands:
-- ALTER DATABASE talentra SET timezone TO 'UTC';
-- ALTER DATABASE talentra SET client_encoding TO 'UTF8';