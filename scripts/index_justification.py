#!/usr/bin/env python3
"""Measure one index per module, with and without it, and the partitioning options.

    python scripts/index_justification.py --confirm-dev-database --output index_justification.json

Method: inside one transaction per case, tables that are too small are filled with
generated rows, the query runs --runs times on a warm cache, the index is dropped,
and the query runs again. The transaction is always rolled back, so no rows or
index changes remain. DROP INDEX locks its table until then: use a development
database only. Needs a superuser, and the synthetic data from
generate_synthetic_data.py and generate_synthetic_hiring_data.py.
"""

import argparse
import json
import math
import time
from datetime import datetime, timezone

import psycopg2

RECENT = "now() - g * interval '20 seconds'"

# module, index, reason, [(table, rows, {column: SQL using g})], query
CASES = [
    ("master_data", "idx_city_name_trgm", "City autocomplete matches any part of a name",
     [("master_data.city", 200_000, {"name": "md5(g::text)"})],
     "SELECT id, name FROM master_data.city WHERE name ILIKE '%abc12%' AND deleted_at IS NULL LIMIT 20"),
    ("profile", "idx_prof_view_cand_time", "\"Who viewed my profile\", newest first",
     [("profile.profile_view_history", 500_000, {"candidate_id": "1 + g % 20000", "viewed_at": RECENT})],
     "SELECT viewer_user_account_id, viewed_at FROM profile.profile_view_history "
     "WHERE candidate_id = 777 ORDER BY viewed_at DESC LIMIT 20"),
    ("jobs_applications", "idx_application_cand_time", "A candidate's application list, on every visit",
     [],
     "SELECT id, applied_at FROM jobs_applications.application WHERE candidate_id = "
     "(SELECT max(id) - 1000 FROM profile.candidate) AND deleted_at IS NULL ORDER BY applied_at DESC LIMIT 20"),
    ("administration", "idx_audit_log_target", "Audit history of one record",
     [("administration.audit_log", 500_000,
       {"target_schema_name": "'profile'", "target_table_name": "'candidate'", "target_record_id": "g % 50000"})],
     "SELECT occurred_at FROM administration.audit_log WHERE target_schema_name = 'profile' "
     "AND target_table_name = 'candidate' AND target_record_id = 777"),
    ("organisation", "idx_org_member_user_id", "Which organisations a user acts for: checked by access policies",
     [("organisation.organisation_member", 300_000,
       {"organisation_id": "1 + g % 5000", "user_account_id": "g", "is_primary_admin": "FALSE"})],
     "SELECT organisation_id FROM organisation.organisation_member WHERE user_account_id = 777 AND is_active"),
    ("gig_marketplace", "idx_gig_req_status_win", "Open gigs by start time",
     [("gig_marketplace.gig_request", 300_000,
       {"status_lookup_value_id": "1 + g % 5", "start_window_at": "now() + (g - 150000) * interval '1 minute'",
        "end_window_at": "now() + g * interval '1 minute'", "currency_code": "'INR'"})],
     "SELECT id, title FROM gig_marketplace.gig_request WHERE status_lookup_value_id = 3 "
     "AND start_window_at > now() AND deleted_at IS NULL ORDER BY start_window_at LIMIT 20"),
    ("licences", "idx_user_session_active_user", "Active-session count at every login",
     [("licences.user_session", 500_000,
       {"user_account_id": "1 + g % 100000", "subscription_licence_id": "1 + g % 5000", "session_token_hash": "'bench-' || g",
        "issued_at": "now()", "expires_at": "now() + interval '1 day'"})],
     "SELECT count(*) FROM licences.user_session WHERE user_account_id = 777 AND is_active "
     "AND revoked_at IS NULL AND expires_at > now()"),
    ("sourcing", "idx_outreach_rec_cand", "Has this candidate already been contacted?",
     [("sourcing.outreach_recipient", 500_000, {"outreach_batch_id": "g", "candidate_id": "1 + g % 50000"})],
     "SELECT id FROM sourcing.outreach_recipient WHERE candidate_id = 777"),
    ("subscriptions", "idx_wallet_ledger_wallet_time", "Wallet statement, newest first",
     [("subscriptions.wallet_ledger", 500_000,
       {"wallet_id": "1 + g % 2000", "direction": "'C'", "currency_code": "'INR'", "occurred_at": RECENT})],
     "SELECT amount, balance_after FROM subscriptions.wallet_ledger WHERE wallet_id = 777 "
     "ORDER BY occurred_at DESC LIMIT 20"),
    ("notifications", "idx_notif_deliv_user_unread", "Unread notifications, on every page",
     [("notifications.notification_delivery", 1_000_000,
       {"recipient_user_account_id": "1 + g % 50000", "created_at": RECENT,
        "read_at": "CASE WHEN g % 10 <> 0 THEN now() END"})],
     "SELECT id, title FROM notifications.notification_delivery WHERE recipient_user_account_id = 771 "
     "AND read_at IS NULL ORDER BY created_at DESC LIMIT 20"),
    ("analytics", "idx_fact_app_pipe_org", "Hiring funnel for one organisation",
     [("analytics.fact_application_pipeline", 500_000,
       {"source_application_id": "g", "dim_organisation_id": "1 + g % 1000", "dim_job_posting_id": "1 + g % 20000",
        "dim_application_stage_id": "1 + g % 10"})],
     "SELECT dim_application_stage_id, count(*) FROM analytics.fact_application_pipeline "
     "WHERE dim_organisation_id = 77 GROUP BY 1"),
]


