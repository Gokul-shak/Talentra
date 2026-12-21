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
    jobs_applications.application_partitioned,
    subscriptions.wallet
TO talentra_app;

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

-- Applications: candidate owner or super admin.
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
CREATE POLICY application_access_policy ON jobs_applications.application
    FOR ALL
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
    )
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
