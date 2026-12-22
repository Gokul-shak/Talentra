-- Talentra — Administration queries (docket B67). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: What each role may do
-- expect: rows
SELECT r.code AS role, count(*) AS permissions, string_agg(p.code, ', ' ORDER BY p.code) AS permission_codes
FROM administration.role r
JOIN administration.role_permission rp ON rp.role_id = r.id AND rp.is_active
JOIN administration.permission p ON p.id = rp.permission_id AND p.is_active AND p.deleted_at IS NULL
WHERE r.deleted_at IS NULL
GROUP BY r.code ORDER BY permissions DESC, r.code;

-- name: Audited actions by table
-- expect: rows
SELECT a.target_schema_name || '.' || a.target_table_name AS record, lv.code AS action, count(*) AS events
FROM administration.audit_log a
JOIN master_data.lookup_value lv ON lv.id = a.action_lookup_value_id
GROUP BY 1, 2 ORDER BY events DESC, record, action LIMIT 10;

-- name: Active demo accounts without a role or without consent to the terms
-- expect: none
SELECT ua.id, ua.email
FROM administration.user_account ua
WHERE ua.email::TEXT LIKE 'demo.%' AND ua.deleted_at IS NULL
  AND (NOT EXISTS (SELECT 1 FROM administration.user_role ur WHERE ur.user_account_id = ua.id AND ur.is_active)
       OR NOT EXISTS (SELECT 1 FROM administration.consent_record c
                      JOIN master_data.lookup_value lv ON lv.id = c.consent_type_lookup_value_id AND lv.code = 'TERMS'
                      WHERE c.user_account_id = ua.id AND c.is_granted AND c.withdrawn_at IS NULL));
