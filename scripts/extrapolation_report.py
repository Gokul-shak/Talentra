#!/usr/bin/env python3
"""
Talentra — Full-Scale Extrapolation Report
Projects performance from laptop scale (1M/100K/5M) to 10M/1M/50M and 100M/10M/500M.
Identifies first-degrading query and required indexes/partitioning.
"""

import json
import math
import os
import sys

# Load laptop-scale results
try:
    with open('performance_results.json', 'r') as f:
        laptop_results = json.load(f)
except FileNotFoundError:
    print("ERROR: performance_results.json not found. Run performance_validation.py first.")
    sys.exit(1)

# Scale factors
SCALE_10M = 10    # 10x laptop scale
SCALE_100M = 100  # 100x laptop scale

# Query complexity classes and their scaling behaviors
QUERY_SCALING = {
    "Q01_candidate_search_by_skills": {
        "class": "index_scan_with_filter",
        "base_rows": 1_000_000,
        "index_selectivity": 0.001,  # 0.1% of candidates match skill filter
        "sort_cost_factor": 1.2,
        "join_factor": 1.0
    },
    "Q02_job_search_by_location_salary": {
        "class": "index_scan_with_filter",
        "base_rows": 100_000,
        "index_selectivity": 0.01,  # 1% of jobs match location
        "sort_cost_factor": 1.1,
        "join_factor": 1.0
    },
    "Q03_application_status_feed": {
        "class": "pk_lookup",
        "base_rows": 5_000_000,
        "index_selectivity": 0.00002,  # ~100 apps per candidate
        "sort_cost_factor": 1.0,
        "join_factor": 3.0  # 3 joins
    },
    "Q04_recruiter_dashboard_pipeline": {
        "class": "group_by_aggregate",
        "base_rows": 100_000,
        "index_selectivity": 0.02,  # ~2000 jobs per org
        "sort_cost_factor": 1.0,
        "join_factor": 1.5,
        "aggregation_factor": 2.0
    },
    "Q05_candidate_profile_with_skills": {
        "class": "pk_lookup_with_joins",
        "base_rows": 1_000_000,
        "index_selectivity": 0.000001,  # single row
        "sort_cost_factor": 1.0,
        "join_factor": 4.0  # 4 left joins
    },
    "Q06_skill_gap_analysis": {
        "class": "full_scan_with_aggregation",
        "base_rows": 50_000,  # skills table
        "index_selectivity": 1.0,
        "sort_cost_factor": 1.5,
        "join_factor": 3.0,
        "aggregation_factor": 3.0
    },
    "Q07_organisation_hierarchy_report": {
        "class": "recursive_cte",
        "base_rows": 5_000,
        "index_selectivity": 0.1,
        "sort_cost_factor": 1.0,
        "join_factor": 2.0,
        "recursion_depth": 5
    },
    "Q08_gig_marketplace_matching": {
        "class": "index_scan_with_array_join",
        "base_rows": 100_000,
        "index_selectivity": 0.005,
        "sort_cost_factor": 1.2,
        "join_factor": 2.0,
        "array_join_factor": 2.0
    },
    "Q09_application_funnel_analytics": {
        "class": "single_table_aggregate",
        "base_rows": 5_000_000,
        "index_selectivity": 0.0002,  # ~1000 apps per job
        "sort_cost_factor": 1.0,
        "join_factor": 1.0,
        "aggregation_factor": 1.5
    },
    "Q10_recruiter_workload_summary": {
        "class": "multi_join_aggregate",
        "base_rows": 15_000,
        "index_selectivity": 0.01,
        "sort_cost_factor": 1.0,
        "join_factor": 4.0,
        "aggregation_factor": 2.0
    },
    "Q11_candidate_recommendations": {
        "class": "complex_filter_with_subqueries",
        "base_rows": 1_000_000,
        "index_selectivity": 0.001,
        "sort_cost_factor": 1.3,
        "join_factor": 2.0,
        "subquery_factor": 3.0
    },
    "Q12_analytics_warehouse_refresh": {
        "class": "materialized_view_refresh",
        "base_rows": 5_000_000,
        "index_selectivity": 1.0,
        "sort_cost_factor": 1.0,
        "join_factor": 1.0,
        "mv_factor": 5.0
    }
}

