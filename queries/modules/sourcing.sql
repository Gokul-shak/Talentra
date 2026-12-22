-- Talentra — Sourcing and consultant queries (docket B68). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Sourcing requests by status and candidates submitted
-- expect: rows
SELECT st.code AS status, count(DISTINCT r.id) AS requests, count(s.id) AS candidates_submitted
FROM sourcing.sourcing_request r
JOIN master_data.lookup_value st ON st.id = r.request_status_lookup_value_id
LEFT JOIN sourcing.sourcing_shortlist s ON s.sourcing_request_id = r.id AND s.deleted_at IS NULL
WHERE r.deleted_at IS NULL
GROUP BY st.code ORDER BY requests DESC, status;

-- name: Outreach results per batch
-- expect: rows
SELECT b.batch_name, count(*) AS recipients, count(r.sent_at) AS sent, count(r.opened_at) AS opened, count(r.responded_at) AS responded
FROM sourcing.outreach_batch b JOIN sourcing.outreach_recipient r ON r.outreach_batch_id = b.id
WHERE b.deleted_at IS NULL
GROUP BY b.id ORDER BY b.id;

-- name: Requests on jobs closed to consultants, or outreach to people who blocked the sender
-- expect: none
SELECT 'job closed to consultants' AS problem, r.id FROM sourcing.sourcing_request r
JOIN jobs_applications.job_posting j ON j.id = r.job_posting_id
WHERE r.deleted_at IS NULL AND NOT j.is_open_to_consultants
UNION ALL
SELECT 'blocked recipient', r.id FROM sourcing.outreach_recipient r
JOIN sourcing.outreach_batch b ON b.id = r.outreach_batch_id
JOIN profile.candidate c ON c.id = r.candidate_id
JOIN administration.user_block ub ON ub.blocker_user_account_id = c.user_account_id AND ub.is_active AND ub.deleted_at IS NULL
 AND (ub.expires_at IS NULL OR ub.expires_at > now())
 AND (ub.blocked_organisation_id = b.organisation_id OR ub.blocked_user_account_id = b.created_by_user_account_id);
