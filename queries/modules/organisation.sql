-- Talentra — Organisation and account queries (docket B68). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Organisation hierarchy
-- expect: rows
WITH RECURSIVE tree AS (
    SELECT id, display_name::TEXT AS path, 0 AS depth FROM organisation.organisation
    WHERE parent_organisation_id IS NULL AND deleted_at IS NULL AND legal_name NOT LIKE 'Synthetic%'
    UNION ALL
    SELECT o.id, t.path || ' > ' || o.display_name, t.depth + 1
    FROM organisation.organisation o JOIN tree t ON o.parent_organisation_id = t.id
    WHERE o.deleted_at IS NULL
)
SELECT path, depth FROM tree ORDER BY path;

-- name: Recruiters currently mapped to each organisation
-- expect: rows
SELECT o.display_name, count(*) AS members, count(*) FILTER (WHERE m.can_post_jobs) AS can_post_jobs,
       count(*) FILTER (WHERE m.can_manage_billing) AS can_manage_billing
FROM organisation.organisation o
JOIN organisation.organisation_member m ON m.organisation_id = o.id AND m.is_active AND m.unassigned_at IS NULL
WHERE o.deleted_at IS NULL AND o.legal_name NOT LIKE 'Synthetic%'
GROUP BY o.id, o.display_name ORDER BY o.display_name;

-- name: Tax identifiers shown unmasked, or verified organisations without a verification date
-- expect: none
SELECT 'unmasked identifier' AS problem, r.organisation_id FROM organisation.organisation_registration r
WHERE r.deleted_at IS NULL AND r.identifier_masked NOT LIKE '%*%' AND r.identifier_masked !~* 'x{3,}'
UNION ALL
SELECT 'verified without date', o.id FROM organisation.organisation o
JOIN master_data.lookup_value lv ON lv.id = o.verification_status_lookup_value_id AND lv.code = 'VERIFIED'
WHERE o.deleted_at IS NULL AND o.verified_at IS NULL;
