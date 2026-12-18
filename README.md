# Talentra - Job Search and Demand Management Platform

## Database Design Implementation

This repository contains the complete database schema implementation for **Talentra**, a job search and demand management platform designed for the Northbridge Workforce Systems Hackathon.

### Project Overview

**Scale Targets:**
- Laptop scale: 1M candidate profiles, 100K job requirements, 5M applications
- Full scale: 10M candidate profiles, 1M job requirements, 100M applications

**Database Engine:** PostgreSQL 15+ (also compatible with MySQL 8.0+)

### Repository Structure

```
Talentra/
├── migrations/
│   └── 000_master_schema.sql      # Master migration runner
├── modules/
│   ├── master_data/               # Reference data, enumerations, translations
│   ├── profile/                   # Candidate profiles, skills, experience, resumes
│   ├── jobs_applications/         # Job postings, applications, hiring pipeline
│   ├── administration/            # Users, roles, permissions, audit, sessions
│   ├── organisation/              # Companies, locations, recruiters, hierarchy
│   ├── gig_marketplace/           # Gig requests, workers, assignments, ratings
│   ├── subscriptions_payments/    # Plans, subscriptions, wallet, payments
│   ├── notifications/             # Templates, preferences, deliveries, community
│   └── analytics/                 # Star schema, dimensions, facts, aggregates
├── indexes/
│   └── schema.sql                 # Additional performance indexes
├── seed_data/
│   ├── master_data.sql            # Countries, skills, roles, etc.
│   ├── administration.sql         # Roles, permissions, default users
│   ├── organisation.sql           # Sample companies, locations, recruiters
│   └── profile.sql                # Sample candidate profile with full data
├── queries/
│   └── schema.sql                 # Fixed query set for performance validation
└── diagrams/                      # ER diagrams (to be added)
```

### Modules Overview

| Module | Type | Description |
|--------|------|-------------|
| **master_data** | Common (Phase 1) | Cities, states, countries, skills, qualifications, industries, job roles, employment types, work types, languages, reference codes, UI translations |
| **profile** | Common (Phase 1) | Candidate identity, education, experience, skills, languages, resumes, projects, assessments, courses, completion scoring |
| **jobs_applications** | Common (Phase 1) | Job requirements, positions, questionnaires, applications, pipeline status, interviews, offers, hiring |
| **administration** | Individual (Phase 2) | Users, credentials, roles, permissions, sessions, audit trail, consent, blocking |
| **organisation** | Individual (Phase 2) | Companies, locations, tax IDs, recruiter mapping, account admins, hierarchy |
| **gig_marketplace** | Individual (Phase 3) | Gig requests, worker profiles, availability, applications, assignments, ratings, earnings |
| **subscriptions_payments** | Individual (Phase 3) | Plans, subscriptions, wallet, payments, invoices, refunds, download history |
| **notifications** | Individual (Phase 3) | Templates, preferences, job alerts, deliveries, community, support, FAQs |
| **analytics** | Individual (Phase 3) | Star schema with dimensions, facts, aggregates for KPI dashboards |

### Design Principles (Per Hackathon Requirements)

1. **Naming Conventions**: snake_case, singular table names, `id` primary keys, `table_id` foreign keys
2. **Keys & Constraints**: Surrogate keys, unique natural keys, enforced FKs, check constraints
3. **Standard Domains**: Defined for identifiers, names, emails, phones, money, dates, enums
4. **Audit & Lifecycle**: `created_at/by`, `updated_at/by`, soft deletes, append-only audit
5. **Nullability**: Justified nulls, unknown ≠ not applicable, no sentinel values
6. **Sensitive Data**: Classification (Public/Internal/Personal/Sensitive) per column
7. **Multilingual**: UTF-8, translation tables with language fallback
8. **Physical Objects**: Analytical objects prefixed, partitioning strategy documented
9. **Licensing/Devices**: Device limits, session tracking, concurrent login enforcement
10. **Money/Subscriptions**: Append-only ledgers, non-overlapping periods, credit tracking

### Key Design Decisions

#### Gig Marketplace: Separate Subsystem
Gigs are modeled as a **separate subsystem** (`gig_marketplace` module) rather than sharing the core job/application model because:
- **Distinct business rules**: Time windows, pricing models, external fulfillment
- **Different entities**: Gig workers have separate profiles from candidates
- **Reporting isolation**: Gig metrics (completion rate, earnings) differ from job metrics
- **Future flexibility**: Can evolve independently without affecting core hiring
- **Trade-off**: Some code duplication, but clearer domain boundaries

#### Multi-tenancy via Organisation Hierarchy
- Organisations form a hierarchy (parent/child) using closure table
- All data scoped to organisation via `organisation_id`
- Recruiters mapped to organisations with role-based permissions
- Account administrators manage users, billing, subscriptions per organisation

