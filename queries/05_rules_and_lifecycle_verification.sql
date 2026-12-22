-- =============================================================================
-- Talentra — Data rules, module access and candidate lifecycle verification
-- Purpose : Fail if a rule in data_rules.sql, rls_policies_modules.sql or
--           candidate_lifecycle.sql does not hold. Everything is rolled back.
-- Usage   : psql -d talentra -v ON_ERROR_STOP=1 -f queries/05_rules_and_lifecycle_verification.sql
-- =============================================================================
BEGIN;
CREATE TEMP TABLE ids (name TEXT PRIMARY KEY, id BIGINT NOT NULL);
GRANT SELECT ON ids TO talentra_app;
CREATE FUNCTION pg_temp.id_of(p_name TEXT) RETURNS BIGINT LANGUAGE sql AS 'SELECT id FROM ids WHERE name = p_name';
-- Runs a statement that must fail with the given SQLSTATE.
CREATE FUNCTION pg_temp.must_fail(p_what TEXT, p_state TEXT, p_sql TEXT) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE <> p_state THEN RAISE EXCEPTION '%: expected %, got % %', p_what, p_state, SQLSTATE, SQLERRM; END IF;
        RETURN;
    END;
    RAISE EXCEPTION '% was allowed', p_what;
END;
$$;
CREATE FUNCTION pg_temp.must_count(p_what TEXT, p_expected BIGINT, p_sql TEXT) RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_count BIGINT;
BEGIN
    EXECUTE 'SELECT count(*) FROM ' || p_sql INTO v_count;
    IF v_count <> p_expected THEN RAISE EXCEPTION '%: expected % rows, got %', p_what, p_expected, v_count; END IF;
END;
$$;

DO $$
DECLARE
    l      BIGINT := (SELECT min(id) FROM master_data.lookup_value);
    v_user BIGINT;
    v_org  BIGINT;
    v_cand BIGINT;
    v_plan BIGINT;
    v_sub  BIGINT;
    v_id   BIGINT;
BEGIN
    INSERT INTO subscriptions.subscription_plan (code, name, target_audience_lookup_value_id, billing_cycle_lookup_value_id, price_amount, currency_code)
    VALUES ('RULE_TEST', 'Rule test', l, l, 10, 'INR') RETURNING id INTO v_plan;

    FOR i IN 1..2 LOOP  -- a billing admin per organisation, each with a licence and a payment
        INSERT INTO administration.user_account (email, primary_role_lookup_value_id, account_status_lookup_value_id)
        VALUES ('rule-admin-' || i || '@example.test', l, l) RETURNING id INTO v_user;
        INSERT INTO organisation.organisation (legal_name, display_name, organisation_type_lookup_value_id, verification_status_lookup_value_id, account_status_lookup_value_id)
        VALUES ('Rule test ' || i, 'Rule test ' || i, l, l, l) RETURNING id INTO v_org;
        INSERT INTO organisation.organisation_member (organisation_id, user_account_id, member_role_lookup_value_id, can_manage_billing)
        VALUES (v_org, v_user, l, TRUE);
        INSERT INTO subscriptions.subscription (organisation_id, subscription_plan_id, subscription_status_lookup_value_id, started_at, current_period_start, current_period_end)
        VALUES (v_org, v_plan, l, now(), now(), now() + interval '30 days') RETURNING id INTO v_sub;
        INSERT INTO subscriptions.payment_order
            (user_account_id, organisation_id, order_reference, order_type_lookup_value_id, gross_amount, tax_amount, net_amount, currency_code, payment_status_lookup_value_id, external_gateway_name)
        VALUES (v_user, v_org, 'RULE-TEST-' || i, l, 10, 0, 10, 'INR', l, 'Test');
        INSERT INTO licences.subscription_licence
            (organisation_id, subscription_id, licence_key_code, max_users, max_devices_per_user, licence_status_lookup_value_id, valid_from, valid_until)
        VALUES (v_org, v_sub, 'RULE-TEST-' || i, 1, 2, l, now(), now() + interval '1 day') RETURNING id INTO v_id;
        INSERT INTO ids VALUES ('admin' || i, v_user), ('org' || i, v_org), ('licence' || i, v_id);
    END LOOP;

    FOR i IN 1..2 LOOP
        INSERT INTO administration.user_account (email, phone_e164, primary_role_lookup_value_id, account_status_lookup_value_id)
        VALUES ('rule-person-' || i || '@example.test', '+91990000000' || i, l, l) RETURNING id INTO v_user;
        INSERT INTO profile.candidate
            (user_account_id, first_name, last_name, bio, date_of_birth, last_active_at, availability_status_lookup_value_id, profile_visibility_lookup_value_id, registration_source_lookup_value_id)
        VALUES (v_user, repeat('அ', 150), 'RuleTestSurname', 'RuleTestBio', DATE '1990-01-01',
                CASE WHEN i = 2 THEN now() - interval '3 years' ELSE now() END, l, l, l) RETURNING id INTO v_cand;
        INSERT INTO profile.candidate_contact (candidate_id, contact_type_lookup_value_id, contact_value) VALUES (v_cand, l, 'RuleTestContact');
        INSERT INTO profile.candidate_resume (candidate_id, version_number, title, file_storage_key, file_mime_type, file_size_bytes)
        VALUES (v_cand, 1, 'RuleTestResume', 'rule-test/' || i || '.pdf', 'application/pdf', 1);
        INSERT INTO administration.user_credential (user_account_id, credential_type_lookup_value_id, password_hash) VALUES (v_user, l, 'RuleTestHash');
        INSERT INTO licences.user_session (user_account_id, session_token_hash, expires_at) VALUES (v_user, 'rule-test-' || i, now() + interval '1 day');
        INSERT INTO notifications.notification_delivery
            (recipient_user_account_id, notification_type_lookup_value_id, channel_lookup_value_id, title, body, delivery_status_lookup_value_id)
        VALUES (v_user, l, l, 'RuleTestTitle', 'RuleTestBody', l);
        INSERT INTO ids VALUES ('user' || i, v_user), ('candidate' || i, v_cand);
    END LOOP;
