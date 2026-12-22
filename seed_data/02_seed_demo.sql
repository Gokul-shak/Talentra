-- =============================================================================
-- Talentra — Demo data (docket B62, B63, B64)
-- Fictional people and organisations, all under example.test / *.example.
-- Not part of install_talentra.sql: load it only into a development database.
--
--   psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/02_seed_demo.sql
--
-- Needs 01_seed_core.sql. Running it again changes nothing. It cannot be removed row by
-- row, because the ledger and history tables are append-only: recreate the database.
-- The 1M-profile data (B60, B61) comes from scripts/generate_synthetic_*.py.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_encoding = 'UTF8';

SELECT EXISTS (
    SELECT 1 FROM administration.user_account WHERE email = 'demo.admin@example.test'
) AS demo_loaded \gset
\if :demo_loaded
    \echo 'Demo data is already loaded; nothing to do.'
    \quit
\endif

BEGIN;

-- Lookup id by code. A missing code is an error, not a NULL.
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

-- Numbered demo records, so later sections can refer to "candidate 7".
CREATE TEMP TABLE demo (kind TEXT, n INTEGER, id BIGINT NOT NULL, PRIMARY KEY (kind, n)) ON COMMIT DROP;
-- VOLATILE because the planner may run a STABLE function on a snapshot that is too old to
-- see rows added earlier in the same DO block.
CREATE FUNCTION pg_temp.d(p_kind TEXT, p_n INTEGER) RETURNS BIGINT LANGUAGE plpgsql VOLATILE AS $$
DECLARE
    v_id BIGINT;
BEGIN
    SELECT id INTO v_id FROM demo WHERE kind = p_kind AND n = p_n;
    IF v_id IS NULL THEN RAISE EXCEPTION 'Missing demo record %/%', p_kind, p_n; END IF;
    RETURN v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Shared reference records
-- ---------------------------------------------------------------------------
INSERT INTO master_data.state (country_id, state_code, name)
SELECT c.id, v.code, v.name
FROM (VALUES ('KA', 'Karnataka'), ('TN', 'Tamil Nadu'), ('MH', 'Maharashtra'), ('DL', 'Delhi')) AS v(code, name)
JOIN master_data.country c ON c.iso_alpha2 = 'IN'
ON CONFLICT DO NOTHING;

INSERT INTO master_data.city (state_id, name, latitude, longitude, timezone_name)
SELECT s.id, v.city, v.lat, v.lon, 'Asia/Kolkata'
FROM (VALUES
    (1, 'Karnataka', 'Bengaluru', 12.9716, 77.5946), (2, 'Tamil Nadu', 'Chennai', 13.0827, 80.2707),
    (3, 'Maharashtra', 'Mumbai', 19.0760, 72.8777), (4, 'Delhi', 'New Delhi', 28.6139, 77.2090)
) AS v(n, state, city, lat, lon)
JOIN master_data.state s ON s.name = v.state AND s.deleted_at IS NULL
ON CONFLICT DO NOTHING;
INSERT INTO demo
SELECT 'city', v.n, min(c.id)
FROM (VALUES (1, 'Bengaluru'), (2, 'Chennai'), (3, 'Mumbai'), (4, 'New Delhi')) AS v(n, name)
JOIN master_data.city c ON c.name = v.name AND c.deleted_at IS NULL
GROUP BY v.n;

INSERT INTO master_data.industry (code, name)
VALUES ('RETAIL', 'Retail'), ('LOGISTICS', 'Logistics'), ('HEALTHCARE', 'Healthcare'),
       ('SOFTWARE', 'Software'), ('HOSPITALITY', 'Hospitality'), ('STAFFING', 'Staffing')
ON CONFLICT DO NOTHING;
INSERT INTO demo
SELECT 'industry', v.n, i.id
FROM (VALUES (1, 'RETAIL'), (2, 'LOGISTICS'), (3, 'HEALTHCARE'), (4, 'SOFTWARE'), (5, 'HOSPITALITY'), (6, 'STAFFING')) AS v(n, code)
JOIN master_data.industry i ON i.code = v.code AND i.deleted_at IS NULL;

INSERT INTO master_data.job_role (code, name)
VALUES ('STORE_MANAGER', 'Store Manager'), ('WAREHOUSE_ASSOCIATE', 'Warehouse Associate'),
       ('STAFF_NURSE', 'Staff Nurse'), ('BACKEND_ENGINEER', 'Backend Engineer'),
       ('FRONT_OFFICE_EXECUTIVE', 'Front Office Executive')
ON CONFLICT DO NOTHING;
INSERT INTO demo
SELECT 'job_role', v.n, r.id
FROM (VALUES (1, 'STORE_MANAGER'), (2, 'WAREHOUSE_ASSOCIATE'), (3, 'STAFF_NURSE'), (4, 'BACKEND_ENGINEER'), (5, 'FRONT_OFFICE_EXECUTIVE')) AS v(n, code)
JOIN master_data.job_role r ON r.code = v.code AND r.deleted_at IS NULL;

INSERT INTO master_data.skill_category (code, name) VALUES ('GENERAL', 'General') ON CONFLICT DO NOTHING;
INSERT INTO master_data.skill (skill_category_id, code, name, is_verified)
SELECT sc.id, v.code, v.name, TRUE
FROM (VALUES
    ('ELECTRICAL_WIRING', 'Electrical Wiring'), ('PLUMBING', 'Plumbing'),
    ('GRAPHIC_DESIGN', 'Graphic Design'), ('DATA_ENTRY', 'Data Entry'),
    ('VIDEO_EDITING', 'Video Editing'), ('EVENT_STAFFING', 'Event Staffing'),
    ('FORKLIFT_DRIVING', 'Forklift Driving'), ('CUSTOMER_SUPPORT', 'Customer Support')
) AS v(code, name)
JOIN master_data.skill_category sc ON sc.code = 'GENERAL' AND sc.deleted_at IS NULL
ON CONFLICT DO NOTHING;
INSERT INTO demo
SELECT 'skill', v.n, s.id
FROM (VALUES (1, 'ELECTRICAL_WIRING'), (2, 'PLUMBING'), (3, 'GRAPHIC_DESIGN'), (4, 'DATA_ENTRY'),
             (5, 'VIDEO_EDITING'), (6, 'EVENT_STAFFING'), (7, 'FORKLIFT_DRIVING'), (8, 'CUSTOMER_SUPPORT')) AS v(n, code)
JOIN master_data.skill s ON s.code = v.code AND s.deleted_at IS NULL;

-- ---------------------------------------------------------------------------
-- 2. Users, roles, credentials and consent
--    60 candidates, 10 recruiters (2 per employer), 3 consultants, 12 gig workers, 1 admin
-- ---------------------------------------------------------------------------
WITH people(kind, n, email, persona, role_code) AS (
    SELECT 'user_candidate', n, format('demo.candidate.%s@example.test', lpad(n::TEXT, 3, '0')), 'CANDIDATE', 'CANDIDATE'
    FROM generate_series(1, 60) n
    UNION ALL
    SELECT 'user_recruiter', n, format('demo.recruiter.%s@example.test', lpad(n::TEXT, 2, '0')),
           CASE WHEN n % 2 = 1 THEN 'EMPLOYER' ELSE 'RECRUITER' END,
           CASE WHEN n % 2 = 1 THEN 'EMPLOYER_ADMIN' ELSE 'RECRUITER' END
    FROM generate_series(1, 10) n
    UNION ALL
    SELECT 'user_consultant', n, format('demo.consultant.%s@example.test', n), 'CONSULTANT', 'CONSULTANT'
    FROM generate_series(1, 3) n
    UNION ALL
    SELECT 'user_gig', n, format('demo.gig.%s@example.test', lpad(n::TEXT, 2, '0')), 'GIG_WORKER', 'GIG_WORKER'
    FROM generate_series(1, 12) n
    UNION ALL
    SELECT 'user_admin', 1, 'demo.admin@example.test', 'ADMIN', 'PLATFORM_ADMIN'
), accounts AS (
    INSERT INTO administration.user_account
        (email, primary_role_lookup_value_id, account_status_lookup_value_id, preferred_language_id, is_email_verified)
    SELECT p.email, pg_temp.lv('USER_PERSONA', p.persona), pg_temp.lv('ACCOUNT_STATUS', 'ACTIVE'), l.id, TRUE
    FROM people p
    JOIN master_data.language l
      ON l.deleted_at IS NULL
     AND l.iso_code = CASE WHEN p.kind = 'user_candidate' THEN (ARRAY['en', 'hi', 'ta', 'ar', 'fr'])[p.n % 5 + 1] ELSE 'en' END
    RETURNING id, email
), numbered AS (
    INSERT INTO demo SELECT p.kind, p.n, a.id FROM accounts a JOIN people p USING (email)
)
INSERT INTO administration.user_role (user_account_id, role_id)
SELECT a.id, r.id
FROM accounts a
JOIN people p USING (email)
JOIN administration.role r ON r.code = p.role_code AND r.deleted_at IS NULL;

-- Everything after this point is recorded in the audit trail as done by the demo admin.
SELECT set_config('talentra.app_user_id', pg_temp.d('user_admin', 1)::TEXT, TRUE),
       set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE);

