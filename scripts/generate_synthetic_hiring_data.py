#!/usr/bin/env python3
"""Generate deterministic synthetic employers, jobs, and job applications."""

import argparse
import os
import time

import psycopg2


INDUSTRIES = (
    ("SYNTH_TECH", "Synthetic Technology"),
    ("SYNTH_FINANCE", "Synthetic Finance"),
    ("SYNTH_HEALTH", "Synthetic Healthcare"),
    ("SYNTH_RETAIL", "Synthetic Retail"),
    ("SYNTH_EDUCATION", "Synthetic Education"),
    ("SYNTH_MANUFACTURING", "Synthetic Manufacturing"),
    ("SYNTH_LOGISTICS", "Synthetic Logistics"),
    ("SYNTH_MEDIA", "Synthetic Media"),
    ("SYNTH_ENERGY", "Synthetic Energy"),
    ("SYNTH_HOSPITALITY", "Synthetic Hospitality"),
)

JOB_ROLES = (
    ("SYNTH_SOFTWARE_ENGINEER", "Synthetic Software Engineer"),
    ("SYNTH_DATA_ENGINEER", "Synthetic Data Engineer"),
    ("SYNTH_PRODUCT_MANAGER", "Synthetic Product Manager"),
    ("SYNTH_DESIGNER", "Synthetic Product Designer"),
    ("SYNTH_SECURITY_ENGINEER", "Synthetic Security Engineer"),
    ("SYNTH_PLATFORM_ENGINEER", "Synthetic Platform Engineer"),
    ("SYNTH_ANALYST", "Synthetic Business Analyst"),
    ("SYNTH_PROJECT_MANAGER", "Synthetic Project Manager"),
    ("SYNTH_RECRUITER", "Synthetic Recruiter"),
    ("SYNTH_ACCOUNTANT", "Synthetic Accountant"),
    ("SYNTH_NURSE", "Synthetic Nurse"),
    ("SYNTH_TEACHER", "Synthetic Teacher"),
    ("SYNTH_SALES", "Synthetic Sales Representative"),
    ("SYNTH_MARKETING", "Synthetic Marketing Specialist"),
    ("SYNTH_OPERATIONS", "Synthetic Operations Manager"),
    ("SYNTH_SUPPORT", "Synthetic Support Specialist"),
    ("SYNTH_CLOUD_ENGINEER", "Synthetic Cloud Engineer"),
    ("SYNTH_QA_ENGINEER", "Synthetic QA Engineer"),
    ("SYNTH_HR_MANAGER", "Synthetic HR Manager"),
    ("SYNTH_LOGISTICS_COORDINATOR", "Synthetic Logistics Coordinator"),
)

LOOKUP_TYPES = (
    (
        "ORG_TYPE",
        "Organisation Type",
        (("COMPANY", "Company"),),
    ),
    (
        "VERIFICATION_STATUS",
        "Verification Status",
        (("VERIFIED", "Verified"),),
    ),
    (
        "COMPANY_SIZE",
        "Company Size",
        (("SIZE_201_500", "201-500 employees"),),
    ),
    (
        "ORGANISATION_MEMBER_ROLE",
        "Organisation Member Role",
        (("RECRUITER", "Recruiter"),),
    ),
    (
        "PUBLISHING_STATUS",
        "Job Publishing Status",
        (("PUBLISHED", "Published"),),
    ),
    (
        "APPLICATION_SOURCE",
        "Application Source",
        (("SYNTHETIC_TEST", "Synthetic Test"),),
    ),
    (
        "APPLICATION_STATUS",
        "Application Status",
        (
            ("SUBMITTED", "Submitted"),
            ("SCREENING", "Screening"),
            ("SHORTLISTED", "Shortlisted"),
            ("INTERVIEW_SCHEDULED", "Interview Scheduled"),
            ("INTERVIEW_COMPLETED", "Interview Completed"),
            ("OFFER_EXTENDED", "Offer Extended"),
            ("OFFER_ACCEPTED", "Offer Accepted"),
            ("JOINED", "Joined"),
            ("REJECTED", "Rejected"),
            ("WITHDRAWN", "Withdrawn"),
        ),
    ),
)


