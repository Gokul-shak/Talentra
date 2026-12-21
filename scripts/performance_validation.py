#!/usr/bin/env python3
"""Run the 12-query Talentra benchmark against the current synthetic dataset."""

import json
import math
import os
import statistics
import time

import psycopg2


QUERIES = {
    "Q01_candidate_lookup": """
        SELECT id, headline, profile_completion_score, last_active_at
        FROM profile.candidate
        WHERE id = %s
    """,
    "Q02_active_candidates": """
        SELECT count(*)
        FROM profile.candidate
        WHERE deleted_at IS NULL AND is_open_to_work
    """,
    "Q03_candidates_by_skill": """
        SELECT cs.skill_id, count(*)
        FROM profile.candidate_skill cs
        GROUP BY cs.skill_id
        ORDER BY cs.skill_id
    """,
    "Q04_candidate_skill_lookup": """
        SELECT c.id, c.headline, s.name
        FROM profile.candidate c
        JOIN profile.candidate_skill cs ON cs.candidate_id = c.id
        JOIN master_data.skill s ON s.id = cs.skill_id
        WHERE c.id = %s
        LIMIT 20
    """,
    "Q05_job_postings_count": """
        SELECT count(*)
        FROM jobs_applications.job_posting
        WHERE deleted_at IS NULL
    """,
    "Q06_applications_count": """
        SELECT count(*)
        FROM jobs_applications.application
        WHERE deleted_at IS NULL
    """,
    "Q07_organisation_count": """
        SELECT count(*)
        FROM organisation.organisation
        WHERE deleted_at IS NULL
    """,
    "Q08_audit_volume": """
        SELECT count(*)
        FROM administration.audit_log
        WHERE occurred_at > now() - interval '24 hours'
    """,
    "Q09_wallet_count": """
        SELECT count(*)
        FROM subscriptions.wallet
        WHERE deleted_at IS NULL
    """,
    "Q10_monthly_hiring_funnel": """
        SELECT *
        FROM analytics.mv_monthly_hiring_funnel
        LIMIT 50
    """,
    "Q11_partition_health": """
        SELECT count(*)
        FROM pg_inherits
    """,
    "Q12_database_size": """
        SELECT pg_database_size(current_database())
    """,
}


def percentile(ordered_values, proportion):
    rank = max(1, math.ceil(proportion * len(ordered_values)))
    return ordered_values[rank - 1]


def main():
    iterations = int(os.getenv("PERF_ITERATIONS", "100"))
    conn = psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        database=os.getenv("PGDATABASE", "talentra"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )
    results = {}

    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id FROM profile.candidate ORDER BY id LIMIT 1"
            )
            candidate_id = cur.fetchone()[0]

            for name, sql in QUERIES.items():
                latencies = []
                params = (candidate_id,) if name in (
                    "Q01_candidate_lookup",
                    "Q04_candidate_skill_lookup",
                ) else None

                cur.execute("DISCARD PLANS")
                for _ in range(iterations):
                    started = time.perf_counter()
                    cur.execute(sql, params)
                    cur.fetchall()
                    latencies.append((time.perf_counter() - started) * 1000)

                ordered = sorted(latencies)
                results[name] = {
                    "iterations": iterations,
                    "p50_ms": round(statistics.median(ordered), 3),
                    "p95_ms": round(percentile(ordered, 0.95), 3),
                    "p99_ms": round(percentile(ordered, 0.99), 3),
                    "mean_ms": round(statistics.mean(ordered), 3),
                }
                print(f"{name}: {results[name]}")
    finally:
        conn.close()

    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
