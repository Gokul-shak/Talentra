#!/usr/bin/env python3
"""Benchmark the fixed Talentra query set and save results for extrapolation.

Method: one client, warm cache, parameters rotated over sampled rows. Each query
runs up to --iterations times or --budget seconds, whichever ends first, but
never fewer than 20 times. The write query is always rolled back.

    python scripts/performance_validation.py --output performance_results.json
"""

import argparse
import json
import math
import os
import platform
import statistics
import time
from datetime import datetime, timezone

import psycopg2

MIN_RUNS = 20

# name -> (table whose growth drives the cost, SQL)
QUERIES = {
    "Q01_candidate_profile_with_skills": ("candidates", """
        SELECT c.id, c.headline, c.total_experience_months, s.name
        FROM profile.candidate c
        LEFT JOIN profile.candidate_skill cs ON cs.candidate_id = c.id
        LEFT JOIN master_data.skill s ON s.id = cs.skill_id
        WHERE c.id = %(candidate_id)s AND c.deleted_at IS NULL
    """),
    "Q02_candidate_search_by_skill": ("candidates", """
        SELECT c.id, c.headline, c.total_experience_months, c.last_active_at
        FROM profile.candidate_skill cs
        JOIN profile.candidate c ON c.id = cs.candidate_id
        WHERE cs.skill_id = %(skill_id)s
          AND c.is_open_to_work AND c.deleted_at IS NULL
          AND c.deletion_requested_at IS NULL
          AND c.total_experience_months BETWEEN 24 AND 72
        ORDER BY c.last_active_at DESC, c.id
        LIMIT 50
    """),
    "Q03_job_search_by_role_and_salary": ("jobs", """
        SELECT jp.id, jp.title, jp.min_salary_amount, jp.max_salary_amount, jp.published_at
        FROM jobs_applications.job_posting jp
        WHERE jp.job_role_id = %(job_role_id)s
          AND jp.publishing_status_lookup_value_id = %(published_id)s
          AND jp.max_salary_amount >= 85000
          AND jp.deleted_at IS NULL
        ORDER BY jp.published_at DESC, jp.id
        LIMIT 20
    """),
    "Q04_job_title_keyword_search": ("jobs", """
        SELECT jp.id, jp.title
        FROM jobs_applications.job_posting jp
        WHERE jp.title ILIKE '%%position ' || %(job_number)s || '%%'
          AND jp.deleted_at IS NULL
        LIMIT 20
    """),
    "Q05_candidate_application_feed": ("applications", """
        SELECT a.id, a.applied_at, jp.title, lv.display_name
        FROM jobs_applications.application a
        JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
        JOIN master_data.lookup_value lv ON lv.id = a.current_status_lookup_value_id
        WHERE a.candidate_id = %(candidate_id)s AND a.deleted_at IS NULL
        ORDER BY a.applied_at DESC
        LIMIT 20
    """),
    "Q06_applicants_for_job": ("applications", """
        SELECT a.id, a.applied_at, c.headline, c.total_experience_months
        FROM jobs_applications.application a
        JOIN profile.candidate c ON c.id = a.candidate_id
        WHERE a.job_posting_id = %(job_id)s
          AND a.current_status_lookup_value_id = %(status_id)s
          AND a.deleted_at IS NULL
        ORDER BY a.applied_at DESC
        LIMIT 50
    """),
    "Q07_recruiter_pipeline_by_organisation": ("applications", """
        SELECT a.current_status_lookup_value_id, count(*)
        FROM jobs_applications.job_posting jp
        JOIN jobs_applications.application a ON a.job_posting_id = jp.id
        WHERE jp.organisation_id = %(organisation_id)s
          AND jp.deleted_at IS NULL AND a.deleted_at IS NULL
        GROUP BY a.current_status_lookup_value_id
    """),
    "Q08_skill_supply_aggregate": ("candidates", """
        SELECT cs.skill_id, count(*)
        FROM profile.candidate_skill cs
        GROUP BY cs.skill_id
    """),
    "Q09_platform_application_funnel": ("applications", """
        SELECT a.current_status_lookup_value_id, count(*)
        FROM jobs_applications.application a
        WHERE a.deleted_at IS NULL
        GROUP BY a.current_status_lookup_value_id
    """),
    "Q10_change_application_status": ("applications", """
        UPDATE jobs_applications.application
        SET current_status_lookup_value_id = %(status_id)s, last_status_changed_at = now()
        WHERE id = %(application_id)s
        RETURNING id
    """),
}


def percentile(ordered, proportion):
    return ordered[max(1, math.ceil(proportion * len(ordered))) - 1]


def fetch_column(cur, sql, params=None):
    cur.execute(sql, params)
    return [row[0] for row in cur.fetchall()]