-- The hash is not a valid argon2 string, so nobody can log in to a demo account.
INSERT INTO administration.user_credential
    (user_account_id, credential_type_lookup_value_id, password_hash, password_algo, password_updated_at)
SELECT id, pg_temp.lv('CREDENTIAL_TYPE', 'PASSWORD'), 'demo-account-login-disabled', 'argon2id', now() - interval '60 days'
FROM demo WHERE kind LIKE 'user\_%';

INSERT INTO administration.consent_record
    (user_account_id, consent_type_lookup_value_id, policy_version, is_granted, granted_at, withdrawn_at, source_channel_lookup_value_id)
SELECT d.id, pg_temp.lv('CONSENT_TYPE', t.code), '2026-01', TRUE, now() - interval '60 days',
       CASE WHEN t.code = 'MARKETING' AND d.n % 6 = 0 THEN now() - interval '10 days' END,
       pg_temp.lv('CONSENT_CHANNEL', 'WEB')
FROM demo d
CROSS JOIN (VALUES ('TERMS'), ('DATA_PROCESSING'), ('MARKETING')) AS t(code)
WHERE d.kind LIKE 'user\_%' AND (t.code <> 'MARKETING' OR d.kind = 'user_candidate');

INSERT INTO administration.system_error_log
    (severity_lookup_value_id, module_code, error_code, error_message, occurred_at, resolved_at, resolved_by_user_account_id)
VALUES
    (pg_temp.lv('ERROR_SEVERITY', 'WARNING'), 'NOTIFICATIONS', 'SMS_PROVIDER_TIMEOUT', 'SMS provider did not respond in 10 s.',
     now() - interval '3 days', now() - interval '3 days' + interval '20 minutes', pg_temp.d('user_admin', 1)),
    (pg_temp.lv('ERROR_SEVERITY', 'ERROR'), 'SUBSCRIPTIONS', 'GATEWAY_UNAVAILABLE', 'Payment gateway returned HTTP 503.',
     now() - interval '1 day', NULL, NULL);

-- ---------------------------------------------------------------------------
-- 3. Organisations, locations, registrations and mapped recruiters
--    Organisation 2 is a subsidiary of 1; organisation 6 is the consultants' agency.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_names CONSTANT TEXT[] := ARRAY['Nimbus Retail', 'Nimbus Logistics', 'Cedar Health', 'Quarry Software', 'Harbour Hotels', 'Bridgeway Talent'];
    v_id BIGINT;
BEGIN
    FOR i IN 1..6 LOOP
        INSERT INTO organisation.organisation
            (parent_organisation_id, legal_name, display_name, organisation_type_lookup_value_id, industry_id,
             company_size_lookup_value_id, website_url, founded_year, verification_status_lookup_value_id,
             account_status_lookup_value_id, verified_at, verified_by_user_account_id)
        VALUES
            (CASE WHEN i = 2 THEN pg_temp.d('org', 1) END, v_names[i] || ' Demo Pvt Ltd', v_names[i],
             pg_temp.lv('ORG_TYPE', CASE WHEN i = 6 THEN 'CONSULTANCY' ELSE 'COMPANY' END), pg_temp.d('industry', i),
             pg_temp.lv('COMPANY_SIZE', 'SIZE_201_500'),
             'https://' || replace(lower(v_names[i]), ' ', '-') || '.example', 1990 + i * 5,
             pg_temp.lv('VERIFICATION_STATUS', CASE WHEN i = 5 THEN 'PENDING' ELSE 'VERIFIED' END),
             pg_temp.lv('ACCOUNT_STATUS', 'ACTIVE'),
             CASE WHEN i <> 5 THEN now() - interval '50 days' END,
             CASE WHEN i <> 5 THEN pg_temp.d('user_admin', 1) END)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('org', i, v_id);

        INSERT INTO organisation.organisation_location
            (organisation_id, location_type_lookup_value_id, address_line_1, city_id, is_primary)
        VALUES (v_id, pg_temp.lv('LOCATION_TYPE', 'HEAD_OFFICE'), i || ' Example Road', pg_temp.d('city', (i - 1) % 4 + 1), TRUE);

        INSERT INTO organisation.organisation_registration
            (organisation_id, identifier_type_lookup_value_id, country_id, identifier_token, identifier_masked,
             verification_status_lookup_value_id, issued_date)
        SELECT v_id, pg_temp.lv('REGISTRATION_TYPE', 'GSTIN'), c.id, 'demo-vault-token-' || i, 'DEMO*******' || i,
               pg_temp.lv('VERIFICATION_STATUS', CASE WHEN i = 5 THEN 'PENDING' ELSE 'VERIFIED' END), DATE '2020-04-01'
        FROM master_data.country c WHERE c.iso_alpha2 = 'IN' AND c.deleted_at IS NULL;
    END LOOP;

    FOR i IN 1..10 LOOP  -- recruiters 1-2 belong to organisation 1, 3-4 to organisation 2, ...
        INSERT INTO organisation.organisation_member
            (organisation_id, user_account_id, member_role_lookup_value_id, is_primary_admin, can_post_jobs, can_manage_billing, assigned_at)
        VALUES
            (pg_temp.d('org', (i + 1) / 2), pg_temp.d('user_recruiter', i),
             pg_temp.lv('ORGANISATION_MEMBER_ROLE', CASE WHEN i % 2 = 1 THEN 'ADMIN' ELSE 'RECRUITER' END),
             i % 2 = 1, TRUE, i % 2 = 1, now() - interval '50 days')
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('member', i, v_id);
    END LOOP;
    FOR i IN 1..3 LOOP
        INSERT INTO organisation.organisation_member (organisation_id, user_account_id, member_role_lookup_value_id, is_primary_admin)
        VALUES (pg_temp.d('org', 6), pg_temp.d('user_consultant', i), pg_temp.lv('ORGANISATION_MEMBER_ROLE', 'CONSULTANT'), i = 1);
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Candidates: names in five scripts or languages; 59 and 60 duplicate 1 and 2
-- ---------------------------------------------------------------------------
WITH source AS (
    SELECT n, CASE WHEN n > 58 THEN n - 58 ELSE n END AS b FROM generate_series(1, 60) n
), inserted AS (
    INSERT INTO profile.candidate
        (user_account_id, first_name, last_name, headline, date_of_birth, current_city_id, total_experience_months,
         expected_salary_amount, expected_salary_currency, notice_period_days, availability_status_lookup_value_id,
         is_open_to_work, profile_visibility_lookup_value_id, profile_completion_score, last_active_at,
         registration_source_lookup_value_id, content_language_id)
    SELECT pg_temp.d('user_candidate', n),
           (CASE b % 5
                WHEN 0 THEN ARRAY['Asha', 'Rohan', 'Meera', 'Vikram']
                WHEN 1 THEN ARRAY['आरव', 'दिया', 'कबीर', 'नेहा']
                WHEN 2 THEN ARRAY['கவின்', 'மலர்', 'அருண்', 'தேன்மொழி']
                WHEN 3 THEN ARRAY['ليلى', 'عمر', 'سارة', 'يوسف']
                ELSE ARRAY['Zoé', 'François', 'Hélène', 'Jérôme'] END)[b / 5 % 4 + 1],
           (CASE b % 5
                WHEN 0 THEN ARRAY['Iyer', 'Kulkarni', 'Das']
                WHEN 1 THEN ARRAY['शर्मा', 'वर्मा', 'गुप्ता']
                WHEN 2 THEN ARRAY['செல்வன்', 'முருகன்', 'ராஜன்']
                WHEN 3 THEN ARRAY['حداد', 'منصور', 'خليل']
                ELSE ARRAY['Lefèvre', 'Besançon', 'Moreau'] END)[b / 20 % 3 + 1],
           (ARRAY['Store Manager', 'Warehouse Associate', 'Staff Nurse', 'Backend Engineer', 'Front Office Executive'])[b % 5 + 1],
           DATE '1985-01-15' + b * 97, pg_temp.d('city', b % 4 + 1), b * 4, 300000 + b * 15000, 'INR', b % 4 * 15,
           pg_temp.lv('AVAILABILITY_STATUS', (ARRAY['IMMEDIATELY', 'SHORT_NOTICE', 'NOT_LOOKING'])[b % 3 + 1]), b % 3 <> 2,
           pg_temp.lv('PROFILE_VISIBILITY', (ARRAY['PUBLIC', 'RECRUITERS_ONLY', 'PRIVATE'])[b % 3 + 1]), 50 + b % 50,
           now() - n * interval '6 hours', pg_temp.lv('REGISTRATION_SOURCE', 'WEB'),
           (SELECT id FROM master_data.language
            WHERE deleted_at IS NULL AND iso_code = (ARRAY['en', 'hi', 'ta', 'ar', 'fr'])[b % 5 + 1])
    FROM source
    RETURNING id, user_account_id
)
INSERT INTO demo
SELECT 'candidate', d.n, i.id FROM inserted i JOIN demo d ON d.kind = 'user_candidate' AND d.id = i.user_account_id;

