-- Talentra — Jobs and Applications queries (docket B66). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Hiring pipeline per demo job
-- expect: rows
SELECT j.reference_code, j.title, count(DISTINCT a.id) AS applications, count(DISTINCT s.application_id) AS shortlisted,
       count(DISTINCT i.application_id) AS interviewed, count(DISTINCT o.application_id) AS offered,
       count(DISTINCT oc.application_id) FILTER (WHERE oc.actual_joining_date IS NOT NULL) AS joined
FROM jobs_applications.job_posting j
JOIN jobs_applications.application a ON a.job_posting_id = j.id AND a.deleted_at IS NULL
LEFT JOIN jobs_applications.application_shortlist s ON s.application_id = a.id AND s.is_active
LEFT JOIN jobs_applications.interview i ON i.application_id = a.id AND i.deleted_at IS NULL
LEFT JOIN jobs_applications.job_offer o ON o.application_id = a.id AND o.deleted_at IS NULL
LEFT JOIN jobs_applications.application_outcome oc ON oc.application_id = a.id
WHERE j.reference_code LIKE 'DEMO-JOB-%' AND j.deleted_at IS NULL
GROUP BY j.id ORDER BY j.id;

-- name: Upcoming interviews with their panel
-- expect: rows
SELECT j.title, i.round_number, t.code AS interview_type, count(p.id) AS panelists
FROM jobs_applications.interview i
JOIN jobs_applications.application a ON a.id = i.application_id
JOIN jobs_applications.job_posting j ON j.id = a.job_posting_id
JOIN master_data.lookup_value t ON t.id = i.interview_type_lookup_value_id
JOIN master_data.lookup_value st ON st.id = i.interview_status_lookup_value_id AND st.code = 'SCHEDULED'
LEFT JOIN jobs_applications.interview_panelist p ON p.interview_id = i.id
WHERE i.deleted_at IS NULL
GROUP BY i.id, j.title, t.code ORDER BY i.scheduled_start_at, i.id LIMIT 10;

-- name: Applications whose status differs from the last entry in their history
-- expect: none
SELECT a.id, a.current_status_lookup_value_id, h.to_status_lookup_value_id AS last_recorded
FROM jobs_applications.application a
JOIN LATERAL (SELECT to_status_lookup_value_id FROM jobs_applications.application_status_history
              WHERE application_id = a.id ORDER BY changed_at DESC, id DESC LIMIT 1) h ON TRUE
WHERE a.id IN (SELECT application_id FROM jobs_applications.application_status_history)
  AND h.to_status_lookup_value_id <> a.current_status_lookup_value_id;
