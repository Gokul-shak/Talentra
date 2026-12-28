-- =============================================================================
-- Talentra — least-privilege access for the API
-- Run after 001_api_support.sql, as a superuser such as postgres. Safe to run again.
--
-- talentra_app receives only the statements and columns the routes use, and every
-- table it writes to has row-level security. Three things have no direct access at
-- all and go through the functions in section 2, which make their own checks:
--   passwords, admin and other roles, and employer or consultant approval.
-- Wallet balances still change only through subscriptions.fn_post_wallet_entry.
-- =============================================================================
\set ON_ERROR_STOP on
BEGIN;

-- The functions below run as their owner and must see past row-level security.
DO $$
BEGIN
    IF NOT (SELECT rolsuper OR rolbypassrls FROM pg_roles WHERE rolname = current_user) THEN
        RAISE EXCEPTION 'Run this file as a superuser, or as a role with BYPASSRLS.';
    END IF;
END;
$$;

GRANT USAGE ON SCHEMA talentra_api, master_data TO talentra_app;

-- ---------------------------------------------------------------------------
-- 1. Who is asking? Looked up as the owner, never taken from the request.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION talentra_api.fn_code(p_lookup_value_id BIGINT) RETURNS TEXT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$ SELECT code FROM master_data.lookup_value WHERE id = p_lookup_value_id $$;

CREATE OR REPLACE FUNCTION talentra_api.fn_lookup(p_type TEXT, p_code TEXT) RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT lv.id FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
    WHERE lt.code = p_type AND lv.code = p_code AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_is_platform_admin() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (
        SELECT 1 FROM administration.user_role ur JOIN administration.role r ON r.id = ur.role_id
        WHERE ur.user_account_id = public.fn_app_user_id() AND r.code = 'PLATFORM_ADMIN' AND r.is_active AND r.deleted_at IS NULL
          AND ur.is_active AND (ur.expires_at IS NULL OR ur.expires_at > now()))
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_is_consultant() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (SELECT 1 FROM talentra_api.account_capability_request
                   WHERE user_account_id = public.fn_app_user_id() AND capability_code = 'CONSULTANT' AND status = 'APPROVED')
$$;

