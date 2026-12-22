-- =============================================================================
-- Module 7: licences — 02_constraints.sql
-- =============================================================================

-- Concurrency-safe seat limit enforcement (SELECT ... FOR UPDATE serialises allocations)
CREATE OR REPLACE FUNCTION licences.fn_enforce_licence_seat_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_max_users     INTEGER;
    v_valid_from    TIMESTAMPTZ;
    v_valid_until   TIMESTAMPTZ;
    v_active_seats  INTEGER;
BEGIN
    IF NEW.revoked_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    SELECT sl.max_users, sl.valid_from, sl.valid_until
    INTO v_max_users, v_valid_from, v_valid_until
    FROM licences.subscription_licence sl
    WHERE sl.id = NEW.subscription_licence_id
      AND sl.deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Subscription licence % does not exist or is deleted.', NEW.subscription_licence_id;
    END IF;

    IF NOW() < v_valid_from OR NOW() >= v_valid_until THEN
        RAISE EXCEPTION 'Subscription licence % is outside its active validity window.', NEW.subscription_licence_id;
    END IF;

    SELECT COUNT(*)
    INTO v_active_seats
    FROM licences.licence_seat ls
    WHERE ls.subscription_licence_id = NEW.subscription_licence_id
      AND ls.revoked_at IS NULL;

    IF v_active_seats >= v_max_users THEN
        RAISE EXCEPTION 'Licence seat limit reached (%/%). Revoke an existing seat before allocating another.',
            v_active_seats, v_max_users
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

-- Concurrency-safe device limit enforcement per user
CREATE OR REPLACE FUNCTION licences.fn_enforce_device_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_max_devices   INTEGER := 5; -- Default standalone consumer cap
    v_active_count  INTEGER;
BEGIN
    IF NEW.is_active = FALSE OR NEW.revoked_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- Lock user row to serialise concurrent device registrations
    PERFORM 1 FROM administration.user_account ua WHERE ua.id = NEW.user_account_id FOR UPDATE;

    IF NEW.subscription_licence_id IS NOT NULL THEN
        SELECT sl.max_devices_per_user INTO v_max_devices
        FROM licences.subscription_licence sl
        WHERE sl.id = NEW.subscription_licence_id
          AND sl.deleted_at IS NULL
        FOR SHARE;
    END IF;

    SELECT COUNT(*)
    INTO v_active_count
    FROM licences.user_device ud
    WHERE ud.user_account_id = NEW.user_account_id
      AND ud.is_active = TRUE
      AND ud.revoked_at IS NULL;

    IF v_active_count >= v_max_devices THEN
        RAISE EXCEPTION 'Maximum registered device limit (%) reached for user %.',
            v_max_devices, NEW.user_account_id
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

-- Concurrency-safe concurrent session enforcement & automatic stale session expiration
CREATE OR REPLACE FUNCTION licences.fn_enforce_session_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_max_sessions  INTEGER := 5; -- Default standalone consumer cap
    v_active_count  INTEGER;
BEGIN
    IF NEW.is_active = FALSE OR NEW.revoked_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- Serialise concurrent logins for the same user
    PERFORM 1 FROM administration.user_account ua WHERE ua.id = NEW.user_account_id FOR UPDATE;

    -- Expire any sessions whose expires_at has already passed
    UPDATE licences.user_session
    SET is_active = FALSE
    WHERE user_account_id = NEW.user_account_id
      AND is_active = TRUE
      AND expires_at <= NOW();

    IF NEW.subscription_licence_id IS NOT NULL THEN
        SELECT sl.max_active_sessions_per_user INTO v_max_sessions
        FROM licences.subscription_licence sl
        WHERE sl.id = NEW.subscription_licence_id
          AND sl.deleted_at IS NULL
        FOR SHARE;
    END IF;

    SELECT COUNT(*)
    INTO v_active_count
    FROM licences.user_session us
    WHERE us.user_account_id = NEW.user_account_id
      AND us.is_active = TRUE
      AND us.revoked_at IS NULL
      AND us.expires_at > NOW();

    IF v_active_count >= v_max_sessions THEN
        RAISE EXCEPTION 'Maximum concurrent active session limit (%) reached for user %.',
            v_max_sessions, NEW.user_account_id
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

-- Check constraints
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'ck_sub_lic_positive_limits', 'CHECK (max_users > 0 AND max_devices_per_user > 0 AND max_active_sessions_per_user > 0)');
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'ck_sub_lic_validity_window', 'CHECK (valid_until > valid_from)');
SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'ck_lic_seat_revoked_after', 'CHECK (revoked_at IS NULL OR revoked_at >= allocated_at)');
SELECT public.fn_ensure_constraint('licences', 'user_device', 'ck_user_device_revoked_after', 'CHECK (revoked_at IS NULL OR revoked_at >= registered_at)');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'ck_user_sess_expiry', 'CHECK (expires_at > issued_at)');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'ck_user_sess_revoked_consistency', 'CHECK ((revoked_at IS NULL) OR (is_active = FALSE AND revoked_at >= issued_at))');

