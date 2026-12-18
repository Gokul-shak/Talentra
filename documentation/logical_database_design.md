# Talentra — Logical Database Design

## 1. Purpose and Scope

This document presents the **Logical Database Design** for **Talentra**, a job search, hiring pipeline, consultant sourcing, gig marketplace, licensing, subscription/wallet, and analytical reporting platform built on a single PostgreSQL 19 database (`talentra`) organized into 11 cohesive module schemas.

The logical design was completed prior to physical SQL generation and establishes:
- Every entity and its owning module.
- Attributes, candidate primary keys, and surrogate keys.
- Foreign key relationships, cardinalities, optionality, and junction tables.
- Unique business keys and nullable-attribute justifications.
- Core domain business rules and cross-module integration boundaries.

---

## 2. Architectural Decisions at the Logical Level

### 2.1 Single Database, 11 Bounded Schemas
All transactional and analytical workloads reside in one PostgreSQL database (`talentra`) separated into 11 schemas:
1. `master_data` — Reference taxonomies, geographies, skills, job roles, lookup enumerations, and multilingual UI translations.
2. `administration` — Identity, credentials, RBAC roles/permissions, consent, audit trail, user blocking, and system error logs.
3. `organisation` — Employer/agency/institute entities, hierarchies, locations, tokenised tax/registration records, members, and verification reviews.
4. `profile` — Candidate profiles, career history, resumes, assessments, enrolments, completion scoring, views, bookmarks, and referrals.
5. `jobs_applications` — Job requirements, positions, questionnaires, applications, append-only status transitions, shortlists, interviews, offers, and outcomes.
6. `gig_marketplace` — Gig worker profiles, service offerings, availability, gig requests, bids/applications, assignments, external fulfilment handoff references, ratings, and preference lists.
7. `licences` — Subscription licences, seat allocations, registered devices, canonical user sessions, login history, and revocation events.
8. `sourcing` — Consultant sourcing mandates, consultant openness, acceptance/decline responses, bulk outreach batches/recipients, and sourcing shortlists.
9. `subscriptions` *(stored under `modules/subscriptions_payments/`)* — Plans, entitlements, subscriptions, non-overlapping periods, payment orders, invoices, refunds, wallets, append-only wallet ledgers, credit consumption, and profile download history.
10. `notifications` — Notification preferences, job alert preferences, privacy/language settings, delivery logs, community posts/reactions, support tickets, FAQs, and referral events.
11. `analytics` — Dimensional star schema (`dim_*`, `fact_*`) and materialized views strictly separated from OLTP tables.

### 2.2 Explicit Architecture Decision: Separate `gig_marketplace` vs. Shared `jobs_applications`
**Decision:** Model `gig_marketplace` as a dedicated subsystem rather than sharing `jobs_applications.job_posting` and `jobs_applications.application`.

| Dimension | Shared Model (`jobs_applications`) | Dedicated Subsystem (`gig_marketplace`) — **Selected** |
|---|---|---|
| Time & Pricing Semantics | Monthly/annual salary ranges, `vacancy_count`, notice periods | Short-term `start_window_at`/`end_window_at`, hourly/daily/fixed rates, worker service catalogue |
| Worker Availability | Open-to-work boolean & notice period days | Explicit time-bounded availability slots (`gig_worker_availability`) |
| Fulfilment & Payout | Employer payroll after joining (`application_outcome`) | External fulfilment handoff (`external_fulfilment_ref`) & payout reconciliation (`gig_earning_reference`) |
| Pipeline & Analytics | Multi-round interviews, panelists, formal offer letters | Direct proposal/bid, assignment, mutual rating, favourite/blacklist |
| Schema Cleanliness | Dozens of mutually exclusive nullable columns | High cohesion, strict `NOT NULL` invariants, zero cross-domain pollution |

**Trade-off:** Minor conceptual overlap (both have skills, city, work type, and an application step), which is mitigated cleanly by referencing shared `master_data` entities (`skill`, `city`, `work_type`, `lookup_value`) and optionally linking `gig_worker_profile.candidate_id` to `profile.candidate`.

