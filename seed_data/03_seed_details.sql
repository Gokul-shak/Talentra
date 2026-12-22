-- =============================================================================
-- Talentra — Demo details (docket B60, B61)
-- Fills the reference, profile and hiring tables that 02_seed_demo.sql leaves empty:
-- translations, qualifications, career history, screening, interviews, offers, outcomes.
-- Fictional data. Dates follow each application's status history.
--
--   psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/03_seed_details.sql
--
-- Needs 02_seed_demo.sql. Running it again changes nothing.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_encoding = 'UTF8';

SELECT EXISTS (SELECT 1 FROM profile.resume_template WHERE code = 'DEMO_CLASSIC') AS details_loaded \gset
\if :details_loaded
    \echo 'Demo details are already loaded; nothing to do.'
    \quit
\endif

BEGIN;
SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', TRUE),
       set_config('talentra.app_user_id', (SELECT id::TEXT FROM administration.user_account WHERE email = 'demo.admin@example.test'), TRUE);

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

-- ---------------------------------------------------------------------------
-- 1. Reference data
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE new_lookup (type_code TEXT, type_name TEXT, codes TEXT[]) ON COMMIT DROP;
INSERT INTO new_lookup VALUES
    ('QUALIFICATION_LEVEL', 'Qualification Level', ARRAY['SCHOOL','DIPLOMA','BACHELOR','MASTER','CERTIFICATE']),
    ('GRADE_SCALE', 'Grade Scale', ARRAY['CGPA_10','PERCENTAGE']),
    ('LANGUAGE_PROFICIENCY', 'Language Proficiency', ARRAY['BASIC','CONVERSATIONAL','FLUENT','NATIVE']),
    ('CONTACT_TYPE', 'Contact Type', ARRAY['EMAIL','PHONE']),
    ('CANDIDATE_ACTIVITY_TYPE', 'Candidate Activity Type', ARRAY['LOGIN','PROFILE_UPDATE','APPLICATION_SUBMITTED']),
    ('ASSESSMENT_ATTEMPT_STATUS', 'Assessment Attempt Status', ARRAY['PASSED','FAILED']),
    ('ENROLMENT_STATUS', 'Enrolment Status', ARRAY['IN_PROGRESS','COMPLETED']),
    ('REQUIREMENT_LEVEL', 'Requirement Level', ARRAY['MANDATORY','PREFERRED']),
    ('QUESTION_TYPE', 'Question Type', ARRAY['TEXT','YES_NO']),
    ('SHORTLIST_STAGE', 'Shortlist Stage', ARRAY['INITIAL','FINAL']),
    ('INTERVIEW_TYPE', 'Interview Type', ARRAY['VIDEO','IN_PERSON']),
    ('INTERVIEW_STATUS', 'Interview Status', ARRAY['SCHEDULED','COMPLETED']),
    ('INTERVIEW_RECOMMENDATION', 'Interview Recommendation', ARRAY['PROCEED','HOLD','REJECT']),
    ('PANEL_ROLE', 'Interview Panel Role', ARRAY['LEAD','MEMBER']),
    ('OFFER_STATUS', 'Offer Status', ARRAY['ISSUED','ACCEPTED']),
    ('OUTCOME_REASON', 'Outcome Reason', ARRAY['POSITION_FILLED','SKILLS_MISMATCH','CANDIDATE_CHOICE']);
INSERT INTO master_data.lookup_type (code, name, description, is_system)
SELECT type_code, type_name, 'Demo reference data', TRUE FROM new_lookup n
WHERE NOT EXISTS (SELECT 1 FROM master_data.lookup_type t WHERE t.code = n.type_code AND t.deleted_at IS NULL);
INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order, is_default)
SELECT t.id, c.code, initcap(replace(c.code, '_', ' ')), c.n, FALSE
FROM new_lookup n
JOIN master_data.lookup_type t ON t.code = n.type_code AND t.deleted_at IS NULL
CROSS JOIN LATERAL unnest(n.codes) WITH ORDINALITY AS c(code, n)
WHERE NOT EXISTS (SELECT 1 FROM master_data.lookup_value v WHERE v.lookup_type_id = t.id AND v.code = c.code AND v.deleted_at IS NULL);