END;
$$;

-- 1. Domain rules
SELECT pg_temp.must_fail('More sessions than devices', '23514',
    format('UPDATE licences.subscription_licence SET max_active_sessions_per_user = 3 WHERE id = %s', pg_temp.id_of('licence1')));
SELECT pg_temp.must_fail('A bio over the length limit', '23514',
    format('UPDATE profile.candidate SET bio = repeat(''x'', 4001) WHERE id = %s', pg_temp.id_of('candidate1')));
SELECT pg_temp.must_fail('An unknown record type', '23514',
    format('INSERT INTO profile.candidate_bookmark (candidate_id, target_entity_type, target_entity_id) VALUES (%s, ''SPACESHIP'', 1)', pg_temp.id_of('candidate1')));
DO $$
DECLARE
    v_missing TEXT;
BEGIN
    SELECT string_agg(f.conrelid::REGCLASS || '.' || a.attname, ', ') INTO v_missing
    FROM pg_constraint f
    JOIN pg_class t ON t.oid = f.conrelid AND t.relkind = 'r' AND NOT t.relispartition
    JOIN pg_attribute a ON a.attrelid = f.conrelid AND a.attnum = f.conkey[1]
    WHERE f.contype = 'f' AND a.attname NOT LIKE '%\_lookup\_value\_id'
      AND a.attname NOT IN ('created_by', 'updated_by', 'content_language_id')
      AND NOT EXISTS (SELECT 1 FROM pg_index i WHERE i.indrelid = f.conrelid AND i.indkey[0] = f.conkey[1]);
    IF v_missing IS NOT NULL THEN RAISE EXCEPTION 'Foreign keys without an index: %', v_missing; END IF;

    SELECT string_agg(a.attrelid::REGCLASS || '.' || a.attname, ', ') INTO v_missing
    FROM pg_attribute a
    JOIN pg_class t ON t.oid = a.attrelid AND t.relkind = 'r' AND NOT t.relispartition
    WHERE a.atttypid = 'text'::REGTYPE AND a.attnum > 0 AND NOT a.attisdropped
      AND t.relnamespace IN (SELECT relnamespace FROM pg_class c JOIN pg_attribute x ON x.attrelid = c.oid
                             WHERE x.attname = 'created_by' AND c.relkind = 'r')
      AND NOT EXISTS (SELECT 1 FROM pg_constraint k WHERE k.conrelid = a.attrelid AND k.contype = 'c'
                      AND a.attnum = ANY (k.conkey) AND pg_get_constraintdef(k.oid) LIKE '%char_length%');
    IF v_missing IS NOT NULL THEN RAISE EXCEPTION 'Text columns without a maximum length: %', v_missing; END IF;
