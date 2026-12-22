# Talentra — Schema Justification & Architectural Trade-offs

This document explains why each module, table group, normalisation choice, and deliberate denormalisation exists, along with access-control and external integration boundaries.

---

## 1. Module-by-Module Justification

| Schema | Why It Exists & What Would Break Without It |
|---|---|
| `master_data` | Centralises geographies, skills, job roles, industries, employment/work types, and multilingual lookups. Without it, free-text strings (`"Remote"`, `"remote"`, `"WFH"`) would fragment search, job matching, and analytics. |
| `administration` | Decouples authentication identity (`user_account`, `user_credential`), RBAC (`role`, `permission`), GDPR consent, immutable audit logs, and blocking lists from domain personas (`candidate`, `organisation_member`, `gig_worker_profile`). A single human user can act as both candidate and gig worker without duplicating login credentials. |
| `organisation` | Supports corporate hierarchies (`parent_organisation_id`), multi-city offices, tokenised tax identifiers (`organisation_registration`), KYC verification history, and role-scoped company memberships (`organisation_member`). |
| `profile` | Separates candidate career history, versioned resumes, assessments, course enrolments, completion scores, and talent-pool shortlists from job-specific applications. |
| `jobs_applications` | Models the complete ATS hiring funnel (requirements -> screening questionnaires -> applications -> immutable status history -> shortlists -> multi-panel interviews -> versioned offers -> final outcomes). |
| `gig_marketplace` | Isolates short-term gig workflows (service offerings, calendar availability, time windows, bids, external fulfilment handoff, mutual ratings) from FTE salaried recruitment. |
| `licences` | Enforces B2B subscription seats, device caps, concurrent session limits, login telemetry, and session revocation using transactional locking triggers. |
| `sourcing` | Enables third-party consultant mandates, openness preferences, acceptance/decline workflows, bulk outreach campaigns, and consultant candidate shortlists under strict `is_open_to_consultants` rules. |
| `subscriptions` | Separates commercial pricing plans, entitlements, non-overlapping billing periods, payment orders, invoices, refunds, and immutable append-only credit wallets from licence/seat enforcement. |
| `notifications` | Manages channel opt-ins, candidate job alerts, privacy preferences, outbound delivery tracking, community forums/reactions, support tickets, multilingual FAQs, and referral milestone events. |
| `analytics` | Provides a read-optimised Kimball star schema (`dim_*`, `fact_*`) and materialized views completely decoupled from OLTP tables so heavy reporting queries never contend with transactional writes. |

---

## 2. Key Architectural Decisions & Trade-offs

### 2.1 Separate `gig_marketplace` vs. Unified `job_posting`
- **Choice:** Separate subsystem (`gig_marketplace`).
- **Trade-off:** Two tables handle job-like postings (`jobs_applications.job_posting` and `gig_marketplace.gig_request`). However, unifying them would force 15+ mutually exclusive nullable columns (`vacancy_count`, `notice_period_days`, `external_fulfilment_ref`, `start_window_at`, `pricing_model_lookup_value_id`), weaken `CHECK` constraints, and complicate RLS/analytics. Sharing `master_data.skill`, `master_data.city`, and `master_data.work_type` preserves taxonomic consistency.

### 2.2 Separate `employment_type` and `work_type`
- **Choice:** `master_data.employment_type` (Full-time, Part-time, Contract, Internship) and `master_data.work_type` (On-site, Remote, Hybrid, Field) are distinct entities, with `jobs_applications.job_work_type` supporting M:N work modes per job (e.g., a single role open to both Hybrid and Remote).
- **Benefit:** Eliminates combinatorial explosion (`"Full-time Remote"`, `"Full-time Hybrid"`).

### 2.3 Application Status State Machine vs. Boolean Flags
- **Choice:** `application.current_status_lookup_value_id` + append-only `application_status_history`.
- **Rejected Alternative:** Separate `is_shortlisted`, `is_interviewed`, `is_offered`, `is_rejected`, `is_joined` booleans.
- **Benefit:** Prevents impossible states (`is_hired = TRUE AND is_rejected = TRUE`), preserves exact actor and timestamp per transition, and feeds `analytics.fact_application_pipeline` cleanly.

### 2.4 Optional Master Data Extension: `skill_category`
- **Choice:** Included `master_data.skill_category` with self-referential hierarchy (`parent_skill_category_id`).
- **Benefit:** Supports hierarchical skill trees (`Engineering -> Data -> PostgreSQL`) for candidate discovery and skill-demand analytics.

### 2.5 Deliberate Denormalisation Cases (Documented)
Every OLTP table is normalized to 3NF/BCNF except four intentional, tightly controlled denormalisations:
1. `profile.candidate.profile_completion_score` — Cached latest score alongside full breakdown in `profile_completion_snapshot` for fast candidate search sorting.
2. `gig_marketplace.gig_worker_profile.average_rating` & `total_completed_gigs` — Cached summary metrics for marketplace search cards, derived from `gig_rating` and `gig_assignment`.
3. `subscriptions.wallet.cached_balance` — Cached wallet balance (`CHECK >= 0`) synchronized atomically with append-only `wallet_ledger.balance_after` so balance checks do not require full ledger scans at high concurrency.
4. `jobs_applications.job_recruiter_assignment.organisation_id` & `jobs_applications.application_shortlist.job_posting_id` — Propagated parent keys enabling composite foreign keys that enforce company-level and job-level integrity declaratively in PostgreSQL.