### 2.3 Canonical Session Ownership (`licences.user_session`)
Both Module 4 (Administration) and Module 7 (Licences, Seats, Devices & Sessions) require session management. Rather than duplicating session tables across schemas, `licences.user_session` serves as the **single canonical session table** for all authenticated users (with nullable `subscription_licence_id`, `licence_seat_id`, and `user_device_id` for non-corporate users such as candidates or gig workers, and enforced seat/device/session caps for B2B licensed users).

### 2.4 Lookup & Multilingual Strategy
All fixed enumerations use `master_data.lookup_type` + `master_data.lookup_value` + `master_data.lookup_value_translation`, while UI labels use `master_data.ui_translation_key` + `master_data.ui_translation`. Every lookup value stores a default-language `display_name` as an automatic fallback when a translation for the user's requested language does not exist.

---

## 3. Module-by-Module Logical Model

### Module 1: `master_data` (17 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `country` | Sovereign countries & default currency/dial codes | `iso_alpha2`, `iso_alpha3` | `id` | `iso_numeric`, `phone_dial_code`, `default_currency_code`, `deleted_at` (optional metadata; soft delete) |
| `state` | Administrative states/provinces within a country | `(country_id, state_code)` / `(country_id, name)` | `id` | `state_code` (not all territories assign codes), `deleted_at` |
| `city` | Cities/towns with optional geo coordinates | `(state_id, name)` | `id` | `latitude`, `longitude`, `timezone_name` (may be unpopulated for minor towns), `deleted_at` |
| `skill_category` | Optional hierarchical taxonomy for skills *(adopted extension)* | `code` | `id` | `parent_skill_category_id` (NULL for root categories), `description`, `deleted_at` |
| `skill` | Standardised skills catalog | `code`, `name` | `id` | `skill_category_id` (uncategorised imports initially), `description`, `deleted_at` |
| `qualification` | Academic degrees, diplomas, and certifications | `code` | `id` | `level_lookup_value_id`, `description`, `deleted_at` |
| `industry` | Hierarchical industry sectors | `code` | `id` | `parent_industry_id` (NULL for top-level industries), `description`, `deleted_at` |
| `job_role` | Standardised functional job roles | `code` | `id` | `description`, `deleted_at` |
| `job_role_industry` | Junction M:N linking `job_role` and `industry` | `(job_role_id, industry_id)` | `id` | None (beyond audit columns) |
| `employment_type` | Separate entity: Full-time, Part-time, Contract, Intern | `code` | `id` | `description`, `deleted_at` |
| `work_type` | Separate entity: On-site, Remote, Hybrid, Field | `code` | `id` | `description`, `deleted_at` |
| `language` | Supported ISO languages & RTL flag | `iso_code` | `id` | `native_name`, `deleted_at` |
| `lookup_type` | Enumeration domain definitions | `code` | `id` | `description`, `deleted_at` |
| `lookup_value` | Enumeration values with default-language fallback | `(lookup_type_id, code)` | `id` | `description`, `deleted_at` |
| `lookup_value_translation` | Language-specific lookup labels | `(lookup_value_id, language_id)` | `id` | `translated_description` (optional tooltip/help text) |
| `ui_translation_key` | Canonical UI string keys with default fallback text | `translation_key` | `id` | `description` (optional translator context) |
| `ui_translation` | Language-specific UI string translations | `(ui_translation_key_id, language_id)` | `id` | None (beyond audit columns) |

**Evaluation of Optional Extensions (`skill_category`):** Included as a core table because Talentra's candidate matching, job faceting, and `analytics` reporting require grouping thousands of granular skills (e.g., `PostgreSQL`, `Redis`) under parent categories (e.g., `Databases`, `Backend Engineering`).