def connection():
    return psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        database=os.getenv("PGDATABASE", "talentra"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )


def ensure_lookup_data(cur):
    for type_code, type_name, values in LOOKUP_TYPES:
        cur.execute(
            """
            INSERT INTO master_data.lookup_type
                (code, name, description, is_system)
            SELECT %s, %s, 'Synthetic hiring test data', TRUE
            WHERE NOT EXISTS (
                SELECT 1
                FROM master_data.lookup_type
                WHERE code = %s AND deleted_at IS NULL
            )
            """,
            (type_code, type_name, type_code),
        )
        cur.execute(
            """
            SELECT id
            FROM master_data.lookup_type
            WHERE code = %s AND deleted_at IS NULL
            ORDER BY id
            LIMIT 1
            """,
            (type_code,),
        )
        row = cur.fetchone()
        if not row:
            raise RuntimeError(f"Unable to create lookup type {type_code}")
        lookup_type_id = row[0]

        for sort_order, (value_code, display_name) in enumerate(values, start=1):
            cur.execute(
                """
                INSERT INTO master_data.lookup_value
                    (lookup_type_id, code, display_name, sort_order, is_default)
                SELECT %s, %s, %s, %s, %s
                WHERE NOT EXISTS (
                    SELECT 1
                    FROM master_data.lookup_value
                    WHERE lookup_type_id = %s
                      AND code = %s
                      AND deleted_at IS NULL
                )
                """,
                (
                    lookup_type_id,
                    value_code,
                    display_name,
                    sort_order,
                    sort_order == 1,
                    lookup_type_id,
                    value_code,
                ),
            )


def lookup_id(cur, type_code, value_code):
    cur.execute(
        """
        SELECT lv.id
        FROM master_data.lookup_type lt
        JOIN master_data.lookup_value lv ON lv.lookup_type_id = lt.id
        WHERE lt.code = %s
          AND lv.code = %s
          AND lt.deleted_at IS NULL
          AND lv.deleted_at IS NULL
        ORDER BY lv.id
        LIMIT 1
        """,
        (type_code, value_code),
    )
    row = cur.fetchone()
    if not row:
        raise RuntimeError(f"Required lookup value is missing: {type_code}/{value_code}")
    return row[0]


def ensure_taxonomy(cur):
    for code, name in INDUSTRIES:
        cur.execute(
            """
            INSERT INTO master_data.industry (code, name, description)
            SELECT %s, %s, 'Synthetic hiring test industry'
            WHERE NOT EXISTS (
                SELECT 1 FROM master_data.industry
                WHERE code = %s AND deleted_at IS NULL
            )
            """,
            (code, name, code),
        )

    for code, name in JOB_ROLES:
        cur.execute(
            """
            INSERT INTO master_data.job_role (code, name, description)
            SELECT %s, %s, 'Synthetic hiring test role'
            WHERE NOT EXISTS (
                SELECT 1 FROM master_data.job_role
                WHERE code = %s AND deleted_at IS NULL
            )
            """,
            (code, name, code),
        )

    industry_ids = []
    for code, _ in INDUSTRIES:
        cur.execute(
            "SELECT id FROM master_data.industry WHERE code = %s AND deleted_at IS NULL ORDER BY id LIMIT 1",
            (code,),
        )
        row = cur.fetchone()
        if not row:
            raise RuntimeError(f"Unable to create synthetic industry {code}")
        industry_ids.append(row[0])

    role_ids = []
    for code, _ in JOB_ROLES:
        cur.execute(
            "SELECT id FROM master_data.job_role WHERE code = %s AND deleted_at IS NULL ORDER BY id LIMIT 1",
            (code,),
        )
        row = cur.fetchone()
        if not row:
            raise RuntimeError(f"Unable to create synthetic job role {code}")
        role_ids.append(row[0])

    for index, role_id in enumerate(role_ids):
        industry_id = industry_ids[index % len(industry_ids)]
        cur.execute(
            """
            INSERT INTO master_data.job_role_industry
                (job_role_id, industry_id, is_primary)
            SELECT %s, %s, TRUE
            WHERE NOT EXISTS (
                SELECT 1
                FROM master_data.job_role_industry
                WHERE job_role_id = %s AND industry_id = %s
            )
            """,
            (role_id, industry_id, role_id, industry_id),
        )

    return industry_ids, role_ids


