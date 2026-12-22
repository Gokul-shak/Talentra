-- Verify that sensitive actions reach the audit trail (docket B79, rule group 9).
-- Every check raises an exception on failure. All test data is rolled back.
-- Run as the database owner.

BEGIN;

CREATE TEMP TABLE audit_test ON COMMIT DROP AS
WITH lookups AS (
    SELECT
        max(lv.id) FILTER (WHERE lt.code = 'USER_PERSONA' AND lv.code = 'CANDIDATE') AS role_id,
        max(lv.id) FILTER (WHERE lt.code = 'ACCOUNT_STATUS' AND lv.code = 'ACTIVE') AS status_id
    FROM master_data.lookup_value lv
    JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
), new_user AS (
    INSERT INTO administration.user_account
        (email, primary_role_lookup_value_id, account_status_lookup_value_id)
    SELECT 'audit-verification@example.test', role_id, status_id FROM lookups
    RETURNING id
)
SELECT new_user.id AS user_id, lookups.status_id AS any_lookup_id FROM new_user, lookups;
GRANT SELECT ON audit_test TO talentra_app;

SELECT set_config('talentra.app_user_id', user_id::TEXT, TRUE) FROM audit_test;
SELECT set_config('talentra.app_persona', 'CANDIDATE', TRUE);

CREATE FUNCTION pg_temp.expect_audit(p_table TEXT, p_action TEXT, p_expected BIGINT)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_found BIGINT;
BEGIN
    SELECT count(*) INTO v_found
    FROM administration.audit_log al
    JOIN master_data.lookup_value lv ON lv.id = al.action_lookup_value_id
    WHERE al.target_table_name = p_table AND lv.code = p_action
      AND al.actor_user_account_id = (SELECT user_id FROM audit_test);
    IF v_found <> p_expected THEN
        RAISE EXCEPTION 'audit %/%: expected % row(s), found %', p_table, p_action, p_expected, v_found;
    END IF;
END;
$$;

-- 1. A credential insert is audited and the hash is not copied.
INSERT INTO administration.user_credential
    (user_account_id, credential_type_lookup_value_id, password_hash, password_algo)
SELECT user_id, any_lookup_id, 'secret-hash-value', 'argon2id' FROM audit_test;
SELECT pg_temp.expect_audit('user_credential', 'INSERT', 1);

-- 2. A contact change is audited with the actor; the value is redacted.
UPDATE administration.user_account SET phone_e164 = '+919876543210'
WHERE id = (SELECT user_id FROM audit_test);
SELECT pg_temp.expect_audit('user_account', 'UPDATE', 1);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM administration.audit_log
        WHERE concat(before_snapshot, after_snapshot) ~ 'secret-hash-value|9876543210'
    ) THEN
        RAISE EXCEPTION 'Sensitive value was copied into audit_log';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM administration.audit_log
        WHERE target_table_name = 'user_account'
          AND after_snapshot = '{"phone_e164": "[REDACTED]"}'::jsonb
    ) THEN
        RAISE EXCEPTION 'user_account audit row should hold only the redacted changed column';
    END IF;
END;
$$;

-- Personal and pay columns must exist under these names and be redacted.
DO $$
DECLARE
    v_column TEXT[];
BEGIN
    FOREACH v_column SLICE 1 IN ARRAY ARRAY[
        ['profile.candidate', 'bio'],
        ['profile.candidate', 'date_of_birth'],
        ['profile.candidate', 'expected_salary_amount'],
        ['jobs_applications.application', 'cover_note'],
        ['jobs_applications.job_offer', 'offered_salary_amount'],
        ['jobs_applications.job_offer', 'variable_pay_amount'],
        ['subscriptions.invoice', 'billing_name'],
        ['subscriptions.invoice', 'billing_address_summary']
    ] LOOP
        IF NOT EXISTS (
            SELECT 1 FROM pg_attribute
            WHERE attrelid = v_column[1]::REGCLASS AND attname = v_column[2] AND NOT attisdropped
        ) THEN
            RAISE EXCEPTION 'Redaction check names a missing column: %.%', v_column[1], v_column[2];
        END IF;
        IF administration.fn_redact_snapshot(jsonb_build_object(v_column[2], 'x'))
           <> jsonb_build_object(v_column[2], '[REDACTED]') THEN
            RAISE EXCEPTION '%.% is not redacted in the audit trail', v_column[1], v_column[2];
        END IF;
    END LOOP;