def fill(cur, table, rows, values):
    """Insert generated rows, giving every other required column a valid filler."""
    cur.execute(
        """SELECT attname, format_type(atttypid, NULL), CASE WHEN atttypmod > 4 THEN atttypmod - 4 END
           FROM pg_attribute WHERE attrelid = %s::regclass AND attnum > 0 AND NOT attisdropped
             AND attnotnull AND NOT atthasdef AND attidentity = ''""", (table,))
    columns = dict(values)
    for name, kind, length in cur.fetchall():
        filler = {"bigint": "1", "integer": "1", "smallint": "1", "numeric": "1", "boolean": "TRUE", "date": "current_date",
                  "timestamp with time zone": "now()", "jsonb": "'{}'::jsonb", "uuid": "gen_random_uuid()"}
        columns.setdefault(name, filler.get(kind, f"left('bench-' || g, {length or 60})"))
    cur.execute(f"INSERT INTO {table} ({', '.join(columns)}) SELECT {', '.join(columns.values())} "
                f"FROM generate_series(1, {rows}) g")
    cur.execute(f"ANALYZE {table}")


def measure(cur, query, runs):
    cur.execute(query)  # warm the cache
    times = []
    for _ in range(runs):
        start = time.perf_counter()
        cur.execute(query)
        cur.fetchall()
        times.append((time.perf_counter() - start) * 1000)
    times.sort()
    cur.execute("EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) " + query)
    plan = cur.fetchone()[0][0]["Plan"]
    nodes, stack = [], [plan]
    while stack:
        node = stack.pop()
        nodes.append(node["Node Type"] + (f" using {node['Index Name']}" if "Index Name" in node else ""))
        stack.extend(node.get("Plans", []))
    rank = lambda p: round(times[max(1, math.ceil(p * runs)) - 1], 3)
    return {"p50_ms": rank(0.5), "p95_ms": rank(0.95), "p99_ms": rank(0.99),
            "buffers": plan["Shared Hit Blocks"] + plan["Shared Read Blocks"], "plan": nodes}


def timed(cur, sql):
    start = time.perf_counter()
    cur.execute(sql)
    return round((time.perf_counter() - start) * 1000, 1)


