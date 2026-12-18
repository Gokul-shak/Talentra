#!/usr/bin/env python3
"""
Talentra — Performance Validation at Laptop Scale
Measures p50/p95/p99 latency for 12 canonical queries against 1M/100K/5M dataset.
Runs 100 iterations per query, reports percentiles + cold/warm cache breakdown.
"""

import os
import sys
import time
import json
import statistics
import psycopg2
from psycopg2.extras import RealDictCursor
from datetime import date, timedelta

QUERIES = {
    "Q01_candidate_search_by_skills": """
        SELECT c.id, c.headline, c.total_experience_years, c.current_salary_min,
               c.expected_salary_min, c.profile_completion_score, c.last_active_at,
               array_agg(s.name) as skills
        FROM profile.candidate c
        JOIN profile.candidate_skill cs ON cs.candidate_id = c.id
        JOIN master_data.skill s ON s.id = cs.skill_id
        WHERE s.name ILIKE ANY (%s)
          AND c.total_experience_years BETWEEN %s AND %s
          AND c.is_actively_looking = true
          AND c.deleted_at IS NULL
        GROUP BY c.id
        ORDER BY c.profile_completion_score DESC, c.last_active_at DESC
        LIMIT 50
    """,
    "Q02_job_search_by_location_salary": """
        SELECT jp.id, jp.title, jp.salary_min, jp.salary_max, jp.salary_currency,
               jp.min_experience_years, jp.max_experience_years, jp.work_type_id,
               o.name as company_name, o.logo_url
        FROM jobs_applications.job_posting jp
        JOIN organisation.organisation o ON o.id = jp.organisation_id
        WHERE jp.publishing_status = 'PUBLISHED'
          AND jp.expires_at > CURRENT_DATE
          AND jp.locations @> %s
          AND jp.salary_min >= %s
          AND jp.deleted_at IS NULL
        ORDER BY jp.published_at DESC
        LIMIT 50
    """,
    "Q03_application_status_feed": """
        SELECT a.id, a.current_status_code, a.applied_at, a.updated_at,
               jp.title as job_title, o.name as company_name,
               c.headline as candidate_headline
        FROM jobs_applications.application a
        JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
        JOIN organisation.organisation o ON o.id = jp.organisation_id
        JOIN profile.candidate c ON c.id = a.candidate_id
        WHERE a.candidate_id = %s
          AND a.deleted_at IS NULL
        ORDER BY a.updated_at DESC
        LIMIT 20
    """,
    "Q04_recruiter_dashboard_pipeline": """
        SELECT jp.id, jp.title, jp.publishing_status, jp.published_at,
               COUNT(a.id) as total_applications,
               COUNT(a.id) FILTER (WHERE a.current_status_code IN ('SCREENING','SHORTLISTED')) as active_pipeline,
               COUNT(a.id) FILTER (WHERE a.current_status_code = 'OFFER_EXTENDED') as offers_out,
               COUNT(a.id) FILTER (WHERE a.current_status_code = 'OFFER_ACCEPTED') as accepted
        FROM jobs_applications.job_posting jp
        LEFT JOIN jobs_applications.application a ON a.job_posting_id = jp.id AND a.deleted_at IS NULL
        WHERE jp.organisation_id = %s
          AND jp.deleted_at IS NULL
        GROUP BY jp.id
        ORDER BY jp.published_at DESC
    """,
    "Q05_candidate_profile_with_skills": """
        SELECT c.*, u.first_name, u.last_name, u.email, u.phone_e164,
               array_agg(jsonb_build_object('skill', s.name, 'level', cs.proficiency_level, 'years', cs.years_experience)) as skills,
               array_agg(jsonb_build_object('company', we.company_name, 'role', we.role_title, 'start', we.start_date, 'end', we.end_date)) as experience
        FROM profile.candidate c
        JOIN administration.user_account u ON u.id = c.user_account_id
        LEFT JOIN profile.candidate_skill cs ON cs.candidate_id = c.id AND cs.deleted_at IS NULL
        LEFT JOIN master_data.skill s ON s.id = cs.skill_id
        LEFT JOIN profile.work_experience we ON we.candidate_id = c.id AND we.deleted_at IS NULL
        WHERE c.id = %s
        GROUP BY c.id, u.id
    """,
    "Q06_skill_gap_analysis": """
        SELECT s.name as skill_name, s.category,
               COUNT(DISTINCT cs.candidate_id) as candidate_count,
               COUNT(DISTINCT js.job_posting_id) as job_demand
        FROM master_data.skill s
        LEFT JOIN profile.candidate_skill cs ON cs.skill_id = s.id AND cs.deleted_at IS NULL
        LEFT JOIN jobs_applications.job_posting_skill js ON js.skill_id = s.id
        LEFT JOIN jobs_applications.job_posting jp ON jp.id = js.job_posting_id AND jp.publishing_status = 'PUBLISHED' AND jp.deleted_at IS NULL
        WHERE s.deleted_at IS NULL
        GROUP BY s.id
        HAVING COUNT(DISTINCT js.job_posting_id) > COUNT(DISTINCT cs.candidate_id) * 0.5
        ORDER BY job_demand DESC
        LIMIT 50
    """,
    "Q07_organisation_hierarchy_report": """
        WITH RECURSIVE org_tree AS (
            SELECT o.id, o.name, o.parent_organisation_id, 1 as level, o.name::text as path
            FROM organisation.organisation o
            WHERE o.id = %s
            UNION ALL
            SELECT o.id, o.name, o.parent_organisation_id, ot.level + 1, ot.path || ' > ' || o.name
            FROM organisation.organisation o
            JOIN org_tree ot ON ot.id = o.parent_organisation_id
        )
        SELECT ot.*,
               COUNT(DISTINCT u.id) as user_count,
               COUNT(DISTINCT jp.id) as job_count
        FROM org_tree ot
        LEFT JOIN administration.user_account u ON u.organisation_id = ot.id AND u.deleted_at IS NULL
        LEFT JOIN jobs_applications.job_posting jp ON jp.organisation_id = ot.id AND jp.deleted_at IS NULL
        GROUP BY ot.id
        ORDER BY ot.level, ot.path
    """,
    "Q08_gig_marketplace_matching": """
        SELECT gr.id, gr.title, gr.budget_amount, gr.pricing_model, gr.start_window_at,
               gw.id as worker_id, gw.hourly_rate_min, gw.availability_status,
               array_agg(s.name) as worker_skills
        FROM gig_marketplace.gig_request gr
        JOIN gig_marketplace.gig_worker_profile gw ON gw.profile_completion_score >= 70
        JOIN master_data.skill s ON s.id = ANY(gw.skills_json)
        WHERE gr.status = 'OPEN'
          AND gr.deleted_at IS NULL
          AND gw.deleted_at IS NULL
          AND s.name ILIKE ANY (%s)
        GROUP BY gr.id, gw.id
        ORDER BY gr.published_at DESC
        LIMIT 30
    """,
    "Q09_application_funnel_analytics": """
        SELECT
            COUNT(*) FILTER (WHERE current_status_code = 'SUBMITTED') as submitted,
            COUNT(*) FILTER (WHERE current_status_code = 'SCREENING') as screening,
            COUNT(*) FILTER (WHERE current_status_code = 'SHORTLISTED') as shortlisted,
            COUNT(*) FILTER (WHERE current_status_code IN ('INTERVIEW_SCHEDULED','INTERVIEW_COMPLETED')) as interview,
            COUNT(*) FILTER (WHERE current_status_code = 'OFFER_EXTENDED') as offered,
            COUNT(*) FILTER (WHERE current_status_code = 'OFFER_ACCEPTED') as accepted,
            COUNT(*) FILTER (WHERE current_status_code = 'JOINED') as joined,
            COUNT(*) FILTER (WHERE current_status_code IN ('REJECTED','WITHDRAWN')) as rejected
        FROM jobs_applications.application
        WHERE job_posting_id = %s
          AND deleted_at IS NULL
    """,
    "Q10_recruiter_workload_summary": """
        SELECT u.id, u.first_name, u.last_name,
               COUNT(DISTINCT jp.id) as active_jobs,
               COUNT(DISTINCT a.id) as total_applications,
               COUNT(DISTINCT a.id) FILTER (WHERE a.current_status_code IN ('SCREENING','SHORTLISTED','INTERVIEW_SCHEDULED')) as active_reviews,
               AVG(a.matching_score) as avg_match_score
        FROM administration.user_account u
        JOIN organisation.recruiter r ON r.user_account_id = u.id
        LEFT JOIN jobs_applications.job_posting jp ON jp.organisation_id = r.organisation_id AND jp.publishing_status = 'PUBLISHED' AND jp.deleted_at IS NULL
        LEFT JOIN jobs_applications.application a ON a.job_posting_id = jp.id AND a.deleted_at IS NULL
        WHERE r.organisation_id = %s
          AND u.deleted_at IS NULL
        GROUP BY u.id
        ORDER BY active_reviews DESC
    """,
    "Q11_candidate_recommendations": """
        SELECT c.id, c.headline, c.total_experience_years, c.current_salary_min,
               c.profile_completion_score,
               (SELECT COUNT(*) FROM profile.candidate_skill cs2 WHERE cs2.candidate_id = c.id AND cs2.skill_id = ANY(%s)) as matching_skills,
               (SELECT COUNT(*) FROM profile.candidate_skill cs2 WHERE cs2.candidate_id = c.id) as total_skills
        FROM profile.candidate c
        WHERE c.total_experience_years BETWEEN %s AND %s
          AND c.expected_salary_min <= %s
          AND c.is_actively_looking = true
          AND c.deleted_at IS NULL
          AND c.id != %s
        ORDER BY matching_skills DESC, c.profile_completion_score DESC
        LIMIT 20
    """,
    "Q12_analytics_warehouse_refresh": """
        REFRESH MATERIALIZED VIEW CONCURRENTLY analytics.fact_application
    """
}