**Key Relationships:**
- `country` 1:N `state` 1:N `city` (mandatory parent).
- `skill_category` 1:N `skill_category` (optional self-hierarchy); `skill_category` 1:N `skill`.
- `industry` 1:N `industry` (optional self-hierarchy).
- `job_role` M:N `industry` via `job_role_industry`.
- `lookup_type` 1:N `lookup_value` 1:N `lookup_value_translation` N:1 `language`.
- `ui_translation_key` 1:N `ui_translation` N:1 `language`.

---

### Module 2: `administration` (10 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `user_account` | Core authenticated user identity across all personas | `email` (lowercase) | `id` | `phone_e164` (email-only registration allowed), `preferred_language_id` (falls back to system default), `last_login_at` (before first login), `deleted_at` |
| `user_credential` | Password hashes or external IdP subject references | `(user_account_id, credential_type_lookup_value_id)` | `id` | `password_hash`, `password_algo`, `password_updated_at` (NULL for SSO/OAuth), `external_idp_provider`, `external_idp_subject_ref` (NULL for local password), `locked_until` |
| `role` | Platform RBAC roles (Candidate, Recruiter, Consultant, Admin, etc.) | `code` | `id` | `description`, `deleted_at` |
| `permission` | Fine-grained resource-action permissions | `code` | `id` | `description`, `deleted_at` |
| `role_permission` | Junction M:N `role` <-> `permission` | `(role_id, permission_id)` | `id` | None |
| `user_role` | Junction M:N `user_account` <-> `role` | `(user_account_id, role_id)` | `id` | `expires_at` (NULL for permanent roles) |
| `consent_record` | Versioned GDPR/privacy consent grants and withdrawals | `(user_account_id, consent_type_lookup_value_id, policy_version, granted_at)` | `id` | `withdrawn_at` (NULL while active), `ip_address_hash` |
| `audit_log` | Immutable append-only audit trail for sensitive actions | `(occurred_at, correlation_id, id)` | `id` | `actor_user_account_id` (system jobs), `target_record_id`, `before_snapshot`, `after_snapshot`, `reason`, `ip_address_hash` |
| `user_block` | Blocking lists (candidate blocking employer/recruiter/consultant, or admin/user blocks) | `(blocker_user_account_id, blocked_user_account_id)` / `(blocker_user_account_id, blocked_organisation_id)` | `id` | `blocked_user_account_id` OR `blocked_organisation_id` (mutually optional, CHECK enforces at least one), `reason`, `expires_at`, `deleted_at` |
| `system_error_log` | Operational error telemetry & resolution tracking | `id` | `id` | `user_account_id` (unauthenticated errors), `stack_trace`, `request_context`, `resolved_at`, `resolved_by_user_account_id` |

**Business Rules:**
- Emails must be stored in lowercase and satisfy RFC-style format validation.
- Phone numbers must follow E.164 (`+[1-9][0-9]{6,14}`).
- `audit_log` is strictly append-only (enforced via `BEFORE UPDATE OR DELETE` trigger).
- `user_block` prevents `blocker_user_account_id = blocked_user_account_id`.

---

### Module 3: `organisation` (5 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `organisation` | Employers, staffing agencies, consulting firms, institutes | `legal_name` + `organisation_type` | `id` | `parent_organisation_id` (NULL for root parent orgs), `industry_id`, `company_size_lookup_value_id`, `website_url`, `founded_year`, `summary`, `verified_at`, `verified_by_user_account_id`, `deleted_at` |
| `organisation_location` | Physical offices (HQ, branches, registered offices) | `(organisation_id, city_id, address_line_1)` | `id` | `address_line_2`, `postal_code`, `deleted_at` |
| `organisation_registration` | Tokenised/masked tax and statutory registration IDs | `(organisation_id, identifier_type_lookup_value_id, country_id)` | `id` | `issued_date`, `expiry_date`, `verified_at`, `deleted_at` (raw tax IDs never stored in clear text) |
| `organisation_member` | Maps recruiters, account admins, hiring managers, placement officers to orgs | `(organisation_id, user_account_id)` | `id` | `unassigned_at` (NULL while active) |
| `organisation_verification_review` | Audit history of organisation KYC/verification reviews | `id` | `id` | `previous_status_lookup_value_id` (first review), `review_notes` |

