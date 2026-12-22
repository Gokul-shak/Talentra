-- Verify who may change applications and wallets.
-- Every check raises an exception on failure. All test data is rolled back.
-- Run as the database owner.

BEGIN;

CREATE TEMP TABLE ids (name TEXT PRIMARY KEY, id BIGINT NOT NULL) ON COMMIT DROP;
GRANT SELECT ON ids TO talentra_app;
CREATE FUNCTION pg_temp.id_of(p_name TEXT) RETURNS BIGINT LANGUAGE sql STABLE
AS $$ SELECT id FROM ids WHERE name = p_name $$;

-- Two organisations, each with a recruiter, a job and an application from one candidate.
DO $$
DECLARE
    v_lookup BIGINT := (SELECT min(id) FROM master_data.lookup_value);
    v_type   BIGINT := (SELECT min(id) FROM master_data.employment_type);
    v_industry BIGINT;
    v_role     BIGINT;
    v_user     BIGINT;
    v_org      BIGINT;
    v_job      BIGINT;
    v_id       BIGINT;
    v_candidate BIGINT;
BEGIN
    INSERT INTO ids
    SELECT lv.code, lv.id
    FROM master_data.lookup_value lv
    JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
    WHERE lt.code = 'APPLICATION_STATUS';
    INSERT INTO master_data.industry (code, name) VALUES ('ACL_TEST', 'Access test')
    RETURNING id INTO v_industry;
    INSERT INTO master_data.job_role (code, name) VALUES ('ACL_TEST', 'Access test')
    RETURNING id INTO v_role;

    INSERT INTO administration.user_account
        (email, primary_role_lookup_value_id, account_status_lookup_value_id)
    VALUES ('acl-candidate@example.test', v_lookup, v_lookup) RETURNING id INTO v_user;
    INSERT INTO ids VALUES ('candidate_user', v_user);
    INSERT INTO profile.candidate
        (user_account_id, first_name, last_name, availability_status_lookup_value_id,
         profile_visibility_lookup_value_id, registration_source_lookup_value_id)
    VALUES (v_user, 'Access', 'Test', v_lookup, v_lookup, v_lookup)
    RETURNING id INTO v_candidate;

    FOR i IN 1..2 LOOP
        INSERT INTO administration.user_account
            (email, primary_role_lookup_value_id, account_status_lookup_value_id)
        VALUES ('acl-recruiter-' || i || '@example.test', v_lookup, v_lookup)
        RETURNING id INTO v_user;
        INSERT INTO organisation.organisation
            (legal_name, display_name, organisation_type_lookup_value_id,
             verification_status_lookup_value_id, account_status_lookup_value_id)
        VALUES ('ACL test ' || i, 'ACL test ' || i, v_lookup, v_lookup, v_lookup)
        RETURNING id INTO v_org;
        INSERT INTO organisation.organisation_member
            (organisation_id, user_account_id, member_role_lookup_value_id)
        VALUES (v_org, v_user, v_lookup);
        INSERT INTO jobs_applications.job_posting
            (organisation_id, job_role_id, industry_id, employment_type_id, title,
             reference_code, description, publishing_status_lookup_value_id)
        VALUES (v_org, v_role, v_industry, v_type, 'ACL test', 'ACL-TEST-' || i, 'Test', v_lookup)
        RETURNING id INTO v_job;
        INSERT INTO jobs_applications.application
            (job_posting_id, candidate_id, application_source_lookup_value_id,
             current_status_lookup_value_id)
        VALUES (v_job, v_candidate, v_lookup, pg_temp.id_of('SUBMITTED')) RETURNING id INTO v_id;
        INSERT INTO ids VALUES ('recruiter' || i, v_user), ('application' || i, v_id);
    END LOOP;
END;
$$;

SET LOCAL ROLE talentra_app;

-- 1. A recruiter moves an application to a new status, and nothing else.
SELECT set_config('talentra.app_user_id', pg_temp.id_of('recruiter1')::TEXT, TRUE),
       set_config('talentra.app_persona', 'RECRUITER', TRUE);
DO $$
DECLARE
    v_rows BIGINT;
