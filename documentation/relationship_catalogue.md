# Talentra — Relationship Catalogue

This catalogue documents all intra-module and cross-module relationships, cardinalities, optionality, and junction tables across Talentra's 118 tables.

Notation:
- `1:1` — One-to-One
- `1:N` — One-to-Many
- `M:N` — Many-to-Many (resolved via explicit junction entity)
- Optionality: **Mandatory** (`NOT NULL` FK) vs **Optional** (nullable FK)

---

## 1. Junction Tables for Many-to-Many (M:N) Relationships

| Junction Table | Owning Schema | Left Entity | Right Entity | Extra Attributes |
|---|---|---|---|---|
| `job_role_industry` | `master_data` | `master_data.job_role` | `master_data.industry` | `is_primary`, `is_active` |
| `role_permission` | `administration` | `administration.role` | `administration.permission` | `is_active` |
| `user_role` | `administration` | `administration.user_account` | `administration.role` | `assigned_at`, `expires_at`, `is_active` |
| `candidate_skill` | `profile` | `profile.candidate` | `master_data.skill` | `proficiency_lookup_value_id`, `years_of_experience`, `is_primary`, `last_used_year` |
| `candidate_language` | `profile` | `profile.candidate` | `master_data.language` | `proficiency_lookup_value_id`, `can_read`, `can_write`, `can_speak` |
| `candidate_qualification` | `profile` | `profile.candidate` | `master_data.qualification` | `issuing_authority`, `credential_ref`, `obtained_date`, `expiry_date`, `is_verified` |
| `job_work_type` | `jobs_applications` | `jobs_applications.job_posting` | `master_data.work_type` | `is_primary` |
| `job_location` | `jobs_applications` | `jobs_applications.job_posting` | `master_data.city` | `is_primary` |
| `job_required_skill` | `jobs_applications` | `jobs_applications.job_posting` | `master_data.skill` | `requirement_level_lookup_value_id`, `min_proficiency_lookup_value_id`, `min_years_experience` |
| `job_required_qualification` | `jobs_applications` | `jobs_applications.job_posting` | `master_data.qualification` | `is_mandatory` |
| `job_recruiter_assignment` | `jobs_applications` | `jobs_applications.job_posting` | `organisation.organisation_member` | `organisation_id` (composite FK guard), `is_lead_recruiter`, `assigned_at`, `unassigned_at`, `is_active` |
| `gig_request_skill` | `gig_marketplace` | `gig_marketplace.gig_request` | `master_data.skill` | `is_mandatory` |

---

## 2. Intra-Module Relationships

### 2.1 `master_data`
- `country` (1) ── (0..N) `state`: Mandatory FK `state.country_id`
- `state` (1) ── (0..N) `city`: Mandatory FK `city.state_id`
- `skill_category` (0..1) ── (0..N) `skill_category`: Optional self-FK `parent_skill_category_id`
- `skill_category` (0..1) ── (0..N) `skill`: Optional FK `skill.skill_category_id`
- `industry` (0..1) ── (0..N) `industry`: Optional self-FK `parent_industry_id`
- `job_role` (1) ── (0..N) `job_role_industry` (N) ── (1) `industry`: Both FKs Mandatory
- `lookup_type` (1) ── (0..N) `lookup_value`: Mandatory FK `lookup_value.lookup_type_id`
- `lookup_value` (1) ── (0..N) `lookup_value_translation`: Mandatory FK `lookup_value_id`
- `language` (1) ── (0..N) `lookup_value_translation`: Mandatory FK `language_id`
- `lookup_value` (0..1) ── (0..N) `qualification`: Optional FK `qualification.level_lookup_value_id`
- `ui_translation_key` (1) ── (0..N) `ui_translation`: Mandatory FK `ui_translation_key_id`
- `language` (1) ── (0..N) `ui_translation`: Mandatory FK `language_id`