**Business Rules:**
- `parent_organisation_id <> id` (an organisation cannot be its own parent).
- Composite unique key `(id, organisation_id)` on `organisation_member` enables cross-module composite FK enforcement so recruiters can only be assigned to jobs belonging to their own company.

---

### Module 4: `profile` (19 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `candidate` | Candidate core profile, preferences & retention lifecycle | `user_account_id` (1:1) | `id` | `middle_name`, `headline`, `bio`, `date_of_birth`, `gender_lookup_value_id`, `current_city_id`, `preferred_work_type_id`, salary fields (optional disclosure), `notice_period_days`, `deletion_requested_at`, `scheduled_purge_at`, `deleted_at` |
| `candidate_contact` | Secondary emails, phones, LinkedIn, portfolio URLs | `(candidate_id, contact_type_lookup_value_id, contact_value)` | `id` | `deleted_at` |
| `candidate_education` | Academic education history | `id` | `id` | `organisation_id` (unlisted schools), `field_of_study`, `end_date` (NULL if `is_current`), `grade_value`, `grade_scale_lookup_value_id`, `description`, `deleted_at` |
| `candidate_experience` | Work experience timeline | `id` | `id` | `organisation_id` (unlisted employers), `job_role_id`, `city_id`, `end_date` (NULL if `is_current`), `description`, `deleted_at` |
| `candidate_skill` | Junction M:N `candidate` <-> `master_data.skill` | `(candidate_id, skill_id)` | `id` | `years_of_experience`, `last_used_year` |
| `candidate_language` | Junction M:N `candidate` <-> `master_data.language` | `(candidate_id, language_id)` | `id` | None |
| `candidate_qualification` | Junction M:N `candidate` <-> `master_data.qualification` | `(candidate_id, qualification_id, issuing_authority)` | `id` | `credential_ref`, `obtained_date`, `expiry_date` |
| `resume_template` | Platform resume builder templates | `code` | `id` | `description`, `preview_image_url`, `deleted_at` |
| `candidate_resume` | Versioned candidate resume documents | `(candidate_id, version_number)` | `id` | `resume_template_id` (uploaded PDFs), `parsed_summary`, `deleted_at` |
| `candidate_project` | Portfolio projects | `id` | `id` | `role_name`, `project_url`, `end_date` (ongoing), `summary`, `deleted_at` |
| `assessment` | Platform/partner skill assessment catalog | `code` | `id` | `skill_id` (general aptitude), `passing_score`, `deleted_at` |
| `candidate_assessment` | Candidate assessment attempts & scores | `id` | `id` | `score_obtained`, `percentile` (pending evaluation), `expires_at`, `certificate_ref` |
| `candidate_course_enrolment` | Upskilling/course enrolments & progress | `id` | `id` | `external_course_ref`, `skill_id`, `completed_at` (in progress), `deleted_at` |
| `profile_completion_snapshot` | Weighted profile completion score & section breakdown | `id` | `id` | None |
| `profile_view_history` | Who viewed a candidate profile and from which context | `id` | `id` | `viewer_organisation_id` (individual viewers) |
| `candidate_activity_history` | Candidate behavioural activity feed | `id` | `id` | `entity_type`, `entity_id`, `metadata` |
| `candidate_bookmark` | Candidate-saved jobs, gigs, or organisations | `(candidate_id, target_entity_type, target_entity_id)` | `id` | `notes`, `deleted_at` |
| `profile_shortlist` | Employer/recruiter shortlist of candidate profiles (talent pool) | `(organisation_id, candidate_id, shortlist_name)` | `id` | `created_by_user_account_id`, `notes`, `deleted_at` |
| `candidate_referral` | Candidate referral tracking & conversion | `referral_code` | `id` | `referred_candidate_id` (until signup), `converted_at` |