END;
$$;

-- One payment credits a wallet once, however often the gateway repeats its message.
SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE);
WITH w AS (INSERT INTO subscriptions.wallet (organisation_id, currency_code) VALUES (pg_temp.id_of('org1'), 'INR') RETURNING id)
INSERT INTO ids SELECT 'wallet', id FROM w;
SELECT subscriptions.fn_post_wallet_entry(pg_temp.id_of('wallet'), 'CREDIT_TOPUP', 'C', 10, 'PAYMENT_ORDER', -1);
SELECT pg_temp.must_fail('Crediting one payment twice', '23505',
    'SELECT subscriptions.fn_post_wallet_entry(pg_temp.id_of(''wallet''), ''CREDIT_TOPUP'', ''C'', 10, ''PAYMENT_ORDER'', -1)');

-- 2. Module access: own organisation and own rows only, and no secrets
SET LOCAL ROLE talentra_app;
SELECT set_config('talentra.app_user_id', pg_temp.id_of('admin1')::TEXT, TRUE), set_config('talentra.app_persona', 'EMPLOYER_ADMIN', TRUE),
       set_config('talentra.app_organisation_id', pg_temp.id_of('org2')::TEXT, TRUE);  -- a false claim must not help
SELECT pg_temp.must_count('Own payment', 1, format('subscriptions.payment_order WHERE organisation_id = %s', pg_temp.id_of('org1')));
SELECT pg_temp.must_count('Another organisation''s payment', 0, format('subscriptions.payment_order WHERE organisation_id = %s', pg_temp.id_of('org2')));
SELECT pg_temp.must_count('Own licence', 1, format('licences.subscription_licence WHERE organisation_id = %s', pg_temp.id_of('org1')));
SELECT pg_temp.must_count('Another organisation''s licence', 0, format('licences.subscription_licence WHERE organisation_id = %s', pg_temp.id_of('org2')));
SELECT pg_temp.must_count('Another organisation''s members', 0, format('organisation.organisation_member WHERE organisation_id = %s', pg_temp.id_of('org2')));
SELECT pg_temp.must_count('Another user''s notifications', 0, format('notifications.notification_delivery WHERE recipient_user_account_id = %s', pg_temp.id_of('user1')));
SELECT pg_temp.must_fail('Reading credentials', '42501', 'SELECT 1 FROM administration.user_credential');
SELECT pg_temp.must_fail('Reading session tokens', '42501', 'SELECT session_token_hash FROM licences.user_session');
SELECT pg_temp.must_fail('Reading tax identifier tokens', '42501', 'SELECT identifier_token FROM organisation.organisation_registration');
SELECT pg_temp.must_fail('Changing a payment', '42501', 'UPDATE subscriptions.payment_order SET gross_amount = 0');

-- 3. Export and deletion: the owner only
SELECT pg_temp.must_fail('Exporting another person''s data', '42501', format('SELECT profile.fn_export_candidate(%s)', pg_temp.id_of('candidate1')));
SELECT pg_temp.must_fail('Deleting another person', '42501', format('SELECT profile.fn_request_candidate_deletion(%s)', pg_temp.id_of('candidate1')));
SELECT set_config('talentra.app_user_id', pg_temp.id_of('user1')::TEXT, TRUE), set_config('talentra.app_persona', 'CANDIDATE', TRUE);
SELECT pg_temp.must_count('Own notifications', 1, 'notifications.notification_delivery');
DO $$
DECLARE
    v_export TEXT := profile.fn_export_candidate(pg_temp.id_of('candidate1'))::TEXT;
