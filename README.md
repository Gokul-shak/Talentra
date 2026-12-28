# Talentra — Database Architecture & PostgreSQL 19 Implementation

Talentra is a job search, hiring pipeline, consultant sourcing, gig marketplace, subscription/wallet, licensing, and analytical reporting platform designed on **PostgreSQL 19** (`talentra` database, 11 module schemas, 118 tables, 3 analytical materialized views).

## Repository Structure

```text
database/
  01_create_database.sql        # Bootstrap 'talentra' DB (UTF-8, UTC)
  02_create_schemas.sql         # Idempotent creation of all 11 schemas
  03_extensions.sql             # pgcrypto, btree_gist, pg_trgm
  04_common_functions.sql       # Shared UTC updated_at, append-only & constraint helpers
  install_talentra.sql          # Master dependency-ordered installation script

modules/
  master_data/                  # Schema: master_data (17 tables)
  administration/               # Schema: administration (10 tables)
  organisation/                 # Schema: organisation (5 tables)
  profile/                      # Schema: profile (19 tables)
  jobs_applications/            # Schema: jobs_applications (17 tables)
  gig_marketplace/              # Schema: gig_marketplace (10 tables)
  licences/                     # Schema: licences (6 tables)
  sourcing/                     # Schema: sourcing (6 tables)
  subscriptions_payments/       # Schema: subscriptions (11 tables)
  notifications/                # Schema: notifications (9 tables)
  analytics/                    # Schema: analytics (8 star-schema tables + 3 MVs)

indexes/                        # Cross-module partial/composite indexes
seed_data/                      # Idempotent reference lookup, role, stage & date seeds
queries/                        # Validation, visibility & OLAP reporting queries
diagrams/                       # Complete, cross-module & 11 module Mermaid ERDs
documentation/                  # Logical, physical, compliance & data dictionary docs
```

## Quick Installation (PostgreSQL 19)

1. Bootstrap the `talentra` database (if not yet created):
   ```bash
   psql -U postgres -d postgres -f database/01_create_database.sql
   ```
2. Install all schemas, tables, constraints, triggers, indexes, materialized views, and seed data:
   ```bash
   psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f database/install_talentra.sql
   ```

## Demo Data

A small connected dataset covers every module: users, organisations, recruiters, gigs, licences,
sourcing, payments, notifications and analytics. Load it into a development database only:

```bash
psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/02_seed_demo.sql
```

Then load the details: translations, qualifications, career history, interviews, offers and outcomes.

```bash
psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/03_seed_details.sql
```

Demo accounts cannot log in. Running either file again changes nothing.

To show a healthy platform in the KPI report, optionally load a third file, then measure the KPIs.
It adds new fictional events, such as accepted offers and resolved tickets, so the higher scores
show that the KPIs respond, not that performance improved. Say so wherever you show them.

```bash
psql -d talentra -v ON_ERROR_STOP=1 -f seed_data/04_seed_healthy_demo.sql
psql -d talentra -f queries/07_kpi_scorecard.sql
```

## Frontend and API

The React/Vite workspace and Express API live in this repository. See [Backend setup and API coverage](BACKEND.md) for environment variables, PostgreSQL migration, endpoint details, security gates, and remaining user story work.
See [Talentra product strategy and workflow](PRODUCT_STRATEGY.md) for the competitor review, trust model, candidate transparency design, and production roadmap.

```powershell
npm install
npm run dev:api
npm run dev
```

The API uses `DATABASE_URL`, `JWT_SECRET`, and `WEB_ORIGIN` from `.env`. Apply `server/migrations/001_api_support.sql`, then `002_api_access.sql`, after the core database install. Keep the API database credential private; never place it in browser configuration.

## Synthetic Test Data

The synthetic generator creates deterministic, non-personal test records without external datasets.
Configure PostgreSQL authentication locally (for example, with
`%APPDATA%\postgresql\pgpass.conf`); do not put database passwords in source files.

```bash
python -m pip install psycopg2-binary
python scripts/generate_synthetic_data.py --users 1000000 --batch-size 100000 --reset
```

The default 1M run creates 1M synthetic user accounts, 1M candidate profiles, 23 skills,
and approximately 3M candidate-skill links. The same batched process supports larger tests:

```bash
python scripts/generate_synthetic_data.py --users 10000000 --batch-size 100000
```

For hiring-flow scale tests, generate the synthetic candidates first (each candidate can
apply to several jobs), then create
100,000 jobs and 5,000,000 applications across 1,000 synthetic employers:

```bash
python scripts/generate_synthetic_hiring_data.py --jobs 100000 --applications 5000000 --organisations 1000 --batch-size 100000
```

The hiring-data generator resumes from existing synthetic job/application records.
Its `--reset` option deletes jobs with the reserved `SYNTH-JOB-` reference prefix
and their applications; employer and taxonomy reference records are retained.

Do not use synthetic emails or names as real PII. The candidate generator's `--reset`
removes only records matching `synthetic.candidate.*@example.test` and their applications
to `SYNTH-JOB-` jobs. Run the hiring generator again afterwards to recreate those applications.

## Documentation Deliverables