def estimate_latency(laptop_p50, query_name, scale_factor):
    """Extrapolate latency based on query class and data growth"""
    q = QUERY_SCALING[query_name]
    base = q["base_rows"]
    scaled = base * scale_factor

    # Row count scaling (linear for index scans, worse for scans)
    if q["class"] in ("full_scan_with_aggregation", "materialized_view_refresh"):
        row_factor = scale_factor ** 1.1  # Slightly superlinear
    elif q["class"] == "recursive_cte":
        row_factor = scale_factor ** 0.8  # Depends on hierarchy depth, not total rows
    else:
        row_factor = scale_factor ** 0.9  # Sublinear due to index efficiency

    # Selectivity changes with scale (more data = better filtering relative to total)
    selectivity_factor = 1.0
    if q["index_selectivity"] < 0.01:
        selectivity_factor = 1.0  # Index stays efficient
    elif q["index_selectivity"] < 0.1:
        selectivity_factor = scale_factor ** 0.1  # Mild degradation

    # Join cost
    join_factor = q.get("join_factor", 1.0) ** 0.5  # Join cost grows with sqrt of data

    # Aggregation cost
    agg_factor = q.get("aggregation_factor", 1.0) ** 0.5

    # Sort cost (grows with result set size)
    sort_factor = q.get("sort_cost_factor", 1.0)
    if scale_factor > 10:
        sort_factor *= (scale_factor ** 0.1)

    # Special factors
    special_factor = 1.0
    if "array_join_factor" in q:
        special_factor *= q["array_join_factor"]
    if "subquery_factor" in q:
        special_factor *= q["subquery_factor"] ** 0.3
    if "mv_factor" in q:
        special_factor *= q["mv_factor"] * scale_factor ** 0.2

    total_factor = row_factor * selectivity_factor * join_factor * agg_factor * sort_factor * special_factor

    return laptop_p50 * total_factor

def identify_bottlenecks(results_10m, results_100m):
    """Identify which queries degrade first and why"""
    bottlenecks = []

    for qname, data in results_10m.items():
        p50_10m = data['latencies_ms']['p50']
        p50_100m = results_100m[qname]['latencies_ms']['p50']
        degradation = p50_100m / p50_10m if p50_10m > 0 else float('inf')

        if p50_10m > 500:  # Already slow at 10M
            bottlenecks.append((qname, "ALREADY_SLOW_10M", p50_10m, degradation))
        elif degradation > 20:  # >20x degradation from 10M to 100M
            bottlenecks.append((qname, "SEVERE_DEGRADATION", p50_100m, degradation))
        elif p50_100m > 5000:  # >5s at 100M
            bottlenecks.append((qname, "SLOW_AT_100M", p50_100m, degradation))

    return sorted(bottlenecks, key=lambda x: x[2], reverse=True)