END;
$$;

-- 3. Housekeeping-only updates are not audited.
UPDATE administration.user_account SET last_login_at = now()
WHERE id = (SELECT user_id FROM audit_test);
SELECT pg_temp.expect_audit('user_account', 'UPDATE', 1);

-- 4. As the application role: five sessions open, the sixth is refused and recorded.
SET LOCAL ROLE talentra_app;
DO $$
DECLARE
    v_user   BIGINT := (SELECT user_id FROM audit_test);
    v_type   BIGINT := (SELECT any_lookup_id FROM audit_test);
    v_result RECORD;
BEGIN
    FOR i IN 1..6 LOOP
        SELECT * INTO v_result
        FROM licences.fn_open_session(v_user, 'audit-test-token-' || i, now() + interval '1 hour');
        IF (i <= 5) <> (v_result.session_id IS NOT NULL) OR (i = 6) <> (v_result.denied_reason IS NOT NULL) THEN
            RAISE EXCEPTION 'Session %: unexpected result %', i, v_result;
        END IF;

        SELECT * INTO v_result
        FROM licences.fn_register_device(v_user, 'audit-test-device-' || i, 'Test device', v_type);
        IF (i <= 5) <> (v_result.device_id IS NOT NULL) THEN
            RAISE EXCEPTION 'Device %: unexpected result %', i, v_result;
        END IF;
    END LOOP;

    -- 5. A user cannot open a session for someone else.
    BEGIN
        PERFORM licences.fn_open_session(v_user + 1, 'audit-test-other', now() + interval '1 hour');
        RAISE EXCEPTION 'Opened a session for another user';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    -- 6. The application role cannot forge audit rows.
    BEGIN
        INSERT INTO administration.audit_log
            (action_lookup_value_id, target_schema_name, target_table_name)
        VALUES (v_type, 'forged', 'forged');
        RAISE EXCEPTION 'Application role inserted into audit_log';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM administration.fn_write_audit('INSERT', 'forged', 'forged', NULL, NULL, NULL);
        RAISE EXCEPTION 'Application role called fn_write_audit';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END;
$$;
RESET ROLE;
SELECT pg_temp.expect_audit('user_session', 'LIMIT_EXCEEDED', 1);
SELECT pg_temp.expect_audit('user_device', 'LIMIT_EXCEEDED', 1);

-- 7. Revoking a session and a device is audited.
UPDATE licences.user_session SET is_active = FALSE, revoked_at = now()
WHERE session_token_hash = 'audit-test-token-1';
UPDATE licences.user_device SET is_active = FALSE, revoked_at = now()
WHERE device_fingerprint_hash = 'audit-test-device-1';
SELECT pg_temp.expect_audit('user_session', 'REVOKE', 1);
SELECT pg_temp.expect_audit('user_device', 'REVOKE', 1);

-- 8. View and download history: direct changes refused.
DO $$
DECLARE
    v_user      BIGINT := (SELECT user_id FROM audit_test);
    v_lookup    BIGINT := (SELECT any_lookup_id FROM audit_test);
    v_candidate BIGINT;
    v_viewer    BIGINT;
    v_statement TEXT;
