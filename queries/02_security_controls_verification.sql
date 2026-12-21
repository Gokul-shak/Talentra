-- Verify RLS isolation and partitioned audit immutability.
-- Run as a database owner in the 'talentra' database.

BEGIN;
INSERT INTO master_data.lookup_type (code, name)
VALUES
    ('PROFILE_VISIBILITY', 'Profile Visibility'),
    ('AVAILABILITY_STATUS', 'Availability Status'),
    ('REGISTRATION_SOURCE', 'Registration Source')
ON CONFLICT DO NOTHING;

INSERT INTO master_data.lookup_value
    (lookup_type_id, code, display_name, sort_order, is_default)
SELECT lt.id, v.code, v.display_name, v.sort_order, TRUE
FROM master_data.lookup_type lt
JOIN (VALUES
    ('PROFILE_VISIBILITY', 'PUBLIC', 'Public', 1),
    ('AVAILABILITY_STATUS', 'AVAILABLE', 'Available', 1),
    ('REGISTRATION_SOURCE', 'RLS_TEST', 'RLS Verification', 1)
) AS v(type_code, code, display_name, sort_order)
  ON lt.code = v.type_code
WHERE NOT EXISTS (
    SELECT 1 FROM master_data.lookup_value lv
    WHERE lv.lookup_type_id = lt.id
      AND lv.code = v.code
);

WITH test_account AS (
    INSERT INTO administration.user_account
        (email, primary_role_lookup_value_id, account_status_lookup_value_id)
    SELECT
        'rls-verification@example.test',
        (
            SELECT lv.id
            FROM master_data.lookup_value lv
            JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
            WHERE lt.code = 'USER_PERSONA' AND lv.code = 'CANDIDATE'
            ORDER BY lv.id LIMIT 1
        ),
        (
            SELECT lv.id
            FROM master_data.lookup_value lv
            JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
            WHERE lt.code = 'ACCOUNT_STATUS' AND lv.code = 'ACTIVE'
            ORDER BY lv.id LIMIT 1
        )
    RETURNING id
)
INSERT INTO profile.candidate
    (user_account_id, first_name, last_name,
     availability_status_lookup_value_id,
     profile_visibility_lookup_value_id,
     registration_source_lookup_value_id)
SELECT
    test_account.id,
    'RLS',
    'Verification',
    (
        SELECT lv.id
        FROM master_data.lookup_value lv
        JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
        WHERE lt.code = 'AVAILABILITY_STATUS' AND lv.code = 'AVAILABLE'
        ORDER BY lv.id LIMIT 1
    ),
    (
        SELECT lv.id
        FROM master_data.lookup_value lv
        JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
        WHERE lt.code = 'PROFILE_VISIBILITY' AND lv.code = 'PUBLIC'
        ORDER BY lv.id LIMIT 1
    ),
    (
        SELECT lv.id
        FROM master_data.lookup_value lv
        JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
        WHERE lt.code = 'REGISTRATION_SOURCE' AND lv.code = 'RLS_TEST'
        ORDER BY lv.id LIMIT 1
    )
FROM test_account;

SELECT set_config(
    'talentra.app_user_id',
    (SELECT id::text FROM administration.user_account WHERE email = 'rls-verification@example.test'),
    TRUE
);
SELECT set_config('talentra.app_persona', 'CANDIDATE', TRUE);
SET LOCAL ROLE talentra_app;

DO $$
DECLARE
    visible_candidates BIGINT;
BEGIN
    SELECT count(*) INTO visible_candidates
    FROM profile.candidate;

    IF visible_candidates <> 1 THEN
        RAISE EXCEPTION 'Candidate RLS expected 1 row, found %', visible_candidates;
    END IF;
END;
$$;
ROLLBACK;

BEGIN;
DO $$
DECLARE
    audit_id BIGINT;
    action_id BIGINT;
    mutation_blocked BOOLEAN := FALSE;
BEGIN
    SELECT id INTO action_id
    FROM master_data.lookup_value
    ORDER BY id
    LIMIT 1;

    IF action_id IS NULL THEN
        RAISE EXCEPTION 'Cannot test append-only trigger: no lookup value exists';
    END IF;

    INSERT INTO administration.audit_log_partitioned
        (action_lookup_value_id, target_schema_name, target_table_name)
    VALUES (action_id, 'verification', 'append_only_test')
    RETURNING id INTO audit_id;

    BEGIN
        UPDATE administration.audit_log_partitioned
        SET reason = 'must be rejected'
        WHERE id = audit_id
          AND occurred_at >= date_trunc('month', now());
    EXCEPTION
        WHEN SQLSTATE '23001' THEN
            mutation_blocked := TRUE;
    END;

    IF NOT mutation_blocked THEN
        RAISE EXCEPTION 'Partitioned audit log accepted an UPDATE';
    END IF;
END;
$$;
ROLLBACK;
