#!/usr/bin/env python3
"""
Generate deterministic synthetic Talentra users and candidates.

The default target is 1 million users/candidates and 3 million candidate-skill
links. Use --users 10000000 for 10-million-scale capacity testing.
"""

import argparse
import os
import sys
import time

import psycopg2


def connection():
    return psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        database=os.getenv("PGDATABASE", "talentra"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )


def lookup_id(cur, lookup_type, lookup_code):
    cur.execute(
        """
        SELECT lv.id
        FROM master_data.lookup_type lt
        JOIN master_data.lookup_value lv ON lv.lookup_type_id = lt.id
        WHERE lt.code = %s
          AND lv.code = %s
          AND lt.deleted_at IS NULL
          AND lv.deleted_at IS NULL
        LIMIT 1
        """,
        (lookup_type, lookup_code),
    )
    row = cur.fetchone()
    if not row:
        raise RuntimeError(
            f"Required lookup value is missing: {lookup_type}/{lookup_code}"
        )
    return row[0]


def ensure_synthetic_lookup_data(cur):
    cur.execute(
        """
        INSERT INTO master_data.lookup_type
            (code, name, description, is_system)
        VALUES
            ('AVAILABILITY_STATUS', 'Availability Status', 'Candidate availability', TRUE),
            ('PROFILE_VISIBILITY', 'Profile Visibility', 'Candidate profile visibility', TRUE),
            ('REGISTRATION_SOURCE', 'Registration Source', 'User registration source', TRUE),
            ('SKILL_PROFICIENCY', 'Skill Proficiency', 'Candidate skill proficiency', TRUE),
            ('APPLICATION_SOURCE', 'Application Source', 'Application source channels', TRUE)
        ON CONFLICT DO NOTHING
        """
    )

    cur.execute(
        """
        INSERT INTO master_data.lookup_value
            (lookup_type_id, code, display_name, sort_order, is_default)
        SELECT lt.id, v.code, v.name, v.sort_order, v.is_default
        FROM master_data.lookup_type lt
        JOIN (VALUES
            ('AVAILABILITY_STATUS', 'IMMEDIATELY', 'Immediately Available', 1, TRUE),
            ('AVAILABILITY_STATUS', 'SHORT_NOTICE', 'Short Notice', 2, FALSE),
            ('AVAILABILITY_STATUS', 'NOT_LOOKING', 'Not Looking', 3, FALSE),
            ('PROFILE_VISIBILITY', 'PUBLIC', 'Public', 1, TRUE),
            ('PROFILE_VISIBILITY', 'PRIVATE', 'Private', 2, FALSE),
            ('PROFILE_VISIBILITY', 'RECRUITERS_ONLY', 'Recruiters Only', 3, FALSE),
            ('REGISTRATION_SOURCE', 'SYNTHETIC_TEST', 'Synthetic Test Data', 1, TRUE),
            ('REGISTRATION_SOURCE', 'WEB', 'Web', 2, FALSE),
            ('SKILL_PROFICIENCY', 'BEGINNER', 'Beginner', 1, FALSE),
            ('SKILL_PROFICIENCY', 'INTERMEDIATE', 'Intermediate', 2, TRUE),
            ('SKILL_PROFICIENCY', 'ADVANCED', 'Advanced', 3, FALSE),
            ('SKILL_PROFICIENCY', 'EXPERT', 'Expert', 4, FALSE),
            ('APPLICATION_SOURCE', 'DIRECT', 'Direct', 1, TRUE),
            ('APPLICATION_SOURCE', 'JOB_BOARD', 'Job Board', 2, FALSE)
        ) AS v(type_code, code, name, sort_order, is_default)
          ON lt.code = v.type_code
        WHERE NOT EXISTS (
            SELECT 1
            FROM master_data.lookup_value lv
            WHERE lv.lookup_type_id = lt.id
              AND lv.code = v.code
        )
        """
    )


def ensure_synthetic_skills(cur):
    cur.execute(
        """
        INSERT INTO master_data.skill_category
            (code, name, description, sort_order)
        SELECT 'SYNTHETIC_TECH', 'Synthetic Technology',
               'Synthetic test skill category', 1
        WHERE NOT EXISTS (
            SELECT 1
            FROM master_data.skill_category
            WHERE code = 'SYNTHETIC_TECH'
        )
        """
    )

    cur.execute(
        """
        INSERT INTO master_data.skill
            (skill_category_id, code, name, description)
        SELECT
            sc.id,
            v.code,
            v.name,
            'Synthetic test skill'
        FROM master_data.skill_category sc
        JOIN (VALUES
            ('SYN_PYTHON', 'Python'),
            ('SYN_JAVA', 'Java'),
            ('SYN_JAVASCRIPT', 'JavaScript'),
            ('SYN_REACT', 'React'),
            ('SYN_NODEJS', 'Node.js'),
            ('SYN_SQL', 'SQL'),
            ('SYN_POSTGRESQL', 'PostgreSQL'),
            ('SYN_AWS', 'AWS'),
            ('SYN_DOCKER', 'Docker'),
            ('SYN_KUBERNETES', 'Kubernetes'),
            ('SYN_ML', 'Machine Learning'),
            ('SYN_DATA_ANALYSIS', 'Data Analysis'),
            ('SYN_PROJECT_MANAGEMENT', 'Project Management'),
            ('SYN_AGILE', 'Agile'),
            ('SYN_SALESFORCE', 'Salesforce'),
            ('SYN_TABLEAU', 'Tableau'),
            ('SYN_POWERBI', 'Power BI'),
            ('SYN_EXCEL', 'Excel'),
            ('SYN_COMMUNICATION', 'Communication'),
            ('SYN_LEADERSHIP', 'Leadership'),
            ('SYN_PROBLEM_SOLVING', 'Problem Solving'),
            ('SYN_TEAMWORK', 'Teamwork'),
            ('SYN_ADAPTABILITY', 'Adaptability')
        ) AS v(code, name) ON sc.code = 'SYNTHETIC_TECH'
        WHERE NOT EXISTS (
            SELECT 1
            FROM master_data.skill s
            WHERE s.code = v.code
        )
        """
    )


