-- =============================================================================
-- Talentra — Healthy demo data (optional)
-- Moves the fictional demo data forward so that the KPI report shows a healthy platform.
-- It proves that the KPIs respond to the data. It says nothing about real performance:
-- say so wherever the resulting scores are shown.
--
--   psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/04_seed_healthy_demo.sql
--
-- Needs 02_seed_demo.sql and 03_seed_details.sql. Running it again changes nothing.
-- Without this file the demo data gives the original scores. Changes are made as new
-- events: no history, ledger or audit row is edited, and every trigger stays on.
-- Measure the result with queries/07_kpi_scorecard.sql.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_encoding = 'UTF8';

SELECT EXISTS (SELECT 1 FROM administration.user_account WHERE email = 'demo.recruiter.11@example.test') AS healthy_loaded \gset
\if :healthy_loaded
    \echo 'Healthy demo data is already loaded; nothing to do.'
    \quit
\endif

BEGIN;
SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE),
       set_config('talentra.app_user_id', (SELECT id::TEXT FROM administration.user_account WHERE email = 'demo.admin@example.test'), TRUE);

-- Lookup id by code, and demo user id by email name. A missing one is an error, not a NULL.
CREATE FUNCTION pg_temp.lv(p_type TEXT, p_code TEXT) RETURNS BIGINT LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_id BIGINT;
BEGIN
    SELECT lv.id INTO v_id
    FROM master_data.lookup_value lv
    JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
    WHERE lt.code = p_type AND lv.code = p_code AND lt.deleted_at IS NULL AND lv.deleted_at IS NULL;
    IF v_id IS NULL THEN RAISE EXCEPTION 'Missing lookup value %/%', p_type, p_code; END IF;
    RETURN v_id;
END;
$$;
CREATE FUNCTION pg_temp.u(p_name TEXT) RETURNS BIGINT LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_id BIGINT;
BEGIN
    SELECT id INTO v_id FROM administration.user_account WHERE email = p_name || '@example.test' AND deleted_at IS NULL;
    IF v_id IS NULL THEN RAISE EXCEPTION 'Missing demo user %', p_name; END IF;
    RETURN v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Hiring: five open offers are accepted, and ten new applications arrive
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE new_event (application_id BIGINT, from_id BIGINT, to_id BIGINT, user_id BIGINT) ON COMMIT DROP;

INSERT INTO new_event
SELECT a.id, a.current_status_lookup_value_id, pg_temp.lv('APPLICATION_STATUS', 'OFFER_ACCEPTED'), c.user_account_id
FROM jobs_applications.job_offer o
JOIN jobs_applications.application a ON a.id = o.application_id
    AND a.current_status_lookup_value_id = pg_temp.lv('APPLICATION_STATUS', 'OFFER_EXTENDED')
JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id AND jp.reference_code LIKE 'DEMO-JOB-%'
JOIN profile.candidate c ON c.id = a.candidate_id
WHERE o.responded_at IS NULL AND o.deleted_at IS NULL
ORDER BY o.offer_expiry_at DESC, o.id LIMIT 5;

UPDATE jobs_applications.application a SET current_status_lookup_value_id = e.to_id, last_status_changed_at = now()
FROM new_event e WHERE a.id = e.application_id;
-- An offer past its date was extended by the employer before it was accepted.
UPDATE jobs_applications.job_offer o
SET offer_status_lookup_value_id = pg_temp.lv('OFFER_STATUS', 'ACCEPTED'), responded_at = now(),
    offer_expiry_at = GREATEST(o.offer_expiry_at, now() + interval '1 day'), offered_joining_date = CURRENT_DATE + 30
FROM new_event e WHERE o.application_id = e.application_id AND o.deleted_at IS NULL;

