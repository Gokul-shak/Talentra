#!/usr/bin/env python3
"""Run the fixed query set, module queries and seed validation, and record the output.

    python scripts/run_query_set.py                  # writes the two reports in documentation/
    python scripts/run_query_set.py --modules-only   # checks module queries, writes nothing

Needs the synthetic data plus seed_data/02_seed_demo.sql and 03_seed_details.sql;
--modules-only needs only the two demo files. Uses the usual PG* variables. Every
transaction is rolled back. Exits with status 1 if a module query breaks its
expectation or a query fails. Seed validation failures are recorded, not fatal.
"""

import argparse
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from pathlib import Path

import psycopg2

from performance_validation import QUERIES, collect_parameters

ROOT = Path(__file__).resolve().parent.parent
MAX_ROWS = 10

# The ten benchmark queries, plus a lookup and a payment, make up the fixed set (B65).
KINDS = {"Q01": "functional", "Q02": "performance", "Q03": "functional", "Q04": "functional", "Q05": "functional",
         "Q06": "functional", "Q07": "functional", "Q08": "performance", "Q09": "performance", "Q10": "transactional"}
EXTRA = {
    "Q11_status_labels_in_hindi": ("lookup", """
        SELECT lv.code, COALESCE(t.translated_name, lv.display_name) AS label
        FROM master_data.lookup_value lv
        JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id AND lt.code = 'APPLICATION_STATUS'
        LEFT JOIN master_data.language l ON l.iso_code = 'hi' AND l.deleted_at IS NULL
        LEFT JOIN master_data.lookup_value_translation t ON t.lookup_value_id = lv.id AND t.language_id = l.id AND t.is_active
        WHERE lv.is_active AND lv.deleted_at IS NULL
        ORDER BY lv.sort_order
    """),
    "Q12_credit_a_wallet": ("transactional", """
        SELECT subscriptions.fn_post_wallet_entry((SELECT min(id) FROM subscriptions.wallet),
                                                  'CREDIT_TOPUP', 'C', 100, 'PAYMENT_ORDER', -1) AS result
    """),
}


def connect():
    conn = psycopg2.connect(host=os.getenv("PGHOST", "localhost"), port=os.getenv("PGPORT", "5432"),
                            dbname=os.getenv("PGDATABASE", "talentra"), user=os.getenv("PGUSER", "postgres"),
                            password=os.getenv("PGPASSWORD"))
    with conn.cursor() as cur:
        cur.execute("SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', FALSE)")
    conn.commit()
    return conn


def parse(path):
    """Yield (name, expectation, sql) for each "-- name:" section."""
    for part in re.split(r"^-- name: ", path.read_text(encoding="utf-8"), flags=re.M)[1:]:
        name, body = part.split("\n", 1)
        expect = re.match(r"-- expect: (\w+)\n", body)
        yield name.strip(), expect and expect.group(1), re.sub(r"^--.*\n", "", body, flags=re.M).strip().rstrip(";")


def execute(conn, sql, params=None):
    with conn.cursor() as cur:
        start = time.perf_counter()
        cur.execute(sql, params)
        rows = cur.fetchall()
        elapsed = (time.perf_counter() - start) * 1000
        columns = [col.name for col in cur.description]
    conn.rollback()
    return columns, rows, elapsed


def table(columns, rows):
    def cell(value):
        return "" if value is None else str(value).replace("|", "\\|").replace("\n", " ")
    lines = ["| " + " | ".join(columns) + " |", "|" + "---|" * len(columns)]
    lines += ["| " + " | ".join(map(cell, row)) + " |" for row in rows[:MAX_ROWS]]
    if len(rows) > MAX_ROWS:
        lines.append(f"\n*First {MAX_ROWS} of {len(rows)} rows.*")
    return "\n".join(lines)


def dedent(sql):
    lines = [line for line in sql.replace("%%", "%").splitlines() if line.strip()]
    margin = min(len(line) - len(line.lstrip()) for line in lines)
    return "\n".join(line[margin:] for line in lines)


