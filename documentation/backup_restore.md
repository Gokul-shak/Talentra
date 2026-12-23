# Talentra — Backup & Restore Strategy

**Version:** 1.0  
**Date:** 2026-12-18  
**Classification:** INTERNAL — OPERATIONS

---

## 1. Backup Strategy Overview

| Backup Type | Frequency | Retention | RPO | RTO | Use Case |
|-------------|-----------|-----------|-----|-----|----------|
| **Full Physical (pg_basebackup)** | Daily 02:00 UTC | 30 days | ≤ 5 min | ~30 min/100GB | Disaster recovery, PITR base |
| **WAL Archiving** | Continuous (archive_timeout=300s) | 7 days | ≤ 60 sec | ~15 min | Point-in-time recovery |
| **Logical (pg_dump)** | Daily 03:00 UTC | 14 days | ≤ 5 min | ~45 min/100GB | Schema migration, selective restore, cross-version |
| **Incremental (pg_basebackup --incremental)** | Hourly | 7 days | ≤ 1 hour | ~10 min/100GB | Faster recovery (PG 17+) |

These are proposed operating targets, not configured schedules or verified
production RPO/RTO guarantees.

## Local Full-Size Logical Restore Drill

On 2026-12-21, a custom-format logical backup of the local PostgreSQL 19 test
database was restored into a uniquely named, isolated temporary database. The
775.9 MiB compressed dump took 1.4 minutes to create; `pg_restore` took 7.2
minutes. Exact row counts matched for candidate profiles, job postings,
applications, organizations, user accounts, wallet ledger entries, and audit
logs. The temporary restore database and dump were removed after verification.

This validates a same-host logical backup/restore path and gives a local
restore-time measurement only. It does not validate off-host backup survival or
production RTO/RPO. Physical restore and point-in-time recovery are covered by
the separate drill below.

## Local Physical Restore and Point-in-Time Recovery Drill

On 2026-12-22, `scripts/physical_restore_drill.py` passed twice: on a separate local
server with only the demo data, then on the main local server (1M candidates, 5M
applications). Sizes are for the whole server.

| Step | Demo data (77.8 MB) | Main server (3,073 MB) |
|---|---:|---:|
| Base backup (`pg_basebackup`) | 19.2 s | 20.1 s |
| Backup verification (`pg_verifybackup`) | 0.7 s | 2.7 s |
| Restore, including copy, WAL replay and promotion | 15.0 s | 15.9 s |
| Row counts in 8 key tables match the source | Yes | Yes |
| Row written before the recovery point kept, row written after it absent | Yes | Yes |

Other checks were running during the demo-data drill, so do not compare the two
columns to estimate growth. Both drills ran on one machine with little WAL to replay;
they do not validate off-host recovery or a production RTO. WAL was collected with
`pg_receivewal`, because continuous WAL archiving was off on the main local server.

## Continuous Archiving on a Local Windows Server

`scripts/continuous_backup.ps1` turns on WAL archiving, takes verified full backups, keeps
the newest two and removes archived files they do not need. On 2026-12-23 it was tested on
a separate, temporary PostgreSQL 19 server: a restore from the archive to a named point kept
the row written before it and left out the row written after it. Archiving was then switched on
for the main local server. Its first full backup, restored to a temporary server and replayed
from the archive, matched the live database: 1,000,060 candidates, 5,000,130 applications,
197,701 audit rows and 17 wallet ledger entries. The archive is on the same
disk as the database, so it does not protect against losing the disk.

---

## 2. Physical Backup (pg_basebackup)

### 2.1 Daily Full Backup Script

