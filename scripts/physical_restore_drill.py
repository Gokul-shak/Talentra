#!/usr/bin/env python3
"""Physical backup, restore and point-in-time recovery drill, with timings.

    python scripts/physical_restore_drill.py --work-dir D:/talentra_drill --port 55999

Takes a base backup of the server in PGHOST/PGPORT, restores it as a second server on
127.0.0.1:<port>, recovers to a named restore point, and compares the result. WAL is
collected with pg_receivewal, so archive_mode and a restart are not needed.

The source is only read, apart from one small temporary database that proves the
recovery point and is dropped at the end. The backup contains the whole server, not
just PGDATABASE. The work directory must not exist; it needs about twice the server's
size and is deleted afterwards unless --keep is given. PostgreSQL client and server
programs must be on PATH, and the user needs REPLICATION and superuser rights.
"""

import argparse
import json
import os
import shutil
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path

import psycopg2

TABLES = ["profile.candidate", "profile.candidate_skill", "jobs_applications.job_posting", "jobs_applications.application",
          "organisation.organisation", "administration.user_account", "administration.audit_log",
          "subscriptions.wallet_ledger"]


def connect(**overrides):
    conn = psycopg2.connect("", **overrides)
    conn.autocommit = True
    return conn


def scalar(conn, sql):
    with conn.cursor() as cur:
        cur.execute(sql)
        return cur.fetchone()[0] if cur.description else None


def run(*command):
    start = time.perf_counter()
    subprocess.run([str(part) for part in command], check=True, stdout=subprocess.DEVNULL)
    return round(time.perf_counter() - start, 1)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--work-dir", type=Path, required=True)
    parser.add_argument("--port", type=int, required=True, help="a free port for the restored server")
    parser.add_argument("--rto-seconds", type=float, default=1800, help="target from documentation/backup_restore.md")
    parser.add_argument("--output", default="physical_restore_drill.json")
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()
    work = args.work_dir.resolve()
    work.mkdir(parents=True)  # fails if it exists, so nothing is overwritten
    base, wal, restored = work / "base", work / "wal", work / "restored"
    wal.mkdir()

    source = connect()
    marker_db = f"talentra_drill_{os.getpid()}"
    receiver = marker = None
    server_started = marker_created = False
    report = {"measured_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
              "server": scalar(source, "SELECT version()"),
              "server_size_mb": float(scalar(source, "SELECT round(sum(pg_database_size(oid)) / 1048576, 1) FROM pg_database"))}
    try:
        receiver = subprocess.Popen(["pg_receivewal", "-D", str(wal), "--no-loop"])
        report["backup_seconds"] = run("pg_basebackup", "-D", base, "-X", "stream", "-c", "fast")
        report["verify_seconds"] = run("pg_verifybackup", base)

        # Changes made after the backup: one before the recovery point, one after it.
        scalar(source, f"CREATE DATABASE {marker_db}")
        marker_created = True
        marker = connect(dbname=marker_db)
        scalar(marker, "CREATE TABLE marker (note TEXT)")
        expected = {table: scalar(source, f"SELECT count(*) FROM {table}") for table in TABLES}
        scalar(marker, "INSERT INTO marker VALUES ('before')")
        scalar(source, "SELECT pg_create_restore_point('talentra_drill')")
        scalar(marker, "INSERT INTO marker VALUES ('after')")
        last_file = scalar(source, "SELECT pg_walfile_name(pg_switch_wal())")
        deadline = time.monotonic() + 120
        while not (wal / last_file).exists():
            if receiver.poll() is not None or time.monotonic() > deadline:
                raise SystemExit("pg_receivewal did not deliver the WAL needed for recovery.")
            time.sleep(0.2)

        # The recovery time starts here: copy the backup into place, start, replay.
        start = time.perf_counter()
        shutil.copytree(base, restored)
        report["copy_seconds"] = round(time.perf_counter() - start, 1)
        (restored / "recovery.signal").touch()
        copy = f'copy "{wal}\\%f" "%p"' if os.name == "nt" else f'cp "{wal}/%f" "%p"'
        with open(restored / "postgresql.auto.conf", "a", encoding="utf-8") as conf:
            conf.write("\nrestore_command = '" + copy.replace("\\", "\\\\") + "'\n"
                       "recovery_target_name = 'talentra_drill'\nrecovery_target_action = 'promote'\n"
                       f"port = {args.port}\nlisten_addresses = '127.0.0.1'\narchive_mode = off\n")
        run("pg_ctl", "-D", restored, "-l", work / "restored.log", "-w", "-t", "1800", "start")
        server_started = True
        # Same password as the source: a pgpass entry may not cover this address and port.
        target = {"host": "127.0.0.1", "port": args.port, "password": source.info.password}
        check = connect(**target)
        while scalar(check, "SELECT pg_is_in_recovery()"):
            time.sleep(0.2)
        report["restore_seconds"] = round(time.perf_counter() - start, 1)

        actual = {table: scalar(check, f"SELECT count(*) FROM {table}") for table in TABLES}
        notes = scalar(connect(dbname=marker_db, **target), "SELECT array_agg(note) FROM marker")
        report.update(row_counts=actual, rows_match=actual == expected, recovered_to_point=notes == ["before"],
                      rto_target_seconds=args.rto_seconds, within_rto=report["restore_seconds"] <= args.rto_seconds)
        report["passed"] = report["rows_match"] and report["recovered_to_point"] and report["within_rto"]
    finally:
        if receiver and receiver.poll() is None:
            receiver.terminate()
            receiver.wait()
        if server_started:
            run("pg_ctl", "-D", restored, "-m", "immediate", "-w", "stop")
        if marker:
            marker.close()
        if marker_created:
            scalar(source, f"DROP DATABASE {marker_db} WITH (FORCE)")
        if not args.keep:
            shutil.rmtree(work)

    with open(args.output, "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
    print(json.dumps(report, indent=2))
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