def reset_synthetic_data(cur):
    # Bulk removal of synthetic rows is not a business action. Disabling the
    # audit triggers needs table ownership and is undone if the reset rolls back.
    cur.execute(
        """
        ALTER TABLE profile.candidate DISABLE TRIGGER trg_audit_row_change;
        ALTER TABLE administration.user_account DISABLE TRIGGER trg_audit_row_change;
        ALTER TABLE jobs_applications.application DISABLE TRIGGER trg_audit_row_change;

        -- Applications block candidate deletion. Only those on synthetic jobs are
        -- removed; the hiring generator recreates them on its next run.
        DELETE FROM jobs_applications.application a
        USING jobs_applications.job_posting jp,
              profile.candidate c,
              administration.user_account ua
        WHERE jp.id = a.job_posting_id
          AND c.id = a.candidate_id
          AND ua.id = c.user_account_id
          AND jp.reference_code LIKE 'SYNTH-JOB-%'
          AND ua.email LIKE 'synthetic.candidate.%@example.test';

        DELETE FROM profile.candidate_skill
        WHERE candidate_id IN (
            SELECT c.id
            FROM profile.candidate c
            JOIN administration.user_account ua ON ua.id = c.user_account_id
            WHERE ua.email LIKE 'synthetic.candidate.%@example.test'
        );

        DELETE FROM profile.candidate
        WHERE user_account_id IN (
            SELECT id
            FROM administration.user_account
            WHERE email LIKE 'synthetic.candidate.%@example.test'
        );

        DELETE FROM administration.user_account
        WHERE email LIKE 'synthetic.candidate.%@example.test';

        ALTER TABLE profile.candidate ENABLE TRIGGER trg_audit_row_change;
        ALTER TABLE administration.user_account ENABLE TRIGGER trg_audit_row_change;
        ALTER TABLE jobs_applications.application ENABLE TRIGGER trg_audit_row_change;
        """
    )