INSERT INTO master_data.qualification (code, name, level_lookup_value_id)
SELECT v.code, v.name, pg_temp.lv('QUALIFICATION_LEVEL', v.level)
FROM (VALUES ('HSC', 'Higher Secondary Certificate', 'SCHOOL'), ('DIP_RETAIL', 'Diploma in Retail Management', 'DIPLOMA'),
             ('BSC_NURSING', 'BSc Nursing', 'BACHELOR'), ('BTECH_CS', 'BTech Computer Science', 'BACHELOR'),
             ('BCOM', 'Bachelor of Commerce', 'BACHELOR'), ('MBA', 'Master of Business Administration', 'MASTER'),
             ('CERT_FIRST_AID', 'First Aid Certificate', 'CERTIFICATE')) AS v(code, name, level)
WHERE NOT EXISTS (SELECT 1 FROM master_data.qualification q WHERE q.code = v.code AND q.deleted_at IS NULL);

-- French has no WITHDRAWN label, so the fallback to the default language can be seen.
INSERT INTO master_data.lookup_value_translation (lookup_value_id, language_id, translated_name)
SELECT pg_temp.lv('APPLICATION_STATUS', t.code), l.id, x.label
FROM (VALUES
    ('SUBMITTED', 'जमा किया गया', 'சமர்ப்பிக்கப்பட்டது', 'Soumise', 'تم التقديم'),
    ('SCREENING', 'प्रारंभिक जाँच', 'முதற்கட்ட ஆய்வு', 'Présélection', 'الفرز الأولي'),
    ('SHORTLISTED', 'चयन सूची में', 'தேர்வுப் பட்டியலில்', 'Retenue', 'في القائمة المختصرة'),
    ('INTERVIEW_SCHEDULED', 'साक्षात्कार निर्धारित', 'நேர்காணல் திட்டமிடப்பட்டது', 'Entretien prévu', 'تم تحديد المقابلة'),
    ('INTERVIEW_COMPLETED', 'साक्षात्कार पूर्ण', 'நேர்காணல் முடிந்தது', 'Entretien terminé', 'اكتملت المقابلة'),
    ('OFFER_EXTENDED', 'प्रस्ताव दिया गया', 'பணி வாய்ப்பு வழங்கப்பட்டது', 'Offre envoyée', 'تم تقديم العرض'),
    ('OFFER_ACCEPTED', 'प्रस्ताव स्वीकृत', 'பணி வாய்ப்பு ஏற்கப்பட்டது', 'Offre acceptée', 'تم قبول العرض'),
    ('JOINED', 'कार्यभार ग्रहण किया', 'பணியில் சேர்ந்தார்', 'Embauché', 'تم الانضمام'),
    ('REJECTED', 'अस्वीकृत', 'நிராகரிக்கப்பட்டது', 'Refusée', 'مرفوض'),
    ('WITHDRAWN', 'वापस लिया गया', 'திரும்பப் பெறப்பட்டது', NULL, 'تم السحب')) AS t(code, hi, ta, fr, ar)
CROSS JOIN LATERAL (VALUES ('hi', t.hi), ('ta', t.ta), ('fr', t.fr), ('ar', t.ar)) AS x(iso, label)
JOIN master_data.language l ON l.iso_code = x.iso AND l.deleted_at IS NULL
WHERE x.label IS NOT NULL
ON CONFLICT DO NOTHING;

INSERT INTO master_data.ui_translation_key (translation_key, module_code, default_text) VALUES
    ('job.apply', 'jobs_applications', 'Apply'), ('job.search', 'jobs_applications', 'Search jobs'),
    ('profile.save', 'profile', 'Save'), ('common.sign_out', 'administration', 'Sign out')
