-- =============================================================================
-- Talentra — audit_triggers.sql
-- Purpose : Write administration.audit_log rows for sensitive actions
--           (docket rule groups 4, 6 and 9; backlog B79).
-- Run after rls_policies.sql. Idempotent.
--
-- The application sets, per transaction:
--   SET LOCAL talentra.app_user_id     = '<bigint>';   -- recorded as the actor
--   SET LOCAL talentra.ip_address_hash = '<hash>';     -- optional
--   SET LOCAL talentra.correlation_id  = '<uuid>';     -- optional
-- Changes made without app_user_id are recorded with a NULL actor and the
-- database login in "reason".
-- =============================================================================

INSERT INTO master_data.lookup_type (code, name, description, is_system)
VALUES ('AUDIT_ACTION', 'Audit Action', 'Actions recorded in the append-only audit trail', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order, is_default)
SELECT lt.id, v.code, v.display_name, v.sort_order, FALSE
FROM master_data.lookup_type lt
CROSS JOIN (VALUES
    ('INSERT', 'Created', 1),
    ('UPDATE', 'Updated', 2),
    ('SOFT_DELETE', 'Soft Deleted', 3),
    ('DELETE', 'Deleted', 4),
    ('REVOKE', 'Revoked', 5),
    ('LIMIT_EXCEEDED', 'Limit Exceeded', 6)
) AS v(code, display_name, sort_order)
WHERE lt.code = 'AUDIT_ACTION' AND lt.deleted_at IS NULL
ON CONFLICT DO NOTHING;

-- audit_log has FORCE ROW LEVEL SECURITY, so the owner that the SECURITY DEFINER
-- writer runs as needs its own INSERT policy. talentra_app still has no INSERT.
DROP POLICY IF EXISTS audit_log_owner_insert_policy ON administration.audit_log;
CREATE POLICY audit_log_owner_insert_policy ON administration.audit_log
    FOR INSERT TO CURRENT_USER WITH CHECK (TRUE);

-- Values that must never be copied into the audit trail. The key is kept, so the
-- trail shows that the column changed, and erasure requests do not need to
-- rewrite append-only history. Payment, invoice and refund amounts are kept on
-- purpose: they are the evidence a financial audit needs. Pay amounts are not.
CREATE OR REPLACE FUNCTION administration.fn_redact_snapshot(p_row JSONB)
RETURNS JSONB
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog
AS $$
    SELECT jsonb_object_agg(
        e.key,
        CASE
            WHEN e.value <> 'null'::jsonb AND e.key = ANY (ARRAY[
                'password_hash', 'session_token_hash', 'device_fingerprint_hash',
                'external_idp_subject_ref', 'identifier_token', 'identifier_masked',
                'external_gateway_order_ref', 'external_gateway_payment_ref',
                'external_gateway_refund_ref', 'ip_address_hash', 'user_agent',
                'email', 'phone_e164', 'first_name', 'middle_name', 'last_name',
                'date_of_birth', 'headline', 'summary', 'bio', 'cover_note',
                'billing_name', 'billing_address_summary',
                'current_salary_amount', 'expected_salary_amount', 'offered_salary_amount',
                'variable_pay_amount'
            ]) THEN '"[REDACTED]"'::jsonb
            ELSE e.value
        END
    )
    FROM jsonb_each(p_row) AS e
$$;