def generate_batch(cur, offset, batch_size):
    candidate_role = lookup_id(cur, "USER_PERSONA", "CANDIDATE")
    account_status = lookup_id(cur, "ACCOUNT_STATUS", "ACTIVE")
    availability = lookup_id(cur, "AVAILABILITY_STATUS", "IMMEDIATELY")
    visibility = lookup_id(cur, "PROFILE_VISIBILITY", "PUBLIC")
    registration_source = lookup_id(
        cur, "REGISTRATION_SOURCE", "SYNTHETIC_TEST"
    )

    proficiency_ids = {
        code: lookup_id(cur, "SKILL_PROFICIENCY", code)
        for code in ("BEGINNER", "INTERMEDIATE", "ADVANCED", "EXPERT")
    }

    cur.execute(
        """
        WITH nums AS (
            -- Every 50th profile repeats the person before it under a new email, so 2%%
            -- of the data is known duplicates. All personal values derive from "person".
            SELECT n, CASE WHEN n %% 50 = 0 THEN n - 1 ELSE n END AS person
            FROM generate_series(%s, %s) AS g(n)
        ),
        -- Six in ten people have Latin-script Indian names; the rest are split evenly
        -- between Hindi, Tamil, Arabic and French.
        names(script, first_names, last_names) AS (
            VALUES
                (0, ARRAY['आरव','दिया','कबीर','नेहा','रोहन','अनन्या','विवान'], ARRAY['शर्मा','वर्मा','गुप्ता','मिश्रा','जोशी']),
                (1, ARRAY['கவின்','மலர்','அருண்','தேன்மொழி','இளவரசன்','நிலா','முகிலன்'], ARRAY['செல்வன்','முருகன்','ராஜன்','குமரன்','வேலன்']),
                (2, ARRAY['ليلى','عمر','سارة','يوسف','مريم','خالد','نور'], ARRAY['حداد','منصور','خليل','ناصر','صالح']),
                (3, ARRAY['Zoé','François','Hélène','Jérôme','Chloé','Benoît','Maëlle'], ARRAY['Lefèvre','Besançon','Moreau','Gauthier','Noël']),
                (4, ARRAY['Asha','Rohan','Meera','Vikram','Kavya','Arjun','Divya'], ARRAY['Iyer','Kulkarni','Das','Reddy','Menon'])
        ),
        inserted AS (
            INSERT INTO administration.user_account
                (email, phone_e164, primary_role_lookup_value_id,
                 account_status_lookup_value_id, is_email_verified,
                 is_phone_verified)
            SELECT
                'synthetic.candidate.' || lpad(n::text, 8, '0') || '@example.test',
                NULL,
                %s,
                %s,
                TRUE,
                FALSE
            FROM nums
            ON CONFLICT DO NOTHING
            RETURNING id, email
        ),
        inserted_candidates AS (
            INSERT INTO profile.candidate
            (user_account_id, first_name, last_name, date_of_birth, headline,
             total_experience_months, current_city_id,
             expected_salary_amount, expected_salary_currency,
             availability_status_lookup_value_id,
             is_open_to_work,
             profile_visibility_lookup_value_id,
             profile_completion_score,
             last_active_at,
             registration_source_lookup_value_id)
        SELECT
            ua.id,
            names.first_names[n.person / 10 %% 7 + 1],
            names.last_names[n.person / 70 %% 5 + 1],
            DATE '1965-01-01' + (n.person::bigint * 7919 %% 14600)::int,
            'Synthetic test candidate',
            ((n.person::bigint * 17) %% 300),
            NULL,
            (300000 + ((n.person::bigint * 730) %% 4700000))::numeric,
            'INR',
            %s,
            ((n.n %% 100) < 75),
            %s,
            (50 + ((n.n * 7) %% 51))::numeric,
            now() - ((n.n %% 180) * interval '1 day'),
            %s
        FROM inserted ua
        JOIN nums n
          ON ua.email = 'synthetic.candidate.' || lpad(n.n::text, 8, '0') || '@example.test'
        JOIN names ON names.script = LEAST(n.person %% 10, 4)
            RETURNING id
        ),
        skill_pool AS (
            SELECT array_agg(id ORDER BY id) AS skill_ids
            FROM master_data.skill
            WHERE deleted_at IS NULL
        )
        INSERT INTO profile.candidate_skill
            (candidate_id, skill_id, proficiency_lookup_value_id,
             years_of_experience, is_primary)
        SELECT
            candidate.id,
            skill_pool.skill_ids[
                ((candidate.id + skill_number.n - 2) %% cardinality(skill_pool.skill_ids)) + 1
            ],
            CASE
                WHEN (skill_number.n %% 10) < 2 THEN %s
                WHEN (skill_number.n %% 10) < 7 THEN %s
                WHEN (skill_number.n %% 10) < 9 THEN %s
                ELSE %s
            END,
            ((candidate.id %% 20) + skill_number.n)::numeric,
            skill_number.n = 1
        FROM inserted_candidates candidate
        CROSS JOIN generate_series(1, 3) AS skill_number(n)
        CROSS JOIN skill_pool
        WHERE cardinality(skill_pool.skill_ids) > 0
        ON CONFLICT DO NOTHING
        """,
        (
            offset + 1,
            offset + batch_size,
            candidate_role,
            account_status,
            availability,
            visibility,
            registration_source,
            proficiency_ids["BEGINNER"],
            proficiency_ids["INTERMEDIATE"],
            proficiency_ids["ADVANCED"],
            proficiency_ids["EXPERT"],
        ),
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--users", type=int, default=1_000_000)
    parser.add_argument("--batch-size", type=int, default=100_000)
    parser.add_argument("--reset", action="store_true")
    args = parser.parse_args()

    if args.users < 1:
        parser.error("--users must be at least 1")
    if args.batch_size < 1:
        parser.error("--batch-size must be at least 1")

    start = time.time()
    conn = connection()
    conn.autocommit = False

    try:
        with conn.cursor() as cur:
            if args.reset:
                reset_synthetic_data(cur)
                conn.commit()

            ensure_synthetic_lookup_data(cur)
            conn.commit()
            ensure_synthetic_skills(cur)
            conn.commit()

            cur.execute(
                """
                SELECT coalesce(
                    max((substring(email FROM '\\.([0-9]+)@example\\.test$'))::bigint),
                    0
                )
                FROM administration.user_account
                WHERE email LIKE 'synthetic.candidate.%@example.test'
                """
            )
            first_missing = cur.fetchone()[0] + 1

            for first_number in range(first_missing, args.users + 1, args.batch_size):
                batch = min(args.batch_size, args.users - first_number + 1)
                with conn.cursor() as cur:
                    generate_batch(cur, first_number - 1, batch)
                    conn.commit()
                print(
                    f"Generated through {first_number + batch - 1:,} / "
                    f"{args.users:,} users",
                    flush=True,
                )

        elapsed = time.time() - start
        print(
            f"Completed synthetic generation: {args.users:,} users "
            f"in {elapsed:.1f}s",
            flush=True,
        )
    finally:
        conn.close()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise
