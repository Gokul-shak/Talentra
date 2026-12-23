-- Talentra — Licences, seats, devices and sessions queries (docket B67). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Seat use per licence
-- expect: rows
SELECT o.display_name, l.max_users, count(s.id) FILTER (WHERE s.revoked_at IS NULL) AS seats_used, l.max_devices_per_user, l.valid_until::DATE
FROM licences.subscription_licence l
JOIN organisation.organisation o ON o.id = l.organisation_id
LEFT JOIN licences.licence_seat s ON s.subscription_licence_id = l.id
WHERE l.deleted_at IS NULL
GROUP BY l.id, o.display_name ORDER BY o.display_name;

-- name: Login attempts by result
-- expect: rows
SELECT lv.code AS result, count(*) AS attempts
FROM licences.login_history h JOIN master_data.lookup_value lv ON lv.id = h.attempt_result_lookup_value_id
GROUP BY lv.code ORDER BY attempts DESC, result;

-- name: Licences or users over their seat, device or session limit
-- expect: none
SELECT 'seats' AS limit_name, l.id AS licence_id, NULL::BIGINT AS user_id FROM licences.subscription_licence l
JOIN licences.licence_seat s ON s.subscription_licence_id = l.id AND s.revoked_at IS NULL
GROUP BY l.id HAVING count(*) > l.max_users
UNION ALL
SELECT 'devices', l.id, d.user_account_id FROM licences.subscription_licence l
JOIN licences.user_device d ON d.subscription_licence_id = l.id AND d.is_active AND d.revoked_at IS NULL
GROUP BY l.id, d.user_account_id HAVING count(*) > l.max_devices_per_user
UNION ALL
SELECT 'sessions', l.id, s.user_account_id FROM licences.subscription_licence l
JOIN licences.user_session s ON s.subscription_licence_id = l.id AND s.is_active AND s.revoked_at IS NULL AND s.expires_at > now()
GROUP BY l.id, s.user_account_id HAVING count(*) > l.max_active_sessions_per_user;
