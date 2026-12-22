-- Talentra row-level security
-- Application code must set:
--   SET LOCAL talentra.app_user_id = '<bigint>';
--   SET LOCAL talentra.app_persona = 'CANDIDATE|RECRUITER|...';
--   SET LOCAL talentra.app_organisation_id = '<bigint or 0>';
-- Super-admin access requires talentra.app_persona = 'SUPER_ADMIN'.
-- These settings are trusted only when database credentials are private to
-- authenticated application middleware. Do not expose talentra_app credentials
-- to end users or allow direct client connections.

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'talentra_app') THEN
        CREATE ROLE talentra_app NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'talentra_readonly') THEN
        CREATE ROLE talentra_readonly NOLOGIN;
    END IF;
END $$;

ALTER ROLE talentra_app NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
ALTER ROLE talentra_readonly NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;

-- User account: owner or super admin.
ALTER TABLE administration.user_account ENABLE ROW LEVEL SECURITY;
ALTER TABLE administration.user_account FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS user_account_access_policy ON administration.user_account;
CREATE POLICY user_account_access_policy ON administration.user_account
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    );

GRANT USAGE ON SCHEMA profile, jobs_applications, subscriptions, administration TO talentra_app, talentra_readonly;
GRANT SELECT ON
    administration.user_account,
    profile.candidate,
    profile.candidate_skill,
    profile.candidate_skill_partitioned,
    jobs_applications.application,
    jobs_applications.application_partitioned,
    subscriptions.wallet,
    subscriptions.wallet_ledger,
    subscriptions.wallet_ledger_partitioned,
    administration.audit_log,
    administration.audit_log_partitioned
TO talentra_app, talentra_readonly;
GRANT INSERT, UPDATE, DELETE ON
    profile.candidate,
    profile.candidate_skill,
    profile.candidate_skill_partitioned,
    jobs_applications.application,
    jobs_applications.application_partitioned
TO talentra_app;

-- Wallets: the application may open one, always with a zero balance. Balances
-- change only through subscriptions.fn_post_wallet_entry.
REVOKE INSERT, UPDATE, DELETE ON subscriptions.wallet FROM talentra_app;
GRANT INSERT (organisation_id, user_account_id, currency_code, created_by, updated_by)
    ON subscriptions.wallet TO talentra_app;

-- Candidate profile: owner or super admin.
ALTER TABLE profile.candidate ENABLE ROW LEVEL SECURITY;
ALTER TABLE profile.candidate FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS candidate_access_policy ON profile.candidate;
CREATE POLICY candidate_access_policy ON profile.candidate
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR user_account_id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR user_account_id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    );

-- Candidate skills: same owner/super-admin boundary.
ALTER TABLE profile.candidate_skill ENABLE ROW LEVEL SECURITY;
ALTER TABLE profile.candidate_skill FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS candidate_skill_access_policy ON profile.candidate_skill;
CREATE POLICY candidate_skill_access_policy ON profile.candidate_skill
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = candidate_skill.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = candidate_skill.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    );

-- Applications: candidate owner, the job's hiring team, or super admin.
CREATE OR REPLACE FUNCTION public.fn_can_manage_job_application(p_job_posting_id BIGINT)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT
        current_setting('talentra.app_persona', true)
            IN ('RECRUITER', 'EMPLOYER_ADMIN', 'HIRING_MANAGER')
        AND EXISTS (
            SELECT 1
            FROM jobs_applications.job_posting jp
            JOIN organisation.organisation_member om
              ON om.organisation_id = jp.organisation_id
            WHERE jp.id = p_job_posting_id
              AND om.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
              AND om.is_active
              AND om.unassigned_at IS NULL
        );
$$;
REVOKE ALL ON FUNCTION public.fn_can_manage_job_application(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.fn_can_manage_job_application(BIGINT)
    TO talentra_app, talentra_readonly;

ALTER TABLE jobs_applications.application ENABLE ROW LEVEL SECURITY;
ALTER TABLE jobs_applications.application FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS application_access_policy ON jobs_applications.application;
DROP POLICY IF EXISTS application_select_policy ON jobs_applications.application;
CREATE POLICY application_select_policy ON jobs_applications.application
    FOR SELECT
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
        OR public.fn_can_manage_job_application(application.job_posting_id)
    );
DROP POLICY IF EXISTS application_insert_policy ON jobs_applications.application;
CREATE POLICY application_insert_policy ON jobs_applications.application
    FOR INSERT
    TO talentra_app
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    );
-- With no WITH CHECK clause, the USING condition also applies to the new row.
DROP POLICY IF EXISTS application_update_policy ON jobs_applications.application;
CREATE POLICY application_update_policy ON jobs_applications.application
    FOR UPDATE
    TO talentra_app
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
        OR public.fn_can_manage_job_application(application.job_posting_id)
    );
