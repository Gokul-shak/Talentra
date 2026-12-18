-- =============================================================================
-- Talentra — 04_common_functions.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Shared trigger functions and idempotent constraint helper.
-- =============================================================================

-- Automatically maintain UTC updated_at on row updates
CREATE OR REPLACE FUNCTION public.fn_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$;

-- Enforce strict append-only immutability on audit/ledger/history tables
CREATE OR REPLACE FUNCTION public.fn_prevent_append_only_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'Table %.% is append-only and does not permit % operations.',
        TG_TABLE_SCHEMA, TG_TABLE_NAME, TG_OP
        USING ERRCODE = 'restrict_violation';
END;
$$;

-- Idempotently attach a named table constraint (UNIQUE, CHECK, FK, EXCLUDE)
CREATE OR REPLACE FUNCTION public.fn_ensure_constraint(
    p_schema_name TEXT,
    p_table_name TEXT,
    p_constraint_name TEXT,
    p_constraint_sql TEXT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint c
        JOIN pg_class t ON t.oid = c.conrelid
        JOIN pg_namespace n ON n.oid = t.relnamespace
        WHERE n.nspname = p_schema_name
          AND t.relname = p_table_name
          AND c.conname = p_constraint_name
    ) THEN
        EXECUTE format(
            'ALTER TABLE %I.%I ADD CONSTRAINT %I %s',
            p_schema_name, p_table_name, p_constraint_name, p_constraint_sql
        );
    END IF;
END;
$$;