CREATE OR REPLACE FUNCTION administration.fn_write_audit(
    p_action TEXT,
    p_schema TEXT,
    p_table TEXT,
    p_record_id BIGINT,
    p_before JSONB,
    p_after JSONB,
    p_reason TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_actor     BIGINT := NULLIF(current_setting('talentra.app_user_id', TRUE), '')::BIGINT;
    v_action_id BIGINT;
BEGIN
    SELECT lv.id INTO v_action_id
    FROM master_data.lookup_value lv
    JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
    WHERE lt.code = 'AUDIT_ACTION' AND lv.code = p_action
      AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL;

    IF v_action_id IS NULL THEN
        RAISE EXCEPTION 'Audit action % is not configured; refusing an unaudited change.', p_action;
    END IF;

    INSERT INTO administration.audit_log (
        actor_user_account_id, action_lookup_value_id, target_schema_name,
        target_table_name, target_record_id, before_snapshot, after_snapshot,
        reason, correlation_id, ip_address_hash, created_by, updated_by
    ) VALUES (
        v_actor, v_action_id, p_schema, p_table, p_record_id,
        administration.fn_redact_snapshot(p_before),
        administration.fn_redact_snapshot(p_after),
        COALESCE(p_reason, CASE WHEN v_actor IS NULL THEN 'db_login=' || session_user END),
        NULLIF(current_setting('talentra.correlation_id', TRUE), '')::UUID,
        NULLIF(current_setting('talentra.ip_address_hash', TRUE), ''),
        v_actor, v_actor
    );
END;
$$;

CREATE OR REPLACE FUNCTION administration.fn_audit_row_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    -- Housekeeping columns: a change to only these is not a sensitive action.
    c_ignored CONSTANT TEXT[] := ARRAY[
        'updated_at', 'updated_by', 'last_login_at', 'last_active_at',
        'last_activity_at', 'last_seen_at'
    ];
    v_old    JSONB;
    v_new    JSONB;
    v_before JSONB;
    v_after  JSONB;
    v_action TEXT := TG_OP;
BEGIN
    IF TG_OP <> 'INSERT' THEN v_old := to_jsonb(OLD); END IF;
    IF TG_OP <> 'DELETE' THEN v_new := to_jsonb(NEW); END IF;

    IF TG_OP = 'UPDATE' THEN
        -- Keep only the columns that changed.
        SELECT jsonb_object_agg(n.key, v_old -> n.key), jsonb_object_agg(n.key, n.value)
        INTO v_before, v_after
        FROM jsonb_each(v_new) AS n
        WHERE n.value IS DISTINCT FROM v_old -> n.key
          AND n.key <> ALL (c_ignored);

        IF v_after IS NULL THEN
            RETURN NULL;
        END IF;

        IF v_old ->> 'revoked_at' IS NULL AND v_new ->> 'revoked_at' IS NOT NULL THEN
            v_action := 'REVOKE';
        ELSIF v_old ->> 'deleted_at' IS NULL AND v_new ->> 'deleted_at' IS NOT NULL THEN
            v_action := 'SOFT_DELETE';
        END IF;
    ELSE
        v_before := v_old;
        v_after := v_new;
    END IF;

    PERFORM administration.fn_write_audit(
        v_action, TG_TABLE_SCHEMA::TEXT, TG_TABLE_NAME::TEXT,
        (COALESCE(v_new, v_old) ->> 'id')::BIGINT, v_before, v_after
    );
    RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION administration.fn_write_audit(TEXT, TEXT, TEXT, BIGINT, JSONB, JSONB, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION administration.fn_audit_row_change() FROM PUBLIC;

-- Attach triggers.
DO $$
DECLARE
    t RECORD;
BEGIN
    FOR t IN
        SELECT * FROM (VALUES
            -- Access control, credentials and consent: every change.
            ('administration.user_credential',          'INSERT OR UPDATE OR DELETE'),
            ('administration.role',                     'INSERT OR UPDATE OR DELETE'),
            ('administration.permission',               'INSERT OR UPDATE OR DELETE'),
            ('administration.role_permission',          'INSERT OR UPDATE OR DELETE'),
            ('administration.user_role',                'INSERT OR UPDATE OR DELETE'),
            ('administration.consent_record',           'INSERT OR UPDATE OR DELETE'),
            ('administration.user_block',               'INSERT OR UPDATE OR DELETE'),
            ('organisation.organisation_member',        'INSERT OR UPDATE OR DELETE'),
            ('organisation.organisation_registration',  'INSERT OR UPDATE OR DELETE'),
            -- Licences and money: every change.
            ('licences.subscription_licence',           'INSERT OR UPDATE OR DELETE'),
            ('licences.licence_seat',                   'INSERT OR UPDATE OR DELETE'),
            ('licences.user_device',                    'INSERT OR UPDATE OR DELETE'),
            ('subscriptions.subscription',              'INSERT OR UPDATE OR DELETE'),
            ('subscriptions.payment_order',             'INSERT OR UPDATE OR DELETE'),
            ('subscriptions.invoice',                   'INSERT OR UPDATE OR DELETE'),
            ('subscriptions.refund',                    'INSERT OR UPDATE OR DELETE'),
            ('subscriptions.wallet',                    'INSERT OR UPDATE OR DELETE'),
            ('jobs_applications.job_offer',             'INSERT OR UPDATE OR DELETE'),
            -- High-volume tables: creation is already evidenced by created_at /
            -- created_by (and login_history for sessions).
            ('administration.user_account',             'UPDATE OR DELETE'),
            ('organisation.organisation',               'UPDATE OR DELETE'),
            ('profile.candidate',                       'UPDATE OR DELETE'),
            ('jobs_applications.application',           'UPDATE OR DELETE'),
            ('licences.user_session',                   'UPDATE OR DELETE')
        ) AS v(table_name, events)
    LOOP
        EXECUTE format(
            'CREATE OR REPLACE TRIGGER trg_audit_row_change AFTER %s ON %s
             FOR EACH ROW EXECUTE FUNCTION administration.fn_audit_row_change()',
            t.events, t.table_name::REGCLASS
        );
    END LOOP;
END;
$$;

-- Row triggers do not fire for TRUNCATE.
CREATE OR REPLACE TRIGGER trg_audit_log_no_truncate
    BEFORE TRUNCATE ON administration.audit_log
    FOR EACH STATEMENT EXECUTE FUNCTION public.fn_prevent_append_only_mutation();

-- -----------------------------------------------------------------------------
-- Login entry points.
-- The limit triggers raise an exception, which would also roll back an audit row
-- written inside them. These functions catch the refusal, record it, and return
-- a denial instead, so the evidence is committed. Direct INSERTs stay blocked.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION licences.fn_assert_self_or_admin(p_user_account_id BIGINT)
RETURNS VOID
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF NULLIF(current_setting('talentra.app_user_id', TRUE), '')::BIGINT IS DISTINCT FROM p_user_account_id
       AND COALESCE(current_setting('talentra.app_persona', TRUE), '') <> 'SUPER_ADMIN' THEN
        RAISE EXCEPTION 'Not permitted to act for user %.', p_user_account_id
            USING ERRCODE = 'insufficient_privilege';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION licences.fn_open_session(
    p_user_account_id BIGINT,
    p_session_token_hash TEXT,
    p_expires_at TIMESTAMPTZ,
    p_subscription_licence_id BIGINT DEFAULT NULL,
    p_licence_seat_id BIGINT DEFAULT NULL,
    p_user_device_id BIGINT DEFAULT NULL,
    OUT session_id BIGINT,
    OUT denied_reason TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_constraint TEXT;
BEGIN
    PERFORM licences.fn_assert_self_or_admin(p_user_account_id);

    INSERT INTO licences.user_session (
        user_account_id, subscription_licence_id, licence_seat_id, user_device_id,
        session_token_hash, expires_at, ip_address_hash, created_by, updated_by
    ) VALUES (
        p_user_account_id, p_subscription_licence_id, p_licence_seat_id, p_user_device_id,
        p_session_token_hash, p_expires_at,
        NULLIF(current_setting('talentra.ip_address_hash', TRUE), ''),
        p_user_account_id, p_user_account_id
    ) RETURNING id INTO session_id;
EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME, denied_reason = MESSAGE_TEXT;
    IF v_constraint <> '' THEN
        RAISE;  -- a genuine CHECK constraint failure, not the session limit
    END IF;
    PERFORM administration.fn_write_audit(
        'LIMIT_EXCEEDED', 'licences', 'user_session', NULL, NULL,
        jsonb_build_object('user_account_id', p_user_account_id,
                           'subscription_licence_id', p_subscription_licence_id,
                           'user_device_id', p_user_device_id),
        denied_reason
    );
END;
$$;

CREATE OR REPLACE FUNCTION licences.fn_register_device(
    p_user_account_id BIGINT,
    p_device_fingerprint_hash TEXT,
    p_device_name TEXT,
    p_device_type_lookup_value_id BIGINT,
    p_subscription_licence_id BIGINT DEFAULT NULL,
    OUT device_id BIGINT,
    OUT denied_reason TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_constraint TEXT;
BEGIN
    PERFORM licences.fn_assert_self_or_admin(p_user_account_id);

    INSERT INTO licences.user_device (
        user_account_id, subscription_licence_id, device_fingerprint_hash,
        device_name, device_type_lookup_value_id, created_by, updated_by
    ) VALUES (
        p_user_account_id, p_subscription_licence_id, p_device_fingerprint_hash,
        p_device_name, p_device_type_lookup_value_id, p_user_account_id, p_user_account_id
    ) RETURNING id INTO device_id;
EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME, denied_reason = MESSAGE_TEXT;
    IF v_constraint <> '' THEN
        RAISE;
    END IF;
    PERFORM administration.fn_write_audit(
        'LIMIT_EXCEEDED', 'licences', 'user_device', NULL, NULL,
        jsonb_build_object('user_account_id', p_user_account_id,
                           'subscription_licence_id', p_subscription_licence_id),
        denied_reason
    );
END;
$$;

REVOKE ALL ON FUNCTION licences.fn_open_session(BIGINT, TEXT, TIMESTAMPTZ, BIGINT, BIGINT, BIGINT) FROM PUBLIC;
REVOKE ALL ON FUNCTION licences.fn_register_device(BIGINT, TEXT, TEXT, BIGINT, BIGINT) FROM PUBLIC;
GRANT USAGE ON SCHEMA licences TO talentra_app;
GRANT EXECUTE ON FUNCTION licences.fn_open_session(BIGINT, TEXT, TIMESTAMPTZ, BIGINT, BIGINT, BIGINT) TO talentra_app;
GRANT EXECUTE ON FUNCTION licences.fn_register_device(BIGINT, TEXT, TEXT, BIGINT, BIGINT) TO talentra_app;