**Business Rules:**
- **Recruiters cannot register candidates on their behalf:** Trigger checks that on `profile.candidate` insert, `created_by` (if present) must equal `user_account_id` or not hold an active Recruiter role acting on someone else's behalf.
- **Blocked parties cannot view the candidate:** `profile_view_history` insert trigger and visibility views check `administration.user_block` so a blocked user or blocked organisation cannot view or log views against the blocking candidate.
- **Retention:** `deletion_requested_at`, `last_active_at`, and `scheduled_purge_at` support automated anonymisation/purge after user deletion request or prolonged inactivity.

---

### Module 5: `jobs_applications` (17 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `job_posting` | Core job requisition, salary band, vacancy count & publishing state | `(organisation_id, reference_code)` | `id` | `hiring_manager_user_account_id`, `primary_city_id` (remote jobs), `summary`, `responsibilities`, experience/salary bounds (when undisclosed), `published_at`, `application_deadline`, `closed_at`, `deleted_at` |
| `job_work_type` | Junction M:N `job_posting` <-> `master_data.work_type` | `(job_posting_id, work_type_id)` | `id` | None |
| `job_location` | Multi-location job postings (`job_posting` <-> `city`) | `(job_posting_id, city_id)` | `id` | None |
| `job_required_skill` | Junction M:N `job_posting` <-> `skill` with must/nice-to-have level | `(job_posting_id, skill_id)` | `id` | `min_proficiency_lookup_value_id`, `min_years_experience` |
| `job_required_qualification` | Junction M:N `job_posting` <-> `qualification` | `(job_posting_id, qualification_id)` | `id` | None |
| `job_recruiter_assignment` | Assigns company recruiters to job postings (composite FK enforced) | `(job_posting_id, organisation_member_id)` | `id` | `unassigned_at` |
| `questionnaire` | Screening questionnaires attached to jobs or org templates | `id` | `id` | `job_posting_id` (reusable org template), `description`, `deleted_at` |
| `questionnaire_question` | Ordered screening questions | `(questionnaire_id, sort_order)` | `id` | `options_json` (NULL for free-text/numeric), `deleted_at` |
| `application` | Candidate job application with single `current_status_lookup_value_id` | `(job_posting_id, candidate_id)` | `id` | `candidate_resume_id`, `sourcing_request_id` (direct applications), `cover_note`, salary expectation, `deleted_at` |
| `application_answer` | Candidate responses to screening questions | `(application_id, questionnaire_question_id)` | `id` | `answer_text`, `answer_json` (one populated depending on type) |
| `application_status_history` | Append-only state transition log for hiring lifecycle | `id` | `id` | `from_status_lookup_value_id` (NULL on initial submission), `change_reason` |
| `application_shortlist` | Stage-specific shortlists within a job pipeline | `(application_id, shortlist_stage_lookup_value_id)` | `id` | `rank_order`, `notes` |
| `interview` | Interview rounds per application | `(application_id, round_number)` | `id` | `meeting_link_or_location`, `feedback_summary`, `rating_score`, `recommendation_lookup_value_id`, `deleted_at` |
| `interview_panelist` | Interviewers assigned to an interview round + individual scores | `(interview_id, user_account_id)` | `id` | `feedback_notes`, `score`, `submitted_at` |
| `job_offer` | Versioned formal employment offers | `(application_id, offer_version)` | `id` | `variable_pay_amount`, `offered_joining_date`, `offer_expiry_at`, `issued_at`, `responded_at`, `decline_reason`, `deleted_at` |
| `application_outcome` | Final joining, rejection, or withdrawal record (1:1 with `application`) | `application_id` | `id` | `outcome_reason_lookup_value_id`, `actual_joining_date` (NULL if rejected/withdrawn), `detailed_notes` |
| `job_search_history` | Candidate/user search queries and applied filter JSON | `id` | `id` | `user_account_id`, `candidate_id` (anonymous search), `search_query`, `filters_json` |

**Business Rules:**
- Hiring lifecycle is modelled via `application.current_status_lookup_value_id` + append-only `application_status_history` (no unrelated boolean status flags).
- `job_recruiter_assignment` enforces company isolation at database level via composite FKs referencing `(job_posting_id, organisation_id)` and `(organisation_member_id, organisation_id)`.
- `max_salary_amount >= min_salary_amount` and `max_experience_months >= min_experience_months` enforced via CHECK constraints.

