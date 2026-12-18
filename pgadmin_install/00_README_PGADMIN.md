# Talentra — PgAdmin Installation Guide

## Overview

This directory contains PostgreSQL SQL files formatted for **PgAdmin 4** (Query Tool).  
They do **not** use `psql` meta-commands (`\i`, `\c`, `\set`, `\echo`, `\gexec`, etc.).

## Installation Order

Execute each file **in sequence** using PgAdmin's Query Tool (F5 or ▶ Execute):

### Step 0: Create Database (Run while connected to `postgres` database)
```
01_create_database.sql
```
- Creates the `talentra` database with UTF-8 encoding and UTC timezone
- After running, **disconnect and reconnect to the `talentra` database** in PgAdmin

### Step 1: Core Setup (Run connected to `talentra` database)
```
02_create_schemas.sql
03_extensions.sql
04_common_functions.sql
```

### Step 2: Module Tables (Phase 1 - All 11 modules)
```
10_master_data_tables.sql
11_administration_tables.sql
12_organisation_tables.sql
13_profile_tables.sql
14_jobs_applications_tables.sql
15_gig_marketplace_tables.sql
16_subscriptions_payments_tables.sql
17_licences_tables.sql
18_sourcing_tables.sql
19_notifications_tables.sql
20_analytics_tables.sql
```

### Step 3: Module Constraints & Triggers (Phase 2)
```
30_master_data_constraints.sql
31_administration_constraints.sql
32_organisation_constraints.sql
33_profile_constraints.sql
34_jobs_applications_constraints.sql
35_gig_marketplace_constraints.sql
36_subscriptions_payments_constraints.sql
37_licences_constraints.sql
38_sourcing_constraints.sql
39_notifications_constraints.sql
40_analytics_constraints.sql
```

### Step 4: Module Indexes & Views (Phase 3)
```
50_master_data_indexes.sql
51_administration_indexes.sql
52_organisation_indexes.sql
53_profile_indexes.sql
54_jobs_applications_indexes.sql
55_gig_marketplace_indexes.sql
56_subscriptions_payments_indexes.sql
57_licences_indexes.sql
58_sourcing_indexes.sql
59_notifications_indexes.sql
60_analytics_indexes.sql
61_cross_module_indexes.sql
```

### Step 5: Seed Data (Phase 4)
```
70_seed_core.sql
```

### Step 6: Optional Extensions
```
80_partitioning_strategy.sql
81_monitoring_views.sql
```

### Step 7: Validation & Reporting
```
90_validation_queries.sql
```

---

## How to Run in PgAdmin

1. **Open PgAdmin 4** and connect to your PostgreSQL server
2. **For Step 0**: Right-click `postgres` database → Query Tool → Open `01_create_database.sql` → Execute (F5)
3. **Refresh** (F5) the database list, then **connect to `talentra`** database
4. **For Steps 1-7**: Right-click `talentra` database → Query Tool → Open each `.sql` file in order → Execute (F5)
5. **Verify**: After Step 5, run `90_validation_queries.sql` to confirm installation

---

## Key Differences from psql Version

| psql Feature | PgAdmin Alternative |
|--------------|---------------------|
| `\i file.sql` | Manually open each file in Query Tool |
| `\c dbname` | Disconnect/Reconnect via UI |
| `\set ON_ERROR_STOP on` | PgAdmin stops on error by default |
| `\echo 'msg'` | Comments in SQL (`-- msg`) |
| `\gexec` | Not needed; `CREATE DATABASE ...` runs directly |

---

## Troubleshooting

- **Extension errors**: Ensure `pgcrypto`, `btree_gist`, `pg_trgm` are available in your PostgreSQL installation
- **FK errors**: Tables must be created in the exact order above (dependency order)
- **Permission errors**: Run as superuser (`postgres`) or a user with `CREATE` privileges
- **Large script timeout**: Increase PgAdmin → Preferences → Query Tool → Max rows / timeout

---

## File Sources

All SQL files are generated from the Dhanu branch source:
- `database/*.sql` → Core setup
- `modules/*/01_tables.sql` → Module tables
- `modules/*/02_constraints.sql` → Module constraints
- `modules/*/03_indexes.sql` → Module indexes
- `indexes/01_cross_module_indexes.sql` → Cross-module indexes
- `seed_data/01_seed_core.sql` → Seed data
- `queries/01_validation_and_reporting.sql` → Validation
- `database/partitioning_strategy.sql` → Partitioning (optional)
- `database/monitoring_views.sql` → Monitoring views (optional)

Generated: 2026-12-18