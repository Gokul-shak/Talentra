-- Talentra — Profile queries (docket B66). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Likely duplicate profiles (same name, birth date and experience)
-- expect: rows
SELECT count(*) AS duplicate_groups, sum(profiles) AS profiles_in_groups, max(profiles) AS largest_group
FROM (SELECT count(*) AS profiles FROM profile.candidate WHERE deleted_at IS NULL
      GROUP BY first_name, last_name, date_of_birth, total_experience_months HAVING count(*) > 1) d;

-- name: Career history of one candidate
-- expect: rows
SELECT e.job_title, e.company_name, e.start_date, e.end_date, e.is_current, q.name AS qualification
FROM administration.user_account ua
JOIN profile.candidate c ON c.user_account_id = ua.id AND c.deleted_at IS NULL
JOIN profile.candidate_experience e ON e.candidate_id = c.id AND e.deleted_at IS NULL
LEFT JOIN profile.candidate_education ed ON ed.candidate_id = c.id AND ed.deleted_at IS NULL
LEFT JOIN master_data.qualification q ON q.id = ed.qualification_id
WHERE ua.email = 'demo.candidate.001@example.test'
ORDER BY e.start_date DESC;

-- name: Current jobs with an end date, or finished jobs without one
-- expect: none
SELECT id, candidate_id, is_current, end_date FROM profile.candidate_experience
WHERE deleted_at IS NULL AND is_current = (end_date IS NOT NULL);