def run_modules(conn):
    out, failed = [], []
    for path in sorted((ROOT / "queries/modules").glob("*.sql")):
        out.append(f"\n### `{path.stem}`\n\nSource: [queries/modules/{path.name}](../queries/modules/{path.name})\n")
        for name, expect, sql in parse(path):
            columns, rows, elapsed = execute(conn, sql)
            passed = bool(rows) == (expect == "rows")
            status = "PASS" if passed else "FAIL"
            print(f"{status}  {path.stem}: {name} ({len(rows)} rows, {elapsed:.0f} ms)")
            if not passed:
                failed.append(f"{path.stem}: {name}")
            if expect == "none":
                out.append(f"**Check: {name}.** {status}: {len(rows)} found.\n")
            else:
                out.append(f"**{name}** ({elapsed:.1f} ms)\n")
            if rows:
                out.append(table(columns, rows) + "\n")
    return out, failed


def run_fixed(conn):
    with conn.cursor() as cur:
        pools = collect_parameters(cur)
    conn.rollback()
    params = {key: pool[0] for key, pool in pools.items()}
    queries = [(name, KINDS[name[:3]], sql, params, True) for name, (_, sql) in QUERIES.items()]
    queries += [(name, kind, sql, None, False) for name, (kind, sql) in EXTRA.items()]
    out = []
    for name, kind, sql, values, want_plan in queries:
        execute(conn, sql, values)  # warm-up
        columns, rows, elapsed = execute(conn, sql, values)
        print(f"ok    {name} ({len(rows)} rows, {elapsed:.0f} ms)")
        out.append(f"\n### {name}\n\nType: {kind}. Time: {elapsed:.1f} ms, one warm run.\n\n```sql\n{dedent(sql)}\n```\n")
        if values:
            used = [f"`{key}` = {value}" for key, value in values.items() if f"%({key})s" in sql]
            if used:
                out.append("Parameters: " + ", ".join(used) + "\n")
        out.append(table(columns, rows) + "\n")
        if want_plan:
            _, plan, _ = execute(conn, "EXPLAIN (ANALYZE, BUFFERS) " + sql, values)
            out.append("<details><summary>Execution plan</summary>\n\n```text\n" + "\n".join(r[0] for r in plan) + "\n```\n\n</details>\n")
    return out


def run_validation():
    def check(item):
        conn = connect()
        try:
            return item[0], execute(conn, item[2])[1][0][0]
        finally:
            conn.close()
    with ThreadPoolExecutor(4) as pool:
        return list(pool.map(check, parse(ROOT / "queries/06_seed_validation.sql")))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--modules-only", action="store_true")
    args = parser.parse_args()
    conn = connect()
    modules, failed = run_modules(conn)
    if not args.modules_only:
        fixed = run_fixed(conn)
        validation = run_validation()
        _, counts, _ = execute(conn, """SELECT current_setting('server_version'), (SELECT count(*) FROM profile.candidate),
            (SELECT count(*) FROM jobs_applications.job_posting), (SELECT count(*) FROM jobs_applications.application)""")
        version, candidates, jobs, applications = counts[0]
        source = (f"Generated by `scripts/run_query_set.py` on {date.today()}. Do not edit by hand.\n\n"
                  f"PostgreSQL {version}; {candidates:,} candidates, {jobs:,} jobs, {applications:,} applications. All data is fictional.\n")
        (ROOT / "documentation/query_results.md").write_text(
            f"# Talentra — Query Set and Results\n\n{source}\nTimes here are single runs that show the query works; "
            "measured latency is in [performance_report.md](performance_report.md). Writes are rolled back.\n\n"
            "## Fixed query set (B65)\n" + "\n".join(fixed) + "\n## Module queries (B66 to B69)\n\n"
            f"{'All expectations met.' if not failed else 'Failed: ' + '; '.join(failed)}\n" + "\n".join(modules),
            encoding="utf-8", newline="\n")
        broken = sum(1 for _, count in validation if count)
        rows = "\n".join("| {} | {} | {:,} | {} |".format(*name.split(" | "), count, "**Fail**" if count else "Pass")
                         for name, count in validation)
        (ROOT / "documentation/seed_validation_report.md").write_text(
            f"# Talentra — Seed Validation Report (B66)\n\n{source}\n"
            f"{len(validation) - broken} of {len(validation)} checks pass. The queries are in "
            "[queries/06_seed_validation.sql](../queries/06_seed_validation.sql). Failures are explained, and domains the schema "
            "does not cover are listed, in [coverage_gap_register.md](coverage_gap_register.md).\n\n"
            "| Rule group | Rule broken by | Count | Result |\n|---|---|---:|---|\n" + rows + "\n",
            encoding="utf-8", newline="\n")
        for name, count in validation:
            print(f"{'FAIL' if count else 'PASS'}  {name}: {count:,}")
    conn.close()
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