BEGIN
    UPDATE jobs_applications.application
    SET current_status_lookup_value_id = pg_temp.id_of('OFFER_EXTENDED'), last_status_changed_at = now()
    WHERE id = pg_temp.id_of('application1');
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN RAISE EXCEPTION 'Recruiter could not change an application status'; END IF;

    BEGIN
        UPDATE jobs_applications.application SET cover_note = 'changed'
        WHERE id = pg_temp.id_of('application1');
        RAISE EXCEPTION 'Recruiter changed the candidate''s cover note';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    DELETE FROM jobs_applications.application WHERE id = pg_temp.id_of('application1');
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN RAISE EXCEPTION 'Recruiter deleted an application'; END IF;

    -- 2. Another organisation's application is out of reach.
    IF EXISTS (SELECT 1 FROM jobs_applications.application WHERE id = pg_temp.id_of('application2')) THEN
        RAISE EXCEPTION 'Recruiter can see another organisation''s application';
    END IF;
    UPDATE jobs_applications.application SET last_status_changed_at = now()
    WHERE id = pg_temp.id_of('application2');
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN RAISE EXCEPTION 'Recruiter changed another organisation''s application'; END IF;
END;
$$;

-- 3. The candidate still controls their own application.
SELECT set_config('talentra.app_user_id', pg_temp.id_of('candidate_user')::TEXT, TRUE),
       set_config('talentra.app_persona', 'CANDIDATE', TRUE);
DO $$
DECLARE
    v_rows BIGINT;
BEGIN
    UPDATE jobs_applications.application SET cover_note = 'mine'
    WHERE id = pg_temp.id_of('application1');
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN RAISE EXCEPTION 'Candidate could not edit their application'; END IF;
END;
$$;

-- Candidates may only withdraw, or accept an offer that was extended.
CREATE FUNCTION pg_temp.expect_move(p_application TEXT, p_status TEXT, p_allowed BOOLEAN)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
    v_moved BOOLEAN := TRUE;
BEGIN
    BEGIN
        UPDATE jobs_applications.application
        SET current_status_lookup_value_id = pg_temp.id_of(p_status)
        WHERE id = pg_temp.id_of(p_application);
        IF NOT FOUND THEN RAISE EXCEPTION '% is not visible', p_application; END IF;
    EXCEPTION WHEN insufficient_privilege THEN v_moved := FALSE;
    END;
    IF v_moved <> p_allowed THEN
        RAISE EXCEPTION 'Move of % to %: expected allowed=%, got %',
            p_application, p_status, p_allowed, v_moved;
    END IF;
END;
$$;
SELECT pg_temp.expect_move('application1', 'JOINED', FALSE);
SELECT set_config('talentra.app_persona', 'RECRUITER', TRUE);
SELECT pg_temp.expect_move('application1', 'JOINED', FALSE);
SELECT set_config('talentra.app_persona', 'CANDIDATE', TRUE);
SELECT pg_temp.expect_move('application1', 'OFFER_ACCEPTED', TRUE);
SELECT pg_temp.expect_move('application2', 'OFFER_ACCEPTED', FALSE);
SELECT pg_temp.expect_move('application2', 'WITHDRAWN', TRUE);
SELECT pg_temp.expect_move('application2', 'SUBMITTED', FALSE);

-- The hiring team decides its own steps, but does not act for the candidate or reopen
-- a closed application.
SELECT set_config('talentra.app_user_id', pg_temp.id_of('recruiter1')::TEXT, TRUE),
       set_config('talentra.app_persona', 'RECRUITER', TRUE);
SELECT pg_temp.expect_move('application1', 'WITHDRAWN', FALSE);
SELECT pg_temp.expect_move('application1', 'OFFER_EXTENDED', TRUE);
SELECT pg_temp.expect_move('application1', 'OFFER_ACCEPTED', FALSE);
SELECT pg_temp.expect_move('application1', 'REJECTED', TRUE);
SELECT pg_temp.expect_move('application1', 'SHORTLISTED', FALSE);
SELECT set_config('talentra.app_user_id', pg_temp.id_of('candidate_user')::TEXT, TRUE),
       set_config('talentra.app_persona', 'CANDIDATE', TRUE);

