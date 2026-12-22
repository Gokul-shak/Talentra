-- =============================================================================
-- Talentra — rls_policies_modules.sql
-- Purpose : Read access for the application roles in the modules that
--           rls_policies.sql does not cover (docket section 3, backlog B79).
-- Run after rls_policies.sql. Idempotent.
--
-- Read only: these tables have no INSERT, UPDATE or DELETE grant for talentra_app.
-- administration.user_credential has no grant at all.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.fn_app_user_id()
RETURNS BIGINT LANGUAGE sql STABLE
AS $$ SELECT NULLIF(current_setting('talentra.app_user_id', TRUE), '')::BIGINT $$;

CREATE OR REPLACE FUNCTION public.fn_app_is_super_admin()
RETURNS BOOLEAN LANGUAGE sql STABLE
AS $$ SELECT COALESCE(current_setting('talentra.app_persona', TRUE), '') = 'SUPER_ADMIN' $$;

-- Membership is looked up, not taken from a session setting.
CREATE OR REPLACE FUNCTION public.fn_app_is_member(p_organisation_id BIGINT, p_needs_billing BOOLEAN DEFAULT FALSE)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
    SELECT EXISTS (
        SELECT 1 FROM organisation.organisation_member om
        WHERE om.organisation_id = p_organisation_id
          AND om.user_account_id = NULLIF(current_setting('talentra.app_user_id', TRUE), '')::BIGINT
          AND om.is_active AND om.unassigned_at IS NULL
          AND (om.can_manage_billing OR NOT p_needs_billing)
    )
$$;
REVOKE ALL ON FUNCTION public.fn_app_is_member(BIGINT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.fn_app_is_member(BIGINT, BOOLEAN) TO talentra_app, talentra_readonly;

GRANT USAGE ON SCHEMA organisation, gig_marketplace, licences, sourcing, notifications TO talentra_app, talentra_readonly;

ALTER TABLE administration.user_credential ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
    p         RECORD;
    v_columns TEXT;
BEGIN
    FOR p IN
        SELECT * FROM (VALUES
            -- table, who may read a row, columns never exposed
            ('administration.consent_record', 'user_account_id = public.fn_app_user_id()', ARRAY['ip_address_hash']),
            ('administration.user_block', 'blocker_user_account_id = public.fn_app_user_id()', '{}'),

            ('organisation.organisation', 'deleted_at IS NULL', '{}'),
            ('organisation.organisation_member', 'user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id)', '{}'),
            ('organisation.organisation_registration', 'public.fn_app_is_member(organisation_id, TRUE)', ARRAY['identifier_token']),

            ('gig_marketplace.gig_worker_profile', 'deleted_at IS NULL AND (is_active OR user_account_id = public.fn_app_user_id())', '{}'),
            ('gig_marketplace.gig_request', 'deleted_at IS NULL', '{}'),
            ('gig_marketplace.gig_application',
             'EXISTS (SELECT 1 FROM gig_marketplace.gig_worker_profile w WHERE w.id = gig_worker_profile_id AND w.user_account_id = public.fn_app_user_id())
              OR EXISTS (SELECT 1 FROM gig_marketplace.gig_request r WHERE r.id = gig_request_id AND r.requester_user_account_id = public.fn_app_user_id())', '{}'),
            ('gig_marketplace.gig_assignment',
             'EXISTS (SELECT 1 FROM gig_marketplace.gig_worker_profile w WHERE w.id = gig_worker_profile_id AND w.user_account_id = public.fn_app_user_id())
              OR EXISTS (SELECT 1 FROM gig_marketplace.gig_request r WHERE r.id = gig_request_id AND r.requester_user_account_id = public.fn_app_user_id())', '{}'),
            ('gig_marketplace.gig_earning_reference',
             'EXISTS (SELECT 1 FROM gig_marketplace.gig_worker_profile w WHERE w.id = gig_worker_profile_id AND w.user_account_id = public.fn_app_user_id())', '{}'),

            ('licences.subscription_licence', 'public.fn_app_is_member(organisation_id)', '{}'),
            ('licences.licence_seat', 'user_account_id = public.fn_app_user_id()', '{}'),
            ('licences.user_device', 'user_account_id = public.fn_app_user_id()', ARRAY['device_fingerprint_hash']),
            ('licences.user_session', 'user_account_id = public.fn_app_user_id()', ARRAY['session_token_hash', 'ip_address_hash']),
            ('licences.login_history', 'user_account_id = public.fn_app_user_id()', ARRAY['ip_address_hash']),

            ('sourcing.sourcing_request', 'consultant_user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id)', '{}'),
            ('sourcing.sourcing_shortlist',
             'submitted_by_user_account_id = public.fn_app_user_id()
              OR EXISTS (SELECT 1 FROM sourcing.sourcing_request r WHERE r.id = sourcing_request_id AND public.fn_app_is_member(r.organisation_id))', '{}'),
            ('sourcing.outreach_batch', 'public.fn_app_is_member(organisation_id)', '{}'),
            ('sourcing.outreach_recipient',
             'recipient_user_account_id = public.fn_app_user_id()
              OR EXISTS (SELECT 1 FROM sourcing.outreach_batch b WHERE b.id = outreach_batch_id)', '{}'),

            ('subscriptions.subscription', 'user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id, TRUE)', '{}'),
            ('subscriptions.payment_order', 'user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id, TRUE)', '{}'),
            ('subscriptions.invoice', 'user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id, TRUE)', '{}'),
            ('subscriptions.refund', 'EXISTS (SELECT 1 FROM subscriptions.payment_order o WHERE o.id = payment_order_id)', '{}'),
            ('subscriptions.profile_download_history', 'downloaded_by_user_account_id = public.fn_app_user_id() OR public.fn_app_is_member(organisation_id)', '{}'),

            ('notifications.notification_delivery', 'recipient_user_account_id = public.fn_app_user_id()', '{}'),
            ('notifications.user_notification_preference', 'user_account_id = public.fn_app_user_id()', '{}'),
            ('notifications.user_privacy_setting', 'user_account_id = public.fn_app_user_id()', '{}'),
            ('notifications.job_alert_preference',
             'EXISTS (SELECT 1 FROM profile.candidate c WHERE c.id = candidate_id AND c.user_account_id = public.fn_app_user_id())', '{}'),
            ('notifications.support_ticket', 'reporter_user_account_id = public.fn_app_user_id()', '{}')
        ) AS v(table_name, may_read, hidden_columns)
    LOOP
        EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY', p.table_name);
        EXECUTE format('DROP POLICY IF EXISTS app_read_policy ON %s', p.table_name);
        EXECUTE format('CREATE POLICY app_read_policy ON %s FOR SELECT TO talentra_app, talentra_readonly
                        USING (public.fn_app_is_super_admin() OR (%s))', p.table_name, p.may_read);
        SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum) INTO v_columns
        FROM pg_attribute
        WHERE attrelid = p.table_name::REGCLASS AND attnum > 0 AND NOT attisdropped
          AND attname <> ALL (p.hidden_columns::TEXT[]);
        EXECUTE format('GRANT SELECT (%s) ON %s TO talentra_app, talentra_readonly', v_columns, p.table_name);
    END LOOP;
END;
$$;