def ensure_employers(cur, organisation_count, industry_ids):
    employer_role_id = lookup_id(cur, "USER_PERSONA", "EMPLOYER")
    active_status_id = lookup_id(cur, "ACCOUNT_STATUS", "ACTIVE")
    organisation_type_id = lookup_id(cur, "ORG_TYPE", "COMPANY")
    verified_status_id = lookup_id(cur, "VERIFICATION_STATUS", "VERIFIED")
    company_size_id = lookup_id(cur, "COMPANY_SIZE", "SIZE_201_500")
    member_role_id = lookup_id(cur, "ORGANISATION_MEMBER_ROLE", "RECRUITER")

    cur.execute(
        """
        INSERT INTO administration.user_account
            (email, primary_role_lookup_value_id,
             account_status_lookup_value_id, is_email_verified)
        SELECT
            'synthetic.employer.' || lpad(n::text, 6, '0') || '@example.test',
            %s, %s, TRUE
        FROM generate_series(1, %s) AS g(n)
        ON CONFLICT DO NOTHING
        """,
        (employer_role_id, active_status_id, organisation_count),
    )

    cur.execute(
        """
        WITH params AS (
            SELECT %s::bigint[] AS industry_ids
        )
        INSERT INTO organisation.organisation
            (legal_name, display_name, organisation_type_lookup_value_id,
             industry_id, company_size_lookup_value_id,
             verification_status_lookup_value_id, account_status_lookup_value_id,
             verified_at)
        SELECT
            'Synthetic Test Employer ' || lpad(n::text, 6, '0'),
            'Synthetic Test Employer ' || lpad(n::text, 6, '0'),
            %s,
            params.industry_ids[
                ((n - 1) %% cardinality(params.industry_ids)) + 1
            ],
            %s, %s, %s, now()
        FROM generate_series(1, %s) AS g(n)
        CROSS JOIN params
        WHERE NOT EXISTS (
            SELECT 1
            FROM organisation.organisation o
            WHERE o.legal_name = 'Synthetic Test Employer ' || lpad(n::text, 6, '0')
              AND o.deleted_at IS NULL
        )
        ON CONFLICT DO NOTHING
        """,
        (
            industry_ids,
            organisation_type_id,
            company_size_id,
            verified_status_id,
            active_status_id,
            organisation_count,
        ),
    )

    cur.execute(
        """
        INSERT INTO organisation.organisation_member
            (organisation_id, user_account_id, member_role_lookup_value_id,
             is_primary_admin, can_post_jobs, can_manage_billing)
        SELECT o.id, ua.id, %s, TRUE, TRUE, TRUE
        FROM generate_series(1, %s) AS g(n)
        JOIN administration.user_account ua
          ON ua.email = 'synthetic.employer.' || lpad(n::text, 6, '0') || '@example.test'
        JOIN organisation.organisation o
          ON o.legal_name = 'Synthetic Test Employer ' || lpad(n::text, 6, '0')
        WHERE NOT EXISTS (
            SELECT 1
            FROM organisation.organisation_member om
            WHERE om.organisation_id = o.id
              AND om.user_account_id = ua.id
              AND om.is_active
        )
        ON CONFLICT DO NOTHING
        """,
        (member_role_id, organisation_count),
    )

    cur.execute(
        """
        SELECT id FROM administration.user_account
        WHERE email LIKE 'synthetic.employer.%%@example.test'
          AND deleted_at IS NULL
        ORDER BY email
        LIMIT %s
        """,
        (organisation_count,),
    )
    employer_ids = [row[0] for row in cur.fetchall()]

    cur.execute(
        """
        SELECT id FROM organisation.organisation
        WHERE display_name LIKE 'Synthetic Test Employer %%'
          AND deleted_at IS NULL
        ORDER BY display_name
        LIMIT %s
        """,
        (organisation_count,),
    )
    organisation_ids = [row[0] for row in cur.fetchall()]

    cur.execute(
        """
        SELECT om.id
        FROM organisation.organisation_member om
        JOIN organisation.organisation o ON o.id = om.organisation_id
        JOIN administration.user_account ua ON ua.id = om.user_account_id
        WHERE o.display_name LIKE 'Synthetic Test Employer %%'
          AND ua.email LIKE 'synthetic.employer.%%@example.test'
          AND om.is_active
        ORDER BY o.display_name
        LIMIT %s
        """,
        (organisation_count,),
    )
    member_ids = [row[0] for row in cur.fetchall()]

    if not (
        len(employer_ids) == organisation_count
        and len(organisation_ids) == organisation_count
        and len(member_ids) == organisation_count
    ):
        raise RuntimeError(
            "Synthetic employer setup is incomplete; check duplicate or soft-deleted records"
        )

    return employer_ids, organisation_ids, member_ids


