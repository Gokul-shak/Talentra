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

## Frontend and API

The React/Vite workspace and Express API live in this repository. See [Backend setup and API coverage](BACKEND.md) for environment variables, PostgreSQL migration, endpoint details, security gates, and remaining user story work.
See [Talentra product strategy and workflow](PRODUCT_STRATEGY.md) for the competitor review, trust model, candidate transparency design, and production roadmap.

```powershell
npm install
npm run dev:api
npm run dev
```

The API uses `DATABASE_URL`, `JWT_SECRET`, and `WEB_ORIGIN` from `.env`. Apply `server/migrations/001_api_support.sql` after the core database install. Keep the API database credential private; never place it in browser configuration.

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

For hiring-flow scale tests, first generate enough synthetic candidates, then create
100,000 jobs and 5,000,000 applications across 1,000 synthetic employers:

```bash
python scripts/generate_synthetic_hiring_data.py --jobs 100000 --applications 5000000 --organisations 1000 --batch-size 100000
```

The hiring-data generator resumes from existing synthetic job/application records.
Its `--reset` option deletes jobs with the reserved `SYNTH-JOB-` reference prefix
and their applications; employer and taxonomy reference records are retained.

Do not use synthetic emails or names as real PII. The candidate generator's `--reset`
removes only records matching `synthetic.candidate.*@example.test`.

## Documentation Deliverables

- [Logical Database Design](documentation/logical_database_design.md)
- [Physical Database Design](documentation/physical_database_design.md)
- [Schema Justification](documentation/schema_justification.md)
- [Relationship Catalogue](documentation/relationship_catalogue.md)
- [Data Dictionary (1,558 Columns)](documentation/data_dictionary.md)
- [Foreign Key Deletion Rules (332 FKs)](documentation/foreign_key_deletion_rules.md)
- [Data Classification Policy](documentation/data_classification.md)
- [Database Standards Compliance](documentation/database_standards_compliance.md)
- [Diagram Conversion Guide](documentation/diagram_conversion_guide.md)
- [Competitive Benchmark](documentation/competitive_benchmark.md)
- [Verified Performance and Scale Report](documentation/performance_report.md)
- [Interactive Performance Matrix Dashboard](documentation/performance_dashboard.html)
- [Backup and Restore Strategy and Local Drill Results](documentation/backup_restore.md)
- [Rule Compliance Table (10 Rule Groups)](documentation/rule_compliance_table.md)

## Gate 2 Deliverables (Performance, Security, Operations)

- [Performance Validation Script](scripts/performance_validation.py) — schema-aligned operational benchmark queries with p50/p95/p99
- [Extrapolation Report](scripts/extrapolation_report.py) — 10M/100M projection, bottleneck identification
- [Security Design Note](scripts/security_design_note.py) — PII per module, STRIDE threat model, audit tests
- [Backup/Restore Test](scripts/backup_restore_test.py) — physical restore and PITR remain pending; full-size logical restore has been verified locally
- [Synthetic Data Generator](scripts/generate_synthetic_data.py) — resumable, batched user/candidate/skill data generation (supports 10M)
- [Synthetic Hiring Data Generator](scripts/generate_synthetic_hiring_data.py) — resumable 100K-job/5M-application workload
- [Partitioning Strategy](database/partitioning_strategy.sql) — native range/hash partition companions for audit, wallet ledger, candidates, and applications
- [RLS Policies](database/rls_policies.sql) — row-level controls for user, candidate, application, wallet, and audit data
- [RLS/Append-only Verification](queries/02_security_controls_verification.sql) — integration checks for candidate isolation and partitioned audit immutability
- [Monitoring Views](database/monitoring_views.sql) — System health, table bloat, index usage, business metrics, wallet integrity

The RLS policies expect authenticated middleware to set transaction-local
`talentra.app_user_id`, `talentra.app_persona`, and (where applicable)
`talentra.app_organisation_id`. Keep database credentials private to the service;
these custom settings are not an authentication mechanism for untrusted direct clients.

## Generated PDF Diagrams

Presentation-ready vector PDFs for all Mermaid ER diagrams are stored under `diagrams/pdf/`:

- **Combined Compendium (Cover + TOC + All Diagrams):** [Talentra_Complete_Database_Diagrams.pdf](diagrams/pdf/Talentra_Complete_Database_Diagrams.pdf)
- **System-Wide ERD:** [complete_erd.pdf](diagrams/pdf/complete_erd.pdf)
- **Cross-Module Boundaries:** [cross_module_erd.pdf](diagrams/pdf/cross_module_erd.pdf)
- **Module-Level ERDs:** `diagrams/pdf/modules/*.pdf` (`master_data.pdf`, `administration.pdf`, `organisation.pdf`, `profile.pdf`, `jobs_applications.pdf`, `gig_marketplace.pdf`, `licences.pdf`, `sourcing.pdf`, `subscriptions.pdf`, `notifications.pdf`, `analytics.pdf`)

To regenerate all PDFs after editing `.mmd` files, run `.\scripts\convert_diagrams.ps1` (see [Diagram Conversion Guide](documentation/diagram_conversion_guide.md)).

## CI/CD Pipeline

GitHub Actions workflow (`.github/workflows/ci.yml`) validates:
- SQL formatting & naming conventions
- Full schema install + seed data + cross-module indexes
- Validation queries execution
- RLS policies, audit triggers, encryption functions
- Session/device limit constraints
- Documentation completeness
- Python script syntax