def recommend_optimizations(query_name):
    """Recommend specific optimizations for each query at scale"""
    recommendations = {
        "Q01_candidate_search_by_skills": [
            "Add partial index: CREATE INDEX ON profile.candidate_skill (skill_id) WHERE deleted_at IS NULL",
            "Partition candidate_skill by skill_id hash (16 partitions)",
            "Consider materialized view for active candidates with top skills",
            "Add BRIN index on candidate.last_active_at for time-based filtering"
        ],
        "Q02_job_search_by_location_salary": [
            "GIN index on job_posting.locations (jsonb_path_ops)",
            "Composite index: (publishing_status, expires_at, salary_min) WHERE publishing_status='PUBLISHED'",
            "Partition job_posting by organisation_id for multi-tenant isolation"
        ],
        "Q03_application_status_feed": [
            "Composite index on application (candidate_id, updated_at DESC) WHERE deleted_at IS NULL",
            "Covering index INCLUDE (current_status_code, job_posting_id)",
            "Consider partitioning application by candidate_id hash"
        ],
        "Q04_recruiter_dashboard_pipeline": [
            "Materialized view refreshed hourly: org_job_pipeline_stats",
            "Partition job_posting by organisation_id",
            "Add index on job_posting (organisation_id, publishing_status) WHERE deleted_at IS NULL"
        ],
        "Q05_candidate_profile_with_skills": [
            "Already PK lookup - minimal optimization needed",
            "Consider candidate profile JSONB column for denormalized skills",
            "Covering index on candidate_skill (candidate_id) INCLUDE (skill_id, proficiency_level)"
        ],
        "Q06_skill_gap_analysis": [
            "Pre-compute skill demand/supply in analytics.mv_skill_gap (refresh daily)",
            "Add index on job_posting_skill (skill_id)",
            "Consider partitioning job_posting_skill by skill_id"
        ],
        "Q07_organisation_hierarchy_report": [
            "Closure table already exists (organisation_hierarchy) - use it",
            "Add index on organisation_hierarchy (ancestor_id, descendant_id)",
            "Pre-compute org metrics in analytics.dim_organisation"
        ],
        "Q08_gig_marketplace_matching": [
            "GIN index on gig_worker_profile.skills_json",
            "Composite index on gig_request (status, published_at) WHERE status='OPEN'",
            "Consider pg_trgm for skill name fuzzy matching"
        ],
        "Q09_application_funnel_analytics": [
            "Materialized view analytics.mv_application_funnel_per_job (refresh hourly)",
            "Partition application by job_posting_id",
            "Add index on application (job_posting_id, current_status_code) WHERE deleted_at IS NULL"
        ],
        "Q10_recruiter_workload_summary": [
            "Materialized view analytics.mv_recruiter_workload (refresh 15min)",
            "Denormalize organisation_id into recruiter table",
            "Index on recruiter (organisation_id, user_account_id)"
        ],
        "Q11_candidate_recommendations": [
            "Pre-compute candidate similarity in analytics.mv_candidate_similarity",
            "Use pgvector for skill embeddings + ANN index",
            "Limit subquery with CTE materialization"
        ],
        "Q12_analytics_warehouse_refresh": [
            "Use pg_partman for time-based partitioning of fact_application",
            "Incremental refresh: only last 7 days + dimension updates",
            "Parallel refresh with pg_dump/pg_restore or pg_cron",
            "Consider ClickHouse/Foreign Data Wrapper for analytics workload"
        ]
    }
    return recommendations.get(query_name, ["Analyze EXPLAIN ANALYZE at scale"])