---

### Module 6: `gig_marketplace` (10 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `gig_worker_profile` | Gig worker identity, headline, base rate & average rating | `user_account_id` (1:1) | `id` | `candidate_id` (not all gig workers seek FTE roles), `base_city_id`, `default_hourly_rate`, `currency_code`, `deleted_at` |
| `gig_service_offering` | Productised service offerings & charge rates | `id` | `id` | `skill_id`, `description`, `estimated_duration_hours`, `deleted_at` |
| `gig_worker_availability` | Calendar availability/blackout windows | `id` | `id` | `notes` |
| `gig_request` | Short-term gig request with start/end windows and budget band | `id` | `id` | `organisation_id` (individual clients), `city_id` (remote gigs), `budget_min_amount`, `budget_max_amount`, `deleted_at` |
| `gig_request_skill` | Junction M:N `gig_request` <-> `master_data.skill` | `(gig_request_id, skill_id)` | `id` | None |
| `gig_application` | Worker proposals/bids on gig requests | `(gig_request_id, gig_worker_profile_id)` | `id` | `proposal_note`, `deleted_at` |
| `gig_assignment` | Awarded gig + external fulfilment handoff reference | `gig_application_id` (1:1) | `id` | `external_fulfilment_provider`, `external_fulfilment_ref`, `external_handoff_at`, `completed_at`, `deleted_at` |
| `gig_earning_reference` | External payout/settlement reference & reconciled amounts | `external_payout_ref` | `id` | `reconciled_at` |
| `gig_preference_list` | Client favourites and blacklists of gig workers | `(owner_user_account_id, gig_worker_profile_id)` | `id` | `reason` |
| `gig_rating` | Post-assignment mutual ratings (1.00–5.00) | `(gig_assignment_id, rater_user_account_id)` | `id` | `review_comment` |

---

### Module 7: `licences` (6 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `subscription_licence` | Enterprise/team licence tied to an organisation subscription | `licence_key_code` | `id` | `deleted_at` |
| `licence_seat` | Named user seat allocation against a licence | `(subscription_licence_id, user_account_id)` while active | `id` | `allocated_by_user_account_id`, `revoked_at`, `revoked_by_user_account_id` |
| `user_device` | Registered user devices capped per licence | `(user_account_id, device_fingerprint_hash)` while active | `id` | `subscription_licence_id` (consumer devices), `os_family`, `last_seen_at`, `revoked_at` |
| `user_session` | Canonical active/expired/revoked user sessions | `session_token_hash` | `id` | `subscription_licence_id`, `licence_seat_id`, `user_device_id` (unlicensed users), `revoked_at`, `revoked_by_user_account_id`, `revocation_reason_lookup_value_id` |
| `login_history` | Append-only authentication attempt log | `id` | `id` | `user_account_id` (unknown email), `user_device_id`, `user_session_id` (failed logins), `user_agent` |
| `session_revocation_event` | Explicit revocation audit trail | `id` | `id` | `revoked_by_user_account_id` (system timeout), `notes` |

**Concurrency & Enforcement:**
- `max_users`, `max_devices_per_user`, and `max_active_sessions_per_user` are strictly positive (`CHECK > 0`).
- `BEFORE INSERT` triggers acquire row-level locks (`SELECT ... FOR UPDATE` on `subscription_licence` / `user_account`) so concurrent seat allocations, device registrations, and simultaneous logins are serialised safely without race conditions.

---

