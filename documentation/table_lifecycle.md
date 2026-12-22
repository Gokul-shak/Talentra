# Talentra — Table Lifecycle

Docket rule group 4: each table is soft-deleted or hard-deleted, with the rule stated.

## Soft-deleted (53 tables)

Setting `deleted_at` hides the row; queries and unique indexes filter on it.

| Schema | Tables |
|---|---|
| `master_data` | `city`, `country`, `employment_type`, `industry`, `job_role`, `language`, `lookup_type`, `lookup_value`, `qualification`, `skill`, `skill_category`, `state`, `work_type` |
| `administration` | `permission`, `role`, `user_account`, `user_block` |
| `organisation` | `organisation`, `organisation_location`, `organisation_registration` |
| `profile` | `assessment`, `candidate`, `candidate_bookmark`, `candidate_contact`, `candidate_course_enrolment`, `candidate_education`, `candidate_experience`, `candidate_project`, `candidate_resume`, `profile_shortlist`, `resume_template` |
| `jobs_applications` | `application`, `interview`, `job_offer`, `job_posting`, `questionnaire`, `questionnaire_question` |
| `gig_marketplace` | `gig_application`, `gig_assignment`, `gig_request`, `gig_service_offering`, `gig_worker_profile` |
| `subscriptions` | `subscription`, `subscription_plan`, `wallet` |
| `licences` | `subscription_licence` |
| `sourcing` | `outreach_batch`, `sourcing_request`, `sourcing_shortlist` |
| `notifications` | `community_post`, `faq_entry`, `job_alert_preference`, `support_ticket` |

## No `deleted_at` (65 tables)

| Rule | Tables |
|---|---|
| Append-only: no update or delete | `administration.audit_log`, `jobs_applications.application_status_history`, `licences.login_history`, `subscriptions.wallet_ledger`, `profile.profile_view_history`, `subscriptions.profile_download_history` |
| Kept as a financial record; corrected by status or a new entry | `subscriptions.payment_order`, `subscriptions.invoice`, `subscriptions.refund`, `subscriptions.subscription_period`, `subscriptions.credit_consumption`, `gig_marketplace.gig_earning_reference` |
| Kept as evidence; closed by a date or status column | `administration.consent_record`, `organisation.organisation_member`, `organisation.organisation_verification_review`, `licences.licence_seat`, `licences.user_device`, `licences.user_session`, `licences.session_revocation_event`, `jobs_applications.job_recruiter_assignment`, `sourcing.sourcing_request_response` |
| Hard-deleted by `fn_run_retention` after 90 days | `administration.system_error_log`, `notifications.notification_delivery` |
| Hard-deleted when the candidate is erased | `profile.candidate_activity_history`, `profile.candidate_assessment`, `profile.candidate_language`, `profile.candidate_qualification`, `profile.candidate_skill`, `profile.profile_completion_snapshot`, `jobs_applications.job_search_history`, `jobs_applications.application_answer` |
| Kept without personal text when the candidate is erased | `jobs_applications.application_outcome`, `jobs_applications.application_shortlist`, `jobs_applications.interview_panelist`, `profile.candidate_referral`, `notifications.referral_event`, `sourcing.outreach_recipient`, `gig_marketplace.gig_rating` |
| Hard-deleted when the account is erased | `administration.user_credential` |
| Hard-deleted link or setting: removing the row is the change | `administration.role_permission`, `administration.user_role`, `gig_marketplace.gig_request_skill`, `gig_marketplace.gig_preference_list`, `gig_marketplace.gig_worker_availability`, `jobs_applications.job_location`, `jobs_applications.job_required_qualification`, `jobs_applications.job_required_skill`, `jobs_applications.job_work_type`, `master_data.job_role_industry`, `master_data.lookup_value_translation`, `master_data.ui_translation`, `master_data.ui_translation_key`, `notifications.community_reaction`, `notifications.user_notification_preference`, `notifications.user_privacy_setting`, `sourcing.consultant_openness`, `subscriptions.plan_entitlement` |
| Rebuilt from source data; holds no names or contact details | `analytics.dim_application_stage`, `analytics.dim_candidate`, `analytics.dim_date`, `analytics.dim_job_posting`, `analytics.dim_organisation`, `analytics.fact_application_pipeline`, `analytics.fact_job_demand`, `analytics.fact_revenue_transaction` |

## Candidate data

`database/candidate_lifecycle.sql` implements these rules. Nothing runs until
`administration.fn_run_retention` is scheduled, because the periods are not yet approved.

| Event | What happens |
|---|---|
| Deletion requested by the candidate | Profile hidden from `v_active_candidate`, sessions revoked, erasure due in 30 days. Clearing both dates cancels it. |
| No activity for 24 months | Erasure due in 30 days; the application must notify the candidate |
| Erasure due | Contact, history and credentials deleted; name, email and free text overwritten; applications kept without personal text; resume file keys returned for deletion |
| Copy of data requested | `profile.fn_export_candidate` returns it as JSON |

Kept after erasure: invoices and ledger (tax law), consent, login history (with the attempted
email) and the redacted audit trail. Users who still belong to an organisation must leave it first.
