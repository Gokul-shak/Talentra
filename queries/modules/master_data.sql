-- Talentra — Master data queries (docket B66). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Application statuses in French, falling back to the default language
-- expect: rows
SELECT lv.code, COALESCE(t.translated_name, lv.display_name) AS label, t.id IS NULL AS is_fallback
FROM master_data.lookup_value lv
JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id AND lt.code = 'APPLICATION_STATUS'
LEFT JOIN master_data.language l ON l.iso_code = 'fr' AND l.deleted_at IS NULL
LEFT JOIN master_data.lookup_value_translation t ON t.lookup_value_id = lv.id AND t.language_id = l.id AND t.is_active
WHERE lv.is_active AND lv.deleted_at IS NULL
ORDER BY lv.sort_order;

-- name: City autocomplete with state and country
-- expect: rows
SELECT ci.name AS city, s.name AS state, co.name AS country
FROM master_data.city ci
JOIN master_data.state s ON s.id = ci.state_id
JOIN master_data.country co ON co.id = s.country_id
WHERE ci.name ILIKE '%en%' AND ci.is_active AND ci.deleted_at IS NULL
ORDER BY ci.name LIMIT 10;

-- name: Active lookup types without values, or languages without exactly one default
-- expect: none
SELECT 'lookup type without values' AS problem, lt.code AS item
FROM master_data.lookup_type lt
WHERE lt.is_active AND lt.deleted_at IS NULL
  AND NOT EXISTS (SELECT 1 FROM master_data.lookup_value lv WHERE lv.lookup_type_id = lt.id AND lv.is_active AND lv.deleted_at IS NULL)
UNION ALL
SELECT 'default languages', count(*)::TEXT FROM master_data.language WHERE is_default AND deleted_at IS NULL HAVING count(*) <> 1;