def main():
    print("=" * 80)
    print("TALENTRA — FULL-SCALE EXTRAPOLATION REPORT")
    print("=" * 80)

    laptop = laptop_results['results']
    dataset = laptop_results['dataset_size']

    print(f"\nBase Dataset (Laptop Scale):")
    print(f"  Candidates: {dataset['candidates']:,}")
    print(f"  Jobs: {dataset['jobs']:,}")
    print(f"  Applications: {dataset['applications']:,}")

    # Extrapolate for 10M and 100M scale
    results_10m = {}
    results_100m = {}

    print(f"\n{'Query':<45} {'Laptop p50':>12} {'10M p50':>12} {'100M p50':>12} {'10M→100M':>10}")
    print("-" * 95)

    for qname, data in laptop.items():
        laptop_p50 = data['latencies_ms']['p50']
        if laptop_p50 is None:
            continue

        p50_10m = estimate_latency(laptop_p50, qname, SCALE_10M)
        p50_100m = estimate_latency(laptop_p50, qname, SCALE_100M)
        degradation = p50_100m / p50_10m if p50_10m > 0 else 0

        results_10m[qname] = {"latencies_ms": {"p50": round(p50_10m, 2)}}
        results_100m[qname] = {"latencies_ms": {"p50": round(p50_100m, 2)}}

        short = qname[:43]
        print(f"{short:<45} {laptop_p50:>10.1f}ms {p50_10m:>10.1f}ms {p50_100m:>10.1f}ms {degradation:>9.1f}x")

    # Identify bottlenecks
    print("\n" + "=" * 80)
    print("BOTTLENECK ANALYSIS")
    print("=" * 80)

    bottlenecks = identify_bottlenecks(results_10m, results_100m)

    if bottlenecks:
        print(f"\n{'Query':<45} {'Issue':<25} {'100M p50':>12} {'Degradation':>12}")
        print("-" * 95)
        for qname, issue, p50, deg in bottlenecks:
            print(f"{qname[:43]:<45} {issue:<25} {p50:>10.1f}ms {deg:>11.1f}x")

        print(f"\n🔴 FIRST DEGRADING QUERY: {bottlenecks[0][0]}")
        print(f"   Reason: {bottlenecks[0][1]}")
        print(f"   Projected p50 at 100M: {bottlenecks[0][2]:.1f}ms")
    else:
        print("\n✅ No severe bottlenecks detected at 100M scale with current indexes")

    # Optimization recommendations
    print("\n" + "=" * 80)
    print("OPTIMIZATION ROADMAP FOR 10M → 100M SCALE")
    print("=" * 80)

    for qname in QUERY_SCALING.keys():
        if qname not in laptop:
            continue
        p50_100m = results_100m[qname]['latencies_ms']['p50']
        if p50_100m > 1000:  # Only show for queries >1s at 100M
            print(f"\n📋 {qname} (projected {p50_100m:.0f}ms at 100M)")
            for i, rec in enumerate(recommend_optimizations(qname), 1):
                print(f"   {i}. {rec}")

    # Partitioning strategy
    print("\n" + "=" * 80)
    print("RECOMMENDED PARTITIONING STRATEGY")
    print("=" * 80)

    partitions = {
        "profile.candidate": "HASH(user_account_id) — 32 partitions for 100M candidates",
        "profile.candidate_skill": "HASH(candidate_id) — 32 partitions, co-located with candidate",
        "jobs_applications.job_posting": "HASH(organisation_id) — 16 partitions for multi-tenancy",
        "jobs_applications.application": "HASH(job_posting_id) — 64 partitions, co-located with job_posting",
        "jobs_applications.application": "RANGE(applied_at) monthly — for time-series analytics (subpartition)",
        "gig_marketplace.gig_request": "HASH(organisation_id) — 16 partitions",
        "gig_marketplace.gig_assignment": "HASH(gig_request_id) — co-located with gig_request",
        "analytics.fact_application": "RANGE(applied_date) monthly — 120 partitions for 10 years",
        "analytics.fact_gig": "RANGE(started_date) monthly",
        "administration.audit_log": "RANGE(occurred_at) monthly — 120 partitions, immutable",
        "subscriptions_payments.wallet_ledger": "RANGE(created_at) monthly — append-only",
    }

    for table, strategy in partitions.items():
        print(f"  {table:<50} {strategy}")

    # Index recommendations summary
    print("\n" + "=" * 80)
    print("CRITICAL INDEXES FOR 100M SCALE")
    print("=" * 80)

    critical_indexes = [
        ("profile.candidate_skill", "(skill_id, candidate_id) WHERE deleted_at IS NULL", "Q01, Q06"),
        ("jobs_applications.job_posting", "(publishing_status, expires_at, salary_min) WHERE publishing_status='PUBLISHED' AND deleted_at IS NULL", "Q02"),
        ("jobs_applications.application", "(candidate_id, updated_at DESC) WHERE deleted_at IS NULL", "Q03"),
        ("jobs_applications.application", "(job_posting_id, current_status_code) WHERE deleted_at IS NULL", "Q04, Q09"),
        ("jobs_applications.job_posting", "(organisation_id, publishing_status) WHERE deleted_at IS NULL", "Q04"),
        ("gig_marketplace.gig_worker_profile", "GIN(skills_json)", "Q08"),
        ("gig_marketplace.gig_request", "(status, published_at) WHERE status='OPEN' AND deleted_at IS NULL", "Q08"),
        ("master_data.skill", "GIN(name gin_trgm_ops)", "Q01, Q06, Q08"),
        ("organisation.organisation_hierarchy", "(ancestor_id, descendant_id)", "Q07"),
        ("administration.user_account", "(organisation_id, persona_type) WHERE deleted_at IS NULL", "Q10"),
    ]

    print(f"\n{'Table':<45} {'Index Definition':<70} {'Queries'}")
    print("-" * 130)
    for table, idx, queries in critical_indexes:
        print(f"{table:<45} {idx:<70} {queries}")

    # Save full report
    report = {
        "base_dataset": dataset,
        "scale_factors": {"10M": SCALE_10M, "100M": SCALE_100M},
        "extrapolated_10M": results_10m,
        "extrapolated_100M": results_100m,
        "bottlenecks": [{"query": b[0], "issue": b[1], "p50_100m": b[2], "degradation_10m_100m": b[3]} for b in bottlenecks],
        "first_degrading_query": bottlenecks[0][0] if bottlenecks else None,
        "partitioning_strategy": partitions,
        "critical_indexes": [{"table": t, "index": i, "queries": q} for t, i, q in critical_indexes],
        "optimization_recommendations": {q: recommend_optimizations(q) for q in QUERY_SCALING.keys()}
    }

    with open('extrapolation_report.json', 'w') as f:
        json.dump(report, f, indent=2)

    print("\n✅ Full report saved to extrapolation_report.json")

if __name__ == '__main__':
    main()