### 2.2 `administration`
- `user_account` (1) ── (0..N) `user_credential`: Mandatory FK `user_account_id`
- `user_account` (1) ── (0..N) `user_role` (N) ── (1) `role`: Both FKs Mandatory
- `role` (1) ── (0..N) `role_permission` (N) ── (1) `permission`: Both FKs Mandatory
- `user_account` (1) ── (0..N) `consent_record`: Mandatory FK `user_account_id`
- `user_account` (0..1) ── (0..N) `audit_log`: Optional FK `actor_user_account_id` (system actors have NULL)
- `user_account` (1) ── (0..N) `user_block` (as blocker): Mandatory FK `blocker_user_account_id`
- `user_account` (0..1) ── (0..N) `user_block` (as blocked user): Optional FK `blocked_user_account_id`
- `user_account` (0..1) ── (0..N) `system_error_log`: Optional FKs `user_account_id`, `resolved_by_user_account_id`

### 2.3 `organisation`
- `organisation` (0..1) ── (0..N) `organisation`: Optional self-FK `parent_organisation_id` (org hierarchy)
- `organisation` (1) ── (0..N) `organisation_location`: Mandatory FK `organisation_id`
- `organisation` (1) ── (0..N) `organisation_registration`: Mandatory FK `organisation_id`
- `organisation` (1) ── (0..N) `organisation_member`: Mandatory FK `organisation_id`
- `organisation` (1) ── (0..N) `organisation_verification_review`: Mandatory FK `organisation_id`

### 2.4 `profile`
- `candidate` (1) ── (0..N) `candidate_contact`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_education`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_experience`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_skill`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_language`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_qualification`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_resume`: Mandatory FK
- `resume_template` (0..1) ── (0..N) `candidate_resume`: Optional FK `resume_template_id`
- `candidate` (1) ── (0..N) `candidate_project`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_assessment` (N) ── (1) `assessment`: Both Mandatory
- `candidate` (1) ── (0..N) `candidate_course_enrolment`: Mandatory FK
- `candidate` (1) ── (0..N) `profile_completion_snapshot`: Mandatory FK
- `candidate` (1) ── (0..N) `profile_view_history`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_activity_history`: Mandatory FK
- `candidate` (1) ── (0..N) `candidate_bookmark`: Mandatory FK
- `candidate` (1) ── (0..N) `profile_shortlist`: Mandatory FK
- `candidate` (0..1) ── (0..N) `candidate_referral` (as referred candidate): Optional FK `referred_candidate_id`

### 2.5 `jobs_applications`
- `job_posting` (1) ── (0..N) `job_work_type`: Mandatory FK
- `job_posting` (1) ── (0..N) `job_location`: Mandatory FK
- `job_posting` (1) ── (0..N) `job_required_skill`: Mandatory FK
- `job_posting` (1) ── (0..N) `job_required_qualification`: Mandatory FK
- `job_posting` (1) ── (0..N) `job_recruiter_assignment`: Mandatory composite FK `(job_posting_id, organisation_id)`
- `job_posting` (0..1) ── (0..N) `questionnaire`: Optional FK `job_posting_id`
- `questionnaire` (1) ── (0..N) `questionnaire_question`: Mandatory FK
- `job_posting` (1) ── (0..N) `application`: Mandatory FK
- `application` (1) ── (0..N) `application_answer` (N) ── (1) `questionnaire_question`: Both Mandatory
- `application` (1) ── (1..N) `application_status_history`: Mandatory FK
- `application` (1) ── (0..N) `application_shortlist`: Mandatory FK `application_id` & `job_posting_id`
- `application` (1) ── (0..N) `interview`: Mandatory FK
- `interview` (1) ── (0..N) `interview_panelist`: Mandatory FK
- `application` (1) ── (0..N) `job_offer`: Mandatory FK
- `application` (1) ── (0..1) `application_outcome`: Mandatory unique FK `application_id`

### 2.6 `gig_marketplace`
- `gig_worker_profile` (1) ── (0..N) `gig_service_offering`: Mandatory FK
- `gig_worker_profile` (1) ── (0..N) `gig_worker_availability`: Mandatory FK
- `gig_request` (1) ── (0..N) `gig_request_skill`: Mandatory FK
- `gig_request` (1) ── (0..N) `gig_application`: Mandatory FK
- `gig_worker_profile` (1) ── (0..N) `gig_application`: Mandatory FK
- `gig_request` (1) ── (0..N) `gig_assignment`: Mandatory FK
- `gig_application` (1) ── (0..1) `gig_assignment`: Mandatory unique FK `gig_application_id`
- `gig_worker_profile` (1) ── (0..N) `gig_assignment`: Mandatory FK
- `gig_assignment` (1) ── (0..N) `gig_earning_reference`: Mandatory FK
- `gig_worker_profile` (1) ── (0..N) `gig_earning_reference`: Mandatory FK
- `gig_worker_profile` (1) ── (0..N) `gig_preference_list`: Mandatory FK
- `gig_assignment` (1) ── (0..N) `gig_rating`: Mandatory FK