def reset_synthetic_hiring_data(cur):
    # See reset_synthetic_data: bulk synthetic cleanup is not audited.
    cur.execute(
        "ALTER TABLE jobs_applications.application DISABLE TRIGGER trg_audit_row_change"
    )
    cur.execute(
        """
        DELETE FROM jobs_applications.application a
        USING jobs_applications.job_posting jp
        WHERE a.job_posting_id = jp.id
          AND jp.reference_code LIKE 'SYNTH-JOB-%'
        """
    )
    deleted_applications = cur.rowcount
    cur.execute(
        "ALTER TABLE jobs_applications.application ENABLE TRIGGER trg_audit_row_change"
    )

    cur.execute(
        """
        DELETE FROM jobs_applications.job_posting
        WHERE reference_code LIKE 'SYNTH-JOB-%'
        """
    )
    deleted_jobs = cur.rowcount
    return deleted_jobs, deleted_applications


def existing_job_sequence(cur):
    cur.execute(
        """
        SELECT COALESCE(
            MAX(substring(reference_code FROM '^SYNTH-JOB-([0-9]+)$')::bigint),
            0
        )
        FROM jobs_applications.job_posting
        WHERE reference_code ~ '^SYNTH-JOB-[0-9]+$'
        """
    )
    return cur.fetchone()[0]