### Module 8: `sourcing` (6 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `sourcing_request` | Consultant sourcing mandate for a job posting | `id` | `id` | `consultant_user_account_id`, `consultant_organisation_id` (open broadcasts), `commission_terms_summary`, `target_submission_count`, `expires_at`, `responded_at`, `decline_reason`, `deleted_at` |
| `consultant_openness` | Consultant availability and capacity for mandates | `consultant_user_account_id` (1:1) | `id` | `consultant_organisation_id`, `preferred_industries_json`, `max_active_mandates`, `notes` |
| `sourcing_request_response` | Acceptance/decline history per consultant | `(sourcing_request_id, consultant_user_account_id)` | `id` | `response_notes`, `responded_at` |
| `outreach_batch` | Bulk candidate outreach campaign headers | `id` | `id` | `job_posting_id`, `sourcing_request_id` (general talent outreach), `scheduled_at`, `dispatched_at`, `deleted_at` |
| `outreach_recipient` | Individual outreach deliveries & engagement timestamps | `(outreach_batch_id, candidate_id)` | `id` | `sent_at`, `opened_at`, `responded_at`, `failure_reason` |
| `sourcing_shortlist` | Candidate submissions curated by consultants | `(sourcing_request_id, candidate_id)` | `id` | `consultant_notes`, `deleted_at` |

**Business Rules:**
- Trigger on `sourcing_request` and `sourcing_shortlist` rejects any job posting where `is_open_to_consultants = FALSE`.
- Trigger on `outreach_recipient` and `sourcing_shortlist` blocks targeting candidates who have active `user_block` entries against the acting user or organisation.

---

### Module 9: `subscriptions` (`modules/subscriptions_payments/`, 11 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `subscription_plan` | Commercial plan catalog (candidate, employer, consultant) | `code` | `id` | `description`, `default_max_users`, `default_max_devices_per_user`, `deleted_at` |
| `plan_entitlement` | Feature quotas & credit grants per plan | `(subscription_plan_id, entitlement_code)` | `id` | `quota_limit` (NULL when `is_unlimited`), `credit_grant_amount` |
| `subscription` | Active/historical customer subscriptions | `id` | `id` | `organisation_id` or `user_account_id` (at least one required), `cancelled_at`, `cancellation_reason`, `deleted_at` |
| `subscription_period` | Non-overlapping billing windows per subscription | `(subscription_id, period_start, period_end)` | `id` | `cancelled_at` (PostgreSQL `btree_gist` exclusion constraint prevents overlapping non-voided periods) |
| `payment_order` | Payment intent/order referencing external gateway | `order_reference` | `id` | `subscription_id` (wallet top-ups), `organisation_id`, `external_gateway_order_ref`, `external_gateway_payment_ref`, `paid_at` |
| `invoice` | Tax/billing invoice generated from payment orders | `invoice_number` | `id` | `organisation_id`, `due_at`, `billing_address_summary` |
| `refund` | Full or partial refunds against payment orders | `refund_reference` | `id` | `invoice_id`, `external_gateway_refund_ref`, `reason`, `processed_at` |
| `wallet` | Credit/monetary wallet per user OR per organisation | `organisation_id` / `user_account_id` | `id` | Mutually exclusive owner (`organisation_id` XOR `user_account_id`), `deleted_at` |
| `wallet_ledger` | **Append-only** immutable ledger; corrections link `reversal_of_ledger_id` | `id` | `id` | `reference_type`, `reference_id`, `reversal_of_ledger_id`, `description` |
| `credit_consumption` | Feature-level credit usage linked 1:1 to a ledger debit | `wallet_ledger_id` | `id` | None |
| `profile_download_history` | Audit log of resume/profile exports tied to subscription or credit usage | `id` | `id` | `candidate_resume_id`, `organisation_id`, `subscription_id`, `credit_consumption_id` |

---

### Module 10: `notifications` (9 Entities)

