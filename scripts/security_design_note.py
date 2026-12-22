#!/usr/bin/env python3
"""Run the Talentra security checks and record the results.

    python scripts/security_design_note.py --output security_design_note.json

Connects with the usual PG* variables as the database owner. The verification files
roll back their test data. Exits with status 1 if any check fails. The design itself is
described in documentation/security_design.md.
"""

import argparse
import json
import os
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

import psycopg2

ROOT = Path(__file__).resolve().parent.parent

VERIFICATION_FILES = {
    "Candidate isolation and partitioned audit immutability":
        "queries/02_security_controls_verification.sql",
    "Audit trail, redaction, session/device limits, append-only tables":
        "queries/03_audit_verification.sql",
    "Access to applications and wallets":
        "queries/04_access_control_verification.sql",
    "Data rules, module access, secrets, erasure, export and retention":
        "queries/05_rules_and_lifecycle_verification.sql",
}

# Each query returns the objects that break the rule; no rows means a pass.
CATALOG_CHECKS = {
    "Row-level security is enabled and forced on protected tables": """
        SELECT t FROM unnest(ARRAY[
            'administration.user_account', 'administration.audit_log',
            'profile.candidate', 'profile.candidate_skill',
            'jobs_applications.application',
            'subscriptions.wallet', 'subscriptions.wallet_ledger'
        ]) AS t
        JOIN pg_class c ON c.oid = t::regclass
        WHERE NOT (c.relrowsecurity AND c.relforcerowsecurity)
    """,
    "Application roles reach only tables with row-level security": """
        SELECT DISTINCT c.oid::regclass::text
        FROM pg_class c
        CROSS JOIN unnest(ARRAY['talentra_app', 'talentra_readonly']) AS r(role_name)
        WHERE c.relkind IN ('r', 'p') AND NOT c.relrowsecurity
          AND c.relnamespace::regnamespace::text !~ '^(pg_|information_schema)'
          AND has_table_privilege(r.role_name, c.oid, 'SELECT, INSERT, UPDATE, DELETE')
    """,
}


def connect():
    conn = psycopg2.connect(
        host=os.getenv("PGHOST", "localhost"),
        port=os.getenv("PGPORT", "5432"),
        dbname=os.getenv("PGDATABASE", "talentra"),
        user=os.getenv("PGUSER", "postgres"),
        password=os.getenv("PGPASSWORD"),
    )
    conn.autocommit = True  # the verification files manage their own transactions
    return conn


def run_check(sql, returns_offenders):
    """Return None on success, or the reason for failure."""
    conn = connect()
    try:
        with conn.cursor() as cur:
            cur.execute(sql)
            if returns_offenders:
                return ", ".join(row[0] for row in cur.fetchall()) or None
    except psycopg2.Error as exc:
        return str(exc).strip()
    finally:
        conn.close()
    return None


def classified_columns():
    """Personal and Sensitive columns per table, from the data dictionary."""
    tables, table = {}, None
    text = (ROOT / "documentation/data_dictionary.md").read_text(encoding="utf-8")
    for line in text.splitlines():
        heading = re.match(r"### `([a-z_]+\.[a-z_]+)`", line)
        if heading:
            table = heading.group(1)
        row = re.match(r"\| `(\w+)` \|.*\| *\**(Personal|Sensitive)\** *\|\s*$", line)
        if row and table:
            tables.setdefault(table, {})[row.group(1)] = row.group(2)
    return tables


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--output", default="security_design_note.json")
    args = parser.parse_args()

    connect().close()  # stop here if the database cannot be reached

    checks = [
        (name, (ROOT / path).read_text(encoding="utf-8"), False)
        for name, path in VERIFICATION_FILES.items()
    ] + [(name, sql, True) for name, sql in CATALOG_CHECKS.items()]

    results = []
    for name, sql, returns_offenders in checks:
        failure = run_check(sql, returns_offenders)
        results.append({"name": name, "status": "FAIL" if failure else "PASS",
                        "detail": failure})
        print(f"{results[-1]['status']}  {name}" + (f"\n      {failure}" if failure else ""))

    columns = classified_columns()
    print("\nPersonal and Sensitive columns by module:")
    for module in sorted({table.split(".")[0] for table in columns}):
        owned = [cols for table, cols in columns.items() if table.startswith(module + ".")]
        print(f"  {module:<18} {sum(map(len, owned)):>4} columns in {len(owned)} tables")

    with open(args.output, "w", encoding="utf-8") as handle:
        json.dump(
            {
                "tested_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                "checks": results,
                "classified_columns": columns,
            },
            handle,
            indent=2,
        )
    print(f"\nSaved {args.output}")
    return 1 if any(r["status"] == "FAIL" for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