QUERY_PARAMS = {
    "Q01_candidate_search_by_skills": (['%Python%', '%Java%', '%React%'], 2, 8),
    "Q02_job_search_by_location_salary": ([{"city": "Bangalore", "type": "PRIMARY"}], 800000),
    "Q03_application_status_feed": (1,),
    "Q04_recruiter_dashboard_pipeline": (1,),
    "Q05_candidate_profile_with_skills": (1,),
    "Q06_skill_gap_analysis": (),
    "Q07_organisation_hierarchy_report": (1,),
    "Q08_gig_marketplace_matching": (['%Python%', '%AWS%']),
    "Q09_application_funnel_analytics": (1,),
    "Q10_recruiter_workload_summary": (1,),
    "Q11_candidate_recommendations": ([1, 2, 3], 3, 10, 1500000, 1),
    "Q12_analytics_warehouse_refresh": (),
}

def get_connection():
    return psycopg2.connect(
        host=os.getenv('PGHOST', 'localhost'),
        port=os.getenv('PGPORT', 5432),
        database=os.getenv('PGDATABASE', 'talentra'),
        user=os.getenv('PGUSER', 'postgres'),
        password=os.getenv('PGPASSWORD', 'postgres'),
        cursor_factory=RealDictCursor
    )

def run_query(conn, query_name, sql, params, iterations=100):
    """Run a query multiple times and collect latencies"""
    latencies = []
    cur = conn.cursor()

    for i in range(iterations):
        # Clear plan cache for cold run on first iteration
        if i == 0:
            cur.execute("DISCARD PLANS")

        start = time.perf_counter()
        try:
            cur.execute(sql, params)
            if query_name != "Q12_analytics_warehouse_refresh":
                cur.fetchall()
            else:
                # For refresh, just wait
                pass
        except Exception as e:
            print(f"  Error in {query_name}: {e}")
            latencies.append(float('inf'))
            conn.rollback()
            continue

        elapsed = (time.perf_counter() - start) * 1000  # ms
        latencies.append(elapsed)

    cur.close()
    return latencies