INSERT INTO profile.candidate_skill (candidate_id, skill_id, proficiency_lookup_value_id, years_of_experience, is_primary)
SELECT d.id, pg_temp.d('skill', (d.n + k) % 8 + 1), pg_temp.lv('SKILL_PROFICIENCY', (ARRAY['INTERMEDIATE', 'ADVANCED'])[k]), d.n % 10 + k, k = 1
FROM demo d CROSS JOIN generate_series(1, 2) k WHERE d.kind = 'candidate';

WITH inserted AS (
    INSERT INTO profile.candidate_resume (candidate_id, version_number, title, file_storage_key, file_mime_type, file_size_bytes, is_default)
    SELECT id, 1, 'Resume', 'demo/resume/' || n || '.pdf', 'application/pdf', 40000 + n, TRUE FROM demo WHERE kind = 'candidate'
    RETURNING id, candidate_id
)
INSERT INTO demo SELECT 'resume', d.n, i.id FROM inserted i JOIN demo d ON d.kind = 'candidate' AND d.id = i.candidate_id;

-- Blocking: candidates 20 and 21 block organisation 1, candidate 22 a consultant,
-- candidate 23 a recruiter (since expired).
INSERT INTO administration.user_block
    (blocker_user_account_id, blocked_user_account_id, blocked_organisation_id, block_scope_lookup_value_id, reason, expires_at)
VALUES
    (pg_temp.d('user_candidate', 20), NULL, pg_temp.d('org', 1), pg_temp.lv('BLOCK_SCOPE', 'ALL'), 'Former employer', NULL),
    (pg_temp.d('user_candidate', 21), NULL, pg_temp.d('org', 1), pg_temp.lv('BLOCK_SCOPE', 'ALL'), 'Current employer', NULL),
    (pg_temp.d('user_candidate', 22), pg_temp.d('user_consultant', 1), NULL, pg_temp.lv('BLOCK_SCOPE', 'CONTACT'), 'Too many messages', NULL),
    (pg_temp.d('user_candidate', 23), pg_temp.d('user_recruiter', 3), NULL, pg_temp.lv('BLOCK_SCOPE', 'CONTACT'), 'Paused contact', now() - interval '1 day');

-- ---------------------------------------------------------------------------
-- 5. Jobs and applications across the full pipeline (needed by sourcing and analytics)
--    Job n belongs to organisation (n-1) % 5 + 1; odd jobs are open to consultants.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_stages CONSTANT TEXT[] := ARRAY['SUBMITTED', 'SCREENING', 'SHORTLISTED', 'INTERVIEW_SCHEDULED', 'INTERVIEW_COMPLETED',
                                      'OFFER_EXTENDED', 'OFFER_ACCEPTED', 'JOINED', 'REJECTED', 'WITHDRAWN'];
    v_path  INTEGER[];
    v_id    BIGINT;
    v_org   INTEGER;
    v_job   INTEGER;
    v_actor BIGINT;
    v_start TIMESTAMPTZ;
    v_app   INTEGER := 0;
BEGIN
    FOR i IN 1..10 LOOP
        v_org := (i - 1) % 5 + 1;
        INSERT INTO jobs_applications.job_posting
            (organisation_id, hiring_manager_user_account_id, job_role_id, industry_id, employment_type_id, primary_city_id, title,
             reference_code, description, vacancy_count, min_salary_amount, max_salary_amount, salary_currency,
             is_open_to_consultants, publishing_status_lookup_value_id, published_at, content_language_id)
        SELECT pg_temp.d('org', v_org), pg_temp.d('user_recruiter', v_org * 2 - 1), r.id, pg_temp.d('industry', v_org), et.id,
               pg_temp.d('city', (v_org - 1) % 4 + 1), CASE WHEN i > 5 THEN 'Senior ' ELSE '' END || r.name, 'DEMO-JOB-' || i,
               'Demo requirement for ' || r.name || '.', i % 3 + 1, 300000 + i * 20000, 500000 + i * 30000, 'INR',
               i % 2 = 1, pg_temp.lv('PUBLISHING_STATUS', 'PUBLISHED'), now() - interval '45 days',
               (SELECT id FROM master_data.language WHERE deleted_at IS NULL AND iso_code = 'en')
        FROM master_data.job_role r
        JOIN master_data.employment_type et ON et.code = CASE WHEN i % 2 = 0 THEN 'CONTRACT' ELSE 'FULL_TIME' END AND et.deleted_at IS NULL
        WHERE r.id = pg_temp.d('job_role', v_org)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('job', i, v_id);
        INSERT INTO jobs_applications.job_recruiter_assignment (job_posting_id, organisation_id, organisation_member_id, is_lead_recruiter)
        VALUES (v_id, pg_temp.d('org', v_org), pg_temp.d('member', v_org * 2), TRUE);
    END LOOP;

    FOR c IN 1..60 LOOP
        FOR k IN 0..1 LOOP
            v_app := v_app + 1;
            v_job := (c + k * 3) % 10 + 1;
            v_org := (v_job - 1) % 5 + 1;
            v_start := now() - (20 + v_app % 20) * interval '1 day';
            v_path := CASE (v_app * 7 + c / 10) % 10 + 1
                          WHEN 9 THEN ARRAY[1, 2, 9] WHEN 10 THEN ARRAY[1, 10]
                          ELSE ARRAY(SELECT generate_series(1, (v_app * 7 + c / 10) % 10 + 1)) END;
            INSERT INTO jobs_applications.application
                (job_posting_id, candidate_id, candidate_resume_id, application_source_lookup_value_id,
                 current_status_lookup_value_id, applied_at, last_status_changed_at)
            VALUES (pg_temp.d('job', v_job), pg_temp.d('candidate', c), pg_temp.d('resume', c), pg_temp.lv('APPLICATION_SOURCE', 'DIRECT'),
                    pg_temp.lv('APPLICATION_STATUS', v_stages[v_path[cardinality(v_path)]]), v_start,
                    v_start + (cardinality(v_path) - 1) * interval '2 days')
            RETURNING id INTO v_id;
            INSERT INTO demo VALUES ('application', v_app, v_id);

            FOR s IN 1..cardinality(v_path) LOOP
                v_actor := CASE WHEN v_stages[v_path[s]] IN ('SUBMITTED', 'OFFER_ACCEPTED', 'WITHDRAWN')
                                THEN pg_temp.d('user_candidate', c) ELSE pg_temp.d('user_recruiter', v_org * 2) END;
                INSERT INTO jobs_applications.application_status_history
                    (application_id, from_status_lookup_value_id, to_status_lookup_value_id, changed_by_user_account_id, changed_at)
                VALUES (v_id, CASE WHEN s > 1 THEN pg_temp.lv('APPLICATION_STATUS', v_stages[v_path[s - 1]]) END,
                        pg_temp.lv('APPLICATION_STATUS', v_stages[v_path[s]]), v_actor, v_start + (s - 1) * interval '2 days');
            END LOOP;
        END LOOP;
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Gig marketplace: 20 workers (8 also candidates), 10 requests, 6 assignments
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_id     BIGINT;
    v_user   BIGINT;
    v_start  TIMESTAMPTZ;
    v_status TEXT;
    v_worker INTEGER;
    v_rate   NUMERIC;