WITH person AS (
    SELECT c.id, c.user_account_id, r.id AS resume_id, row_number() OVER (ORDER BY u.email) AS n
    FROM administration.user_account u
    JOIN profile.candidate c ON c.user_account_id = u.id AND c.deleted_at IS NULL
    JOIN LATERAL (SELECT id FROM profile.candidate_resume WHERE candidate_id = c.id ORDER BY id LIMIT 1) r ON TRUE
    WHERE u.email LIKE 'demo.candidate.%@example.test'
    ORDER BY u.email LIMIT 10
), added AS (
    INSERT INTO jobs_applications.application
        (job_posting_id, candidate_id, candidate_resume_id, application_source_lookup_value_id, current_status_lookup_value_id,
         applied_at, last_status_changed_at)
    SELECT j.id, p.id, p.resume_id, pg_temp.lv('APPLICATION_SOURCE', CASE WHEN p.n % 2 = 0 THEN 'REFERRAL' ELSE 'JOB_BOARD' END),
           pg_temp.lv('APPLICATION_STATUS', 'SUBMITTED'), now(), now()
    FROM person p
    JOIN LATERAL (  -- a demo job this person has not applied for
        SELECT jp.id FROM jobs_applications.job_posting jp
        WHERE jp.reference_code LIKE 'DEMO-JOB-%'
          AND NOT EXISTS (SELECT 1 FROM jobs_applications.application x WHERE x.job_posting_id = jp.id AND x.candidate_id = p.id)
        ORDER BY (jp.id + p.n) % 10, jp.id LIMIT 1) j ON TRUE
    RETURNING id, candidate_id, current_status_lookup_value_id
)
INSERT INTO new_event
SELECT a.id, NULL, a.current_status_lookup_value_id, p.user_account_id FROM added a JOIN person p ON p.id = a.candidate_id;

INSERT INTO jobs_applications.application_status_history
    (application_id, from_status_lookup_value_id, to_status_lookup_value_id, changed_by_user_account_id, changed_at)
SELECT application_id, from_id, to_id, user_id, now() FROM new_event;

INSERT INTO notifications.notification_delivery
    (recipient_user_account_id, notification_type_lookup_value_id, channel_lookup_value_id, title, body, payload_json,
     delivery_status_lookup_value_id, sent_at)
SELECT e.user_id, pg_temp.lv('NOTIFICATION_TYPE', 'APPLICATION_UPDATE'), pg_temp.lv('NOTIFICATION_CHANNEL', 'IN_APP'),
       'Application update', 'Your application is now: ' || lv.display_name || '.', jsonb_build_object('application_id', e.application_id),
       pg_temp.lv('DELIVERY_STATUS', 'DELIVERED'), now()
FROM new_event e JOIN master_data.lookup_value lv ON lv.id = e.to_id;

-- ---------------------------------------------------------------------------
-- 2. Sourcing: one more candidate who opened the outreach message replies
-- ---------------------------------------------------------------------------
UPDATE sourcing.outreach_recipient SET responded_at = now()
WHERE id = (SELECT r.id FROM sourcing.outreach_recipient r JOIN sourcing.outreach_batch b ON b.id = r.outreach_batch_id
            WHERE b.batch_name LIKE 'Demo campaign %' AND r.opened_at IS NOT NULL AND r.responded_at IS NULL ORDER BY r.id LIMIT 1);

-- ---------------------------------------------------------------------------
-- 3. Gigs: 5 finishes, 6 is brought forward and finishes, every payout is matched
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE open_gig ON COMMIT DROP AS
SELECT a.id, a.gig_request_id, a.gig_worker_profile_id, a.agreed_rate_amount, a.currency_code, a.external_fulfilment_ref,
       a.agreed_start_at > now() AS is_future
FROM gig_marketplace.gig_assignment a
WHERE a.external_fulfilment_ref LIKE 'DEMO-FUL-%' AND a.completed_at IS NULL;

UPDATE gig_marketplace.gig_request r
SET status_lookup_value_id = pg_temp.lv('GIG_STATUS', 'COMPLETED'),
    start_window_at = CASE WHEN g.is_future THEN now() - interval '1 day' ELSE r.start_window_at END,
    end_window_at = CASE WHEN g.is_future THEN now() ELSE r.end_window_at END
FROM open_gig g WHERE r.id = g.gig_request_id;
UPDATE gig_marketplace.gig_assignment a
SET assignment_status_lookup_value_id = pg_temp.lv('GIG_ASSIGNMENT_STATUS', 'COMPLETED'), completed_at = now(),
    agreed_start_at = CASE WHEN g.is_future THEN now() - interval '1 day' ELSE a.agreed_start_at END,
    agreed_end_at = CASE WHEN g.is_future THEN now() ELSE a.agreed_end_at END,
    external_handoff_at = CASE WHEN g.is_future THEN now() - interval '2 days' ELSE a.external_handoff_at END