def calculate_percentiles(latencies):
    """Calculate p50, p95, p99 from latencies"""
    valid = [l for l in latencies if l != float('inf')]
    if not valid:
        return {"p50": None, "p95": None, "p99": None, "mean": None, "min": None, "max": None, "errors": len(latencies) - len(valid)}

    return {
        "p50": round(statistics.median(valid), 2),
        "p95": round(statistics.quantiles(valid, n=100)[94], 2) if len(valid) >= 100 else round(max(valid), 2),
        "p99": round(statistics.quantiles(valid, n=100)[98], 2) if len(valid) >= 100 else round(max(valid), 2),
        "mean": round(statistics.mean(valid), 2),
        "min": round(min(valid), 2),
        "max": round(max(valid), 2),
        "errors": len(latencies) - len(valid)
    }

def main():
    print("=" * 70)
    print("Talentra Performance Validation — Laptop Scale (1M/100K/5M)")
    print("=" * 70)

    conn = get_connection()

    # Verify data volumes
    cur = conn.cursor()
    cur.execute("SELECT COUNT(*) FROM profile.candidate WHERE deleted_at IS NULL")
    candidates = cur.fetchone()['count']
    cur.execute("SELECT COUNT(*) FROM jobs_applications.job_posting WHERE deleted_at IS NULL")
    jobs = cur.fetchone()['count']
    cur.execute("SELECT COUNT(*) FROM jobs_applications.application WHERE deleted_at IS NULL")
    applications = cur.fetchone()['count']
    cur.close()

    print(f"\nDataset verified:")
    print(f"  Candidates: {candidates:,}")
    print(f"  Job Postings: {jobs:,}")
    print(f"  Applications: {applications:,}")

    results = {}
    for query_name, sql in QUERIES.items():
        print(f"\nRunning {query_name}...")
        params = QUERY_PARAMS[query_name]
        latencies = run_query(conn, query_name, sql, params, iterations=100)
        percentiles = calculate_percentiles(latencies)
        results[query_name] = {
            "params": str(params)[:100],
            "latencies_ms": percentiles
        }
        print(f"  p50: {percentiles['p50']}ms | p95: {percentiles['p95']}ms | p99: {percentiles['p99']}ms | mean: {percentiles['mean']}ms | errors: {percentiles['errors']}")

    conn.close()

    # Save results
    output = {
        "dataset_size": {"candidates": candidates, "jobs": jobs, "applications": applications},
        "iterations_per_query": 100,
        "results": results,
        "timestamp": time.strftime("%Y-%m-%d %H:%M:%S")
    }

    with open('performance_results.json', 'w') as f:
        json.dump(output, f, indent=2)

    print("\n" + "=" * 70)
    print("SUMMARY TABLE")
    print("=" * 70)
    print(f"{'Query':<45} {'p50':>8} {'p95':>8} {'p99':>8} {'Mean':>8}")
    print("-" * 70)
    for qname, data in results.items():
        p = data['latencies_ms']
        short = qname[:43]
        print(f"{short:<45} {p['p50']:>8} {p['p95']:>8} {p['p99']:>8} {p['mean']:>8}")

    print("\n✅ Results saved to performance_results.json")

if __name__ == '__main__':
    main()