### 2.7 `licences`
- `subscription_licence` (1) ── (0..N) `licence_seat`: Mandatory FK
- `subscription_licence` (0..1) ── (0..N) `user_device`: Optional FK
- `subscription_licence` (0..1) ── (0..N) `user_session`: Optional FK
- `licence_seat` (0..1) ── (0..N) `user_session`: Optional FK
- `user_device` (0..1) ── (0..N) `user_session`: Optional FK
- `user_device` (0..1) ── (0..N) `login_history`: Optional FK
- `user_session` (0..1) ── (0..N) `login_history`: Optional FK
- `user_session` (1) ── (0..N) `session_revocation_event`: Mandatory FK

### 2.8 `sourcing`
- `sourcing_request` (1) ── (0..N) `sourcing_request_response`: Mandatory FK
- `sourcing_request` (0..1) ── (0..N) `outreach_batch`: Optional FK
- `outreach_batch` (1) ── (0..N) `outreach_recipient`: Mandatory FK
- `sourcing_request` (1) ── (0..N) `sourcing_shortlist`: Mandatory FK

### 2.9 `subscriptions`
- `subscription_plan` (1) ── (0..N) `plan_entitlement`: Mandatory FK
- `subscription_plan` (1) ── (0..N) `subscription`: Mandatory FK
- `subscription` (1) ── (0..N) `subscription_period`: Mandatory FK
- `subscription` (0..1) ── (0..N) `payment_order`: Optional FK
- `payment_order` (1) ── (0..1) `invoice`: Mandatory unique FK
- `payment_order` (1) ── (0..N) `refund`: Mandatory FK
- `invoice` (0..1) ── (0..N) `refund`: Optional FK
- `wallet` (1) ── (0..N) `wallet_ledger`: Mandatory FK
- `wallet_ledger` (0..1) ── (0..N) `wallet_ledger`: Optional self-FK `reversal_of_ledger_id`
- `wallet` (1) ── (0..N) `credit_consumption`: Mandatory FK
- `wallet_ledger` (1) ── (0..1) `credit_consumption`: Mandatory unique FK
- `subscription` (0..1) ── (0..N) `profile_download_history`: Optional FK
- `credit_consumption` (0..1) ── (0..N) `profile_download_history`: Optional FK

### 2.10 `notifications`
- `community_post` (0..1) ── (0..N) `community_post`: Optional self-FK `parent_post_id`
- `community_post` (1) ── (0..N) `community_reaction`: Mandatory FK

### 2.11 `analytics`
- `dim_date` (1) ── (0..N) `fact_job_demand`: Mandatory FK `date_id`
- `dim_organisation` (1) ── (0..N) `fact_job_demand`: Mandatory FK `dim_organisation_id`
- `dim_job_posting` (1) ── (0..N) `fact_job_demand`: Mandatory FK `dim_job_posting_id`
- `dim_date` (1) ── (0..N) `fact_application_pipeline`: Mandatory FKs `applied_date_id`, `stage_date_id`
- `dim_organisation` (1) ── (0..N) `fact_application_pipeline`: Mandatory FK
- `dim_job_posting` (1) ── (0..N) `fact_application_pipeline`: Mandatory FK
- `dim_candidate` (1) ── (0..N) `fact_application_pipeline`: Mandatory FK
- `dim_application_stage` (1) ── (0..N) `fact_application_pipeline`: Mandatory FK
- `dim_date` (1) ── (0..N) `fact_revenue_transaction`: Mandatory FK `transaction_date_id`
- `dim_organisation` (0..1) ── (0..N) `fact_revenue_transaction`: Optional FK `dim_organisation_id`

---

## 3. Cross-Module Relationships (Key Integration Boundaries)