BEGIN
    FOR i IN 1..20 LOOP
        v_user := CASE WHEN i <= 8 THEN pg_temp.d('user_candidate', i) ELSE pg_temp.d('user_gig', i - 8) END;
        INSERT INTO gig_marketplace.gig_worker_profile
            (user_account_id, candidate_id, display_title, base_city_id, default_hourly_rate, currency_code,
             availability_status_lookup_value_id, is_verified)
        SELECT v_user, CASE WHEN i <= 8 THEN pg_temp.d('candidate', i) END, s.name || ' specialist', pg_temp.d('city', i % 4 + 1),
               250 + i * 10, 'INR', pg_temp.lv('AVAILABILITY_STATUS', 'IMMEDIATELY'), i % 3 <> 0
        FROM master_data.skill s WHERE s.id = pg_temp.d('skill', i % 8 + 1)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('worker', i, v_id), ('worker_user', i, v_user);
        INSERT INTO gig_marketplace.gig_service_offering
            (gig_worker_profile_id, skill_id, title, rate_type_lookup_value_id, charge_rate_amount, currency_code, estimated_duration_hours)
        VALUES (v_id, pg_temp.d('skill', i % 8 + 1), 'Standard service', pg_temp.lv('GIG_RATE_TYPE', CASE WHEN i % 2 = 0 THEN 'HOURLY' ELSE 'FIXED' END),
                250 + i * 10, 'INR', 4);
        INSERT INTO gig_marketplace.gig_worker_availability (gig_worker_profile_id, available_from, available_until, availability_type_lookup_value_id)
        VALUES (v_id, now() - interval '30 days', now() + interval '60 days', pg_temp.lv('GIG_AVAILABILITY_TYPE', 'AVAILABLE'));
    END LOOP;

    -- Requests 1-4 are finished, 5 is running, 6 is booked, 7-9 are open, 10 was cancelled.
    FOR i IN 1..10 LOOP
        v_start := CASE WHEN i <= 4 THEN now() - (25 - i * 5) * interval '1 day'
                        WHEN i = 5 THEN now() - interval '1 day' ELSE now() + i * interval '1 day' END;
        v_status := (ARRAY['COMPLETED', 'COMPLETED', 'COMPLETED', 'COMPLETED', 'IN_PROGRESS', 'ASSIGNED', 'OPEN', 'OPEN', 'OPEN', 'CANCELLED'])[i];
        INSERT INTO gig_marketplace.gig_request
            (requester_user_account_id, organisation_id, title, description, work_type_id, city_id, start_window_at, end_window_at,
             pricing_model_lookup_value_id, budget_min_amount, budget_max_amount, currency_code, status_lookup_value_id)
        SELECT pg_temp.d('user_recruiter', i), pg_temp.d('org', (i + 1) / 2), s.name || ' job', 'Short project: ' || lower(s.name) || '.', wt.id,
               pg_temp.d('city', i % 4 + 1), v_start, v_start + interval '2 days',
               pg_temp.lv('GIG_PRICING_MODEL', CASE WHEN i % 2 = 0 THEN 'RATE_BASED' ELSE 'FIXED_PRICE' END),
               1000 * i, 2000 * i, 'INR', pg_temp.lv('GIG_STATUS', v_status)
        FROM master_data.skill s
        JOIN master_data.work_type wt ON wt.code = 'ON_SITE' AND wt.deleted_at IS NULL
        WHERE s.id = pg_temp.d('skill', i % 8 + 1)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('gig', i, v_id);
        INSERT INTO gig_marketplace.gig_request_skill (gig_request_id, skill_id, is_mandatory)
        VALUES (v_id, pg_temp.d('skill', i % 8 + 1), TRUE), (v_id, pg_temp.d('skill', (i + 1) % 8 + 1), FALSE);

        FOR k IN 0..2 LOOP  -- three workers apply; the first is accepted where the gig was assigned
            v_worker := (i + k * 6 - 1) % 20 + 1;
            INSERT INTO gig_marketplace.gig_application
                (gig_request_id, gig_worker_profile_id, proposed_rate_amount, currency_code, status_lookup_value_id, applied_at)
            VALUES (pg_temp.d('gig', i), pg_temp.d('worker', v_worker), 1000 * i + k * 100, 'INR',
                    pg_temp.lv('GIG_APPLICATION_STATUS', CASE WHEN i > 6 THEN 'SUBMITTED' WHEN k = 0 THEN 'ACCEPTED' ELSE 'REJECTED' END),
                    LEAST(v_start, now()) - interval '3 days')
            RETURNING id INTO v_id;
            INSERT INTO demo VALUES ('gig_application', i * 10 + k, v_id);
        END LOOP;

        CONTINUE WHEN i > 6;
        v_rate := 1000 * i;
        INSERT INTO gig_marketplace.gig_assignment
            (gig_request_id, gig_application_id, gig_worker_profile_id, agreed_rate_amount, currency_code, agreed_start_at, agreed_end_at,
             assignment_status_lookup_value_id, external_fulfilment_provider, external_fulfilment_ref, external_handoff_at, completed_at)
        VALUES (pg_temp.d('gig', i), pg_temp.d('gig_application', i * 10), pg_temp.d('worker', i), v_rate, 'INR', v_start, v_start + interval '2 days',
                pg_temp.lv('GIG_ASSIGNMENT_STATUS', CASE WHEN i <= 4 THEN 'COMPLETED' WHEN i = 5 THEN 'IN_PROGRESS' ELSE 'CONFIRMED' END),
                'DemoFulfil', 'DEMO-FUL-' || i, v_start - interval '1 day', CASE WHEN i <= 4 THEN v_start + interval '2 days' END)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('assignment', i, v_id);

        CONTINUE WHEN i > 4;
        INSERT INTO gig_marketplace.gig_earning_reference
            (gig_assignment_id, gig_worker_profile_id, external_payout_ref, gross_amount, platform_fee_amount, net_amount, currency_code,
             settlement_status_lookup_value_id, reconciled_at)
        VALUES (v_id, pg_temp.d('worker', i), 'DEMO-PAYOUT-' || i, v_rate, v_rate * 0.10, v_rate * 0.90, 'INR',
                pg_temp.lv('SETTLEMENT_STATUS', CASE WHEN i = 4 THEN 'PENDING' ELSE 'SETTLED' END),
                CASE WHEN i < 4 THEN v_start + interval '3 days' END);
        INSERT INTO gig_marketplace.gig_rating (gig_assignment_id, rater_user_account_id, ratee_user_account_id, score, review_comment)
        VALUES (v_id, pg_temp.d('user_recruiter', i), pg_temp.d('worker_user', i), 3 + i * 0.5, 'Work completed as agreed.'),
               (v_id, pg_temp.d('worker_user', i), pg_temp.d('user_recruiter', i), 4, 'Clear instructions.');
        UPDATE gig_marketplace.gig_worker_profile SET average_rating = 3 + i * 0.5, total_completed_gigs = 1 WHERE id = pg_temp.d('worker', i);
        INSERT INTO gig_marketplace.gig_preference_list (owner_user_account_id, gig_worker_profile_id, list_type_lookup_value_id, reason)
        VALUES (pg_temp.d('user_recruiter', i), pg_temp.d('worker', i), pg_temp.lv('GIG_LIST_TYPE', 'FAVOURITE'), 'Reliable'),
               (pg_temp.d('user_recruiter', i), pg_temp.d('worker', i + 10), pg_temp.lv('GIG_LIST_TYPE', 'BLACKLIST'), 'Did not attend');
    END LOOP;

    -- Overlap attempt: worker 5 is busy with gig 5, so a second booking in that window must fail.
    BEGIN
        INSERT INTO gig_marketplace.gig_assignment
            (gig_request_id, gig_application_id, gig_worker_profile_id, agreed_rate_amount, currency_code, agreed_start_at, agreed_end_at, assignment_status_lookup_value_id)
        VALUES (pg_temp.d('gig', 7), pg_temp.d('gig_application', 70), pg_temp.d('worker', 5), 500, 'INR', now(), now() + interval '1 day',
                pg_temp.lv('GIG_ASSIGNMENT_STATUS', 'CONFIRMED'));
        RAISE EXCEPTION 'An overlapping gig assignment was accepted';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'Overlapping gig assignment refused, as intended.';
    END;
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Plans, subscriptions, payments, invoices, refunds
--    Subscriptions 1-6 belong to organisations, 11-20 to candidates 1-10.
-- ---------------------------------------------------------------------------
INSERT INTO subscriptions.subscription_plan
    (code, name, target_audience_lookup_value_id, billing_cycle_lookup_value_id, price_amount, currency_code, default_max_users, default_max_devices_per_user)
VALUES
    ('DEMO_CANDIDATE_PRO', 'Candidate Pro', pg_temp.lv('PLAN_AUDIENCE', 'CANDIDATE'), pg_temp.lv('BILLING_CYCLE', 'MONTHLY'), 499, 'INR', 1, 3),
    ('DEMO_EMPLOYER_GROWTH', 'Employer Growth', pg_temp.lv('PLAN_AUDIENCE', 'EMPLOYER'), pg_temp.lv('BILLING_CYCLE', 'MONTHLY'), 9999, 'INR', 3, 2),
    ('DEMO_CONSULTANT', 'Consultant', pg_temp.lv('PLAN_AUDIENCE', 'CONSULTANT'), pg_temp.lv('BILLING_CYCLE', 'MONTHLY'), 2999, 'INR', 3, 2);

INSERT INTO subscriptions.plan_entitlement (subscription_plan_id, entitlement_code, entitlement_name, quota_limit, is_unlimited, credit_grant_amount)
SELECT p.id, v.code, v.name, v.quota, v.quota IS NULL, v.credits
FROM (VALUES
    ('DEMO_CANDIDATE_PRO', 'APPLICATIONS', 'Job applications', NULL::INTEGER, NULL::NUMERIC),
    ('DEMO_CANDIDATE_PRO', 'RESUME_VERSIONS', 'Resume versions', 10, NULL),
    ('DEMO_EMPLOYER_GROWTH', 'JOB_POSTINGS', 'Active job postings', 25, NULL),
    ('DEMO_EMPLOYER_GROWTH', 'PROFILE_DOWNLOADS', 'Profile downloads', 200, 500),
    ('DEMO_EMPLOYER_GROWTH', 'OUTREACH_MESSAGES', 'Outreach messages', 1000, NULL),
    ('DEMO_CONSULTANT', 'ACTIVE_MANDATES', 'Active mandates', 5, NULL)
) AS v(plan, code, name, quota, credits)
JOIN subscriptions.subscription_plan p ON p.code = v.plan AND p.deleted_at IS NULL;

DO $$
DECLARE
    v_plan   RECORD;
    v_org    BIGINT;
    v_user   BIGINT;
    v_name   TEXT;
    v_id     BIGINT;
    v_order  BIGINT;
    v_inv    BIGINT;
    v_tax    NUMERIC;
    v_status TEXT;
    v_start  TIMESTAMPTZ;
