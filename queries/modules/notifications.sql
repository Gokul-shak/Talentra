-- Talentra — Notifications and community queries (docket B67). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Delivery results per channel
-- expect: rows
SELECT ch.code AS channel, st.code AS status, count(*) AS notifications
FROM notifications.notification_delivery d
JOIN master_data.lookup_value ch ON ch.id = d.channel_lookup_value_id
JOIN master_data.lookup_value st ON st.id = d.delivery_status_lookup_value_id
GROUP BY ch.code, st.code ORDER BY channel, status;

-- name: Community posts with replies and reactions
-- expect: rows
SELECT p.title, (SELECT count(*) FROM notifications.community_post r WHERE r.parent_post_id = p.id AND r.deleted_at IS NULL) AS replies,
       (SELECT count(*) FROM notifications.community_reaction x WHERE x.community_post_id = p.id) AS reactions
FROM notifications.community_post p
WHERE p.parent_post_id IS NULL AND p.deleted_at IS NULL
ORDER BY reactions DESC, p.id LIMIT 10;

-- name: Notifications read before they were sent, or resolved tickets without a date
-- expect: none
SELECT 'read before sent' AS problem, id FROM notifications.notification_delivery WHERE read_at < sent_at
UNION ALL
SELECT 'resolved without date', t.id FROM notifications.support_ticket t
JOIN master_data.lookup_value lv ON lv.id = t.status_lookup_value_id AND lv.code = 'RESOLVED'
WHERE t.deleted_at IS NULL AND t.resolved_at IS NULL;