def generate_job_batch(
    cur,
    first_job,
    last_job,
    organisation_ids,
    employer_ids,
    member_ids,
    industry_ids,
    role_ids,
    employment_type_ids,
    published_status_id,
):
    cur.execute(
        """
        WITH params AS (
            SELECT
                %s::bigint[] AS organisation_ids,
                %s::bigint[] AS employer_ids,
                %s::bigint[] AS member_ids,
                %s::bigint[] AS industry_ids,
                %s::bigint[] AS role_ids,
                %s::bigint[] AS employment_type_ids,
                %s::bigint AS published_status_id
        ),
        generated AS (
            SELECT
                n,
                p.organisation_ids[((n - 1) %% cardinality(p.organisation_ids)) + 1] AS organisation_id,
                p.employer_ids[((n - 1) %% cardinality(p.employer_ids)) + 1] AS employer_id,
                p.member_ids[((n - 1) %% cardinality(p.member_ids)) + 1] AS member_id,
                p.industry_ids[((n - 1) %% cardinality(p.industry_ids)) + 1] AS industry_id,
                p.role_ids[((n - 1) %% cardinality(p.role_ids)) + 1] AS role_id,
                p.employment_type_ids[((n - 1) %% cardinality(p.employment_type_ids)) + 1] AS employment_type_id,
                p.published_status_id
            FROM generate_series(%s, %s) AS g(n)
            CROSS JOIN params p
        ),
        inserted AS (
            INSERT INTO jobs_applications.job_posting
                (organisation_id, hiring_manager_user_account_id,
                 job_role_id, industry_id, employment_type_id,
                 title, reference_code, summary, description, vacancy_count,
                 min_experience_months, max_experience_months,
                 min_salary_amount, max_salary_amount, salary_currency,
                 is_salary_disclosed, is_open_to_consultants,
                 publishing_status_lookup_value_id, published_at,
                 application_deadline, created_by, updated_by)
            SELECT
                organisation_id,
                employer_id,
                role_id,
                industry_id,
                employment_type_id,
                'Synthetic position ' || n::text,
                'SYNTH-JOB-' || lpad(n::text, 8, '0'),
                'Synthetic hiring test position',
                'Deterministic synthetic job description for scale testing.',
                1 + (n %% 8)::integer,
                (n %% 120)::integer,
                (n %% 120)::integer + 120,
                30000 + (n %% 100000),
                80000 + (n %% 100000),
                'INR',
                TRUE,
                FALSE,
                published_status_id,
                now() - ((n %% 90) * interval '1 day'),
                now() + ((30 + (n %% 120)) * interval '1 day'),
                employer_id,
                employer_id
            FROM generated
            RETURNING id, organisation_id, reference_code
        )
        INSERT INTO jobs_applications.job_recruiter_assignment
            (job_posting_id, organisation_id, organisation_member_id,
             is_lead_recruiter)
        SELECT
            inserted.id,
            inserted.organisation_id,
            p.member_ids[
                (
                    (substring(
                        inserted.reference_code
                        FROM '^SYNTH-JOB-([0-9]+)$'
                    )::bigint - 1) %% cardinality(p.member_ids)
                ) + 1
            ],
            TRUE
        FROM inserted
        CROSS JOIN params p
        """,
        (
            organisation_ids,
            employer_ids,
            member_ids,
            industry_ids,
            role_ids,
            employment_type_ids,
            published_status_id,
            first_job,
            last_job,
        ),
    )
    if cur.rowcount != last_job - first_job + 1:
        raise RuntimeError(
            f"Expected {last_job - first_job + 1} recruiter assignments, got {cur.rowcount}"
        )