ON CONFLICT DO NOTHING;
INSERT INTO master_data.ui_translation (ui_translation_key_id, language_id, translated_text)
SELECT k.id, l.id, x.label
FROM (VALUES ('job.apply', 'आवेदन करें', 'விண்ணப்பிக்கவும்', 'Postuler', 'تقديم'),
             ('job.search', 'नौकरी खोजें', 'வேலை தேடுக', 'Rechercher des emplois', 'البحث عن وظائف'),
             ('profile.save', 'सहेजें', 'சேமி', 'Enregistrer', 'حفظ'),
             ('common.sign_out', 'साइन आउट', 'வெளியேறு', 'Se déconnecter', 'تسجيل الخروج')) AS t(key, hi, ta, fr, ar)
CROSS JOIN LATERAL (VALUES ('hi', t.hi), ('ta', t.ta), ('fr', t.fr), ('ar', t.ar)) AS x(iso, label)
JOIN master_data.ui_translation_key k ON k.translation_key = t.key
JOIN master_data.language l ON l.iso_code = x.iso AND l.deleted_at IS NULL
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Profiles of the 60 demo candidates
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE cand ON COMMIT DROP AS
SELECT substring(ua.email::TEXT FROM '([0-9]+)@')::INTEGER AS n, c.id, c.user_account_id AS user_id, ua.email::TEXT AS email,
       (ARRAY['STORE_MANAGER','WAREHOUSE_ASSOCIATE','STAFF_NURSE','BACKEND_ENGINEER','FRONT_OFFICE_EXECUTIVE'])
           [substring(ua.email::TEXT FROM '([0-9]+)@')::INTEGER % 5 + 1] AS role_code
FROM profile.candidate c JOIN administration.user_account ua ON ua.id = c.user_account_id
WHERE ua.email::TEXT LIKE 'demo.candidate.%@example.test';
CREATE TEMP TABLE city_list ON COMMIT DROP AS
SELECT id, row_number() OVER (ORDER BY id) - 1 AS n, count(*) OVER () AS total FROM master_data.city WHERE deleted_at IS NULL;

INSERT INTO profile.candidate_contact (candidate_id, contact_type_lookup_value_id, contact_value, is_primary, is_verified)
SELECT id, pg_temp.lv('CONTACT_TYPE', 'EMAIL'), email, TRUE, TRUE FROM cand;

INSERT INTO profile.candidate_education
    (candidate_id, qualification_id, institution_name, field_of_study, start_date, end_date, grade_value, grade_scale_lookup_value_id)
SELECT c.id, q.id, 'Demo College ' || (c.n % 6 + 1), q.name, make_date(2008 + c.n % 6, 7, 1), make_date(2011 + c.n % 6, 5, 31),
       round(6 + (c.n % 35) / 10.0, 1)::TEXT, pg_temp.lv('GRADE_SCALE', 'CGPA_10')
FROM cand c JOIN master_data.qualification q ON q.deleted_at IS NULL AND q.code =
    CASE c.role_code WHEN 'STAFF_NURSE' THEN 'BSC_NURSING' WHEN 'BACKEND_ENGINEER' THEN 'BTECH_CS' WHEN 'STORE_MANAGER' THEN 'DIP_RETAIL' ELSE 'BCOM' END;

INSERT INTO profile.candidate_qualification (candidate_id, qualification_id, issuing_authority, credential_ref, obtained_date, expiry_date, is_verified)
SELECT c.id, q.id, 'Demo Safety Council', 'DEMO-CERT-' || c.n, CURRENT_DATE - 400, CURRENT_DATE + 330, c.n % 2 = 0
FROM cand c JOIN master_data.qualification q ON q.code = 'CERT_FIRST_AID' AND q.deleted_at IS NULL WHERE c.n % 3 = 0;

-- One finished job and one current job each.
INSERT INTO profile.candidate_experience
    (candidate_id, company_name, job_role_id, job_title, employment_type_id, work_type_id, city_id, start_date, end_date, is_current)