#### Wallet & Credit System (Append-Only)
- Wallet ledger is append-only; corrections reference original entry
- Credits consumed for profile downloads, outreach, job postings
- Auto-recharge configurable per organisation
- Payment orders idempotent with idempotency keys

#### Analytics Layer (Star Schema)
- Dimensions: Date, Time, Candidate, Organisation, Job, User, Gig Worker, Plan
- Facts: Application, Job Posting, Profile View, Wallet Transaction, Subscription, Gig Assignment, Notification Delivery
- Aggregates: Daily KPI, Monthly Org KPI, Recruiter Performance, Candidate Engagement, Gig Marketplace KPI
- Materialized views for dashboard performance
- SCD Type 2 for slowly changing dimensions

### Getting Started

#### Prerequisites
- PostgreSQL 15+
- `psql` client
- 16GB+ RAM recommended for laptop-scale seeding

#### Installation

```bash
# Clone repository
git clone https://github.com/Gokul-shakthivel/Talentra.git
cd Talentra

# Create database
createdb talentra

# Run master migration (creates all schemas, tables, indexes, seed data)
psql -d talentra -f migrations/000_master_schema.sql
```

#### Running Migrations Individually

```bash
# Run in dependency order
psql -d talentra -f modules/master_data/schema.sql
psql -d talentra -f modules/profile/schema.sql
psql -d talentra -f modules/jobs_applications/schema.sql
psql -d talentra -f modules/administration/schema.sql
psql -d talentra -f modules/organisation/schema.sql
psql -d talentra -f modules/gig_marketplace/schema.sql
psql -d talentra -f modules/subscriptions_payments/schema.sql
psql -d talentra -f modules/notifications/schema.sql
psql -d talentra -f modules/analytics/schema.sql
psql -d talentra -f indexes/schema.sql

# Seed data
psql -d talentra -f seed_data/master_data.sql
psql -d talentra -f seed_data/administration.sql
psql -d talentra -f seed_data/organisation.sql
psql -d talentra -f seed_data/profile.sql
```

#### Performance Validation

```bash
# Run fixed query set with execution plans
psql -d talentra -f queries/schema.sql
```

### Seed Data

The seed data includes:
- **Master Data**: 10 countries, 15 states, 10 cities, 16 languages, 10 currencies, 11 industries, 25 job roles, 50+ skills, 12 qualifications, 9 employment types, 3 work types, 8 job categories, reference codes for all enumerations
- **Administration**: 9 roles (super_admin through guest), 25 permissions, role-permission mappings, 4 sample users (admin, org_admin, recruiter, candidate)
- **Organisations**: 4 sample organisations (TechCorp, TalentBridge, InnovateInc, GlobalClient) with locations, tax IDs, recruiter mappings
- **Candidate Profile**: Complete profile for John Candidate with education, 2 work experiences, 13 skills, 3 languages, resume, 2 projects, 3 assessments, 2 course enrolments, job alert

### Query Performance Targets

| Query | Description | Target (100K jobs / 1M candidates) |
|-------|-------------|-----------------------------------|
| 1 | Job search with filters | < 100ms |
| 2 | Candidate profile search | < 200ms |
| 3 | Application pipeline | < 50ms |
| 4 | Candidate applications | < 50ms |
| 5 | Organisation dashboard | < 100ms |
| 6 | Wallet transactions | < 20ms |
| 7 | Gig marketplace search | < 100ms |
| 8 | Notification delivery | < 50ms |
| 9 | Subscription renewal due | < 50ms |
| 10 | Security audit events | < 100ms |
| 11 | Profile view history | < 50ms |
| 12 | Daily KPI snapshot | < 10ms |

### Extrapolation to Full Scale

Methodology (per hackathon requirements):
1. Measure at laptop scale (1M candidates, 100K jobs, 5M applications)
2. Project using:
   - Index size growth (B-tree ~O(log n), GIN ~O(n))
   - Buffer cache hit ratio changes
   - Query plan changes at larger row counts
   - Partition pruning effectiveness
3. Identify first-degrading query and root cause

Expected bottlenecks at 10M/100M:
- **Query 2 (Candidate search)**: GIN index on skills may need partitioning
- **Query 5 (Org dashboard)**: Aggregates need pre-computation (materialized views)
- **Query 10 (Audit trail)**: Requires partitioning by month + BRIN indexes

### Security Design

- **PII Handling**: National IDs, tax IDs encrypted/tokenized; payment references never stored
- **Access Control**: Role-based at database level via `check_user_permission()` function
- **Audit Trail**: Append-only, captures all sensitive actions with risk levels
- **Session Management**: Device limits enforced at login, concurrent session tracking
- **Passwords**: bcrypt/argon2 hashes, rotation policies
- **MFA**: TOTP with backup codes

### License

Confidential: For participant use within this hackathon only.

### Contact

Northbridge Workforce Systems - Hackathon Project Docket