BEGIN
    FOR i IN 1..20 LOOP
        CONTINUE WHEN i BETWEEN 7 AND 10;
        SELECT * INTO STRICT v_plan FROM subscriptions.subscription_plan
        WHERE deleted_at IS NULL AND code = CASE WHEN i > 10 THEN 'DEMO_CANDIDATE_PRO' WHEN i = 6 THEN 'DEMO_CONSULTANT' ELSE 'DEMO_EMPLOYER_GROWTH' END;
        v_org  := CASE WHEN i <= 6 THEN pg_temp.d('org', i) END;
        v_user := CASE WHEN i > 10 THEN pg_temp.d('user_candidate', i - 10) WHEN i = 6 THEN pg_temp.d('user_consultant', 1)
                       ELSE pg_temp.d('user_recruiter', i * 2 - 1) END;
        v_name := COALESCE((SELECT legal_name FROM organisation.organisation WHERE id = v_org),
                           (SELECT first_name || ' ' || last_name FROM profile.candidate WHERE user_account_id = v_user));
        v_status := CASE i WHEN 5 THEN 'EXPIRED' WHEN 20 THEN 'CANCELLED' ELSE 'ACTIVE' END;
        -- An expired subscription ran for the two periods before the current one.
        v_start := date_trunc('day', now()) - interval '40 days' - CASE WHEN i = 5 THEN interval '30 days' ELSE interval '0' END;

        INSERT INTO subscriptions.subscription
            (organisation_id, user_account_id, subscription_plan_id, subscription_status_lookup_value_id, auto_renew, started_at,
             current_period_start, current_period_end, cancelled_at, cancellation_reason)
        VALUES (v_org, v_user, v_plan.id, pg_temp.lv('SUBSCRIPTION_STATUS', v_status), v_status = 'ACTIVE', v_start,
                v_start + interval '30 days', v_start + interval '60 days',
                CASE WHEN i = 20 THEN now() - interval '2 days' END, CASE WHEN i = 20 THEN 'Found a job' END)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('subscription', i, v_id);

        FOR p IN 1..2 LOOP  -- first period, then its renewal
            INSERT INTO subscriptions.subscription_period
                (subscription_id, period_start, period_end, period_status_lookup_value_id, is_renewal, cancelled_at)
            VALUES (v_id, v_start + (p - 1) * interval '30 days', v_start + p * interval '30 days',
                    pg_temp.lv('SUBSCRIPTION_PERIOD_STATUS', CASE WHEN p = 1 OR i = 5 THEN 'COMPLETED' WHEN i = 20 THEN 'CANCELLED' ELSE 'ACTIVE' END),
                    p = 2, CASE WHEN p = 2 AND i = 20 THEN now() - interval '2 days' END);
            -- gross = net + 18% tax
            v_tax := round(v_plan.price_amount * 0.18, 2);
            INSERT INTO subscriptions.payment_order
                (subscription_id, user_account_id, organisation_id, order_reference, order_type_lookup_value_id, gross_amount, tax_amount, net_amount,
                 currency_code, payment_status_lookup_value_id, external_gateway_name, external_gateway_order_ref, external_gateway_payment_ref, paid_at)
            VALUES (v_id, v_user, v_org, format('DEMO-ORD-%s-%s', i, p), pg_temp.lv('PAYMENT_ORDER_TYPE', CASE WHEN p = 1 THEN 'SUBSCRIPTION' ELSE 'RENEWAL' END),
                    v_plan.price_amount + v_tax, v_tax, v_plan.price_amount, 'INR',
                    pg_temp.lv('PAYMENT_STATUS', CASE WHEN i = 20 AND p = 2 THEN 'REFUNDED' ELSE 'SUCCEEDED' END), 'DemoPay',
                    format('demo_order_%s_%s', i, p), format('demo_payment_%s_%s', i, p), v_start + (p - 1) * interval '30 days')
            RETURNING id INTO v_order;
            INSERT INTO subscriptions.invoice
                (payment_order_id, organisation_id, user_account_id, invoice_number, invoice_status_lookup_value_id, subtotal_amount, tax_amount,
                 total_amount, currency_code, issued_at, billing_name)
            VALUES (v_order, v_org, v_user, format('DEMO-INV-%s-%s', i, p), pg_temp.lv('INVOICE_STATUS', 'PAID'), v_plan.price_amount, v_tax,
                    v_plan.price_amount + v_tax, 'INR', v_start + (p - 1) * interval '30 days', v_name)
            RETURNING id INTO v_inv;
        END LOOP;

        IF i = 20 THEN  -- the cancelled renewal is refunded in full
            INSERT INTO subscriptions.refund
                (payment_order_id, invoice_id, refund_reference, refund_amount, currency_code, refund_status_lookup_value_id,
                 external_gateway_refund_ref, reason, processed_at)
            VALUES (v_order, v_inv, 'DEMO-REFUND-1', v_plan.price_amount + v_tax, 'INR', pg_temp.lv('REFUND_STATUS', 'PROCESSED'),
                    'demo_refund_1', 'Cancelled within the refund period', now() - interval '1 day');
        END IF;
    END LOOP;

    -- A failed payment has no invoice.
    INSERT INTO subscriptions.payment_order
        (user_account_id, order_reference, order_type_lookup_value_id, gross_amount, tax_amount, net_amount, currency_code,
         payment_status_lookup_value_id, external_gateway_name, external_gateway_order_ref)
    VALUES (pg_temp.d('user_candidate', 11), 'DEMO-ORD-FAILED', pg_temp.lv('PAYMENT_ORDER_TYPE', 'SUBSCRIPTION'), 588.82, 89.82, 499, 'INR',
            pg_temp.lv('PAYMENT_STATUS', 'FAILED'), 'DemoPay', 'demo_order_failed');
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. Wallets, credit consumption and profile downloads
--    Employers 1-4 top up, then pay 50 credits for each of three downloads.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_wallet BIGINT;
    v_order  BIGINT;
    v_entry  BIGINT;
    v_used   BIGINT;
    v_user   BIGINT;
    v_cand   INTEGER;
BEGIN
    FOR i IN 1..4 LOOP
        v_user := pg_temp.d('user_recruiter', i * 2);
        INSERT INTO subscriptions.wallet (organisation_id, currency_code) VALUES (pg_temp.d('org', i), 'INR') RETURNING id INTO v_wallet;
        INSERT INTO subscriptions.payment_order
            (user_account_id, organisation_id, order_reference, order_type_lookup_value_id, gross_amount, tax_amount, net_amount, currency_code,
             payment_status_lookup_value_id, external_gateway_name, external_gateway_order_ref, external_gateway_payment_ref, paid_at)
        VALUES (pg_temp.d('user_recruiter', i * 2 - 1), pg_temp.d('org', i), 'DEMO-TOPUP-' || i, pg_temp.lv('PAYMENT_ORDER_TYPE', 'WALLET_TOPUP'),
                1180, 180, 1000, 'INR', pg_temp.lv('PAYMENT_STATUS', 'SUCCEEDED'), 'DemoPay', 'demo_topup_' || i, 'demo_topup_payment_' || i, now())
        RETURNING id INTO v_order;
        PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'CREDIT_TOPUP', 'C', 1000, 'PAYMENT_ORDER', v_order, 'Wallet top-up');

        FOR k IN 1..3 LOOP
            v_cand := i * 10 + k + 15;
            v_entry := subscriptions.fn_post_wallet_entry(v_wallet, 'DEBIT_CONSUMPTION', 'D', 50, 'CANDIDATE', pg_temp.d('candidate', v_cand), 'Profile download');
            INSERT INTO subscriptions.credit_consumption
                (wallet_id, wallet_ledger_id, user_account_id, feature_code, units_consumed, credits_charged, currency_code)
            VALUES (v_wallet, v_entry, v_user, 'PROFILE_DOWNLOAD', 1, 50, 'INR') RETURNING id INTO v_used;
            INSERT INTO subscriptions.profile_download_history
                (candidate_id, candidate_resume_id, downloaded_by_user_account_id, organisation_id, subscription_id, credit_consumption_id, download_format_lookup_value_id)
            VALUES (pg_temp.d('candidate', v_cand), pg_temp.d('resume', v_cand), v_user, pg_temp.d('org', i), pg_temp.d('subscription', i), v_used,
                    pg_temp.lv('DOWNLOAD_FORMAT', 'PDF'));
            INSERT INTO profile.profile_view_history (candidate_id, viewer_user_account_id, viewer_organisation_id, view_source_lookup_value_id)
            VALUES (pg_temp.d('candidate', v_cand), v_user, pg_temp.d('org', i), pg_temp.lv('VIEW_SOURCE', 'SEARCH'));
        END LOOP;
        IF i = 1 THEN  -- a correction is a new entry that references the original
            PERFORM subscriptions.fn_post_wallet_entry(v_wallet, 'ADJUSTMENT_REVERSAL', 'C', 50, 'WALLET_LEDGER', v_entry, 'Download failed; credit returned', v_entry);
        END IF;
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 9. Licences, seats, devices, sessions and login history (organisations 1-4)
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_licence BIGINT;
    v_seat    BIGINT;
    v_device  BIGINT;
    v_session BIGINT;
    v_user    BIGINT;
    v_email   TEXT;
    v_n       INTEGER;
    v_refused RECORD;