DROP POLICY IF EXISTS application_delete_policy ON jobs_applications.application;
CREATE POLICY application_delete_policy ON jobs_applications.application
    FOR DELETE
    TO talentra_app
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    );

-- The hiring team may move an application through its statuses, not rewrite it.
CREATE OR REPLACE FUNCTION jobs_applications.fn_limit_hiring_team_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
DECLARE
    c_allowed CONSTANT TEXT[] := ARRAY[
        'current_status_lookup_value_id', 'last_status_changed_at', 'updated_at', 'updated_by'
    ];
BEGIN
    IF to_jsonb(NEW) - c_allowed IS DISTINCT FROM to_jsonb(OLD) - c_allowed THEN
        RAISE EXCEPTION 'The hiring team may change only the status of an application.'
            USING ERRCODE = 'insufficient_privilege';
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_application_hiring_team_update
    BEFORE UPDATE ON jobs_applications.application
    FOR EACH ROW
    WHEN (current_setting('talentra.app_persona', true)
          IN ('RECRUITER', 'EMPLOYER_ADMIN', 'HIRING_MANAGER'))
    EXECUTE FUNCTION jobs_applications.fn_limit_hiring_team_update();

-- Wallet data: wallet owner or super admin.
ALTER TABLE subscriptions.wallet ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscriptions.wallet FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS wallet_access_policy ON subscriptions.wallet;
CREATE POLICY wallet_access_policy ON subscriptions.wallet
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR user_account_id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        OR (
            organisation_id IS NOT NULL
            AND organisation_id =
                NULLIF(current_setting('talentra.app_organisation_id', true), '')::bigint
        )
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR user_account_id = NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        OR (
            organisation_id IS NOT NULL
            AND organisation_id =
                NULLIF(current_setting('talentra.app_organisation_id', true), '')::bigint
        )
    );

ALTER TABLE subscriptions.wallet_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscriptions.wallet_ledger FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS wallet_ledger_access_policy ON subscriptions.wallet_ledger;
CREATE POLICY wallet_ledger_access_policy ON subscriptions.wallet_ledger
    FOR SELECT
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM subscriptions.wallet w
            WHERE w.id = wallet_ledger.wallet_id
              AND (
                  w.user_account_id =
                      NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
                  OR w.organisation_id =
                      NULLIF(current_setting('talentra.app_organisation_id', true), '')::bigint
              )
        )
    );

-- Both tables force RLS, so the owner that fn_post_wallet_entry runs as needs policies.
DROP POLICY IF EXISTS wallet_owner_policy ON subscriptions.wallet;
CREATE POLICY wallet_owner_policy ON subscriptions.wallet
    FOR ALL TO CURRENT_USER USING (TRUE) WITH CHECK (TRUE);
DROP POLICY IF EXISTS wallet_ledger_owner_policy ON subscriptions.wallet_ledger;
CREATE POLICY wallet_ledger_owner_policy ON subscriptions.wallet_ledger
    FOR ALL TO CURRENT_USER USING (TRUE) WITH CHECK (TRUE);