---

## 3. Access-Control & External Integration Boundaries

### 3.1 What the Database Enforces vs. Application Layer
The database **declaratively and procedurally enforces**:
- Company-scoped recruiter assignment (`job_recruiter_assignment` composite FKs).
- Consultant mandate eligibility (`job_posting.is_open_to_consultants = TRUE` trigger).
- Candidate self-registration guard (preventing recruiters from inserting candidate rows on behalf of others).
- Block enforcement on profile view logging, outreach recipients, and sourcing shortlists (`user_block`).
- Licence seat, device, and active session ceilings via `SELECT ... FOR UPDATE` locks.
- Append-only immutability for `audit_log`, `application_status_history`, `login_history`, and `wallet_ledger`.

**Application / API layer responsibilities** (cannot be solved by DDL alone):
- Issuing and verifying signed JWT/session tokens and enforcing RBAC `permission` claims on HTTP endpoints.
- Setting session context (`SET LOCAL app.current_user_id = ...`) if PostgreSQL Row-Level Security (RLS) policies are enabled in production.
- Encrypting/tokenising sensitive identifiers (`organisation_registration.identifier_token`, `user_credential.password_hash`) via KMS/vault before writing to PostgreSQL.

### 3.2 External Service Boundaries
- **Payment Gateways (Stripe/Razorpay/etc.):** Talentra stores only `order_reference`, `external_gateway_name`, `external_gateway_order_ref`, `external_gateway_payment_ref`, and `external_gateway_refund_ref`. Raw card numbers, CVVs, UPI tokens, or bank account numbers are **never** stored.
- **External Identity Providers (Google/LinkedIn/SAML):** `user_credential` stores `external_idp_provider` and `external_idp_subject_ref`, never IdP private keys or raw OAuth refresh secrets.
- **External Gig Fulfilment & Payouts:** `gig_assignment` stores `external_fulfilment_provider`, `external_fulfilment_ref`, and `external_handoff_at`; `gig_earning_reference` stores `external_payout_ref` and reconciled amounts.

### 3.3 Integration Boundary Decisions

| Boundary | Source of truth | Stored here | If it is down | Duplicate events | Audit |
|---|---|---|---|---|---|
| Payment gateway | Gateway for payment status; Talentra for orders, invoices and wallet | References, status, amounts. No card or bank data | Order stays `PENDING`; no credit or entitlement is given until confirmed | Unique `order_reference`, gateway payment reference, refund reference, and one wallet credit per order | Every change to orders, invoices, refunds and wallets in `audit_log` |
| Company registration and tax verification | Registry for validity; Talentra for the outcome | Vault token, masked number, country, type, status | Status stays `PENDING`; the organisation remains unverified | One row per organisation, identifier type and country; repeating a check sets the same status | `organisation_registration` audited; reviews in `organisation_verification_review` |
| Identity verification | Verification service | **Not modelled for individuals.** Only organisations are verified | n/a | n/a | n/a |
| Gig fulfilment | External system for progress and earnings; Talentra for the assignment | Handoff reference, status, gross, fee, net, payout reference | Assignment keeps its last status; earnings appear once reconciled (`reconciled_at`) | Unique `external_payout_ref`; one assignment per application | `external_handoff_at`, `reconciled_at` and row timestamps; not in `audit_log` |
| Legacy job and candidate systems | Legacy until a record is migrated, then Talentra | **Nothing yet.** Migration is a separate requirement; it will need a source-system and source-key column with a unique constraint | Import waits; the platform does not depend on it | To be the unique source key | To be decided with the migration |
| Email, SMS and messaging | Provider for delivery; Talentra for content and preferences | Status, provider reference, message text for 90 days | Row stays `QUEUED` and is retried; the in-app copy still works | The application checks `external_provider_msg_ref` before it updates | `notification_delivery`; removed by `fn_run_retention` |
| Social sharing | External site | **Share events are not modelled** | Link fails outside the platform | n/a | n/a |
| Maps and geolocation | Map service | City latitude and longitude | Existing coordinates are used | n/a | Not audited (public reference data) |
| Company reviews and salary data | External provider | **Not modelled** (optional Tier 3) | n/a | n/a | n/a |

---

## 4. Deviations from Initial Docket & Risk Assessment

| Area | Adjustment Made | Risk & Mitigation |
|---|---|---|
| Folder `modules/subscriptions_payments/` | Kept existing folder name for schema `subscriptions` instead of renaming/deleting existing directory. | Low risk: `install_talentra.sql` and docs explicitly map `modules/subscriptions_payments/` -> schema `subscriptions`. |
| Canonical Session Table | Consolidated Administration `Sessions` and Licences `Active sessions` into `licences.user_session` rather than creating two competing session tables. | Zero duplication risk; `administration` docs clearly cross-reference `licences.user_session`. |
| `analytics` Foreign Keys | Omitted runtime FKs from `analytics` star schema into OLTP tables; retained lineage keys (`source_*_id`). | Minimal risk of orphan analytics rows if OLTP is purged—which is desirable so historical KPIs survive GDPR candidate deletion. |