BEGIN
    FOR i IN 1..4 LOOP
        INSERT INTO licences.subscription_licence
            (organisation_id, subscription_id, licence_key_code, max_users, max_devices_per_user, max_active_sessions_per_user,
             licence_status_lookup_value_id, valid_from, valid_until)
        VALUES (pg_temp.d('org', i), pg_temp.d('subscription', i), 'DEMO-LICENCE-' || i, 3, 2, 2, pg_temp.lv('LICENCE_STATUS', 'ACTIVE'),
                now() - interval '40 days', now() + interval '325 days')
        RETURNING id INTO v_licence;
        INSERT INTO demo VALUES ('licence', i, v_licence);

        FOR k IN 1..2 LOOP
            v_n := i * 2 - 2 + k;
            v_user := pg_temp.d('user_recruiter', v_n);
            SELECT email INTO v_email FROM administration.user_account WHERE id = v_user;
            INSERT INTO licences.licence_seat (subscription_licence_id, user_account_id, seat_status_lookup_value_id, allocated_at, allocated_by_user_account_id)
            VALUES (v_licence, v_user, pg_temp.lv('SEAT_STATUS', 'ALLOCATED'), now() - interval '40 days', pg_temp.d('user_recruiter', i * 2 - 1))
            RETURNING id INTO v_seat;
            INSERT INTO licences.user_device
                (user_account_id, subscription_licence_id, device_fingerprint_hash, device_name, device_type_lookup_value_id, os_family, is_trusted, registered_at)
            VALUES (v_user, v_licence, 'demo-device-hash-' || v_n, 'Work laptop', pg_temp.lv('DEVICE_TYPE', 'DESKTOP'), 'Windows', TRUE, now() - interval '39 days')
            RETURNING id INTO v_device;
            INSERT INTO licences.user_session
                (user_account_id, subscription_licence_id, licence_seat_id, user_device_id, session_token_hash, issued_at, expires_at)
            VALUES (v_user, v_licence, v_seat, v_device, 'demo-session-hash-' || v_n, now() - interval '1 hour', now() + interval '30 days')
            RETURNING id INTO v_session;
            INSERT INTO licences.login_history (user_account_id, attempted_email, user_device_id, user_session_id, attempt_result_lookup_value_id, attempted_at)
            VALUES (v_user, v_email, v_device, NULL, pg_temp.lv('LOGIN_RESULT', 'INVALID_CREDENTIALS'), now() - interval '61 minutes'),
                   (v_user, v_email, v_device, v_session, pg_temp.lv('LOGIN_RESULT', 'SUCCESS'), now() - interval '1 hour');

            IF v_n = 1 THEN  -- fill the two allowed sessions; a third login is refused and audited
                INSERT INTO licences.user_session (user_account_id, subscription_licence_id, licence_seat_id, user_device_id, session_token_hash, expires_at)
                VALUES (v_user, v_licence, v_seat, v_device, 'demo-session-hash-second', now() + interval '30 days');
                SELECT * INTO v_refused FROM licences.fn_open_session(v_user, 'demo-session-hash-third', now() + interval '1 day', v_licence, v_seat, v_device);
                IF v_refused.session_id IS NOT NULL THEN RAISE EXCEPTION 'The session limit was not enforced'; END IF;
                INSERT INTO licences.login_history (user_account_id, attempted_email, user_device_id, attempt_result_lookup_value_id)
                VALUES (v_user, v_email, v_device, pg_temp.lv('LOGIN_RESULT', 'LIMIT_EXCEEDED'));
            ELSIF v_n = 8 THEN  -- a lost laptop: seat, device and session are revoked
                UPDATE licences.user_session
                SET is_active = FALSE, revoked_at = now(), revoked_by_user_account_id = pg_temp.d('user_admin', 1),
                    revocation_reason_lookup_value_id = pg_temp.lv('REVOCATION_REASON', 'DEVICE_LOST')
                WHERE id = v_session;
                INSERT INTO licences.session_revocation_event (user_session_id, revoked_by_user_account_id, revocation_reason_lookup_value_id, notes)
                VALUES (v_session, pg_temp.d('user_admin', 1), pg_temp.lv('REVOCATION_REASON', 'DEVICE_LOST'), 'Laptop reported lost');
                UPDATE licences.user_device SET is_active = FALSE, revoked_at = now() WHERE id = v_device;
                UPDATE licences.licence_seat
                SET revoked_at = now(), revoked_by_user_account_id = pg_temp.d('user_admin', 1), seat_status_lookup_value_id = pg_temp.lv('SEAT_STATUS', 'REVOKED')
                WHERE id = v_seat;
            END IF;
        END LOOP;
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 10. Sourcing and outreach
-- ---------------------------------------------------------------------------
INSERT INTO sourcing.consultant_openness (consultant_user_account_id, consultant_organisation_id, is_open_to_requests, preferred_industries_json, max_active_mandates)
SELECT id, pg_temp.d('org', 6), n <> 3, '["SOFTWARE", "HEALTHCARE"]'::JSONB, 5 FROM demo WHERE kind = 'user_consultant';

DO $$
DECLARE
    v_status TEXT;
    v_org    INTEGER;
    v_cons   INTEGER;
    v_id     BIGINT;
    v_batch  BIGINT;
BEGIN
    FOR r IN 1..5 LOOP  -- the odd jobs, which are open to consultants
        v_org := (r * 2 - 2) % 5 + 1;
        v_cons := (r - 1) % 3 + 1;
        v_status := (ARRAY['ACCEPTED', 'ACCEPTED', 'DECLINED', 'ACCEPTED', 'PENDING'])[r];
        INSERT INTO sourcing.sourcing_request
            (organisation_id, job_posting_id, requested_by_user_account_id, consultant_user_account_id, consultant_organisation_id,
             request_status_lookup_value_id, commission_terms_summary, target_submission_count, expires_at, responded_at, decline_reason)
        VALUES (pg_temp.d('org', v_org), pg_temp.d('job', r * 2 - 1), pg_temp.d('user_recruiter', v_org * 2), pg_temp.d('user_consultant', v_cons), pg_temp.d('org', 6),
                pg_temp.lv('SOURCING_REQUEST_STATUS', v_status), '8% of first-year salary', 5, now() + interval '20 days',
                CASE WHEN v_status <> 'PENDING' THEN now() - interval '8 days' END, CASE WHEN v_status = 'DECLINED' THEN 'At capacity' END)
        RETURNING id INTO v_id;
        INSERT INTO demo VALUES ('sourcing', r, v_id);
        CONTINUE WHEN v_status = 'PENDING';
        INSERT INTO sourcing.sourcing_request_response (sourcing_request_id, consultant_user_account_id, response_status_lookup_value_id, responded_at)
        VALUES (v_id, pg_temp.d('user_consultant', v_cons), pg_temp.lv('SOURCING_REQUEST_STATUS', v_status), now() - interval '8 days');
        CONTINUE WHEN v_status = 'DECLINED';
        INSERT INTO sourcing.sourcing_shortlist
            (sourcing_request_id, job_posting_id, candidate_id, submitted_by_user_account_id, shortlist_status_lookup_value_id, consultant_notes)
        SELECT v_id, pg_temp.d('job', r * 2 - 1), pg_temp.d('candidate', r * 5 + k + 30), pg_temp.d('user_consultant', v_cons),
               pg_temp.lv('SOURCING_SHORTLIST_STATUS', (ARRAY['SUBMITTED', 'ACCEPTED', 'REJECTED'])[k]), 'Relevant experience'
        FROM generate_series(1, 3) k;
    END LOOP;

    -- Bulk outreach to candidates 16-25. Organisation 1 cannot reach 20 and 21, who block it.
    FOR i IN 1..2 LOOP
        INSERT INTO sourcing.outreach_batch
            (organisation_id, job_posting_id, created_by_user_account_id, batch_name, channel_lookup_value_id, message_template, batch_status_lookup_value_id, scheduled_at, dispatched_at)
        VALUES (pg_temp.d('org', i), pg_temp.d('job', i), pg_temp.d('user_recruiter', i * 2), 'Demo campaign ' || i, pg_temp.lv('NOTIFICATION_CHANNEL', 'EMAIL'),
                'Hello {{first_name}}, a new role may suit you.', pg_temp.lv('OUTREACH_BATCH_STATUS', 'DISPATCHED'), now() - interval '6 days', now() - interval '5 days')
        RETURNING id INTO v_batch;
        INSERT INTO sourcing.outreach_recipient
            (outreach_batch_id, candidate_id, recipient_user_account_id, delivery_status_lookup_value_id, sent_at, opened_at, responded_at, failure_reason)
        SELECT v_batch, c.id, u.id, pg_temp.lv('DELIVERY_STATUS', CASE WHEN c.n = 16 THEN 'FAILED' WHEN c.n % 2 = 0 THEN 'READ' ELSE 'DELIVERED' END),
               CASE WHEN c.n <> 16 THEN now() - interval '5 days' END, CASE WHEN c.n <> 16 AND c.n % 2 = 0 THEN now() - interval '4 days' END,
               CASE WHEN c.n = 24 THEN now() - interval '3 days' END, CASE WHEN c.n = 16 THEN 'Mailbox unavailable' END
        FROM demo c JOIN demo u ON u.kind = 'user_candidate' AND u.n = c.n
        WHERE c.kind = 'candidate' AND c.n BETWEEN 16 AND 25
          AND NOT EXISTS (
              SELECT 1 FROM administration.user_block b
              WHERE b.blocker_user_account_id = u.id AND b.is_active AND (b.expires_at IS NULL OR b.expires_at > now())
                AND (b.blocked_organisation_id = pg_temp.d('org', i) OR b.blocked_user_account_id = pg_temp.d('user_recruiter', i * 2)));
        UPDATE sourcing.outreach_batch
        SET total_recipient_count = (SELECT count(*) FROM sourcing.outreach_recipient WHERE outreach_batch_id = v_batch)
        WHERE id = v_batch;
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 11. Notifications, preferences, community, support and referrals
-- ---------------------------------------------------------------------------
INSERT INTO notifications.user_privacy_setting (user_account_id, preferred_ui_language_id, show_salary_expectation, allow_gig_invitations)
SELECT u.id, a.preferred_language_id, u.n % 4 = 0, u.n % 2 = 0
FROM demo u JOIN administration.user_account a ON a.id = u.id WHERE u.kind LIKE 'user\_%';