def sample_ids(cur, table, column="id", count=100):
    """Evenly spaced existing values, so runs are repeatable and cover the table."""
    cur.execute(f"SELECT min(id), max(id) FROM {table}")
    low, high = cur.fetchone()
    if low is None:
        raise SystemExit(f"{table} is empty; load the synthetic data first.")
    points = [low + (high - low) * i // count for i in range(count)]
    return fetch_column(
        cur,
        f"""SELECT t.{column} FROM unnest(%s::bigint[]) AS p(id)
            CROSS JOIN LATERAL (SELECT {column} FROM {table} x
                                WHERE x.id >= p.id ORDER BY x.id LIMIT 1) t""",
        (points,),
    )


def lookup_ids(cur, type_code, code=None):
    return fetch_column(
        cur,
        """SELECT lv.id FROM master_data.lookup_value lv
           JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
           WHERE lt.code = %s AND (%s::text IS NULL OR lv.code = %s)
           ORDER BY lv.sort_order, lv.id""",
        (type_code, code, code),
    )


def collect_parameters(cur):
    applications = "jobs_applications.application"
    jobs = "jobs_applications.job_posting"
    return {
        "candidate_id": sample_ids(cur, applications, "candidate_id"),
        "application_id": sample_ids(cur, applications),
        "job_id": sample_ids(cur, jobs),
        "organisation_id": sample_ids(cur, jobs, "organisation_id"),
        "job_role_id": sample_ids(cur, jobs, "job_role_id"),
        "job_number": [str(17 * i) for i in range(1, 101)],
        "skill_id": fetch_column(
            cur, "SELECT id FROM master_data.skill WHERE code LIKE 'SYN%' ORDER BY id"
        ),
        "status_id": lookup_ids(cur, "APPLICATION_STATUS"),
        "published_id": lookup_ids(cur, "PUBLISHING_STATUS", "PUBLISHED"),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--iterations", type=int, default=100)
    parser.add_argument("--budget", type=float, default=8.0, help="seconds per query")
    parser.add_argument("--output", default="performance_results.json")
    args = parser.parse_args()

    conn = psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "talentra"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )
    results = {}
    try:
        with conn.cursor() as cur:
            dataset = {}
            for name, table in (
                ("candidates", "profile.candidate"),
                ("candidate_skills", "profile.candidate_skill"),
                ("jobs", "jobs_applications.job_posting"),
                ("applications", "jobs_applications.application"),
            ):
                cur.execute(f"SELECT count(*) FROM {table}")
                dataset[name] = cur.fetchone()[0]
            cur.execute("SELECT pg_database_size(current_database())")
            dataset["database_bytes"] = cur.fetchone()[0]
            cur.execute(
                """SELECT name, current_setting(name) FROM pg_settings
                   WHERE name IN ('server_version', 'shared_buffers', 'work_mem',
                                  'effective_cache_size', 'max_parallel_workers_per_gather')"""
            )
            settings = dict(cur.fetchall())
            pools = collect_parameters(cur)

            for name, (driver, sql) in QUERIES.items():
                def params(i):
                    return {key: pool[i % len(pool)] for key, pool in pools.items()}

                cur.execute(sql, params(0))  # warm-up, not recorded
                cur.fetchall()
                conn.rollback()

                latencies = []
                began = time.perf_counter()
                while len(latencies) < args.iterations and (
                    len(latencies) < MIN_RUNS
                    or time.perf_counter() - began < args.budget
                ):
                    values = params(len(latencies))
                    started = time.perf_counter()
                    cur.execute(sql, values)
                    cur.fetchall()
                    latencies.append((time.perf_counter() - started) * 1000)
                    conn.rollback()

                cur.execute("EXPLAIN (ANALYZE, BUFFERS) " + sql, params(0))
                plan = [row[0] for row in cur.fetchall()]
                conn.rollback()

                ordered = sorted(latencies)
                results[name] = {
                    "driver": driver,
                    "runs": len(ordered),
                    "p50_ms": round(statistics.median(ordered), 3),
                    "p95_ms": round(percentile(ordered, 0.95), 3),
                    "p99_ms": round(percentile(ordered, 0.99), 3),
                    "mean_ms": round(statistics.mean(ordered), 3),
                    "sql": " ".join(sql.split()),
                    "plan": plan,
                }
                r = results[name]
                print(f"{name:<42} runs={r['runs']:<4} p50={r['p50_ms']:>10.3f} "
                      f"p95={r['p95_ms']:>10.3f} p99={r['p99_ms']:>10.3f} ms")
    finally:
        conn.close()

    with open(args.output, "w", encoding="utf-8") as handle:
        json.dump(
            {
                "measured_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                "client_platform": platform.platform(),
                "logical_cpus": os.cpu_count(),
                "settings": settings,
                "dataset": dataset,
                "results": results,
            },
            handle,
            indent=2,
        )
    print(f"Saved {args.output}")


if __name__ == "__main__":
    main()