```bash
#!/bin/bash
# /opt/talentra/scripts/daily_physical_backup.sh

BACKUP_DIR="/mnt/backups/talentra/physical"
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_PATH="${BACKUP_DIR}/talentra_${DATE}"

mkdir -p "${BACKUP_PATH}"

# Full backup with compression and progress
pg_basebackup \
  -h localhost -p 5432 \
  -U postgres \
  -D "${BACKUP_PATH}" \
  -Ft -z -P -v \
  -l "talentra_daily_${DATE}" \
  -c fast

# Verify backup integrity
pg_verifybackup "${BACKUP_PATH}"

# Upload to object storage (S3/GCS)
aws s3 sync "${BACKUP_PATH}" "s3://talentra-backups/physical/${DATE}/" --storage-class GLACIER_IR

# Cleanup local backups older than 30 days
find "${BACKUP_DIR}" -type d -mtime +30 -exec rm -rf {} \;
```

### 2.2 Restore from Physical Backup

```bash
#!/bin/bash
# /opt/talentra/scripts/restore_physical.sh

BACKUP_PATH="$1"  # e.g., /mnt/backups/talentra/physical/talentra_20261218_020000
TARGET_DIR="/var/lib/postgresql/19/main"

# Stop PostgreSQL
systemctl stop postgresql

# Clean target directory
rm -rf "${TARGET_DIR}"/*

# Extract backup
tar -xzf "${BACKUP_PATH}/base.tar.gz" -C "${TARGET_DIR}"

# Create recovery signal for PITR (if needed)
# touch "${TARGET_DIR}/recovery.signal"
# echo "restore_command = 'cp /mnt/wal_archive/%f %p'" >> "${TARGET_DIR}/postgresql.auto.conf"
# echo "recovery_target_time = '2026-12-18 10:00:00'" >> "${TARGET_DIR}/postgresql.auto.conf"

# Fix permissions
chown -R postgres:postgres "${TARGET_DIR}"
chmod 700 "${TARGET_DIR}"

# Start PostgreSQL
systemctl start postgresql

# Verify
psql -U postgres -d talentra -c "SELECT count(*) FROM profile.candidate;"
```

---

## 3. WAL Archiving (Point-in-Time Recovery)

### 3.1 postgresql.conf Configuration

```postgresql
# WAL Archiving
wal_level = replica
archive_mode = on
archive_command = 'test ! -f /mnt/wal_archive/%f && cp %p /mnt/wal_archive/%f'
archive_timeout = 300  # Force segment switch every 5 min (max RPO 5 min)
max_wal_senders = 10
wal_keep_size = 2GB

# For PITR
restore_command = 'cp /mnt/wal_archive/%f %p'
recovery_target_timeline = 'latest'
```

### 3.2 WAL Archive Directory Setup

```bash
mkdir -p /mnt/wal_archive
chown postgres:postgres /mnt/wal_archive
chmod 700 /mnt/wal_archive

# Sync to object storage every 5 minutes
# */5 * * * * aws s3 sync /mnt/wal_archive s3://talentra-backups/wal/ --delete
```

### 3.3 PITR Recovery Procedure

```bash
# 1. Restore base physical backup (Section 2.2)
# 2. Create recovery.signal with target time
cat > /var/lib/postgresql/19/main/recovery.signal <<EOF
restore_command = 'cp /mnt/wal_archive/%f %p'
recovery_target_time = '2026-12-18 10:30:00+00'
recovery_target_action = 'promote'
EOF

# 3. Start PostgreSQL - it will replay WAL to target time
systemctl start postgresql

# 4. Verify recovery completed
psql -U postgres -d talentra -c "SELECT pg_is_in_recovery();"  -- Should return false
```

---

## 4. Logical Backup (pg_dump)

### 4.1 Daily Schema + Data Backup

