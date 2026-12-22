-- Talentra — Access control demo for the panel talk.
-- Shows the same table through three people's eyes. Everything is rolled back.
--   psql.exe -U postgres -d talentra -q -f presentation/demo_access_control.sql
-- Needs seed_data/02_seed_demo.sql.
\set ON_ERROR_STOP on
\pset footer off
SELECT j1.organisation_id AS org1, j1.id AS job1, j2.id AS job2,
       (SELECT m.user_account_id FROM organisation.organisation_member m JOIN administration.user_account u ON u.id = m.user_account_id
        WHERE m.organisation_id = j1.organisation_id AND m.is_active AND u.email::TEXT LIKE 'demo.recruiter.%' ORDER BY m.id LIMIT 1) AS recruiter,
       (SELECT id FROM administration.user_account WHERE email = 'demo.candidate.001@example.test') AS candidate
FROM jobs_applications.job_posting j1, jobs_applications.job_posting j2
WHERE j1.reference_code = 'DEMO-JOB-1' AND j2.reference_code = 'DEMO-JOB-2' \gset

SELECT string_agg(id::TEXT, ',') AS demo_jobs FROM jobs_applications.job_posting WHERE reference_code LIKE 'DEMO-JOB-%' \gset

BEGIN;
SET LOCAL ROLE talentra_app;  -- the limited login the application uses

\echo '1. Recruiter at the first company: how many applications can they see?'
SELECT set_config('talentra.app_user_id', :'recruiter', TRUE), set_config('talentra.app_persona', 'RECRUITER', TRUE) \gset ignore_
SELECT count(*) FILTER (WHERE job_posting_id = :job1) AS own_company_job,
       count(*) FILTER (WHERE job_posting_id = :job2) AS other_company_job
FROM jobs_applications.application WHERE job_posting_id IN (:job1, :job2);

\echo '2. The same recruiter tries to rewrite a candidate''s cover note:'
\set ON_ERROR_STOP off
SAVEPOINT attempt;
UPDATE jobs_applications.application SET cover_note = 'changed' WHERE job_posting_id = :job1;
ROLLBACK TO attempt;
\echo
\echo '3. The same recruiter tries to read passwords:'
SELECT password_hash FROM administration.user_credential;
ROLLBACK TO attempt;
\set ON_ERROR_STOP on
\echo
\echo '4. A candidate: how many of the 120 demo applications can they see?'
SELECT set_config('talentra.app_user_id', :'candidate', TRUE), set_config('talentra.app_persona', 'CANDIDATE', TRUE) \gset ignore_
SELECT count(*) AS applications_visible, count(DISTINCT candidate_id) AS different_people
FROM jobs_applications.application WHERE job_posting_id IN (:demo_jobs);
ROLLBACK;
