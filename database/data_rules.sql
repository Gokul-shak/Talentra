-- =============================================================================
-- Talentra — data_rules.sql
-- Purpose : Domain rules that apply across modules (docket rule groups 3 and 7).
-- Run after seed_data/01_seed_core.sql. Idempotent.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Stated maximum length for every free-text column (rule group 3).
--    4,000 characters unless listed below. Longer limits are for content such as
--    job descriptions, resume text, posts and diagnostics.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    c RECORD;
BEGIN
    FOR c IN
        SELECT n.nspname, t.relname, a.attname, COALESCE(x.max_length, 4000) AS max_length
        FROM pg_attribute a
        JOIN pg_class t ON t.oid = a.attrelid AND t.relkind = 'r' AND NOT t.relispartition
        JOIN pg_namespace n ON n.oid = t.relnamespace
        LEFT JOIN (VALUES
            ('job_posting', 'description', 20000),
            ('job_posting', 'responsibilities', 20000),
            ('candidate_resume', 'parsed_summary', 20000),
            ('gig_request', 'description', 20000),
            ('community_post', 'body', 20000),
            ('faq_entry', 'answer', 20000),
            ('outreach_batch', 'message_template', 20000),
            ('support_ticket', 'description', 20000),
            ('system_error_log', 'error_message', 20000),
            ('system_error_log', 'stack_trace', 100000),
            ('user_credential', 'password_hash', 512)
        ) AS x(table_name, column_name, max_length)
          ON x.table_name = t.relname AND x.column_name = a.attname
        WHERE a.atttypid = 'text'::regtype AND a.attnum > 0 AND NOT a.attisdropped
          AND n.nspname IN ('master_data', 'administration', 'organisation', 'profile', 'jobs_applications',
                            'gig_marketplace', 'subscriptions', 'licences', 'sourcing', 'notifications', 'analytics')
    LOOP
        PERFORM public.fn_ensure_constraint(
            c.nspname, c.relname, format('ck_%s_%s_len', c.relname, c.attname),
            format('CHECK (char_length(%I) <= %s)', c.attname, c.max_length));
    END LOOP;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Record-type codes come from a lookup table, not free text (rule group 3).
--    The columns keep the code itself, so a trigger checks it on write.
-- -----------------------------------------------------------------------------
INSERT INTO master_data.lookup_type (code, name, description, is_system)
VALUES ('ENTITY_TYPE', 'Entity Type', 'Kinds of record that a polymorphic reference may point to', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order)
SELECT lt.id, v.code, v.display_name, v.sort_order
FROM (VALUES
    ('CANDIDATE', 'Candidate', 1), ('CANDIDATE_RESUME', 'Resume', 2), ('ORGANISATION', 'Organisation', 3),
    ('JOB_POSTING', 'Job Posting', 4), ('APPLICATION', 'Application', 5), ('GIG_REQUEST', 'Gig Request', 6),
    ('OUTREACH_BATCH', 'Outreach Batch', 7), ('SUBSCRIPTION', 'Subscription', 8), ('PAYMENT_ORDER', 'Payment Order', 9),
    ('REFUND', 'Refund', 10), ('WALLET_LEDGER', 'Wallet Ledger Entry', 11)
) AS v(code, display_name, sort_order)
JOIN master_data.lookup_type lt ON lt.code = 'ENTITY_TYPE' AND lt.deleted_at IS NULL
ON CONFLICT DO NOTHING;

-- Arguments: lookup type code, column name. NULL is allowed; NOT NULL is the column's job.
CREATE OR REPLACE FUNCTION public.fn_check_lookup_code()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_code TEXT := to_jsonb(NEW) ->> TG_ARGV[1];
BEGIN
    IF v_code IS NOT NULL AND NOT EXISTS (
        SELECT 1
        FROM master_data.lookup_value lv
        JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
        WHERE lt.code = TG_ARGV[0] AND lv.code = v_code AND lv.is_active
          AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION '% is not a % code (column %).', v_code, TG_ARGV[0], TG_ARGV[1]
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.fn_check_lookup_code() FROM PUBLIC;

CREATE OR REPLACE TRIGGER trg_cand_act_entity_type
    BEFORE INSERT OR UPDATE OF entity_type ON profile.candidate_activity_history
    FOR EACH ROW EXECUTE FUNCTION public.fn_check_lookup_code('ENTITY_TYPE', 'entity_type');
CREATE OR REPLACE TRIGGER trg_cand_bookmark_entity_type
    BEFORE INSERT OR UPDATE OF target_entity_type ON profile.candidate_bookmark
    FOR EACH ROW EXECUTE FUNCTION public.fn_check_lookup_code('ENTITY_TYPE', 'target_entity_type');
CREATE OR REPLACE TRIGGER trg_wallet_ledger_entity_type
    BEFORE INSERT ON subscriptions.wallet_ledger
    FOR EACH ROW EXECUTE FUNCTION public.fn_check_lookup_code('ENTITY_TYPE', 'reference_type');

-- -----------------------------------------------------------------------------
-- 3. Language of user-entered content (rule group 7). NULL means not known.
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_table TEXT;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'profile.candidate', 'profile.candidate_resume', 'jobs_applications.job_posting',
        'gig_marketplace.gig_request', 'notifications.community_post', 'notifications.support_ticket'
    ] LOOP
        EXECUTE format(
            'ALTER TABLE %s ADD COLUMN IF NOT EXISTS content_language_id BIGINT
             REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE RESTRICT', v_table);
        EXECUTE format(
            'COMMENT ON COLUMN %s.content_language_id IS %L', v_table,
            'Language the free text was entered in; NULL when not known');
    END LOOP;
END;
$$;