```bash
#!/bin/bash
# /opt/talentra/scripts/daily_logical_backup.sh

BACKUP_DIR="/mnt/backups/talentra/logical"
DATE=$(date +%Y%m%d_%H%M%S)

# Full dump (schema + data)
pg_dump -h localhost -p 5432 -U postgres -d talentra \
  --no-owner --no-privileges \
  --format=custom --compress=6 \
  --file="${BACKUP_DIR}/talentra_full_${DATE}.dump"

# Schema-only dump (for version control)
pg_dump -h localhost -p 5432 -U postgres -d talentra \
  --schema-only --no-owner --no-privileges \
  --file="${BACKUP_DIR}/talentra_schema_${DATE}.sql"

# Data-only dump (for selective restore)
pg_dump -h localhost -p 5432 -U postgres -d talentra \
  --data-only --no-owner --no-privileges \
  --format=custom --compress=6 \
  --file="${BACKUP_DIR}/talentra_data_${DATE}.dump"

# Upload
aws s3 cp "${BACKUP_DIR}/talentra_full_${DATE}.dump" "s3://talentra-backups/logical/"
aws s3 cp "${BACKUP_DIR}/talentra_schema_${DATE}.sql" "s3://talentra-backups/logical/"
```

### 4.2 Selective Table Restore

```bash
# Restore single table
pg_restore -h localhost -p 5432 -U postgres -d talentra \
  --table=profile.candidate \
  --no-owner --no-privileges \
  --clean --if-exists \
  talentra_data_20261218_030000.dump

# Restore with data transformation
pg_restore -h localhost -p 5432 -U postgres -d talentra_staging \
  --table=profile.candidate \
  --no-owner --no-privileges \
  talentra_data_20261218_030000.dump
```

---

## 5. Backup Verification & Testing

### 5.1 Automated Verification (Weekly)

```bash
#!/bin/bash
# /opt/talentra/scripts/verify_backup.sh

LATEST_DUMP=$(ls -t /mnt/backups/talentra/logical/talentra_full_*.dump | head -1)
TEST_DB="talentra_verify_$(date +%s)"

# Create test database
createdb -U postgres "${TEST_DB}"

# Restore
pg_restore -U postgres -d "${TEST_DB}" --no-owner --no-privileges --jobs=4 "${LATEST_DUMP}"

# Verify key tables
psql -U postgres -d "${TEST_DB}" -c "
  SELECT 'candidate' as table, count(*) FROM profile.candidate WHERE deleted_at IS NULL
  UNION ALL SELECT 'job_posting', count(*) FROM jobs_applications.job_posting WHERE deleted_at IS NULL
  UNION ALL SELECT 'application', count(*) FROM jobs_applications.application WHERE deleted_at IS NULL
  UNION ALL SELECT 'organisation', count(*) FROM organisation.organisation WHERE deleted_at IS NULL;
"

# Verify constraints
psql -U postgres -d "${TEST_DB}" -c "
  SELECT count(*) as fk_count FROM information_schema.table_constraints
  WHERE constraint_type = 'FOREIGN KEY';
"

# Cleanup
dropdb -U postgres "${TEST_DB}"

echo "✅ Backup verification passed"
```

### 5.2 Monthly Full Restore Test

```bash
#!/bin/bash
# /opt/talentra/scripts/monthly_restore_test.sh
# Runs on staging environment

# 1. Restore latest physical backup to staging
./restore_physical.sh /mnt/backups/talentra/physical/latest/

# 2. Run application smoke tests
./run_smoke_tests.sh

# 3. Verify data integrity
psql -U postgres -d talentra_staging -c "
  SELECT count(*) AS discrepancies FROM monitoring.v_wallet_integrity;
"

# 4. Performance baseline
psql -U postgres -d talentra_staging -f /opt/talentra/scripts/benchmark_performance.sql

# 5. Document RTO
echo "RTO: $(date -d @$((END-START)) -u +%H:%M:%S)"
```

---

## 6. RTO/RPO Summary

| Scenario | Strategy | RPO | RTO | Notes |
|----------|----------|-----|-----|-------|
| **Single table corruption** | Logical pg_restore | ≤ 5 min | 5-15 min | Table-level restore |
| **Schema corruption** | Logical full restore | ≤ 5 min | 30-60 min | Full pg_restore |
| **Data center loss** | Physical backup + WAL | ≤ 60 sec | 15-30 min | PITR from last base + WAL |
| **Ransomware/encryption** | Offline physical backup | ≤ 24 hours | 2-4 hours | Requires offline backup copy |
| **Accidental DROP DATABASE** | Physical + WAL | ≤ 60 sec | 10-20 min | PITR to before DROP |
| **Regional outage** | Cross-region replica | 0 (sync) | < 5 min | Streaming replication |