INSERT INTO notifications.user_notification_preference
    (user_account_id, notification_type_lookup_value_id, channel_lookup_value_id, is_enabled, digest_frequency_lookup_value_id)
SELECT u.id, pg_temp.lv('NOTIFICATION_TYPE', t.code), pg_temp.lv('NOTIFICATION_CHANNEL', c.code), c.code <> 'SMS' OR u.n % 3 = 0, pg_temp.lv('DIGEST_FREQUENCY', 'IMMEDIATE')
FROM demo u
CROSS JOIN (VALUES ('APPLICATION_UPDATE'), ('JOB_ALERT')) AS t(code)
CROSS JOIN (VALUES ('IN_APP'), ('EMAIL'), ('SMS')) AS c(code)
WHERE u.kind = 'user_candidate';

INSERT INTO notifications.job_alert_preference
    (candidate_id, alert_name, job_role_id, city_id, min_salary_amount, salary_currency, frequency_lookup_value_id, last_sent_at)
SELECT id, 'My job alert', pg_temp.d('job_role', n % 5 + 1), pg_temp.d('city', n % 4 + 1), 300000, 'INR',
       pg_temp.lv('DIGEST_FREQUENCY', CASE WHEN n % 2 = 0 THEN 'DAILY' ELSE 'WEEKLY' END), now() - interval '1 day'
FROM demo WHERE kind = 'candidate' AND n <= 30;

-- One notification for every status change.
INSERT INTO notifications.notification_delivery
    (recipient_user_account_id, notification_type_lookup_value_id, channel_lookup_value_id, title, body, payload_json,
     delivery_status_lookup_value_id, external_provider_msg_ref, sent_at, read_at, failure_reason)
SELECT c.user_account_id, pg_temp.lv('NOTIFICATION_TYPE', 'APPLICATION_UPDATE'),
       pg_temp.lv('NOTIFICATION_CHANNEL', CASE WHEN h.id % 3 = 0 THEN 'EMAIL' ELSE 'IN_APP' END),
       'Application update', 'Your application is now: ' || lv.display_name || '.', jsonb_build_object('application_id', h.application_id),
       pg_temp.lv('DELIVERY_STATUS', CASE WHEN h.id % 20 = 0 THEN 'FAILED' WHEN h.id % 2 = 0 THEN 'READ' ELSE 'DELIVERED' END),
       CASE WHEN h.id % 3 = 0 THEN 'demo-msg-' || h.id END,
       CASE WHEN h.id % 20 <> 0 THEN h.changed_at END,
       CASE WHEN h.id % 20 <> 0 AND h.id % 2 = 0 THEN h.changed_at + interval '3 hours' END,
       CASE WHEN h.id % 20 = 0 THEN 'Provider timeout' END
FROM jobs_applications.application_status_history h
JOIN demo d ON d.kind = 'application' AND d.id = h.application_id
JOIN jobs_applications.application a ON a.id = h.application_id
JOIN profile.candidate c ON c.id = a.candidate_id
JOIN master_data.lookup_value lv ON lv.id = h.to_status_lookup_value_id;

INSERT INTO notifications.faq_entry (category_lookup_value_id, language_id, question, answer, sort_order, is_published)
SELECT pg_temp.lv('SUPPORT_CATEGORY', v.category), l.id, v.question, v.answer, v.sort_order, TRUE
FROM (VALUES
    ('ACCOUNT', 'en', 'How do I block a company?', 'Open your privacy settings and add the company to your block list.', 1),
    ('ACCOUNT', 'hi', 'मैं किसी कंपनी को कैसे ब्लॉक करूँ?', 'गोपनीयता सेटिंग खोलें और कंपनी को ब्लॉक सूची में जोड़ें।', 1),
    ('ACCOUNT', 'ta', 'ஒரு நிறுவனத்தை எப்படி தடுப்பது?', 'தனியுரிமை அமைப்புகளைத் திறந்து நிறுவனத்தைத் தடுப்புப் பட்டியலில் சேர்க்கவும்.', 1),
    ('BILLING', 'en', 'When is a refund paid?', 'Refunds go back to the original payment method after approval.', 2),
    ('BILLING', 'fr', 'Quand le remboursement est-il versé ?', 'Le remboursement est versé sur le moyen de paiement d''origine après validation.', 2),
    ('APPLICATIONS', 'en', 'Can I withdraw an application?', 'Yes, until it is rejected or you have joined.', 3)
) AS v(category, lang, question, answer, sort_order)
JOIN master_data.language l ON l.iso_code = v.lang AND l.deleted_at IS NULL;

DO $$
DECLARE
    v_post BIGINT;
    v_id   BIGINT;
BEGIN
    FOR i IN 1..5 LOOP
        INSERT INTO notifications.community_post (author_user_account_id, post_type_lookup_value_id, title, body, industry_id, is_pinned, moderation_status_lookup_value_id, published_at)
        VALUES (pg_temp.d('user_candidate', i), pg_temp.lv('POST_TYPE', CASE WHEN i % 2 = 0 THEN 'QUESTION' ELSE 'DISCUSSION' END), 'Demo topic ' || i,
                'How did you prepare for your last interview?', pg_temp.d('industry', i), i = 1, pg_temp.lv('MODERATION_STATUS', CASE WHEN i = 5 THEN 'PENDING' ELSE 'APPROVED' END),
                CASE WHEN i < 5 THEN now() - i * interval '1 day' END)
        RETURNING id INTO v_post;
        CONTINUE WHEN i = 5;
        INSERT INTO notifications.community_post (author_user_account_id, parent_post_id, post_type_lookup_value_id, body, moderation_status_lookup_value_id, published_at)
        VALUES (pg_temp.d('user_candidate', i + 10), v_post, pg_temp.lv('POST_TYPE', 'REPLY'), 'I practised with a friend.', pg_temp.lv('MODERATION_STATUS', 'APPROVED'), now() - i * interval '12 hours');
        INSERT INTO notifications.community_reaction (community_post_id, user_account_id, reaction_type_lookup_value_id)
        SELECT v_post, pg_temp.d('user_candidate', i + k + 20), pg_temp.lv('REACTION_TYPE', CASE WHEN k % 2 = 0 THEN 'HELPFUL' ELSE 'LIKE' END) FROM generate_series(1, 5) k;
    END LOOP;

    FOR i IN 1..5 LOOP
        INSERT INTO notifications.support_ticket
            (reporter_user_account_id, organisation_id, assigned_admin_user_account_id, category_lookup_value_id, priority_lookup_value_id, status_lookup_value_id,
             subject, description, resolution_summary, resolved_at)
        VALUES (CASE WHEN i <= 2 THEN pg_temp.d('user_recruiter', i) ELSE pg_temp.d('user_candidate', i) END, CASE WHEN i <= 2 THEN pg_temp.d('org', 1) END,
                pg_temp.d('user_admin', 1), pg_temp.lv('SUPPORT_CATEGORY', CASE WHEN i <= 2 THEN 'BILLING' ELSE 'ACCOUNT' END),
                pg_temp.lv('TICKET_PRIORITY', CASE WHEN i = 1 THEN 'HIGH' ELSE 'NORMAL' END),
                pg_temp.lv('TICKET_STATUS', (ARRAY['OPEN', 'IN_PROGRESS', 'RESOLVED', 'RESOLVED', 'OPEN'])[i]), 'Demo ticket ' || i, 'Example support request.',
                CASE WHEN i IN (3, 4) THEN 'Explained the setting to the user.' END, CASE WHEN i IN (3, 4) THEN now() - interval '1 day' END);

        INSERT INTO profile.candidate_referral
            (referrer_user_account_id, referred_candidate_id, referred_email, referral_code, referral_status_lookup_value_id, referred_at, converted_at)
        VALUES (pg_temp.d('user_candidate', i), CASE WHEN i <= 3 THEN pg_temp.d('candidate', i + 40) END, format('demo.candidate.%s@example.test', lpad((i + 40)::TEXT, 3, '0')),
                'DEMO-REF-' || i, pg_temp.lv('REFERRAL_STATUS', CASE WHEN i <= 3 THEN 'CONVERTED' ELSE 'SENT' END), now() - interval '30 days',
                CASE WHEN i <= 3 THEN now() - interval '25 days' END)
        RETURNING id INTO v_id;
        INSERT INTO notifications.referral_event (candidate_referral_id, event_type_lookup_value_id, occurred_at)
        VALUES (v_id, pg_temp.lv('REFERRAL_EVENT_TYPE', 'SENT'), now() - interval '30 days');
        IF i <= 3 THEN
            INSERT INTO notifications.referral_event (candidate_referral_id, event_type_lookup_value_id, occurred_at)
            VALUES (v_id, pg_temp.lv('REFERRAL_EVENT_TYPE', 'REGISTERED'), now() - interval '25 days');
        END IF;
    END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 12. Analytics: built from the records above, then aggregated