-- Unique constraints
SELECT public.fn_ensure_constraint('licences', 'user_session', 'uq_user_session_token_hash', 'UNIQUE (session_token_hash)');

-- Foreign keys
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'fk_sub_lic_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'fk_sub_lic_sub', 'FOREIGN KEY (subscription_id) REFERENCES subscriptions.subscription(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'fk_sub_lic_status_lkp', 'FOREIGN KEY (licence_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'fk_lic_seat_licence', 'FOREIGN KEY (subscription_licence_id) REFERENCES licences.subscription_licence(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'fk_lic_seat_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'fk_lic_seat_status_lkp', 'FOREIGN KEY (seat_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'fk_lic_seat_alloc_by', 'FOREIGN KEY (allocated_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'licence_seat', 'fk_lic_seat_rev_by', 'FOREIGN KEY (revoked_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('licences', 'user_device', 'fk_user_dev_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('licences', 'user_device', 'fk_user_dev_licence', 'FOREIGN KEY (subscription_licence_id) REFERENCES licences.subscription_licence(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'user_device', 'fk_user_dev_type_lkp', 'FOREIGN KEY (device_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_licence', 'FOREIGN KEY (subscription_licence_id) REFERENCES licences.subscription_licence(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_seat', 'FOREIGN KEY (licence_seat_id) REFERENCES licences.licence_seat(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_device', 'FOREIGN KEY (user_device_id) REFERENCES licences.user_device(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_rev_by', 'FOREIGN KEY (revoked_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'user_session', 'fk_user_sess_rev_reason', 'FOREIGN KEY (revocation_reason_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- licences.login_history is append-only, so SET NULL can never succeed: use RESTRICT and
-- soft-delete the parent. Replace the constraint on databases installed earlier.
DO $$
DECLARE
    v_name TEXT;
BEGIN
    FOR v_name IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'licences.login_history'::REGCLASS AND confdeltype = 'n'
          AND conname IN ('fk_login_hist_user', 'fk_login_hist_device', 'fk_login_hist_sess')
    LOOP
        EXECUTE format('ALTER TABLE licences.login_history DROP CONSTRAINT %I', v_name);
    END LOOP;
END;
$$;
SELECT public.fn_ensure_constraint('licences', 'login_history', 'fk_login_hist_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'login_history', 'fk_login_hist_device', 'FOREIGN KEY (user_device_id) REFERENCES licences.user_device(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'login_history', 'fk_login_hist_sess', 'FOREIGN KEY (user_session_id) REFERENCES licences.user_session(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('licences', 'login_history', 'fk_login_hist_res_lkp', 'FOREIGN KEY (attempt_result_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('licences', 'session_revocation_event', 'fk_sess_rev_session', 'FOREIGN KEY (user_session_id) REFERENCES licences.user_session(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('licences', 'session_revocation_event', 'fk_sess_rev_actor', 'FOREIGN KEY (revoked_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('licences', 'session_revocation_event', 'fk_sess_rev_reason_lkp', 'FOREIGN KEY (revocation_reason_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_lic_seat_limit BEFORE INSERT ON licences.licence_seat FOR EACH ROW EXECUTE FUNCTION licences.fn_enforce_licence_seat_limit();
CREATE OR REPLACE TRIGGER trg_user_dev_limit BEFORE INSERT ON licences.user_device FOR EACH ROW EXECUTE FUNCTION licences.fn_enforce_device_limit();
CREATE OR REPLACE TRIGGER trg_user_sess_limit BEFORE INSERT ON licences.user_session FOR EACH ROW EXECUTE FUNCTION licences.fn_enforce_session_limit();

CREATE OR REPLACE TRIGGER trg_sub_lic_updated_at BEFORE UPDATE ON licences.subscription_licence FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_lic_seat_updated_at BEFORE UPDATE ON licences.licence_seat FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_dev_updated_at BEFORE UPDATE ON licences.user_device FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_sess_updated_at BEFORE UPDATE ON licences.user_session FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_sess_rev_updated_at BEFORE UPDATE ON licences.session_revocation_event FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- Strict append-only immutability on login_history
CREATE OR REPLACE TRIGGER trg_login_history_append_only
    BEFORE UPDATE OR DELETE ON licences.login_history
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();

-- A user cannot have more active sessions than the licence allows devices (docket rule
-- group 9). The default is 1 because that is valid for every device limit. Older licences
-- that break the rule are lowered to their device limit; the audit trail records it.
ALTER TABLE licences.subscription_licence ALTER COLUMN max_active_sessions_per_user SET DEFAULT 1;
UPDATE licences.subscription_licence
SET max_active_sessions_per_user = max_devices_per_user
WHERE max_active_sessions_per_user > max_devices_per_user;
SELECT public.fn_ensure_constraint('licences', 'subscription_licence', 'ck_sub_lic_sessions_within_devices', 'CHECK (max_active_sessions_per_user <= max_devices_per_user)');