-- The only way the application changes a balance: one ledger entry and the matching
-- balance, under a lock on the wallet. Owners may spend ('D'); only a super admin,
-- such as the payment service, may add ('C').
CREATE OR REPLACE FUNCTION subscriptions.fn_post_wallet_entry(
    p_wallet_id BIGINT,
    p_entry_type_code TEXT,
    p_direction TEXT,
    p_amount NUMERIC,
    p_reference_type TEXT DEFAULT NULL,
    p_reference_id BIGINT DEFAULT NULL,
    p_description TEXT DEFAULT NULL,
    p_reversal_of_ledger_id BIGINT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_user    BIGINT := NULLIF(current_setting('talentra.app_user_id', TRUE), '')::BIGINT;
    v_org     BIGINT := NULLIF(current_setting('talentra.app_organisation_id', TRUE), '')::BIGINT;
    v_admin   BOOLEAN := COALESCE(current_setting('talentra.app_persona', TRUE), '') = 'SUPER_ADMIN';
    v_amount  NUMERIC(14,2) := p_amount;
    v_wallet  subscriptions.wallet%ROWTYPE;
    v_type_id BIGINT;
    v_balance NUMERIC(14,2);
    v_id      BIGINT;
BEGIN
    SELECT * INTO v_wallet
    FROM subscriptions.wallet
    WHERE id = p_wallet_id AND is_active AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND OR NOT (v_admin OR (
        p_direction IS NOT DISTINCT FROM 'D'
        AND COALESCE(v_wallet.user_account_id = v_user OR v_wallet.organisation_id = v_org, FALSE)
    )) THEN
        RAISE EXCEPTION 'Not permitted to post this entry to wallet %.', p_wallet_id
            USING ERRCODE = 'insufficient_privilege';
    END IF;

    IF v_amount IS NULL OR v_amount <= 0 OR p_direction IS NULL OR p_direction NOT IN ('C', 'D') THEN
        RAISE EXCEPTION 'A wallet entry needs a positive amount and direction C or D.'
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    SELECT lv.id INTO v_type_id
    FROM master_data.lookup_value lv
    JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
    WHERE lt.code = 'WALLET_ENTRY_TYPE' AND lv.code = p_entry_type_code
      AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL;
    IF v_type_id IS NULL THEN
        RAISE EXCEPTION 'Unknown wallet entry type %.', p_entry_type_code
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    IF p_reversal_of_ledger_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM subscriptions.wallet_ledger
        WHERE id = p_reversal_of_ledger_id AND wallet_id = p_wallet_id
    ) THEN
        RAISE EXCEPTION 'Ledger entry % does not belong to wallet %.', p_reversal_of_ledger_id, p_wallet_id
            USING ERRCODE = 'invalid_parameter_value';
    END IF;

    v_balance := v_wallet.cached_balance + CASE p_direction WHEN 'C' THEN v_amount ELSE -v_amount END;
    IF v_balance < 0 THEN
        RAISE EXCEPTION 'Insufficient balance in wallet %.', p_wallet_id
            USING ERRCODE = 'check_violation';
    END IF;

    INSERT INTO subscriptions.wallet_ledger (
        wallet_id, entry_type_lookup_value_id, amount, direction, balance_after, currency_code,
        reference_type, reference_id, reversal_of_ledger_id, description, created_by, updated_by
    ) VALUES (
        p_wallet_id, v_type_id, v_amount, p_direction, v_balance, v_wallet.currency_code,
        p_reference_type, p_reference_id, p_reversal_of_ledger_id, p_description, v_user, v_user
    ) RETURNING id INTO v_id;

    UPDATE subscriptions.wallet
    SET cached_balance = v_balance, updated_by = v_user
    WHERE id = p_wallet_id;

    RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION subscriptions.fn_post_wallet_entry(BIGINT, TEXT, TEXT, NUMERIC, TEXT, BIGINT, TEXT, BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION subscriptions.fn_post_wallet_entry(BIGINT, TEXT, TEXT, NUMERIC, TEXT, BIGINT, TEXT, BIGINT) TO talentra_app;

-- Audit records: actor or super admin.
ALTER TABLE administration.audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE administration.audit_log FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS audit_log_access_policy ON administration.audit_log;
CREATE POLICY audit_log_access_policy ON administration.audit_log
    FOR SELECT
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR actor_user_account_id =
            NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    );

-- Partitioned companions use the same RLS boundary.
ALTER TABLE profile.candidate_skill_partitioned ENABLE ROW LEVEL SECURITY;
ALTER TABLE profile.candidate_skill_partitioned FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS candidate_skill_partitioned_access_policy ON profile.candidate_skill_partitioned;
CREATE POLICY candidate_skill_partitioned_access_policy ON profile.candidate_skill_partitioned
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = candidate_skill_partitioned.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = candidate_skill_partitioned.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    );

ALTER TABLE jobs_applications.application_partitioned ENABLE ROW LEVEL SECURITY;
ALTER TABLE jobs_applications.application_partitioned FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS application_partitioned_access_policy ON jobs_applications.application_partitioned;
CREATE POLICY application_partitioned_access_policy ON jobs_applications.application_partitioned
    FOR ALL
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application_partitioned.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    )
    WITH CHECK (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM profile.candidate c
            WHERE c.id = application_partitioned.candidate_id
              AND c.user_account_id =
                  NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
        )
    );

ALTER TABLE administration.audit_log_partitioned ENABLE ROW LEVEL SECURITY;
ALTER TABLE administration.audit_log_partitioned FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS audit_log_partitioned_access_policy ON administration.audit_log_partitioned;
CREATE POLICY audit_log_partitioned_access_policy ON administration.audit_log_partitioned
    FOR SELECT
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR actor_user_account_id =
            NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
    );

ALTER TABLE subscriptions.wallet_ledger_partitioned ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscriptions.wallet_ledger_partitioned FORCE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS wallet_ledger_partitioned_access_policy ON subscriptions.wallet_ledger_partitioned;
CREATE POLICY wallet_ledger_partitioned_access_policy ON subscriptions.wallet_ledger_partitioned
    FOR SELECT
    TO talentra_app, talentra_readonly
    USING (
        COALESCE(NULLIF(current_setting('talentra.app_persona', true), ''), '') = 'SUPER_ADMIN'
        OR EXISTS (
            SELECT 1
            FROM subscriptions.wallet w
            WHERE w.id = wallet_ledger_partitioned.wallet_id
              AND (
                  w.user_account_id =
                      NULLIF(current_setting('talentra.app_user_id', true), '')::bigint
                  OR w.organisation_id =
                      NULLIF(current_setting('talentra.app_organisation_id', true), '')::bigint
              )
        )
    );