SELECT c.id, 'Demo Company ' || (c.n + j.k * 3) % 9 + 1, r.id, CASE WHEN j.k = 1 THEN 'Junior ' ELSE '' END || r.name, et.id, wt.id, city.id,
       CASE WHEN j.k = 1 THEN make_date(2015 + c.n % 4, 6, 1) ELSE make_date(2020 + c.n % 4, 1, 1) END,
       CASE WHEN j.k = 1 THEN make_date(2019 + c.n % 4, 12, 31) END, j.k = 2
FROM cand c
CROSS JOIN generate_series(1, 2) AS j(k)
JOIN master_data.job_role r ON r.code = c.role_code AND r.deleted_at IS NULL
JOIN master_data.employment_type et ON et.code = 'FULL_TIME' AND et.deleted_at IS NULL
JOIN master_data.work_type wt ON wt.code = 'ON_SITE' AND wt.deleted_at IS NULL
JOIN city_list city ON city.n = c.n % city.total;

INSERT INTO profile.candidate_language (candidate_id, language_id, proficiency_lookup_value_id, can_read, can_write, can_speak)
SELECT c.id, l.id, pg_temp.lv('LANGUAGE_PROFICIENCY', CASE WHEN l.iso_code = 'en' THEN 'FLUENT' ELSE 'NATIVE' END), TRUE, TRUE, TRUE
FROM cand c JOIN master_data.language l ON l.deleted_at IS NULL
    AND l.iso_code IN ('en', (ARRAY['hi','ta','fr','ar'])[c.n % 4 + 1]);

INSERT INTO profile.candidate_project (candidate_id, title, role_name, start_date, end_date, summary)
SELECT id, 'Demo project ' || n, 'Lead', DATE '2023-01-01', DATE '2023-06-30', 'Improved a daily process and measured the result.' FROM cand WHERE n % 2 = 0;

INSERT INTO profile.assessment (code, title, skill_id, provider_name, max_score, passing_score)
SELECT 'DEMO_SERVICE', 'Customer service basics', (SELECT id FROM master_data.skill WHERE code = 'CUSTOMER_SUPPORT' AND deleted_at IS NULL), 'Demo Assessments', 100, 60;
INSERT INTO profile.candidate_assessment (candidate_id, assessment_id, score_obtained, percentile, attempt_status_lookup_value_id, attempted_at)
SELECT c.id, a.id, s.score, s.score - 5, pg_temp.lv('ASSESSMENT_ATTEMPT_STATUS', CASE WHEN s.score >= a.passing_score THEN 'PASSED' ELSE 'FAILED' END), now() - interval '40 days'
FROM cand c JOIN profile.assessment a ON a.code = 'DEMO_SERVICE' CROSS JOIN LATERAL (SELECT 45 + c.n % 50 AS score) s WHERE c.n % 2 = 1;

INSERT INTO profile.candidate_course_enrolment
    (candidate_id, course_title, provider_name, enrolment_status_lookup_value_id, progress_percent, enrolled_at, completed_at)
SELECT id, 'Workplace safety', 'Demo Learning', pg_temp.lv('ENROLMENT_STATUS', CASE WHEN n % 8 = 0 THEN 'COMPLETED' ELSE 'IN_PROGRESS' END),
       CASE WHEN n % 8 = 0 THEN 100 ELSE 40 END, now() - interval '60 days', CASE WHEN n % 8 = 0 THEN now() - interval '10 days' END
FROM cand WHERE n % 4 = 0;

INSERT INTO profile.resume_template (code, name, template_schema_ref, is_premium) VALUES
    ('DEMO_CLASSIC', 'Classic', 'templates/classic.json', FALSE), ('DEMO_MODERN', 'Modern', 'templates/modern.json', TRUE);