FROM open_gig g WHERE a.id = g.id;
INSERT INTO gig_marketplace.gig_earning_reference
    (gig_assignment_id, gig_worker_profile_id, external_payout_ref, gross_amount, platform_fee_amount, net_amount, currency_code,
     settlement_status_lookup_value_id, reconciled_at)
SELECT id, gig_worker_profile_id, replace(external_fulfilment_ref, 'DEMO-FUL-', 'DEMO-PAYOUT-'), agreed_rate_amount, agreed_rate_amount * 0.10,
       agreed_rate_amount * 0.90, currency_code, pg_temp.lv('SETTLEMENT_STATUS', 'SETTLED'), now()
FROM open_gig;
UPDATE gig_marketplace.gig_worker_profile w SET total_completed_gigs = total_completed_gigs + 1 FROM open_gig g WHERE w.id = g.gig_worker_profile_id;
UPDATE gig_marketplace.gig_earning_reference
SET settlement_status_lookup_value_id = pg_temp.lv('SETTLEMENT_STATUS', 'SETTLED'), reconciled_at = now()
WHERE external_payout_ref LIKE 'DEMO-PAYOUT-%' AND reconciled_at IS NULL;

-- ---------------------------------------------------------------------------
-- 4. Billing: candidates 11-14 subscribe, each with a paid order and an invoice
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_plan  subscriptions.subscription_plan%ROWTYPE;
    v_user  BIGINT;
    v_name  TEXT;
    v_sub   BIGINT;
    v_order BIGINT;
    v_tax   NUMERIC;
BEGIN
    SELECT * INTO STRICT v_plan FROM subscriptions.subscription_plan WHERE code = 'DEMO_CANDIDATE_PRO' AND deleted_at IS NULL;
    v_tax := round(v_plan.price_amount * 0.18, 2);
    FOR i IN 11..14 LOOP
        v_user := pg_temp.u('demo.candidate.' || lpad(i::TEXT, 3, '0'));
        SELECT first_name || ' ' || last_name INTO STRICT v_name FROM profile.candidate WHERE user_account_id = v_user;
        INSERT INTO subscriptions.subscription
            (user_account_id, subscription_plan_id, subscription_status_lookup_value_id, auto_renew, started_at, current_period_start, current_period_end)
        VALUES (v_user, v_plan.id, pg_temp.lv('SUBSCRIPTION_STATUS', 'ACTIVE'), TRUE, now(), now(), now() + interval '30 days')
        RETURNING id INTO v_sub;
        INSERT INTO subscriptions.subscription_period (subscription_id, period_start, period_end, period_status_lookup_value_id, is_renewal)
        VALUES (v_sub, now(), now() + interval '30 days', pg_temp.lv('SUBSCRIPTION_PERIOD_STATUS', 'ACTIVE'), FALSE);
        INSERT INTO subscriptions.payment_order
            (subscription_id, user_account_id, order_reference, order_type_lookup_value_id, gross_amount, tax_amount, net_amount, currency_code,
             payment_status_lookup_value_id, external_gateway_name, external_gateway_order_ref, external_gateway_payment_ref, paid_at)
        VALUES (v_sub, v_user, format('DEMO-ORD-NEW-%s', i), pg_temp.lv('PAYMENT_ORDER_TYPE', 'SUBSCRIPTION'), v_plan.price_amount + v_tax, v_tax,
                v_plan.price_amount, 'INR', pg_temp.lv('PAYMENT_STATUS', 'SUCCEEDED'), 'DemoPay', format('demo_order_new_%s', i),
                format('demo_payment_new_%s', i), now())
        RETURNING id INTO v_order;
        INSERT INTO subscriptions.invoice
            (payment_order_id, user_account_id, invoice_number, invoice_status_lookup_value_id, subtotal_amount, tax_amount, total_amount,
             currency_code, issued_at, billing_name)
        VALUES (v_order, v_user, format('DEMO-INV-NEW-%s', i), pg_temp.lv('INVOICE_STATUS', 'PAID'), v_plan.price_amount, v_tax,
                v_plan.price_amount + v_tax, 'INR', now(), v_name);
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Licences: recruiter 8 gets a seat back, and new recruiter 11 joins organisation 1
-- ---------------------------------------------------------------------------
INSERT INTO administration.user_account (email, primary_role_lookup_value_id, account_status_lookup_value_id, preferred_language_id, is_email_verified)
SELECT 'demo.recruiter.11@example.test', pg_temp.lv('USER_PERSONA', 'RECRUITER'), pg_temp.lv('ACCOUNT_STATUS', 'ACTIVE'), id, TRUE
FROM master_data.language WHERE iso_code = 'en' AND deleted_at IS NULL;
INSERT INTO administration.user_role (user_account_id, role_id)
SELECT pg_temp.u('demo.recruiter.11'), id FROM administration.role WHERE code = 'RECRUITER' AND deleted_at IS NULL;
INSERT INTO administration.user_credential (user_account_id, credential_type_lookup_value_id, password_hash, password_algo, password_updated_at)
VALUES (pg_temp.u('demo.recruiter.11'), pg_temp.lv('CREDENTIAL_TYPE', 'PASSWORD'), 'demo-account-login-disabled', 'argon2id', now());
INSERT INTO administration.consent_record (user_account_id, consent_type_lookup_value_id, policy_version, is_granted, granted_at, source_channel_lookup_value_id)
SELECT pg_temp.u('demo.recruiter.11'), pg_temp.lv('CONSENT_TYPE', t.code), '2026-01', TRUE, now(), pg_temp.lv('CONSENT_CHANNEL', 'WEB')
FROM (VALUES ('TERMS'), ('DATA_PROCESSING')) AS t(code);
INSERT INTO organisation.organisation_member (organisation_id, user_account_id, member_role_lookup_value_id, is_primary_admin, can_post_jobs, can_manage_billing, assigned_at)
SELECT organisation_id, pg_temp.u('demo.recruiter.11'), pg_temp.lv('ORGANISATION_MEMBER_ROLE', 'RECRUITER'), FALSE, TRUE, FALSE, now()
FROM organisation.organisation_member WHERE user_account_id = pg_temp.u('demo.recruiter.01');