| From (Child) | To (Parent) | Cardinality | Optionality | Purpose |
|---|---|---|---|---|
| `administration.user_account` | `master_data.language` | N:1 | Optional | User preferred UI/email language |
| `administration.user_block` | `organisation.organisation` | N:1 | Optional | Candidate blocking an entire employer/agency |
| `organisation.organisation` | `master_data.industry` | N:1 | Optional | Primary industry sector |
| `organisation.organisation_location` | `master_data.city` | N:1 | Mandatory | Office geography |
| `organisation.organisation_member` | `administration.user_account` | N:1 | Mandatory | Maps platform user to company membership |
| `profile.candidate` | `administration.user_account` | 1:1 | Mandatory | Links candidate profile to authenticated user |
| `profile.candidate_skill` | `master_data.skill` | N:1 | Mandatory | Candidate skills |
| `profile.candidate_language` | `master_data.language` | N:1 | Mandatory | Candidate spoken/written languages |
| `profile.candidate_qualification` | `master_data.qualification` | N:1 | Mandatory | Candidate degrees & certifications |
| `profile.profile_shortlist` | `organisation.organisation` | N:1 | Mandatory | Company-level saved candidate pool |
| `jobs_applications.job_posting` | `organisation.organisation` | N:1 | Mandatory | Owning employer/agency |
| `jobs_applications.job_posting` | `master_data.job_role`, `industry`, `employment_type` | N:1 | Mandatory | Standardized demand taxonomy |
| `jobs_applications.job_work_type` | `master_data.work_type` | N:1 | Mandatory | Remote/Hybrid/On-site modes |
| `jobs_applications.job_recruiter_assignment` | `organisation.organisation_member` | N:1 | Mandatory | Composite FK `(organisation_member_id, organisation_id)` enforces same-company assignment |
| `jobs_applications.application` | `profile.candidate`, `candidate_resume` | N:1 | Mandatory / Optional | Applicant & submitted resume version |
| `jobs_applications.application` | `sourcing.sourcing_request` | N:1 | Optional | Consultant-sourced application lineage |
| `gig_marketplace.gig_worker_profile` | `administration.user_account`, `profile.candidate` | 1:1 / 0..1 | Mandatory / Optional | Worker identity & optional link to FTE candidate profile |
| `gig_marketplace.gig_request` | `administration.user_account`, `organisation.organisation` | N:1 | Mandatory / Optional | Individual or corporate gig client |
| `licences.subscription_licence` | `organisation.organisation`, `subscriptions.subscription` | N:1 | Mandatory | Corporate licence bound to subscription |
| `licences.licence_seat`, `user_device`, `user_session` | `administration.user_account` | N:1 | Mandatory | Seat, device, and session ownership |
| `sourcing.sourcing_request` | `organisation.organisation`, `jobs_applications.job_posting` | N:1 | Mandatory | Mandate tied to consultant-eligible job |
| `sourcing.outreach_recipient`, `sourcing_shortlist` | `profile.candidate` | N:1 | Mandatory | Candidates targeted or shortlisted |
| `subscriptions.subscription`, `wallet`, `payment_order` | `organisation.organisation`, `administration.user_account` | N:1 | Conditional | Commercial billing & credit ownership |
| `subscriptions.profile_download_history` | `profile.candidate`, `profile.candidate_resume` | N:1 | Mandatory / Optional | Tracks recruiter profile/resume exports |
| `notifications.job_alert_preference` | `profile.candidate`, `master_data.*` | N:1 | Mandatory / Optional | Candidate job alert criteria |
| `notifications.referral_event` | `profile.candidate_referral` | N:1 | Mandatory | Referral funnel event tracking |
| `analytics.*` | Decoupled (ETL/ELT lineage via `source_*_id`) | Logical | Decoupled | Star schema has zero runtime FKs into OLTP schemas to avoid lock contention |

> **Architectural Highlight:** `analytics` purposefully stores `source_organisation_id`, `source_job_posting_id`, `source_candidate_id`, `source_application_id`, and `source_payment_order_id` as indexed lineage keys without enforcing cross-schema OLTP foreign keys. This prevents analytical ETL refreshes or OLTP archival/purges from blocking each other.