BEGIN
    IF v_export NOT LIKE '%RuleTestContact%' OR v_export NOT LIKE '%RuleTestBody%' THEN RAISE EXCEPTION 'The export is incomplete'; END IF;
    IF v_export LIKE '%RuleTestHash%' OR v_export LIKE '%rule-test-1%' OR v_export LIKE '%token%' THEN RAISE EXCEPTION 'The export contains a secret'; END IF;
END;
$$;
SELECT profile.fn_request_candidate_deletion(pg_temp.id_of('candidate1'));
SELECT pg_temp.must_count('Open sessions after a deletion request', 0, 'licences.user_session WHERE revoked_at IS NULL');
SELECT pg_temp.must_fail('Erasing without being an admin', '42501', format('SELECT profile.fn_erase_candidate(%s)', pg_temp.id_of('candidate1')));
SELECT pg_temp.must_fail('Running retention without being an admin', '42501', 'SELECT administration.fn_run_retention()');

-- 4. Retention: nothing is erased early, then everything personal goes
RESET ROLE;
CREATE FUNCTION pg_temp.erased(p_n TEXT) RETURNS BOOLEAN LANGUAGE sql AS
    $$ SELECT deleted_at IS NOT NULL FROM profile.candidate WHERE id = pg_temp.id_of('candidate' || p_n) $$;
SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE), set_config('talentra.app_user_id', pg_temp.id_of('admin1')::TEXT, TRUE);
SELECT administration.fn_run_retention(p_batch_size => 100000);
DO $$
BEGIN
    IF pg_temp.erased('1') THEN RAISE EXCEPTION 'Erased before the grace period ended'; END IF;
    IF (SELECT scheduled_purge_at IS NULL FROM profile.candidate WHERE id = pg_temp.id_of('candidate2')) THEN
        RAISE EXCEPTION 'An inactive candidate was not scheduled';
    END IF;
END;
$$;
UPDATE profile.candidate SET deletion_requested_at = now() - interval '31 days', scheduled_purge_at = now() - interval '1 day'
WHERE id = pg_temp.id_of('candidate1');
DO $$
DECLARE
    r       RECORD;
    v_user  BIGINT := pg_temp.id_of('user1');
    v_cand  BIGINT := pg_temp.id_of('candidate1');
    v_table RECORD;
    v_found BOOLEAN;
BEGIN
    SELECT * INTO r FROM administration.fn_run_retention(p_batch_size => 100000);
    IF r.candidates_failed > 0 OR NOT ('rule-test/1.pdf' = ANY (r.resume_files)) THEN RAISE EXCEPTION 'Retention result is wrong: %', r; END IF;
    IF NOT pg_temp.erased('1') OR pg_temp.erased('2') THEN RAISE EXCEPTION 'The wrong candidates were erased'; END IF;
    IF NOT EXISTS (SELECT 1 FROM administration.audit_log a JOIN master_data.lookup_value lv ON lv.id = a.action_lookup_value_id
                   WHERE lv.code = 'ERASE' AND a.target_record_id = v_cand) THEN RAISE EXCEPTION 'The erasure was not audited'; END IF;

    -- Search every table that points at this person, including the audit trail.
    FOR v_table IN
        SELECT a.attrelid::REGCLASS::TEXT AS name, a.attname, CASE WHEN a.attname LIKE '%candidate\_id' THEN v_cand ELSE v_user END AS id
        FROM pg_attribute a JOIN pg_class t ON t.oid = a.attrelid AND t.relkind = 'r' AND NOT t.relispartition
        WHERE a.attname LIKE '%candidate\_id' OR a.attname LIKE '%user\_account\_id'
        UNION ALL VALUES ('profile.candidate', 'id', v_cand), ('administration.user_account', 'id', v_user),
                         ('administration.audit_log', 'target_record_id', v_cand), ('administration.audit_log', 'target_record_id', v_user)
    LOOP
        EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s t WHERE t.%I = $1 AND t::TEXT ~ ''RuleTest|rule-person-1|9900000001|அஅ|1990-01-01'')', v_table.name, v_table.attname)
        INTO v_found USING v_table.id;
        IF v_found THEN RAISE EXCEPTION 'Personal data left in %', v_table.name; END IF;
    END LOOP;
END;
$$;
ROLLBACK;
SELECT 'data rules, module access and candidate lifecycle verification passed' AS result;