INSERT INTO profile.candidate_bookmark (candidate_id, target_entity_type, target_entity_id)
SELECT c.id, 'JOB_POSTING', j.id FROM cand c JOIN jobs_applications.job_posting j ON j.reference_code = 'DEMO-JOB-' || (c.n % 10 + 1) WHERE c.n <= 20;
INSERT INTO profile.profile_completion_snapshot (candidate_id, overall_score, section_scores, missing_sections)
SELECT c.id, p.profile_completion_score, jsonb_build_object('education', 100, 'experience', 100, 'projects', CASE WHEN c.n % 2 = 0 THEN 100 ELSE 0 END),
       CASE WHEN c.n % 2 = 0 THEN '[]'::JSONB ELSE '["projects"]'::JSONB END
FROM cand c JOIN profile.candidate p ON p.id = c.id;
INSERT INTO profile.candidate_activity_history (candidate_id, activity_type_lookup_value_id, occurred_at)
SELECT c.id, pg_temp.lv('CANDIDATE_ACTIVITY_TYPE', a.code), now() - (c.n % 20 + a.days) * interval '1 day'
FROM cand c CROSS JOIN (VALUES ('LOGIN', 1), ('PROFILE_UPDATE', 2)) AS a(code, days);

-- ---------------------------------------------------------------------------
-- 3. Jobs, screening and the hiring pipeline of the 10 demo jobs
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE job ON COMMIT DROP AS
SELECT substring(reference_code FROM '([0-9]+)$')::INTEGER AS n, id, organisation_id, hiring_manager_user_account_id AS manager_id,
       primary_city_id, max_salary_amount, salary_currency
FROM jobs_applications.job_posting WHERE reference_code LIKE 'DEMO-JOB-%';
CREATE TEMP TABLE app ON COMMIT DROP AS  -- when each application reached each stage
SELECT a.id, a.job_posting_id, a.candidate_id, a.applied_at, j.manager_id, j.max_salary_amount, j.salary_currency, s.code AS status, t.*,
       row_number() OVER (PARTITION BY a.job_posting_id ORDER BY a.applied_at, a.id) AS n
FROM jobs_applications.application a
JOIN job j ON j.id = a.job_posting_id
JOIN master_data.lookup_value s ON s.id = a.current_status_lookup_value_id
CROSS JOIN LATERAL (
    SELECT max(h.changed_at) FILTER (WHERE v.code = 'SHORTLISTED') AS shortlisted_at, max(h.changed_at) FILTER (WHERE v.code = 'INTERVIEW_SCHEDULED') AS scheduled_at,
           max(h.changed_at) FILTER (WHERE v.code = 'INTERVIEW_COMPLETED') AS interviewed_at, max(h.changed_at) FILTER (WHERE v.code = 'OFFER_EXTENDED') AS offered_at,
           max(h.changed_at) FILTER (WHERE v.code = 'OFFER_ACCEPTED') AS accepted_at, max(h.changed_at) AS last_at
    FROM jobs_applications.application_status_history h JOIN master_data.lookup_value v ON v.id = h.to_status_lookup_value_id
    WHERE h.application_id = a.id) t;

INSERT INTO master_data.job_role_industry (job_role_id, industry_id, is_primary)
SELECT DISTINCT p.job_role_id, p.industry_id, TRUE
FROM jobs_applications.job_posting p JOIN job j ON j.id = p.id
WHERE p.job_role_id IS NOT NULL AND p.industry_id IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM master_data.job_role_industry x WHERE x.job_role_id = p.job_role_id);
INSERT INTO jobs_applications.job_location (job_posting_id, city_id, is_primary) SELECT id, primary_city_id, TRUE FROM job WHERE primary_city_id IS NOT NULL;
INSERT INTO jobs_applications.job_work_type (job_posting_id, work_type_id, is_primary)
SELECT j.id, w.id, TRUE FROM job j JOIN master_data.work_type w ON w.deleted_at IS NULL AND w.code = CASE WHEN j.n % 5 = 4 THEN 'HYBRID' ELSE 'ON_SITE' END;
INSERT INTO jobs_applications.job_required_skill (job_posting_id, skill_id, requirement_level_lookup_value_id, min_proficiency_lookup_value_id, min_years_experience)
SELECT j.id, s.id, pg_temp.lv('REQUIREMENT_LEVEL', x.level), pg_temp.lv('SKILL_PROFICIENCY', 'INTERMEDIATE'), 1
FROM job j CROSS JOIN (VALUES ('CUSTOMER_SUPPORT', 'MANDATORY'), ('DATA_ENTRY', 'PREFERRED')) AS x(code, level)
JOIN master_data.skill s ON s.code = x.code AND s.deleted_at IS NULL;
INSERT INTO jobs_applications.job_required_qualification (job_posting_id, qualification_id, is_mandatory)
SELECT j.id, q.id, j.n % 5 = 3 FROM job j JOIN master_data.qualification q ON q.deleted_at IS NULL
    AND q.code = CASE j.n % 5 WHEN 3 THEN 'BSC_NURSING' WHEN 4 THEN 'BTECH_CS' ELSE 'HSC' END;