-- ---------------------------------------------------------------------------
INSERT INTO analytics.dim_organisation
    (source_organisation_id, legal_name, organisation_type_code, industry_name, company_size_code, verification_status_code, country_name, city_name)
SELECT o.id, o.legal_name, ot.code, i.name, cs.code, vs.code, co.name, ci.name
FROM organisation.organisation o
JOIN demo d ON d.kind = 'org' AND d.id = o.id
JOIN master_data.lookup_value ot ON ot.id = o.organisation_type_lookup_value_id
JOIN master_data.lookup_value cs ON cs.id = o.company_size_lookup_value_id
JOIN master_data.lookup_value vs ON vs.id = o.verification_status_lookup_value_id
JOIN master_data.industry i ON i.id = o.industry_id
JOIN organisation.organisation_location ol ON ol.organisation_id = o.id AND ol.is_primary
JOIN master_data.city ci ON ci.id = ol.city_id
JOIN master_data.state st ON st.id = ci.state_id
JOIN master_data.country co ON co.id = st.country_id;

INSERT INTO analytics.dim_job_posting
    (source_job_posting_id, source_organisation_id, job_title, job_role_name, industry_name, employment_type_name, publishing_status_code,
     is_open_to_consultants, vacancy_count, min_salary_amount, max_salary_amount, salary_currency)
SELECT jp.id, jp.organisation_id, jp.title, r.name, i.name, et.name, ps.code, jp.is_open_to_consultants, jp.vacancy_count,
       jp.min_salary_amount, jp.max_salary_amount, jp.salary_currency
FROM jobs_applications.job_posting jp
JOIN demo d ON d.kind = 'job' AND d.id = jp.id
JOIN master_data.job_role r ON r.id = jp.job_role_id
JOIN master_data.industry i ON i.id = jp.industry_id
JOIN master_data.employment_type et ON et.id = jp.employment_type_id
JOIN master_data.lookup_value ps ON ps.id = jp.publishing_status_lookup_value_id;

INSERT INTO analytics.dim_candidate
    (source_candidate_id, country_name, city_name, total_experience_months, availability_status_code, profile_completion_score)
SELECT c.id, co.name, ci.name, c.total_experience_months, av.code, c.profile_completion_score
FROM profile.candidate c
JOIN demo d ON d.kind = 'candidate' AND d.id = c.id
JOIN master_data.lookup_value av ON av.id = c.availability_status_lookup_value_id
JOIN master_data.city ci ON ci.id = c.current_city_id
JOIN master_data.state st ON st.id = ci.state_id
JOIN master_data.country co ON co.id = st.country_id;

INSERT INTO analytics.fact_application_pipeline
    (source_application_id, applied_date_id, stage_date_id, dim_organisation_id, dim_job_posting_id, dim_candidate_id, dim_application_stage_id,
     days_in_stage, is_hired, is_rejected)
SELECT a.id, ad.id, sd.id, o.id, j.id, c.id, s.id,
       -- Time in the current stage runs until now, unless the stage is final.
       EXTRACT(EPOCH FROM COALESCE(lead(h.changed_at) OVER (PARTITION BY a.id ORDER BY h.changed_at),
                                   CASE WHEN s.is_terminal THEN h.changed_at ELSE now() END) - h.changed_at) / 86400,
       s.stage_code = 'JOINED', s.stage_code = 'REJECTED'
FROM jobs_applications.application_status_history h
JOIN jobs_applications.application a ON a.id = h.application_id
JOIN demo d ON d.kind = 'application' AND d.id = a.id
JOIN master_data.lookup_value lv ON lv.id = h.to_status_lookup_value_id
JOIN analytics.dim_application_stage s ON s.stage_code = lv.code
JOIN analytics.dim_job_posting j ON j.source_job_posting_id = a.job_posting_id
JOIN analytics.dim_organisation o ON o.source_organisation_id = j.source_organisation_id
JOIN analytics.dim_candidate c ON c.source_candidate_id = a.candidate_id
JOIN analytics.dim_date ad ON ad.full_date = a.applied_at::DATE
JOIN analytics.dim_date sd ON sd.full_date = h.changed_at::DATE;

-- One snapshot per job, dated today.
INSERT INTO analytics.fact_job_demand
    (date_id, dim_organisation_id, dim_job_posting_id, open_vacancies_count, applications_received_count, shortlisted_count,
     interviews_conducted_count, offers_issued_count, hires_count, avg_time_to_hire_days)
SELECT today.id, o.id, j.id, GREATEST(j.vacancy_count - count(*) FILTER (WHERE s.stage_code = 'JOINED'), 0),
       count(*) FILTER (WHERE s.stage_code = 'SUBMITTED'), count(*) FILTER (WHERE s.stage_code = 'SHORTLISTED'),
       count(*) FILTER (WHERE s.stage_code = 'INTERVIEW_COMPLETED'), count(*) FILTER (WHERE s.stage_code = 'OFFER_EXTENDED'),
       count(*) FILTER (WHERE s.stage_code = 'JOINED'), avg(sd.full_date - ad.full_date) FILTER (WHERE s.stage_code = 'JOINED')
FROM analytics.dim_job_posting j
JOIN demo d ON d.kind = 'job' AND d.id = j.source_job_posting_id
JOIN analytics.dim_organisation o ON o.source_organisation_id = j.source_organisation_id
JOIN analytics.dim_date today ON today.full_date = CURRENT_DATE
JOIN analytics.fact_application_pipeline f ON f.dim_job_posting_id = j.id
JOIN analytics.dim_application_stage s ON s.id = f.dim_application_stage_id
JOIN analytics.dim_date ad ON ad.id = f.applied_date_id
JOIN analytics.dim_date sd ON sd.id = f.stage_date_id
GROUP BY today.id, o.id, j.id, j.vacancy_count;

INSERT INTO analytics.fact_revenue_transaction
    (transaction_date_id, dim_organisation_id, source_payment_order_id, transaction_type_code, gross_amount, tax_amount, net_amount, currency_code)
SELECT dd.id, o.id, po.id, ot.code, po.gross_amount, po.tax_amount, po.net_amount, po.currency_code
FROM subscriptions.payment_order po
JOIN master_data.lookup_value ot ON ot.id = po.order_type_lookup_value_id
JOIN master_data.lookup_value ps ON ps.id = po.payment_status_lookup_value_id AND ps.code = 'SUCCEEDED'
JOIN analytics.dim_date dd ON dd.full_date = po.paid_at::DATE
LEFT JOIN analytics.dim_organisation o ON o.source_organisation_id = po.organisation_id
WHERE po.order_reference LIKE 'DEMO-%';

REFRESH MATERIALIZED VIEW analytics.mv_monthly_hiring_funnel;
REFRESH MATERIALIZED VIEW analytics.mv_revenue_by_month;
REFRESH MATERIALIZED VIEW analytics.mv_organisation_recruitment_kpi;

-- ---------------------------------------------------------------------------
-- 13. Checks: any failure rolls the whole load back
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    v_table   TEXT;
    v_has_row BOOLEAN;
BEGIN
    FOR v_table IN
        SELECT c.oid::REGCLASS::TEXT
        FROM pg_class c
        WHERE c.relkind = 'r' AND NOT c.relispartition
          AND (c.relnamespace::REGNAMESPACE::TEXT IN
                   ('gig_marketplace', 'licences', 'sourcing', 'subscriptions', 'notifications', 'analytics', 'administration')
               OR c.oid::REGCLASS::TEXT IN ('organisation.organisation', 'organisation.organisation_member'))
    LOOP
        EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s)', v_table) INTO v_has_row;
        IF NOT v_has_row THEN RAISE EXCEPTION 'Demo data left % empty', v_table; END IF;
    END LOOP;
    IF EXISTS (SELECT 1 FROM monitoring.wallet_integrity) THEN
        RAISE EXCEPTION 'A wallet balance does not match its ledger';
    END IF;
    IF (SELECT count(*) FROM analytics.fact_application_pipeline f JOIN demo d ON d.kind = 'application' AND d.id = f.source_application_id)
       <> (SELECT count(*) FROM jobs_applications.application_status_history h JOIN demo d ON d.kind = 'application' AND d.id = h.application_id) THEN
        RAISE EXCEPTION 'The application facts do not match the status history';
    END IF;
END;
$$;

COMMIT;
\echo 'Demo data loaded.'