INSERT INTO licences.licence_seat (subscription_licence_id, user_account_id, seat_status_lookup_value_id, allocated_at, allocated_by_user_account_id)
SELECT l.id, pg_temp.u(v.member), pg_temp.lv('SEAT_STATUS', 'ALLOCATED'), now(), pg_temp.u(v.admin)
FROM (VALUES ('DEMO-LICENCE-1', 'demo.recruiter.11', 'demo.recruiter.01'), ('DEMO-LICENCE-4', 'demo.recruiter.08', 'demo.recruiter.07')) AS v(licence, member, admin)
JOIN licences.subscription_licence l ON l.licence_key_code = v.licence AND l.deleted_at IS NULL;

-- ---------------------------------------------------------------------------
-- 6. Support: open tickets are resolved. Two tickets were resolved before they were
--    opened, so their opening date is corrected.
-- ---------------------------------------------------------------------------
UPDATE notifications.support_ticket SET created_at = resolved_at - interval '1 day' WHERE subject LIKE 'Demo ticket %' AND resolved_at < created_at;
UPDATE notifications.support_ticket
SET status_lookup_value_id = pg_temp.lv('TICKET_STATUS', 'RESOLVED'), resolved_at = now(), resolution_summary = 'Answered the question and confirmed with the user.'
WHERE subject LIKE 'Demo ticket %' AND resolved_at IS NULL;

-- ---------------------------------------------------------------------------
-- 7. Generated candidates, if any: half were active in the last month, and the least
--    complete profiles (50-59%) gain 30 points. Each score change is audited.
-- ---------------------------------------------------------------------------
UPDATE profile.candidate
SET last_active_at = CASE WHEN id % 2 = 0 THEN now() - (now() - last_active_at) / 6 ELSE last_active_at END,
    profile_completion_score = profile_completion_score + CASE WHEN profile_completion_score < 60 THEN 30 ELSE 0 END
WHERE headline = 'Synthetic test candidate' AND deleted_at IS NULL AND (id % 2 = 0 OR profile_completion_score < 60);

SELECT * FROM analytics.fn_refresh_reports();
COMMIT;
\echo 'Healthy demo data loaded.'