INSERT INTO jobs_applications.questionnaire (organisation_id, job_posting_id, title) SELECT organisation_id, id, 'Screening questions' FROM job;
INSERT INTO jobs_applications.questionnaire_question (questionnaire_id, question_text, question_type_lookup_value_id, options_json, is_required, sort_order)
SELECT q.id, x.question, pg_temp.lv('QUESTION_TYPE', x.kind), x.options, TRUE, x.n
FROM jobs_applications.questionnaire q JOIN job j ON j.id = q.job_posting_id
CROSS JOIN (VALUES (1, 'Can you work weekends?', 'YES_NO', '["Yes","No"]'::JSONB), (2, 'Why does this job interest you?', 'TEXT', NULL)) AS x(n, question, kind, options);
INSERT INTO jobs_applications.application_answer (application_id, questionnaire_question_id, answer_text)
SELECT a.id, qq.id, CASE WHEN qq.sort_order = 2 THEN 'It matches my experience.' WHEN a.n % 4 = 0 THEN 'No' ELSE 'Yes' END
FROM app a JOIN jobs_applications.questionnaire q ON q.job_posting_id = a.job_posting_id
JOIN jobs_applications.questionnaire_question qq ON qq.questionnaire_id = q.id;

INSERT INTO jobs_applications.application_shortlist (application_id, job_posting_id, shortlisted_by_user_account_id, shortlist_stage_lookup_value_id, rank_order, shortlisted_at)
SELECT id, job_posting_id, manager_id, pg_temp.lv('SHORTLIST_STAGE', 'INITIAL'), n, shortlisted_at FROM app WHERE shortlisted_at IS NOT NULL;
INSERT INTO jobs_applications.interview
    (application_id, round_number, interview_type_lookup_value_id, interview_status_lookup_value_id, scheduled_start_at, scheduled_end_at, rating_score, recommendation_lookup_value_id)
SELECT id, 1, pg_temp.lv('INTERVIEW_TYPE', CASE WHEN n % 2 = 0 THEN 'VIDEO' ELSE 'IN_PERSON' END),
       pg_temp.lv('INTERVIEW_STATUS', CASE WHEN interviewed_at IS NULL THEN 'SCHEDULED' ELSE 'COMPLETED' END),
       COALESCE(interviewed_at, now() + interval '3 days') - interval '1 hour', COALESCE(interviewed_at, now() + interval '3 days'),
       CASE WHEN interviewed_at IS NOT NULL THEN CASE WHEN offered_at IS NULL THEN 5.5 ELSE 7.5 + n % 5 * 0.5 END END,
       CASE WHEN interviewed_at IS NOT NULL THEN pg_temp.lv('INTERVIEW_RECOMMENDATION', CASE WHEN offered_at IS NULL THEN 'HOLD' ELSE 'PROCEED' END) END