| Entity | Description | Candidate / Business Key | Surrogate PK | Nullable Attributes & Justification |
|---|---|---|---|---|
| `user_notification_preference` | Opt-in/out per notification type and delivery channel | `(user_account_id, notification_type_lookup_value_id, channel_lookup_value_id)` | `id` | `digest_frequency_lookup_value_id` (instant alerts) |
| `job_alert_preference` | Saved job alert filters & cadence for candidates | `id` | `id` | Optional filter dimensions (`job_role_id`, `city_id`, `work_type_id`, `employment_type_id`, `keywords`, salary), `last_sent_at`, `deleted_at` |
| `user_privacy_setting` | Candidate/user discoverability & preferred UI language | `user_account_id` (1:1) | `id` | `preferred_ui_language_id` |
| `notification_delivery` | Outbound notification queue & delivery/read status | `id` | `id` | `payload_json`, `external_provider_msg_ref`, `sent_at`, `read_at`, `failure_reason` |
| `community_post` | Community discussions, career tips & threaded comments | `id` | `id` | `parent_post_id` (top-level posts), `title` (replies/comments), `industry_id`, `published_at`, `deleted_at` |
| `community_reaction` | Likes, helpful votes, and moderation reports | `(community_post_id, user_account_id, reaction_type_lookup_value_id)` | `id` | None |
| `support_ticket` | Helpdesk & dispute tickets | `id` | `id` | `organisation_id`, `assigned_admin_user_account_id`, `resolution_summary`, `resolved_at`, `deleted_at` |
| `faq_entry` | Multilingual FAQ knowledge base | `id` | `id` | `deleted_at` |
| `referral_event` | Granular lifecycle milestones for referrals | `id` | `id` | `event_metadata` |

---

### Module 11: `analytics` (8 Entities + 3 Materialized Views)

| Entity | Type | Description | Business Key | Surrogate PK |
|---|---|---|---|---|
| `dim_date` | Dimension | Calendar date hierarchy (day, week, month, quarter, year, weekend) | `date_key` (`YYYYMMDD`), `full_date` | `id` |
| `dim_organisation` | Dimension | Conformed employer/agency attributes (non-sensitive) | `source_organisation_id` | `id` |
| `dim_job_posting` | Dimension | Conformed job requirement attributes & salary bands | `source_job_posting_id` | `id` |
| `dim_candidate` | Dimension | De-identified candidate attributes (no PII: no name, email, phone, DOB) | `source_candidate_id` | `id` |
| `dim_application_stage` | Dimension | Hiring funnel stage order & terminal flags | `stage_code` | `id` |
| `fact_job_demand` | Fact | Daily/periodic job demand, vacancies, applications, interviews & hires | `(date_id, dim_job_posting_id)` | `id` |
| `fact_application_pipeline` | Fact | Application stage progression, days in stage, offered salary & hire/reject flags | `(source_application_id, dim_application_stage_id, stage_date_id)` | `id` |
| `fact_revenue_transaction` | Fact | Paid order/refund revenue metrics by date and organisation | `source_payment_order_id` | `id` |

Materialized Views (analytical pre-aggregations):
- `mv_monthly_hiring_funnel` — Monthly conversion funnel across industries and employment types.
- `mv_organisation_recruitment_kpi` — Organisation-level open jobs, applications, hires, and average time-to-hire.
- `mv_revenue_by_month` — Monthly gross, tax, and net revenue by currency and transaction type.

---

## 4. Summary Table Count by Module

| # | Schema | Folder | Table Count | Materialized Views |
|---|---|---|---|---|
| 1 | `master_data` | `modules/master_data/` | 17 | 0 |
| 2 | `administration` | `modules/administration/` | 10 | 0 |
| 3 | `organisation` | `modules/organisation/` | 5 | 0 |
| 4 | `profile` | `modules/profile/` | 19 | 0 |
| 5 | `jobs_applications` | `modules/jobs_applications/` | 17 | 0 |
| 6 | `gig_marketplace` | `modules/gig_marketplace/` | 10 | 0 |
| 7 | `licences` | `modules/licences/` | 6 | 0 |
| 8 | `sourcing` | `modules/sourcing/` | 6 | 0 |
| 9 | `subscriptions` | `modules/subscriptions_payments/` | 11 | 0 |
| 10 | `notifications` | `modules/notifications/` | 9 | 0 |
| 11 | `analytics` | `modules/analytics/` | 8 | 3 |
| **Total** | **11 Schemas** | **11 Module Folders** | **118 Tables** | **3 MVs** |
