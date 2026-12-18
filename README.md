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
- [Rule Compliance Table (10 Rule Groups)](documentation/rule_compliance_table.md)

## Gate 2 Deliverables (Performance, Security, Operations)

- [Performance Validation Script](scripts/performance_validation.py) — 12 canonical queries, p50/p95/p99 at 1M/100K/5M
- [Extrapolation Report](scripts/extrapolation_report.py) — 10M/100M projection, bottleneck identification
- [Security Design Note](scripts/security_design_note.py) — PII per module, STRIDE threat model, audit tests
- [Backup/Restore Test](scripts/backup_restore_test.py) — Full, logical, PITR with RTO measurement
- [Synthetic Data Generator](scripts/generate_synthetic_data.py) — 1M candidates, 100K jobs, 5M apps with quality issues
- [Partitioning Strategy](database/partitioning_strategy.sql) — pg_partman config for audit_log, wallet_ledger, fact tables, hash partitions
- [Monitoring Views](database/monitoring_views.sql) — System health, table bloat, index usage, business metrics, wallet integrity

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