- [Logical Database Design](documentation/logical_database_design.md)
- [Physical Database Design](documentation/physical_database_design.md)
- [Schema Justification](documentation/schema_justification.md)
- [Relationship Catalogue](documentation/relationship_catalogue.md)
- [Data Dictionary (1,564 Columns)](documentation/data_dictionary.md)
- [Presentation](presentation/Talentra_Presentation.pptx) — 20-minute talk with speaker notes and backup slides; [access control demo](presentation/demo_access_control.sql)
- [Detailed report](presentation/Talentra_Detailed_Report.pptx) — every module, all 13 diagrams and the KPI results
- [Query Set and Results](documentation/query_results.md) — queries with recorded output and execution plans
- [Seed Validation Report](documentation/seed_validation_report.md) — seeded data against the docket's rules
- [Coverage Gap Register](documentation/coverage_gap_register.md) — what is not covered, and why
- [Nullable Columns](documentation/nullable_columns.md) — what an empty value means in each
- [Table Lifecycle](documentation/table_lifecycle.md) — soft or hard delete per table, and candidate data retention
- [Foreign Key Deletion Rules (338 FKs)](documentation/foreign_key_deletion_rules.md)
- [Data Classification Policy](documentation/data_classification.md)
- [Database Standards Compliance](documentation/database_standards_compliance.md)
- [Diagram Conversion Guide](documentation/diagram_conversion_guide.md)
- [Competitive Benchmark](documentation/competitive_benchmark.md)
- [Verified Performance and Scale Report](documentation/performance_report.md)
- [Interactive Performance Matrix Dashboard](documentation/performance_dashboard.html)
- [Backup and Restore Strategy and Local Drill Results](documentation/backup_restore.md)
- [Rule Compliance Table (10 Rule Groups)](documentation/rule_compliance_table.md)

## Gate 2 Deliverables (Performance, Security, Operations)

- [Performance Validation Script](scripts/performance_validation.py) — ten fixed queries with p50/p95/p99 and execution plans, saved as JSON
- [Extrapolation Report](scripts/extrapolation_report.py) — projects to full scale from benchmarks measured at two or more dataset sizes
- [Security Design Note](scripts/security_design_note.py) — runs the security checks against a database and lists classified columns per module
- [Index Justification](scripts/index_justification.py) — one index per module measured with and without it, plus partitioning (development database only)
- [Backup/Restore Test](scripts/backup_restore_test.py) — logical backup and restore
- [Physical Restore Drill](scripts/physical_restore_drill.py) — base backup, restore and point-in-time recovery on a second server, with timings
- [Synthetic Data Generator](scripts/generate_synthetic_data.py) — resumable, batched user/candidate/skill data generation (supports 10M)
- [Synthetic Hiring Data Generator](scripts/generate_synthetic_hiring_data.py) — resumable 100K-job/5M-application workload
- [Partitioning Strategy](database/partitioning_strategy.sql) — native range/hash partition companions for audit, wallet ledger, notifications, candidate skills, and applications
- [RLS Policies](database/rls_policies.sql) — row-level controls for user, candidate, application, wallet, and audit data
- [RLS/Append-only Verification](queries/02_security_controls_verification.sql) — integration checks for candidate isolation and partitioned audit immutability
- [Module RLS Policies](database/rls_policies_modules.sql) — read access for organisation, gig, licence, sourcing, billing and notification data
- [Data Rules](database/data_rules.sql) — text lengths, record-type codes, content language
- [Candidate Lifecycle](database/candidate_lifecycle.sql) — deletion request, erasure, export, retention
- [Rules and Lifecycle Verification](queries/05_rules_and_lifecycle_verification.sql) — fails if any of the three above break
- [Query Set Runner](scripts/run_query_set.py) — runs the fixed set, [module queries](queries/modules) and [seed validation](queries/06_seed_validation.sql), and writes the two reports below
- [Audit Triggers](database/audit_triggers.sql) — records sensitive changes, revocations and refused logins in `administration.audit_log`
- [Audit Verification](queries/03_audit_verification.sql) — fails if auditing, redaction or session/device limits break
- [Access Control Verification](queries/04_access_control_verification.sql) — fails if recruiters or wallet owners can change more than they should
- [Report Refresh](database/analytics_refresh.sql) — loads the analytics tables and refreshes the three report views; [schedule it nightly](scripts/schedule_report_refresh.ps1)
- [Continuous Backup](scripts/continuous_backup.ps1) — turns on WAL archiving on a local Windows server and takes full backups
- [KPI Scorecard](queries/07_kpi_scorecard.sql) — measures and rates the 25 business KPIs
- [Monitoring Views](database/monitoring_views.sql) — System health, table bloat, index usage, business metrics, wallet integrity

The RLS policies expect authenticated middleware to set transaction-local
`talentra.app_user_id`, `talentra.app_persona`, and (where applicable)
`talentra.app_organisation_id`. Keep database credentials private to the service;
these custom settings are not an authentication mechanism for untrusted direct clients.

## Generated PDF Diagrams

Presentation-ready vector PDFs for all Mermaid ER diagrams are stored under `diagrams/pdf/`:

- **System-Wide ERD:** [talentra_complete_erd.pdf](diagrams/pdf/talentra_complete_erd.pdf)
- **Cross-Module Boundaries:** [cross_module_erd.pdf](diagrams/pdf/cross_module_erd.pdf)
- **Module-Level ERDs:** `diagrams/pdf/01_master_data.pdf` to `diagrams/pdf/11_analytics.pdf`

To regenerate all PDFs after editing `.mmd` files, run `.\scripts\convert_diagrams.ps1` (see [Diagram Conversion Guide](documentation/diagram_conversion_guide.md)).

## CI/CD Pipeline

GitHub Actions workflow (`.github/workflows/ci.yml`) validates:
- SQL formatting & naming conventions
- Full schema install + seed data + cross-module indexes
- Validation queries execution
- RLS policies, audit trail and redaction
- Session/device limits
- Documentation completeness
- Python script syntax