def create_application_maps(cur, job_count, application_count):
    cur.execute("DROP TABLE IF EXISTS pg_temp.synthetic_candidate_map")
    cur.execute("DROP TABLE IF EXISTS pg_temp.synthetic_job_map")

    cur.execute(
        """
        CREATE TEMP TABLE synthetic_candidate_map
        ON COMMIT PRESERVE ROWS AS
        SELECT
            row_number() OVER (ORDER BY c.id) - 1 AS ordinal,
            c.id AS candidate_id,
            c.user_account_id
        FROM profile.candidate c
        JOIN administration.user_account ua ON ua.id = c.user_account_id
        WHERE ua.email LIKE 'synthetic.candidate.%%@example.test'
          AND c.deleted_at IS NULL
        ORDER BY c.id
        LIMIT %s
        """,
        (application_count,),
    )
    cur.execute(
        "CREATE UNIQUE INDEX ON synthetic_candidate_map (ordinal)"
    )
    cur.execute("ANALYZE synthetic_candidate_map")

    cur.execute(
        """
        CREATE TEMP TABLE synthetic_job_map
        ON COMMIT PRESERVE ROWS AS
        SELECT
            row_number() OVER (ORDER BY jp.id) - 1 AS ordinal,
            jp.id AS job_posting_id,
            jp.published_at
        FROM jobs_applications.job_posting jp
        WHERE jp.reference_code ~ '^SYNTH-JOB-[0-9]+$'
          AND jp.deleted_at IS NULL
        ORDER BY jp.id
        LIMIT %s
        """,
        (job_count,),
    )
    cur.execute("CREATE UNIQUE INDEX ON synthetic_job_map (ordinal)")
    cur.execute("ANALYZE synthetic_job_map")

    cur.execute(
        "SELECT count(*) FROM synthetic_candidate_map"
    )
    candidate_count = cur.fetchone()[0]
    cur.execute("SELECT count(*) FROM synthetic_job_map")
    mapped_job_count = cur.fetchone()[0]

    # Candidates are reused across jobs. Applications to one job are consecutive,
    # so pairs stay unique while each job has no more applicants than candidates.
    applicants_per_job = -(-application_count // job_count)
    if candidate_count < applicants_per_job:
        raise RuntimeError(
            f"Need at least {applicants_per_job:,} synthetic candidates "
            f"(applications per job); found {candidate_count:,}"
        )
    if mapped_job_count != job_count:
        raise RuntimeError(
            f"Need {job_count:,} synthetic jobs for applications; found {mapped_job_count:,}"
        )
    return candidate_count


def existing_application_count(cur):
    cur.execute(
        """
        SELECT count(*)
        FROM jobs_applications.application a
        JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
        WHERE jp.reference_code ~ '^SYNTH-JOB-[0-9]+$'
          AND a.deleted_at IS NULL
        """
    )
    return cur.fetchone()[0]


def generate_application_batch(
    cur,
    first_application,
    last_application,
    job_count,
    application_count,
    candidate_count,
    source_id,
    status_ids,
):
    expected_rows = last_application - first_application + 1
    cur.execute(
        """
        WITH params AS (
            SELECT
                %s::bigint AS source_id,
                %s::bigint[] AS status_ids,
                %s::bigint AS application_count,
                %s::bigint AS job_count,
                %s::bigint AS candidate_count
        )
        INSERT INTO jobs_applications.application
            (job_posting_id, candidate_id,
             application_source_lookup_value_id,
             current_status_lookup_value_id,
             expected_salary_amount, expected_salary_currency,
             applied_at, last_status_changed_at, created_at, updated_at,
             created_by, updated_by)
        SELECT
            jobs.job_posting_id,
            candidates.candidate_id,
            params.source_id,
            params.status_ids[
                ((numbers.n - 1) %% cardinality(params.status_ids)) + 1
            ],
            30000 + ((numbers.n * 37) %% 170000),
            'INR',
            dates.applied_at,
            dates.changed_at,
            dates.applied_at,
            dates.changed_at,
            candidates.user_account_id,
            candidates.user_account_id
        FROM generate_series(%s, %s) AS numbers(n)
        CROSS JOIN params
        JOIN synthetic_candidate_map candidates
          ON candidates.ordinal = (numbers.n - 1) %% params.candidate_count
        JOIN synthetic_job_map jobs
          ON jobs.ordinal = floor(
              (numbers.n - 1)::numeric
              * params.job_count
              / params.application_count
          )::bigint
        -- Published, then applied, then last changed: each falls between the one before and now.
        CROSS JOIN LATERAL (
            SELECT jobs.published_at
                   + (now() - jobs.published_at) * ((numbers.n %% 365) / 365.0) AS applied_at
        ) applied
        CROSS JOIN LATERAL (
            SELECT applied.applied_at,
                   applied.applied_at
                   + (now() - applied.applied_at) * ((numbers.n %% 30) / 30.0) AS changed_at
        ) dates
        ON CONFLICT (job_posting_id, candidate_id)
            WHERE deleted_at IS NULL
        DO NOTHING
        """,
        (
            source_id,
            status_ids,
            application_count,
            job_count,
            candidate_count,
            first_application,
            last_application,
        ),
    )
    if cur.rowcount != expected_rows:
        raise RuntimeError(
            f"Inserted {cur.rowcount:,} of {expected_rows:,} expected applications; "
            "existing synthetic pairs may conflict. Use --reset only if the "
            "synthetic hiring dataset can be cleared."
        )


def main():
    parser = argparse.ArgumentParser(
        description=(
            "Generate resumable synthetic hiring data. Requires the schema, "
            "reference seed data, and synthetic candidate profiles."
        )
    )
    parser.add_argument("--jobs", type=int, default=100_000)
    parser.add_argument("--applications", type=int, default=5_000_000)
    parser.add_argument("--organisations", type=int, default=1_000)
    parser.add_argument("--batch-size", type=int, default=100_000)
    parser.add_argument(
        "--reset",
        action="store_true",
        help=(
            "Delete applications and jobs whose reference code starts "
            "SYNTH-JOB-. Synthetic employer/reference records are retained."
        ),
    )
    args = parser.parse_args()

    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if args.applications < 1:
        parser.error("--applications must be at least 1")
    if args.organisations < 1:
        parser.error("--organisations must be at least 1")
    if args.batch_size < 1:
        parser.error("--batch-size must be at least 1")
    if args.jobs > args.applications:
        parser.error("--jobs cannot exceed --applications for this workload")

    started = time.time()
    conn = connection()
    try:
        with conn.cursor() as cur:
            if args.reset:
                deleted_jobs, deleted_applications = reset_synthetic_hiring_data(cur)
                conn.commit()
                print(
                    f"Reset synthetic hiring data: {deleted_jobs:,} jobs, "
                    f"{deleted_applications:,} applications",
                    flush=True,
                )

            ensure_lookup_data(cur)
            industry_ids, role_ids = ensure_taxonomy(cur)
            conn.commit()

            employer_ids, organisation_ids, member_ids = ensure_employers(
                cur, args.organisations, industry_ids
            )
            cur.execute(
                "SELECT id FROM master_data.employment_type "
                "WHERE deleted_at IS NULL AND is_active ORDER BY id"
            )
            employment_type_ids = [row[0] for row in cur.fetchall()]
            if not employment_type_ids:
                raise RuntimeError("No active employment types are seeded")
            published_status_id = lookup_id(
                cur, "PUBLISHING_STATUS", "PUBLISHED"
            )
            conn.commit()

            existing_max = existing_job_sequence(cur)
            if existing_max > args.jobs:
                raise RuntimeError(
                    f"Found {existing_max:,} synthetic jobs, more than target "
                    f"{args.jobs:,}; increase --jobs or use --reset."
                )

            for first_job in range(existing_max + 1, args.jobs + 1, args.batch_size):
                last_job = min(args.jobs, first_job + args.batch_size - 1)
                generate_job_batch(
                    cur,
                    first_job,
                    last_job,
                    organisation_ids,
                    employer_ids,
                    member_ids,
                    industry_ids,
                    role_ids,
                    employment_type_ids,
                    published_status_id,
                )
                conn.commit()
                print(
                    f"Generated jobs through {last_job:,} / {args.jobs:,}",
                    flush=True,
                )

            source_id = lookup_id(cur, "APPLICATION_SOURCE", "SYNTHETIC_TEST")
            status_ids = [
                lookup_id(cur, "APPLICATION_STATUS", code)
                for code, _ in LOOKUP_TYPES[-1][2]
            ]
            candidate_count = create_application_maps(
                cur, args.jobs, args.applications
            )
            conn.commit()

            generated_applications = existing_application_count(cur)
            if generated_applications > args.applications:
                raise RuntimeError(
                    f"Found {generated_applications:,} applications on synthetic "
                    f"jobs, more than target {args.applications:,}; increase "
                    "--applications or use --reset."
                )

            for first_application in range(
                generated_applications + 1,
                args.applications + 1,
                args.batch_size,
            ):
                last_application = min(
                    args.applications,
                    first_application + args.batch_size - 1,
                )
                generate_application_batch(
                    cur,
                    first_application,
                    last_application,
                    args.jobs,
                    args.applications,
                    candidate_count,
                    source_id,
                    status_ids,
                )
                conn.commit()
                generated_applications = last_application
                print(
                    "Generated applications through "
                    f"{last_application:,} / {args.applications:,}",
                    flush=True,
                )

        elapsed = time.time() - started
        print(
            f"Completed synthetic hiring dataset: {args.jobs:,} jobs, "
            f"{args.applications:,} applications in {elapsed:.1f}s",
            flush=True,
        )
    finally:
        conn.close()


if __name__ == "__main__":
    main()