-- The organisation in the request, only if the user is an active member of it.
CREATE OR REPLACE FUNCTION talentra_api.fn_session_org() RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT organisation_id FROM organisation.organisation_member
    WHERE organisation_id = NULLIF(current_setting('talentra.app_organisation_id', TRUE), '')::BIGINT
      AND user_account_id = public.fn_app_user_id() AND is_active AND unassigned_at IS NULL
    LIMIT 1
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_is_org_admin(p_organisation_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (SELECT 1 FROM organisation.organisation_member
                   WHERE organisation_id = p_organisation_id AND user_account_id = public.fn_app_user_id()
                     AND is_primary_admin AND is_active AND unassigned_at IS NULL)
$$;

-- The person who just registered an organisation, until it has its first member.
CREATE OR REPLACE FUNCTION talentra_api.fn_is_new_org_owner(p_organisation_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (SELECT 1 FROM organisation.organisation WHERE id = p_organisation_id AND created_by = public.fn_app_user_id())
       AND NOT EXISTS (SELECT 1 FROM organisation.organisation_member WHERE organisation_id = p_organisation_id)
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_can_post(p_organisation_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (SELECT 1 FROM organisation.organisation_member
                   WHERE organisation_id = p_organisation_id AND user_account_id = public.fn_app_user_id()
                     AND (is_primary_admin OR can_post_jobs) AND is_active AND unassigned_at IS NULL)
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_can_edit_job(p_job_posting_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$ SELECT COALESCE((SELECT talentra_api.fn_can_post(organisation_id) FROM jobs_applications.job_posting WHERE id = p_job_posting_id), FALSE) $$;

CREATE OR REPLACE FUNCTION talentra_api.fn_hires_for(p_application_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT COALESCE((SELECT public.fn_can_manage_job_application(job_posting_id)
                     FROM jobs_applications.application WHERE id = p_application_id AND deleted_at IS NULL), FALSE)
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_owns_application(p_application_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (SELECT 1 FROM jobs_applications.application a JOIN profile.candidate c ON c.id = a.candidate_id
                   WHERE a.id = p_application_id AND c.user_account_id = public.fn_app_user_id())
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_owns_candidate(p_candidate_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$ SELECT EXISTS (SELECT 1 FROM profile.candidate WHERE id = p_candidate_id AND user_account_id = public.fn_app_user_id()) $$;

CREATE OR REPLACE FUNCTION talentra_api.fn_owns_worker(p_gig_worker_profile_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$ SELECT EXISTS (SELECT 1 FROM gig_marketplace.gig_worker_profile WHERE id = p_gig_worker_profile_id AND user_account_id = public.fn_app_user_id()) $$;

CREATE OR REPLACE FUNCTION talentra_api.fn_owns_gig(p_gig_request_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$ SELECT EXISTS (SELECT 1 FROM gig_marketplace.gig_request WHERE id = p_gig_request_id AND requester_user_account_id = public.fn_app_user_id()) $$;

-- These two return sets so that a policy evaluates them once per query, not once per row.
CREATE OR REPLACE FUNCTION talentra_api.fn_blocker_ids() RETURNS SETOF BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT blocker_user_account_id FROM administration.user_block
    WHERE is_active AND deleted_at IS NULL AND (expires_at IS NULL OR expires_at > now())
      AND (blocked_user_account_id = public.fn_app_user_id() OR blocked_organisation_id = talentra_api.fn_session_org())
$$;
CREATE OR REPLACE FUNCTION talentra_api.fn_applicant_ids() RETURNS SETOF BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT a.candidate_id FROM jobs_applications.application a JOIN jobs_applications.job_posting j ON j.id = a.job_posting_id
    WHERE j.organisation_id = talentra_api.fn_session_org() AND a.deleted_at IS NULL
$$;

-- ---------------------------------------------------------------------------
-- 2. Actions the API may ask for but not do directly
-- ---------------------------------------------------------------------------
-- Login. Only the sign-in routes run with the service context these two require.
CREATE OR REPLACE FUNCTION talentra_api.fn_login_lookup(p_email TEXT)
RETURNS TABLE (id BIGINT, candidate_id BIGINT, candidate_deletion_requested_at TIMESTAMPTZ, persona TEXT, account_status TEXT,
               is_email_verified BOOLEAN, password_hash TEXT, credential_id BIGINT, failed_attempt_count INTEGER, locked_until TIMESTAMPTZ)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT ua.id, c.id, c.deletion_requested_at, talentra_api.fn_code(ua.primary_role_lookup_value_id)::TEXT,
           talentra_api.fn_code(ua.account_status_lookup_value_id)::TEXT, ua.is_email_verified, uc.password_hash::TEXT, uc.id,
           uc.failed_attempt_count::INTEGER, uc.locked_until
    FROM administration.user_account ua
    JOIN administration.user_credential uc ON uc.user_account_id = ua.id AND uc.is_active
        AND uc.credential_type_lookup_value_id = talentra_api.fn_lookup('CREDENTIAL_TYPE', 'PASSWORD')
    LEFT JOIN profile.candidate c ON c.user_account_id = ua.id AND c.deleted_at IS NULL
    WHERE public.fn_app_is_super_admin() AND ua.email::TEXT = lower(p_email) AND ua.deleted_at IS NULL
    ORDER BY uc.created_at DESC LIMIT 1
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_record_password_check(p_credential_id BIGINT, p_matched BOOLEAN) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
    UPDATE administration.user_credential
    SET failed_attempt_count = CASE WHEN p_matched THEN 0 ELSE failed_attempt_count + 1 END,
        locked_until = CASE WHEN p_matched THEN NULL WHEN failed_attempt_count + 1 >= 5 THEN now() + interval '15 minutes' ELSE locked_until END
    WHERE id = p_credential_id AND public.fn_app_is_super_admin()
$$;

-- Session token hashes stay unreadable. This finds the user's own live session from its hash.
CREATE OR REPLACE FUNCTION talentra_api.fn_session_id(p_token_hash TEXT) RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT id FROM licences.user_session
    WHERE session_token_hash = p_token_hash AND user_account_id = public.fn_app_user_id()
      AND is_active AND revoked_at IS NULL AND expires_at > now()
$$;

-- Two rules that must count rows the caller cannot see.
-- Locks the worker so that two requesters cannot book the same hours at once.
CREATE OR REPLACE FUNCTION talentra_api.fn_worker_is_free(p_gig_request_id BIGINT, p_gig_worker_profile_id BIGINT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
BEGIN
    IF NOT talentra_api.fn_owns_gig(p_gig_request_id) THEN
        RAISE EXCEPTION 'Only the requester can assign this gig.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    PERFORM 1 FROM gig_marketplace.gig_worker_profile WHERE id = p_gig_worker_profile_id FOR UPDATE;
    RETURN NOT EXISTS (
        SELECT 1 FROM gig_marketplace.gig_assignment a JOIN gig_marketplace.gig_request r ON r.id = p_gig_request_id
        WHERE a.gig_worker_profile_id = p_gig_worker_profile_id AND a.deleted_at IS NULL
          AND talentra_api.fn_code(a.assignment_status_lookup_value_id) NOT IN ('COMPLETED', 'CANCELLED')
          AND a.agreed_start_at < r.end_window_at AND a.agreed_end_at > r.start_window_at);
END;
$$;
CREATE OR REPLACE FUNCTION talentra_api.fn_consultant_has_capacity(p_user_account_id BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (
        SELECT 1 FROM sourcing.consultant_openness o
        WHERE o.consultant_user_account_id = p_user_account_id AND o.is_open_to_requests
          AND (o.max_active_mandates IS NULL OR o.max_active_mandates > (
              SELECT count(*) FROM sourcing.sourcing_request r
              WHERE r.consultant_user_account_id = p_user_account_id AND r.deleted_at IS NULL
                AND r.request_status_lookup_value_id = talentra_api.fn_lookup('SOURCING_REQUEST_STATUS', 'ACCEPTED'))))
$$;

-- Registration: the first password and the starting role, for the user's own new account.
CREATE OR REPLACE FUNCTION talentra_api.fn_create_login(p_password_hash TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user    BIGINT := public.fn_app_user_id();
    v_persona TEXT;
BEGIN
    SELECT talentra_api.fn_code(primary_role_lookup_value_id) INTO v_persona FROM administration.user_account
    WHERE id = v_user AND NOT is_email_verified AND deleted_at IS NULL FOR UPDATE;
    IF v_persona IS NULL OR v_persona NOT IN ('CANDIDATE', 'CONSULTANT')
       OR EXISTS (SELECT 1 FROM administration.user_credential WHERE user_account_id = v_user) THEN
        RAISE EXCEPTION 'A login can only be created for a new account.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    INSERT INTO administration.user_credential (user_account_id, credential_type_lookup_value_id, password_hash, password_algo, password_updated_at)
    VALUES (v_user, talentra_api.fn_lookup('CREDENTIAL_TYPE', 'PASSWORD'), p_password_hash, 'bcrypt', now());
    INSERT INTO administration.user_role (user_account_id, role_id)
    SELECT v_user, id FROM administration.role WHERE code = v_persona AND deleted_at IS NULL;
    IF NOT FOUND THEN RAISE EXCEPTION 'Required role is missing: %', v_persona; END IF;
END;
$$;

-- A valid, unused token is the only way to activate an account.
CREATE OR REPLACE FUNCTION talentra_api.fn_verify_email(p_token_hash TEXT)
RETURNS TABLE (id BIGINT, candidate_id BIGINT, persona TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user BIGINT;
BEGIN
    SELECT t.user_account_id INTO v_user
    FROM talentra_api.email_verification_token t JOIN administration.user_account ua ON ua.id = t.user_account_id
    WHERE t.token_hash = p_token_hash AND t.consumed_at IS NULL AND t.expires_at > now() AND ua.deleted_at IS NULL
      AND talentra_api.fn_code(ua.account_status_lookup_value_id) = 'PENDING_VERIFICATION'
    FOR UPDATE OF t, ua;
    IF v_user IS NULL THEN RETURN; END IF;
    UPDATE administration.user_account a SET is_email_verified = TRUE, account_status_lookup_value_id = talentra_api.fn_lookup('ACCOUNT_STATUS', 'ACTIVE')
    WHERE a.id = v_user;
    UPDATE talentra_api.email_verification_token t SET consumed_at = now() WHERE t.user_account_id = v_user AND t.consumed_at IS NULL;
    RETURN QUERY SELECT ua.id, c.id, talentra_api.fn_code(ua.primary_role_lookup_value_id)
        FROM administration.user_account ua JOIN profile.candidate c ON c.user_account_id = ua.id AND c.deleted_at IS NULL WHERE ua.id = v_user;
END;
$$;

-- The new user claims a referral that was sent to their own email address.
CREATE OR REPLACE FUNCTION talentra_api.fn_redeem_referral(p_code TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user      BIGINT := public.fn_app_user_id();
    v_candidate BIGINT := (SELECT id FROM profile.candidate WHERE user_account_id = public.fn_app_user_id() AND deleted_at IS NULL);
    v_referral  BIGINT;
BEGIN
    UPDATE profile.candidate_referral r
    SET referred_candidate_id = v_candidate, converted_at = now(), referral_status_lookup_value_id = talentra_api.fn_lookup('REFERRAL_STATUS', 'CONVERTED')
    FROM administration.user_account me
    WHERE me.id = v_user AND v_candidate IS NOT NULL AND r.referral_code = p_code AND lower(r.referred_email::TEXT) = lower(me.email::TEXT)
      AND r.referrer_user_account_id <> v_user AND r.referred_candidate_id IS NULL AND r.converted_at IS NULL
    RETURNING r.id INTO v_referral;
    IF v_referral IS NULL THEN RETURN FALSE; END IF;
    INSERT INTO notifications.referral_event (candidate_referral_id, event_type_lookup_value_id, event_metadata, created_by)
    VALUES (v_referral, talentra_api.fn_lookup('REFERRAL_EVENT_TYPE', 'CONVERTED'), jsonb_build_object('candidateId', v_candidate::TEXT), v_user);
    RETURN TRUE;
END;
$$;

-- Platform administrators decide consultant and employer requests. Nobody decides their own.
CREATE OR REPLACE FUNCTION talentra_api.fn_review_capability(p_request_id BIGINT, p_decision TEXT, p_reason TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user BIGINT;
    v_code TEXT;
BEGIN
    IF NOT talentra_api.fn_is_platform_admin() THEN
        RAISE EXCEPTION 'Platform administrator access is required.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    UPDATE talentra_api.account_capability_request
    SET status = p_decision, reviewer_user_account_id = public.fn_app_user_id(), review_reason = p_reason, reviewed_at = now()
    WHERE id = p_request_id AND status = 'PENDING' AND p_decision IN ('APPROVED', 'DECLINED') AND user_account_id <> public.fn_app_user_id()
    RETURNING user_account_id, capability_code INTO v_user, v_code;
    IF v_user IS NULL THEN RETURN FALSE; END IF;
    IF p_decision = 'APPROVED' THEN
        INSERT INTO administration.user_role (user_account_id, role_id, created_by)
        SELECT v_user, r.id, public.fn_app_user_id() FROM administration.role r
        WHERE r.code = v_code AND r.deleted_at IS NULL
          AND NOT EXISTS (SELECT 1 FROM administration.user_role ur WHERE ur.user_account_id = v_user AND ur.role_id = r.id AND ur.is_active);
    END IF;
    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION talentra_api.fn_review_organisation(p_organisation_id BIGINT, p_decision TEXT, p_reason TEXT) RETURNS BOOLEAN
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_me   BIGINT := public.fn_app_user_id();
    v_from BIGINT := talentra_api.fn_lookup('VERIFICATION_STATUS', 'PENDING');
    v_to   BIGINT := talentra_api.fn_lookup('VERIFICATION_STATUS', p_decision);
BEGIN
    IF NOT talentra_api.fn_is_platform_admin() OR public.fn_app_is_member(p_organisation_id) THEN
        RAISE EXCEPTION 'An independent platform administrator is required.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    UPDATE organisation.organisation
    SET verification_status_lookup_value_id = v_to, updated_by = v_me,
        verified_at = CASE WHEN p_decision = 'VERIFIED' THEN now() END,
        verified_by_user_account_id = CASE WHEN p_decision = 'VERIFIED' THEN v_me END
    WHERE id = p_organisation_id AND verification_status_lookup_value_id = v_from AND deleted_at IS NULL AND p_decision IN ('VERIFIED', 'REJECTED');
    IF NOT FOUND THEN RETURN FALSE; END IF;
    INSERT INTO organisation.organisation_verification_review
        (organisation_id, reviewer_user_account_id, previous_status_lookup_value_id, new_status_lookup_value_id, review_notes, created_by, updated_by)
    VALUES (p_organisation_id, v_me, v_from, v_to, p_reason, v_me, v_me);
    RETURN TRUE;
END;
$$;

-- Email addresses are shown only where the user has a reason to see them.
CREATE OR REPLACE FUNCTION talentra_api.fn_find_account_for_team(p_organisation_id BIGINT, p_email TEXT) RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT id FROM administration.user_account
    WHERE email::TEXT = lower(p_email) AND deleted_at IS NULL AND talentra_api.fn_is_org_admin(p_organisation_id)
$$;
CREATE OR REPLACE FUNCTION talentra_api.fn_team_emails(p_organisation_id BIGINT) RETURNS TABLE (id BIGINT, email TEXT)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT ua.id, ua.email::TEXT FROM organisation.organisation_member m JOIN administration.user_account ua ON ua.id = m.user_account_id
    WHERE m.organisation_id = p_organisation_id AND m.is_active AND m.unassigned_at IS NULL AND public.fn_app_is_member(p_organisation_id)
$$;
CREATE OR REPLACE FUNCTION talentra_api.fn_viewer_emails() RETURNS TABLE (id BIGINT, email TEXT)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT DISTINCT ua.id, ua.email::TEXT FROM profile.profile_view_history v
    JOIN profile.candidate c ON c.id = v.candidate_id AND c.user_account_id = public.fn_app_user_id()
    JOIN administration.user_account ua ON ua.id = v.viewer_user_account_id
$$;
CREATE OR REPLACE FUNCTION talentra_api.fn_has_blocked(p_blocker BIGINT, p_user BIGINT, p_organisation BIGINT) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT p_user IS DISTINCT FROM public.fn_app_user_id()   -- ask only about yourself
        OR EXISTS (SELECT 1 FROM administration.user_block WHERE blocker_user_account_id = p_blocker AND is_active AND deleted_at IS NULL
                     AND (expires_at IS NULL OR expires_at > now()) AND (blocked_user_account_id = p_user OR blocked_organisation_id = p_organisation))
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA talentra_api FROM PUBLIC;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA talentra_api TO talentra_app;

-- The block guards must see every block, including those the current user may not read.
DO $$
DECLARE f REGPROCEDURE;
BEGIN
    FOR f IN SELECT DISTINCT p.oid::REGPROCEDURE FROM pg_trigger t JOIN pg_proc p ON p.oid = t.tgfoid
             WHERE p.proname IN ('fn_enforce_block_on_prof_view', 'fn_enforce_block_on_sourcing') LOOP
        EXECUTE format('ALTER FUNCTION %s SECURITY DEFINER SET search_path = pg_catalog', f);
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Statements and columns
-- ---------------------------------------------------------------------------
GRANT SELECT ON ALL TABLES IN SCHEMA master_data TO talentra_app;   -- reference data, nothing personal

GRANT SELECT ON administration.role, administration.user_role,
    organisation.organisation_location,
    profile.candidate_contact, profile.candidate_resume, profile.candidate_education, profile.candidate_experience,
    profile.candidate_bookmark, profile.candidate_referral, profile.profile_shortlist, profile.profile_view_history,
    jobs_applications.job_posting, jobs_applications.job_work_type, jobs_applications.job_location, jobs_applications.job_required_skill,
    jobs_applications.job_recruiter_assignment, jobs_applications.application_status_history, jobs_applications.application_shortlist,
    jobs_applications.application_outcome, jobs_applications.job_offer, jobs_applications.interview, jobs_applications.interview_panelist,
    gig_marketplace.gig_service_offering, gig_marketplace.gig_request_skill, gig_marketplace.gig_worker_availability,
    gig_marketplace.gig_rating, gig_marketplace.gig_preference_list,
    licences.session_revocation_event, sourcing.consultant_openness, sourcing.sourcing_request_response,
    notifications.faq_entry, notifications.community_post, notifications.community_reaction, notifications.referral_event,
    talentra_api.account_capability_request
TO talentra_app;

-- Accounts and sessions
GRANT INSERT (email, phone_e164, primary_role_lookup_value_id, account_status_lookup_value_id, is_email_verified) ON administration.user_account TO talentra_app;
GRANT UPDATE (last_login_at, updated_by) ON administration.user_account TO talentra_app;
GRANT INSERT (user_account_id, token_hash, expires_at) ON talentra_api.email_verification_token TO talentra_app;
GRANT INSERT (user_account_id, capability_code, evidence_summary) ON talentra_api.account_capability_request TO talentra_app;
GRANT INSERT (user_account_id, consent_type_lookup_value_id, policy_version, is_granted, source_channel_lookup_value_id),
      UPDATE (is_granted, withdrawn_at, updated_at) ON administration.consent_record TO talentra_app;
GRANT INSERT (blocker_user_account_id, blocked_user_account_id, blocked_organisation_id, block_scope_lookup_value_id, reason, expires_at, created_by)
    ON administration.user_block TO talentra_app;
GRANT INSERT (actor_user_account_id, action_lookup_value_id, target_schema_name, target_table_name, target_record_id, after_snapshot)
    ON administration.audit_log TO talentra_app;
GRANT INSERT (user_account_id, session_token_hash, expires_at, user_agent, created_by),
      UPDATE (is_active, revoked_at, revoked_by_user_account_id, revocation_reason_lookup_value_id, updated_by) ON licences.user_session TO talentra_app;
GRANT INSERT (user_session_id, revoked_by_user_account_id, revocation_reason_lookup_value_id, notes, created_by) ON licences.session_revocation_event TO talentra_app;
GRANT INSERT (user_account_id, attempted_email, user_session_id, attempt_result_lookup_value_id, user_agent, created_by) ON licences.login_history TO talentra_app;

-- Profile
GRANT INSERT (candidate_id, contact_type_lookup_value_id, contact_value, is_primary) ON profile.candidate_contact TO talentra_app;
GRANT INSERT (candidate_id, target_entity_type, target_entity_id, created_by), UPDATE (deleted_at, updated_by) ON profile.candidate_bookmark TO talentra_app;
GRANT INSERT (referrer_user_account_id, referred_email, referral_code, referral_status_lookup_value_id) ON profile.candidate_referral TO talentra_app;
GRANT INSERT (organisation_id, candidate_id, shortlist_name, created_by_user_account_id, notes, created_by), UPDATE (notes, updated_by) ON profile.profile_shortlist TO talentra_app;
GRANT INSERT (candidate_id, viewer_user_account_id, viewer_organisation_id, view_source_lookup_value_id, created_by) ON profile.profile_view_history TO talentra_app;

-- Organisations and hiring. Verification status has no UPDATE grant: see fn_review_organisation.
GRANT INSERT (legal_name, display_name, organisation_type_lookup_value_id, industry_id, website_url, verification_status_lookup_value_id, account_status_lookup_value_id, created_by),
      UPDATE (parent_organisation_id, updated_by) ON organisation.organisation TO talentra_app;
GRANT INSERT (organisation_id, location_type_lookup_value_id, address_line_1, city_id, postal_code, is_primary, created_by) ON organisation.organisation_location TO talentra_app;
GRANT INSERT (organisation_id, user_account_id, member_role_lookup_value_id, is_primary_admin, can_post_jobs, can_manage_billing, created_by),
      UPDATE (is_active, unassigned_at, can_post_jobs, can_manage_billing, member_role_lookup_value_id, updated_by) ON organisation.organisation_member TO talentra_app;
GRANT INSERT (organisation_id, hiring_manager_user_account_id, job_role_id, industry_id, employment_type_id, primary_city_id, title, reference_code, summary, description,
              responsibilities, vacancy_count, min_experience_months, max_experience_months, min_salary_amount, max_salary_amount, salary_currency, is_salary_disclosed,
              is_open_to_consultants, publishing_status_lookup_value_id, application_deadline, created_by),
      UPDATE (publishing_status_lookup_value_id, published_at, closed_at, updated_by) ON jobs_applications.job_posting TO talentra_app;
GRANT INSERT (job_posting_id, work_type_id, is_primary, created_by) ON jobs_applications.job_work_type TO talentra_app;
GRANT INSERT (job_posting_id, city_id, is_primary, created_by) ON jobs_applications.job_location TO talentra_app;
GRANT INSERT (job_posting_id, skill_id, requirement_level_lookup_value_id, created_by) ON jobs_applications.job_required_skill TO talentra_app;
GRANT INSERT (job_posting_id, organisation_id, organisation_member_id, is_lead_recruiter, created_by), UPDATE (is_lead_recruiter, updated_by) ON jobs_applications.job_recruiter_assignment TO talentra_app;
GRANT INSERT (application_id, from_status_lookup_value_id, to_status_lookup_value_id, changed_by_user_account_id, change_reason, created_by) ON jobs_applications.application_status_history TO talentra_app;
GRANT INSERT (application_id, job_posting_id, shortlisted_by_user_account_id, shortlist_stage_lookup_value_id, rank_order, notes, created_by),
      UPDATE (rank_order, notes, updated_by) ON jobs_applications.application_shortlist TO talentra_app;
GRANT INSERT (application_id, outcome_type_lookup_value_id, detailed_notes, actual_joining_date, recorded_by_user_account_id, created_by) ON jobs_applications.application_outcome TO talentra_app;
GRANT INSERT (application_id, offer_version, offered_salary_amount, offered_salary_currency, variable_pay_amount, offered_joining_date, offer_expiry_at, offer_status_lookup_value_id, issued_at, created_by),
      UPDATE (offer_status_lookup_value_id, responded_at, updated_by) ON jobs_applications.job_offer TO talentra_app;
GRANT INSERT (application_id, round_number, interview_type_lookup_value_id, interview_status_lookup_value_id, scheduled_start_at, scheduled_end_at, meeting_link_or_location, created_by) ON jobs_applications.interview TO talentra_app;
GRANT INSERT (interview_id, user_account_id, role_in_panel_lookup_value_id, created_by) ON jobs_applications.interview_panelist TO talentra_app;

-- Gigs
GRANT INSERT (user_account_id, display_title, bio, base_city_id, default_hourly_rate, currency_code, availability_status_lookup_value_id, created_by),
      UPDATE (display_title, bio, base_city_id, default_hourly_rate, currency_code, updated_by) ON gig_marketplace.gig_worker_profile TO talentra_app;
GRANT INSERT (gig_worker_profile_id, skill_id, title, description, rate_type_lookup_value_id, charge_rate_amount, currency_code, estimated_duration_hours, created_by) ON gig_marketplace.gig_service_offering TO talentra_app;
GRANT INSERT (requester_user_account_id, title, description, work_type_id, city_id, start_window_at, end_window_at, pricing_model_lookup_value_id, budget_min_amount, budget_max_amount, currency_code, status_lookup_value_id, created_by),
      UPDATE (status_lookup_value_id, updated_by) ON gig_marketplace.gig_request TO talentra_app;
GRANT INSERT (gig_request_id, skill_id, created_by) ON gig_marketplace.gig_request_skill TO talentra_app;
GRANT INSERT (gig_request_id, gig_worker_profile_id, proposed_rate_amount, currency_code, proposal_note, status_lookup_value_id, created_by),
      UPDATE (status_lookup_value_id, updated_by) ON gig_marketplace.gig_application TO talentra_app;
GRANT INSERT (gig_request_id, gig_application_id, gig_worker_profile_id, agreed_rate_amount, currency_code, agreed_start_at, agreed_end_at, assignment_status_lookup_value_id, created_by) ON gig_marketplace.gig_assignment TO talentra_app;
GRANT INSERT (gig_worker_profile_id, available_from, available_until, availability_type_lookup_value_id, notes, created_by) ON gig_marketplace.gig_worker_availability TO talentra_app;
GRANT INSERT (gig_assignment_id, rater_user_account_id, ratee_user_account_id, score, review_comment, created_by) ON gig_marketplace.gig_rating TO talentra_app;
GRANT INSERT (owner_user_account_id, gig_worker_profile_id, list_type_lookup_value_id, reason, is_active, created_by),
      UPDATE (list_type_lookup_value_id, reason, is_active, updated_by) ON gig_marketplace.gig_preference_list TO talentra_app;

-- Sourcing
GRANT INSERT (consultant_user_account_id, is_open_to_requests, max_active_mandates, notes, created_by),
      UPDATE (is_open_to_requests, max_active_mandates, notes, updated_status_at, updated_by) ON sourcing.consultant_openness TO talentra_app;
GRANT INSERT (organisation_id, job_posting_id, requested_by_user_account_id, consultant_user_account_id, request_status_lookup_value_id, commission_terms_summary, target_submission_count, expires_at, created_by),
      UPDATE (consultant_user_account_id, request_status_lookup_value_id, responded_at, decline_reason, updated_by) ON sourcing.sourcing_request TO talentra_app;
GRANT INSERT (sourcing_request_id, consultant_user_account_id, response_status_lookup_value_id, response_notes, responded_at, created_by) ON sourcing.sourcing_request_response TO talentra_app;
GRANT INSERT (sourcing_request_id, job_posting_id, candidate_id, submitted_by_user_account_id, shortlist_status_lookup_value_id, consultant_notes, created_by) ON sourcing.sourcing_shortlist TO talentra_app;

-- Notifications and community
GRANT INSERT (user_account_id, notification_type_lookup_value_id, channel_lookup_value_id, is_enabled, digest_frequency_lookup_value_id, created_by),
      UPDATE (is_enabled, digest_frequency_lookup_value_id, updated_by) ON notifications.user_notification_preference TO talentra_app;
GRANT INSERT (user_account_id, preferred_ui_language_id, show_profile_to_recruiters, show_salary_expectation, allow_consultant_outreach, allow_gig_invitations, searchable_by_name, created_by),
      UPDATE (preferred_ui_language_id, show_profile_to_recruiters, show_salary_expectation, allow_consultant_outreach, allow_gig_invitations, searchable_by_name, updated_by) ON notifications.user_privacy_setting TO talentra_app;
GRANT INSERT (candidate_id, alert_name, city_id, work_type_id, employment_type_id, keywords, min_salary_amount, salary_currency, frequency_lookup_value_id, created_by) ON notifications.job_alert_preference TO talentra_app;
GRANT INSERT (reporter_user_account_id, category_lookup_value_id, priority_lookup_value_id, status_lookup_value_id, subject, description, created_by) ON notifications.support_ticket TO talentra_app;
GRANT INSERT (author_user_account_id, post_type_lookup_value_id, title, body, moderation_status_lookup_value_id, created_by) ON notifications.community_post TO talentra_app;
GRANT INSERT (community_post_id, user_account_id, reaction_type_lookup_value_id), UPDATE (reacted_at) ON notifications.community_reaction TO talentra_app;
GRANT INSERT (candidate_referral_id, event_type_lookup_value_id, event_metadata, created_by) ON notifications.referral_event TO talentra_app;

-- ---------------------------------------------------------------------------
-- 4. Rows. Policies add to the read policies in database/rls_policies*.sql.
--    A super-admin context, used only by the sign-in routes, passes every rule.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS candidate_recruiter_read_policy ON profile.candidate;  -- from the first version of 001
DO $$
DECLARE
    p     RECORD;
    c_me  CONSTANT TEXT := 'public.fn_app_user_id()';
    v_sql TEXT;
BEGIN
    FOR p IN
        SELECT table_name, command, replace(rule, '$me', c_me) AS rule, replace(new_rule, '$me', c_me) AS new_rule FROM (VALUES
            -- table, statement, which rows, which new rows (when different)
            ('administration.user_role', 'SELECT', 'user_account_id = $me', NULL),
            ('administration.user_account', 'SELECT', '(SELECT talentra_api.fn_is_platform_admin())', NULL),
            ('talentra_api.email_verification_token', 'INSERT', 'user_account_id = $me', NULL),
            ('talentra_api.account_capability_request', 'SELECT', 'user_account_id = $me OR (SELECT talentra_api.fn_is_platform_admin())', NULL),
            ('talentra_api.account_capability_request', 'INSERT', 'user_account_id = $me AND status = ''PENDING''', NULL),
            ('administration.consent_record', 'INSERT', 'user_account_id = $me', NULL),
            ('administration.consent_record', 'UPDATE', 'user_account_id = $me', NULL),
            ('administration.user_block', 'INSERT', 'blocker_user_account_id = $me', NULL),
            ('licences.user_session', 'INSERT', 'user_account_id = $me', NULL),
            ('licences.user_session', 'UPDATE', 'user_account_id = $me', NULL),
            ('licences.session_revocation_event', 'SELECT', 'EXISTS (SELECT 1 FROM licences.user_session s WHERE s.id = user_session_id)', NULL),
            ('licences.session_revocation_event', 'INSERT', 'revoked_by_user_account_id = $me AND EXISTS (SELECT 1 FROM licences.user_session s WHERE s.id = user_session_id)', NULL),
            ('licences.login_history', 'INSERT', 'user_account_id = $me', NULL),

            -- A candidate is visible to a hiring team that they applied to, or that may find them in search.
            ('profile.candidate', 'SELECT',
             'id IN (SELECT talentra_api.fn_applicant_ids())
              OR (SELECT talentra_api.fn_is_platform_admin())
              OR (((SELECT talentra_api.fn_session_org()) IS NOT NULL OR (SELECT talentra_api.fn_is_consultant()))
                  AND profile_visibility_lookup_value_id IN (SELECT lv.id FROM master_data.lookup_value lv WHERE lv.code IN (''PUBLIC'', ''RECRUITERS_ONLY''))
                  AND EXISTS (SELECT 1 FROM notifications.user_privacy_setting s WHERE s.user_account_id = candidate.user_account_id AND s.show_profile_to_recruiters
                              AND CASE WHEN (SELECT talentra_api.fn_session_org()) IS NOT NULL THEN s.searchable_by_name ELSE s.allow_consultant_outreach END)
                  AND user_account_id NOT IN (SELECT talentra_api.fn_blocker_ids()))', NULL),
            ('notifications.user_privacy_setting', 'SELECT', 'show_profile_to_recruiters AND ((SELECT talentra_api.fn_session_org()) IS NOT NULL OR (SELECT talentra_api.fn_is_consultant()))', NULL),
            ('notifications.user_privacy_setting', 'INSERT', 'user_account_id = $me', NULL),
            ('notifications.user_privacy_setting', 'UPDATE', 'user_account_id = $me', NULL),
            ('profile.candidate_skill', 'SELECT', 'EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id)', NULL),
            ('profile.candidate_education', 'SELECT', 'EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id)', NULL),
            ('profile.candidate_experience', 'SELECT', 'EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id)', NULL),
            ('profile.candidate_resume', 'SELECT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_contact', 'SELECT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_contact', 'INSERT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_bookmark', 'SELECT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_bookmark', 'INSERT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_bookmark', 'UPDATE', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.candidate_referral', 'SELECT', 'referrer_user_account_id = $me', NULL),
            ('profile.candidate_referral', 'INSERT', 'referrer_user_account_id = $me', NULL),
            ('notifications.referral_event', 'SELECT', 'EXISTS (SELECT 1 FROM profile.candidate_referral r WHERE r.id = candidate_referral_id)', NULL),
            ('notifications.referral_event', 'INSERT', 'EXISTS (SELECT 1 FROM profile.candidate_referral r WHERE r.id = candidate_referral_id)', NULL),
            ('profile.profile_shortlist', 'SELECT', 'public.fn_app_is_member(organisation_id)', NULL),
            ('profile.profile_shortlist', 'INSERT', 'created_by_user_account_id = $me AND public.fn_app_is_member(organisation_id) AND EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id)', NULL),
            ('profile.profile_shortlist', 'UPDATE', 'public.fn_app_is_member(organisation_id)', NULL),
            ('profile.profile_view_history', 'SELECT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('profile.profile_view_history', 'INSERT', 'viewer_user_account_id = $me AND public.fn_app_is_member(viewer_organisation_id) AND EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id)', NULL),

            ('organisation.organisation', 'INSERT', 'created_by = $me AND talentra_api.fn_code(verification_status_lookup_value_id) = ''PENDING''', NULL),
            ('organisation.organisation', 'UPDATE', 'talentra_api.fn_is_org_admin(id)', NULL),
            ('organisation.organisation_location', 'SELECT', 'public.fn_app_is_member(organisation_id)', NULL),
            ('organisation.organisation_location', 'INSERT', 'talentra_api.fn_is_org_admin(organisation_id) OR talentra_api.fn_is_new_org_owner(organisation_id)', NULL),
            ('organisation.organisation_member', 'SELECT', '(SELECT talentra_api.fn_is_platform_admin())', NULL),
            ('organisation.organisation_member', 'INSERT', '(talentra_api.fn_is_org_admin(organisation_id) AND NOT is_primary_admin) OR (user_account_id = $me AND talentra_api.fn_is_new_org_owner(organisation_id))', NULL),
            ('organisation.organisation_member', 'UPDATE', 'talentra_api.fn_is_org_admin(organisation_id) AND NOT is_primary_admin', NULL),

            ('jobs_applications.job_posting', 'SELECT', '(deleted_at IS NULL AND publishing_status_lookup_value_id IS DISTINCT FROM (SELECT talentra_api.fn_lookup(''PUBLISHING_STATUS'', ''DRAFT''))) OR public.fn_app_is_member(organisation_id)', NULL),
            ('jobs_applications.job_posting', 'INSERT', 'created_by = $me AND talentra_api.fn_can_post(organisation_id)', NULL),
            ('jobs_applications.job_posting', 'UPDATE', 'talentra_api.fn_can_post(organisation_id)', NULL),
            ('jobs_applications.job_work_type', 'SELECT', 'EXISTS (SELECT 1 FROM jobs_applications.job_posting j WHERE j.id = job_posting_id)', NULL),
            ('jobs_applications.job_work_type', 'INSERT', 'talentra_api.fn_can_edit_job(job_posting_id)', NULL),
            ('jobs_applications.job_location', 'SELECT', 'EXISTS (SELECT 1 FROM jobs_applications.job_posting j WHERE j.id = job_posting_id)', NULL),
            ('jobs_applications.job_location', 'INSERT', 'talentra_api.fn_can_edit_job(job_posting_id)', NULL),
            ('jobs_applications.job_required_skill', 'SELECT', 'EXISTS (SELECT 1 FROM jobs_applications.job_posting j WHERE j.id = job_posting_id)', NULL),
            ('jobs_applications.job_required_skill', 'INSERT', 'talentra_api.fn_can_edit_job(job_posting_id)', NULL),
            ('jobs_applications.job_recruiter_assignment', 'SELECT', 'public.fn_app_is_member(organisation_id)', NULL),
            ('jobs_applications.job_recruiter_assignment', 'INSERT', 'talentra_api.fn_can_edit_job(job_posting_id) AND talentra_api.fn_can_post(organisation_id)', NULL),
            ('jobs_applications.job_recruiter_assignment', 'UPDATE', 'talentra_api.fn_can_edit_job(job_posting_id)', NULL),

            ('jobs_applications.application_status_history', 'SELECT', 'talentra_api.fn_owns_application(application_id) OR talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.application_status_history', 'INSERT', 'changed_by_user_account_id = $me AND (talentra_api.fn_owns_application(application_id) OR talentra_api.fn_hires_for(application_id))', NULL),
            ('jobs_applications.application_shortlist', 'SELECT', 'talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.application_shortlist', 'INSERT', 'shortlisted_by_user_account_id = $me AND talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.application_shortlist', 'UPDATE', 'talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.application_outcome', 'SELECT', 'talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.application_outcome', 'INSERT', 'recorded_by_user_account_id = $me AND talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.job_offer', 'SELECT', 'talentra_api.fn_owns_application(application_id) OR talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.job_offer', 'INSERT', 'talentra_api.fn_code(offer_status_lookup_value_id) = ''EXTENDED'' AND talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.job_offer', 'UPDATE', 'talentra_api.fn_owns_application(application_id)', NULL),   -- only the candidate answers an offer
            ('jobs_applications.interview', 'SELECT', 'talentra_api.fn_owns_application(application_id) OR talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.interview', 'INSERT', 'talentra_api.fn_hires_for(application_id)', NULL),
            ('jobs_applications.interview_panelist', 'SELECT', 'EXISTS (SELECT 1 FROM jobs_applications.interview i WHERE i.id = interview_id AND talentra_api.fn_hires_for(i.application_id))', NULL),
            ('jobs_applications.interview_panelist', 'INSERT', 'EXISTS (SELECT 1 FROM jobs_applications.interview i WHERE i.id = interview_id AND talentra_api.fn_hires_for(i.application_id))', NULL),

            ('gig_marketplace.gig_worker_profile', 'INSERT', 'user_account_id = $me', NULL),
            ('gig_marketplace.gig_worker_profile', 'UPDATE', 'user_account_id = $me', NULL),
            ('gig_marketplace.gig_service_offering', 'SELECT', '(is_active AND deleted_at IS NULL) OR talentra_api.fn_owns_worker(gig_worker_profile_id)', NULL),
            ('gig_marketplace.gig_service_offering', 'INSERT', 'talentra_api.fn_owns_worker(gig_worker_profile_id)', NULL),
            ('gig_marketplace.gig_request', 'INSERT', 'requester_user_account_id = $me', NULL),
            ('gig_marketplace.gig_request', 'UPDATE', 'requester_user_account_id = $me', NULL),
            ('gig_marketplace.gig_request_skill', 'SELECT', 'TRUE', NULL),
            ('gig_marketplace.gig_request_skill', 'INSERT', 'talentra_api.fn_owns_gig(gig_request_id)', NULL),
            ('gig_marketplace.gig_application', 'INSERT', 'talentra_api.fn_owns_worker(gig_worker_profile_id) AND talentra_api.fn_code(status_lookup_value_id) = ''SUBMITTED''', NULL),
            ('gig_marketplace.gig_application', 'UPDATE', 'talentra_api.fn_owns_gig(gig_request_id)', NULL),
            ('gig_marketplace.gig_assignment', 'INSERT', 'talentra_api.fn_owns_gig(gig_request_id)', NULL),
            ('gig_marketplace.gig_worker_availability', 'SELECT', 'talentra_api.fn_owns_worker(gig_worker_profile_id)', NULL),
            ('gig_marketplace.gig_worker_availability', 'INSERT', 'talentra_api.fn_owns_worker(gig_worker_profile_id)', NULL),
            ('gig_marketplace.gig_rating', 'SELECT', 'TRUE', NULL),
            ('gig_marketplace.gig_rating', 'INSERT', 'rater_user_account_id = $me AND ratee_user_account_id <> $me AND EXISTS (SELECT 1 FROM gig_marketplace.gig_assignment a WHERE a.id = gig_assignment_id AND a.completed_at IS NOT NULL AND talentra_api.fn_owns_gig(a.gig_request_id))', NULL),
            ('gig_marketplace.gig_preference_list', 'SELECT', 'owner_user_account_id = $me', NULL),
            ('gig_marketplace.gig_preference_list', 'INSERT', 'owner_user_account_id = $me', NULL),
            ('gig_marketplace.gig_preference_list', 'UPDATE', 'owner_user_account_id = $me', NULL),

            ('sourcing.consultant_openness', 'SELECT', 'consultant_user_account_id = $me OR is_open_to_requests', NULL),
            ('sourcing.consultant_openness', 'INSERT', 'consultant_user_account_id = $me AND talentra_api.fn_is_consultant()', NULL),
            ('sourcing.consultant_openness', 'UPDATE', 'consultant_user_account_id = $me', NULL),
            ('sourcing.sourcing_request', 'SELECT', 'consultant_user_account_id IS NULL AND (SELECT talentra_api.fn_is_consultant())', NULL),
            ('sourcing.sourcing_request', 'INSERT', 'requested_by_user_account_id = $me AND talentra_api.fn_can_post(organisation_id) AND talentra_api.fn_can_edit_job(job_posting_id)', NULL),
            ('sourcing.sourcing_request', 'UPDATE', '(consultant_user_account_id = $me OR consultant_user_account_id IS NULL) AND (SELECT talentra_api.fn_is_consultant())', 'consultant_user_account_id = $me'),
            ('sourcing.sourcing_request_response', 'SELECT', 'consultant_user_account_id = $me', NULL),
            ('sourcing.sourcing_request_response', 'INSERT', 'consultant_user_account_id = $me AND EXISTS (SELECT 1 FROM sourcing.sourcing_request r WHERE r.id = sourcing_request_id AND r.consultant_user_account_id = $me)', NULL),
            ('sourcing.sourcing_shortlist', 'INSERT', 'submitted_by_user_account_id = $me AND EXISTS (SELECT 1 FROM sourcing.sourcing_request r WHERE r.id = sourcing_request_id AND r.consultant_user_account_id = $me AND r.job_posting_id = sourcing_shortlist.job_posting_id)', NULL),

            ('notifications.user_notification_preference', 'INSERT', 'user_account_id = $me', NULL),
            ('notifications.user_notification_preference', 'UPDATE', 'user_account_id = $me', NULL),
            ('notifications.job_alert_preference', 'INSERT', 'talentra_api.fn_owns_candidate(candidate_id)', NULL),
            ('notifications.support_ticket', 'INSERT', 'reporter_user_account_id = $me', NULL),
            ('notifications.faq_entry', 'SELECT', 'is_published AND deleted_at IS NULL', NULL),
            ('notifications.community_post', 'SELECT', 'deleted_at IS NULL AND (author_user_account_id = $me OR moderation_status_lookup_value_id = (SELECT talentra_api.fn_lookup(''MODERATION_STATUS'', ''APPROVED'')))', NULL),
            ('notifications.community_post', 'INSERT', 'author_user_account_id = $me AND talentra_api.fn_code(moderation_status_lookup_value_id) = ''PENDING''', NULL),
            ('notifications.community_reaction', 'SELECT', 'TRUE', NULL),
            ('notifications.community_reaction', 'INSERT', 'user_account_id = $me AND EXISTS (SELECT 1 FROM notifications.community_post p WHERE p.id = community_post_id)', NULL),
            ('notifications.community_reaction', 'UPDATE', 'user_account_id = $me', NULL)
        ) AS v(table_name, command, rule, new_rule)
    LOOP
        EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY', p.table_name);
        EXECUTE format('DROP POLICY IF EXISTS %I ON %s', 'api_' || lower(p.command) || '_policy', p.table_name);
        v_sql := format('CREATE POLICY %I ON %s FOR %s TO talentra_app', 'api_' || lower(p.command) || '_policy', p.table_name, p.command);
        IF p.command <> 'INSERT' THEN v_sql := v_sql || format(' USING (public.fn_app_is_super_admin() OR (%s))', p.rule); END IF;
        IF p.command <> 'SELECT' THEN v_sql := v_sql || format(' WITH CHECK (public.fn_app_is_super_admin() OR (%s))', COALESCE(p.new_rule, p.rule)); END IF;
        EXECUTE v_sql;
    END LOOP;
END;
$$;

COMMIT;