---

## 7. Backup Storage Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    TALENTRA BACKUP TIERS                        │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  TIER 1: Local NVMe (Hot)          │  TIER 2: S3 Standard      │
│  /mnt/backups/talentra/            │  s3://talentra-backups/   │
│  - Last 7 days physical            │  - Last 30 days physical  │
│  - Last 14 days logical            │  - Last 14 days logical   │
│  - Last 7 days WAL                 │  - Last 7 days WAL        │
│  RTO: 5 min                        │  RTO: 15 min              │
│                                     │                           │
│  TIER 3: S3 Glacier IR (Warm)      │  TIER 4: S3 Glacier Deep  │
│  s3://talentra-backups/archive/    │  s3://talentra-backups/   │
│  - Monthly physical (13 months)    │  archive/                 │
│  - Quarterly logical (3 years)     │  - Yearly physical (7 yr) │
│  - Compliance copies               │  - Compliance (7 yr)      │
│  RTO: 1-12 hours                   │  RTO: 12-48 hours         │
│                                     │                           │
└─────────────────────────────────────────────────────────────────┘
```

---

## 8. Encryption at Rest

| Layer | Method | Key Management |
|-------|--------|----------------|
| **EBS Volumes** | AWS EBS encryption (AES-256) | AWS KMS (CMK) |
| **S3 Objects** | SSE-S3 (AES-256) | AWS managed |
| **pg_basebackup** | tar.gz + OpenSSL AES-256 | HashiCorp Vault transit |
| **WAL Archive** | Server-side encryption | AWS KMS |

---

## 9. Monitoring & Alerting

```sql
-- Backup monitoring queries
-- 1. Last successful backup
SELECT * FROM pg_stat_archiver;

-- 2. WAL archive lag
SELECT
  pg_wal_lsn_diff(pg_current_wal_lsn(), last_archived_lsn) as lag_bytes,
  CASE
    WHEN pg_wal_lsn_diff(pg_current_wal_lsn(), last_archived_lsn) > 16*1024*1024 THEN 'ALERT'
    ELSE 'OK'
  END as status
FROM pg_stat_archiver;

-- 3. Backup age (from backup catalog table)
SELECT backup_type, max(started_at) as last_backup,
       EXTRACT(EPOCH FROM (NOW() - max(started_at)))/3600 as hours_ago
FROM talentra_backup_catalog
GROUP BY backup_type;
```

**Alerts:**
- WAL archive lag > 16 MB → PagerDuty critical
- No physical backup in 26 hours → PagerDuty warning
- pg_verifybackup fails → PagerDuty critical
- Restore test fails monthly → PagerDuty warning

---

## 10. Disaster Recovery Runbook

### 10.1 Scenario: Primary Database Unavailable

```markdown
1. **Assess** - Confirm primary is down (ping, port, process)
2. **Decide** - RTO target: 15 min (PITR) vs 4 hours (full restore)
3. **Execute PITR** (preferred):
   a. Provision new PostgreSQL instance
   b. Restore latest physical backup
   c. Configure restore_command to WAL archive
   d. Set recovery_target_time = NOW() - 1 minute
   e. Start PostgreSQL, verify promotion
4. **Validate** - Run smoke tests, check wallet integrity
5. **Switch DNS** - Update application connection strings
6. **Communicate** - Stakeholder notification
7. **Post-mortem** - Root cause analysis within 48 hours
```

### 10.2 Scenario: Accidental Data Deletion

```markdown
1. **Identify** - Exact time of deletion, affected tables/rows
2. **PITR** - Restore to timestamp before deletion
3. **Extract** - pg_dump deleted data from PITR instance
4. **Restore** - pg_restore into production
4. **Verify** - Row counts, FK integrity, wallet balance
```

---

*Review and test this procedure quarterly. Update with each PostgreSQL major version upgrade.*