def partitioning(cur, runs):
    """Application: hash by job. Notifications: monthly range."""
    result = {}
    cur.execute("SELECT max(id) - 1000 FROM profile.candidate")
    candidate = cur.fetchone()[0]
    cur.execute("SELECT max(id) - 1000 FROM jobs_applications.job_posting")
    job = cur.fetchone()[0]
    cur.execute("INSERT INTO jobs_applications.application_partitioned SELECT * FROM jobs_applications.application")
    cur.execute("CREATE INDEX ON jobs_applications.application_partitioned (candidate_id, applied_at DESC) WHERE deleted_at IS NULL")
    cur.execute("CREATE INDEX ON jobs_applications.application_partitioned "
                "(job_posting_id, current_status_lookup_value_id) WHERE deleted_at IS NULL")
    cur.execute("ANALYZE jobs_applications.application_partitioned")
    for label, where in (("applicants_for_job", f"job_posting_id = {job}"), ("candidate_feed", f"candidate_id = {candidate}")):
        for table in ("application", "application_partitioned"):
            result[f"{label}/{table}"] = measure(
                cur, f"SELECT id, applied_at FROM jobs_applications.{table} WHERE {where} "
                     "AND deleted_at IS NULL ORDER BY applied_at DESC LIMIT 20", runs)
            result[f"{label}/{table}"]["plan"] = sorted(set(result[f"{label}/{table}"]["plan"]))[:4]

    # Twelve months of deliveries; remove the oldest month from each table.
    values = {"recipient_user_account_id": "1 + g % 50000",
              "created_at": "date_trunc('month', now()) - interval '11 months' + g * interval '28.9 seconds'"}
    for table in ("notification_delivery", "notification_delivery_partitioned"):
        fill(cur, f"notifications.{table}", 1_000_000, values)
    cur.execute("SELECT to_char(now() - interval '11 months', 'YYYYMM')")
    month = cur.fetchone()[0]
    result["remove_month/delete_rows_ms"] = timed(
        cur, "DELETE FROM notifications.notification_delivery WHERE created_at < date_trunc('month', now()) - interval '10 months'")
    result["remove_month/rows"] = cur.rowcount
    result["remove_month/drop_partition_ms"] = timed(cur, f"DROP TABLE notifications.notification_delivery_{month}")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--confirm-dev-database", action="store_true", required=True)
    parser.add_argument("--runs", type=int, default=30)
    parser.add_argument("--output", default="index_justification.json")
    args = parser.parse_args()

    conn = psycopg2.connect("")  # PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD
    cur = conn.cursor()
    cur.execute("SELECT (SELECT count(*) FROM jobs_applications.application), version()")
    applications, version = cur.fetchone()
    if applications < 100_000:
        raise SystemExit("Load the synthetic candidates and applications first.")
    report = {"measured_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "server": version,
              "applications": applications, "runs": args.runs, "indexes": {}}

    print(f"{'module':<18} {'index':<31} {'p95 with':>9} {'without':>9} {'faster':>8}")
    for module, index, reason, fills, query in CASES:
        # Skips triggers and foreign keys for the filler rows; CHECK constraints still apply.
        cur.execute("SET LOCAL session_replication_role = replica")
        for table, rows, values in fills:
            fill(cur, table, rows, values)
        cur.execute("SELECT pg_relation_size(%s::regclass)", (f"{module}.{index}",))
        size = cur.fetchone()[0]
        with_index = measure(cur, query, args.runs)
        cur.execute(f"DROP INDEX {module}.{index}")
        without = measure(cur, query, args.runs)
        conn.rollback()
        if not any(index in node for node in with_index["plan"]):
            raise SystemExit(f"{index} is not used by its query: {with_index['plan']}")
        report["indexes"][module] = {"index": index, "reason": reason, "query": query, "index_mb": round(size / 2**20, 1),
                                     "rows": fills[0][1] if fills else applications, "with": with_index, "without": without}
        print(f"{module:<18} {index:<31} {with_index['p95_ms']:>9} {without['p95_ms']:>9} "
              f"{without['p95_ms'] / with_index['p95_ms']:>7.0f}x", flush=True)

    cur.execute("SET LOCAL session_replication_role = replica")
    report["partitioning"] = partitioning(cur, args.runs)
    conn.rollback()
    for name, value in report["partitioning"].items():
        print(f"{name:<45} {value['p95_ms'] if isinstance(value, dict) else value}")
    with open(args.output, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)


if __name__ == "__main__":
    main()