DO $$
BEGIN
    BEGIN
        UPDATE jobs_applications.application a
        SET job_posting_id = (SELECT b.job_posting_id FROM jobs_applications.application b
                              WHERE b.id = pg_temp.id_of('application2'))
        WHERE a.id = pg_temp.id_of('application1');
        RAISE EXCEPTION 'Candidate moved an application to another job';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        INSERT INTO jobs_applications.application
            (job_posting_id, candidate_id, application_source_lookup_value_id,
             current_status_lookup_value_id)
        SELECT job_posting_id, candidate_id, application_source_lookup_value_id,
               pg_temp.id_of('JOINED')
        FROM jobs_applications.application WHERE id = pg_temp.id_of('application1');
        RAISE EXCEPTION 'Candidate created an application that skips the process';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    -- The rule allows a normal application; only the duplicate check stops this one.
    BEGIN
        INSERT INTO jobs_applications.application
            (job_posting_id, candidate_id, application_source_lookup_value_id,
             current_status_lookup_value_id)
        SELECT job_posting_id, candidate_id, application_source_lookup_value_id,
               pg_temp.id_of('SUBMITTED')
        FROM jobs_applications.application WHERE id = pg_temp.id_of('application1');
        RAISE EXCEPTION 'Duplicate application accepted';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
END;
$$;

-- 4. Wallets: the owner opens one and spends from it, but cannot set or add to the balance.
DO $$
DECLARE
    v_user      BIGINT := pg_temp.id_of('candidate_user');
    v_wallet    BIGINT;
    v_balance   NUMERIC;
    v_statement TEXT;
BEGIN
    INSERT INTO subscriptions.wallet (user_account_id, currency_code)
    VALUES (v_user, 'INR') RETURNING id INTO v_wallet;

    FOREACH v_statement IN ARRAY ARRAY[
        'UPDATE subscriptions.wallet SET cached_balance = 999',
        'DELETE FROM subscriptions.wallet',
        'INSERT INTO subscriptions.wallet (user_account_id, currency_code, cached_balance) VALUES (' || v_user || ', ''USD'', 999)',
        'SELECT subscriptions.fn_post_wallet_entry(' || v_wallet || ', ''CREDIT_TOPUP'', ''C'', 999)',
        'SELECT subscriptions.fn_post_wallet_entry(' || v_wallet || ', ''CREDIT_TOPUP'', NULL, 999)'
    ] LOOP
        BEGIN
            EXECUTE v_statement;
            RAISE EXCEPTION 'Wallet owner was allowed to run: %', v_statement;
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;

    PERFORM set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE);
    PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'CREDIT_TOPUP', 'C', 100);
    PERFORM set_config('talentra.app_persona', 'CANDIDATE', TRUE);
    PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'DEBIT_CONSUMPTION', 'D', 30);

    BEGIN
        PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'DEBIT_CONSUMPTION', 'D', 70.01);
        RAISE EXCEPTION 'Wallet was overdrawn';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    -- 5. Someone else cannot spend from it.
    PERFORM set_config('talentra.app_user_id', pg_temp.id_of('recruiter1')::TEXT, TRUE);
    BEGIN
        PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'DEBIT_CONSUMPTION', 'D', 1);
        RAISE EXCEPTION 'Another user spent from the wallet';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('talentra.app_user_id', v_user::TEXT, TRUE);

    SELECT cached_balance INTO v_balance FROM subscriptions.wallet WHERE id = v_wallet;
    IF v_balance <> 70 OR v_balance <> (
        SELECT sum(CASE direction WHEN 'C' THEN amount ELSE -amount END)
        FROM subscriptions.wallet_ledger WHERE wallet_id = v_wallet
    ) THEN
        RAISE EXCEPTION 'Wallet balance % does not match its ledger', v_balance;
    END IF;
END;
$$;
RESET ROLE;

-- 6. Balance changes reach the audit trail: one per ledger entry.
DO $$
BEGIN
    IF (SELECT count(*) FROM administration.audit_log
        WHERE target_table_name = 'wallet'
          AND target_record_id = (SELECT id FROM subscriptions.wallet
                                  WHERE user_account_id = pg_temp.id_of('candidate_user'))
          AND after_snapshot ? 'cached_balance'
          AND before_snapshot ? 'cached_balance') <> 2 THEN
        RAISE EXCEPTION 'Wallet balance changes were not audited';
    END IF;
END;
$$;

ROLLBACK;
SELECT 'access control verification passed' AS result;