FROM app WHERE scheduled_at IS NOT NULL;
INSERT INTO jobs_applications.interview_panelist (interview_id, user_account_id, role_in_panel_lookup_value_id, score, submitted_at)
SELECT i.id, a.manager_id, pg_temp.lv('PANEL_ROLE', 'LEAD'), i.rating_score, a.interviewed_at
FROM jobs_applications.interview i JOIN app a ON a.id = i.application_id;
INSERT INTO jobs_applications.job_offer
    (application_id, offered_salary_amount, offered_salary_currency, offered_joining_date, offer_expiry_at, offer_status_lookup_value_id, issued_at, responded_at)
SELECT id, max_salary_amount * 0.9, salary_currency, (COALESCE(accepted_at, offered_at) + interval '30 days')::DATE, offered_at + interval '14 days',
       pg_temp.lv('OFFER_STATUS', CASE WHEN accepted_at IS NULL THEN 'ISSUED' ELSE 'ACCEPTED' END), offered_at, accepted_at
FROM app WHERE offered_at IS NOT NULL;
INSERT INTO jobs_applications.application_outcome
    (application_id, outcome_type_lookup_value_id, outcome_reason_lookup_value_id, actual_joining_date, recorded_by_user_account_id, recorded_at)
SELECT id, pg_temp.lv('OUTCOME_TYPE', status),
       CASE status WHEN 'REJECTED' THEN pg_temp.lv('OUTCOME_REASON', 'SKILLS_MISMATCH') WHEN 'WITHDRAWN' THEN pg_temp.lv('OUTCOME_REASON', 'CANDIDATE_CHOICE') END,
       CASE WHEN status = 'JOINED' THEN last_at::DATE END, manager_id, last_at
FROM app WHERE status IN ('JOINED', 'REJECTED', 'WITHDRAWN');
INSERT INTO jobs_applications.job_search_history (user_account_id, candidate_id, search_query, filters_json, result_count, searched_at)
SELECT user_id, id, lower(replace(role_code, '_', ' ')), '{"work_type":"ON_SITE"}', 2, now() - (n % 14) * interval '1 day' FROM cand;

-- ---------------------------------------------------------------------------
-- 4. Organisation reviews and talent pools
-- ---------------------------------------------------------------------------
INSERT INTO organisation.organisation_verification_review (organisation_id, reviewer_user_account_id, previous_status_lookup_value_id, new_status_lookup_value_id, review_notes, reviewed_at)
SELECT DISTINCT o.id, admin.id, pg_temp.lv('VERIFICATION_STATUS', 'PENDING'), o.verification_status_lookup_value_id, 'Demo review', COALESCE(o.verified_at, now())
FROM organisation.organisation o JOIN job j ON j.organisation_id = o.id
CROSS JOIN (SELECT id FROM administration.user_account WHERE email = 'demo.admin@example.test') admin;
INSERT INTO profile.profile_shortlist (organisation_id, candidate_id, shortlist_name, created_by_user_account_id)
SELECT DISTINCT j.organisation_id, a.candidate_id, 'Future openings', j.manager_id
FROM app a JOIN job j ON j.id = a.job_posting_id
JOIN profile.candidate c ON c.id = a.candidate_id
WHERE a.interviewed_at IS NOT NULL AND a.offered_at IS NULL
  AND NOT EXISTS (SELECT 1 FROM administration.user_block b WHERE b.blocker_user_account_id = c.user_account_id AND b.blocked_organisation_id = j.organisation_id);

-- Every table must now hold data; any empty one rolls the load back.
DO $$
DECLARE
    v_table   TEXT;
    v_has_row BOOLEAN;
BEGIN
    FOR v_table IN SELECT c.oid::REGCLASS::TEXT FROM pg_class c JOIN pg_attribute a ON a.attrelid = c.oid AND a.attname = 'created_by'
                   WHERE c.relkind = 'r' AND NOT c.relispartition
    LOOP
        EXECUTE format('SELECT EXISTS (SELECT 1 FROM %s)', v_table) INTO v_has_row;
        IF NOT v_has_row THEN RAISE EXCEPTION 'Demo details left % empty', v_table; END IF;
    END LOOP;
END;
$$;
COMMIT;
\echo 'Demo details loaded.'