BEGIN
    INSERT INTO administration.user_account
        (email, primary_role_lookup_value_id, account_status_lookup_value_id)
    SELECT 'audit-viewer@example.test', primary_role_lookup_value_id, account_status_lookup_value_id
    FROM administration.user_account WHERE id = v_user
    RETURNING id INTO v_viewer;

    INSERT INTO profile.candidate
        (user_account_id, first_name, last_name, availability_status_lookup_value_id,
         profile_visibility_lookup_value_id, registration_source_lookup_value_id)
    VALUES (v_user, 'Audit', 'Verification', v_lookup, v_lookup, v_lookup)
    RETURNING id INTO v_candidate;
    INSERT INTO profile.profile_view_history
        (candidate_id, viewer_user_account_id, view_source_lookup_value_id)
    VALUES (v_candidate, v_viewer, v_lookup);
    INSERT INTO subscriptions.profile_download_history
        (candidate_id, downloaded_by_user_account_id, download_format_lookup_value_id)
    VALUES (v_candidate, v_viewer, v_lookup);

    FOREACH v_statement IN ARRAY ARRAY[
        'UPDATE profile.profile_view_history SET viewed_at = now()',
        'DELETE FROM profile.profile_view_history',
        'UPDATE subscriptions.profile_download_history SET downloaded_at = now()',
        'DELETE FROM subscriptions.profile_download_history'
    ] LOOP
        BEGIN
            EXECUTE v_statement || ' WHERE candidate_id = ' || v_candidate;
            RAISE EXCEPTION 'Append-only history accepted: %', v_statement;
        EXCEPTION WHEN restrict_violation THEN NULL;
        END;
    END LOOP;
END;
$$;

-- Wallet ledger entries cannot be changed or deleted.
DO $$
DECLARE
    v_wallet    BIGINT;
    v_statement TEXT;
BEGIN
    INSERT INTO subscriptions.wallet (user_account_id, currency_code)
    SELECT user_id, 'INR' FROM audit_test RETURNING id INTO v_wallet;
    INSERT INTO subscriptions.wallet_ledger
        (wallet_id, entry_type_lookup_value_id, amount, direction, balance_after, currency_code)
    SELECT v_wallet, any_lookup_id, 10, 'C', 10, 'INR' FROM audit_test;

    FOREACH v_statement IN ARRAY ARRAY[
        'UPDATE subscriptions.wallet_ledger SET amount = 1',
        'DELETE FROM subscriptions.wallet_ledger'
    ] LOOP
        BEGIN
            EXECUTE v_statement || ' WHERE wallet_id = ' || v_wallet;
            RAISE EXCEPTION 'Wallet ledger accepted: %', v_statement;
        EXCEPTION WHEN restrict_violation THEN NULL;
        END;
    END LOOP;
END;
$$;

-- A foreign key must not try to change rows of a table that refuses every change.
DO $$
DECLARE
    v_conflicts TEXT;
BEGIN
    SELECT string_agg(DISTINCT c.conrelid::REGCLASS || '.' || c.conname, ', ') INTO v_conflicts
    FROM pg_constraint c
    JOIN pg_trigger t ON t.tgrelid = c.conrelid
    WHERE c.contype = 'f' AND c.confdeltype IN ('n', 'c', 'd')
      AND t.tgfoid = 'public.fn_prevent_append_only_mutation'::REGPROC
      AND t.tgtype & 8 = 8     -- fires on DELETE
      AND t.tgqual IS NULL;    -- with no exemption for foreign-key actions
    IF v_conflicts IS NOT NULL THEN
        RAISE EXCEPTION 'Foreign keys conflict with append-only tables: %', v_conflicts;
    END IF;
END;
$$;

-- 9. The audit trail itself is append-only.
DO $$
DECLARE
    v_statement TEXT;
BEGIN
    FOREACH v_statement IN ARRAY ARRAY[
        'UPDATE administration.audit_log SET reason = ''changed''',
        'DELETE FROM administration.audit_log',
        'TRUNCATE administration.audit_log'
    ] LOOP
        BEGIN
            EXECUTE v_statement;
            RAISE EXCEPTION 'audit_log accepted: %', v_statement;
        EXCEPTION WHEN restrict_violation THEN NULL;
        END;
    END LOOP;
END;
$$;

ROLLBACK;
SELECT 'audit verification passed' AS result;
