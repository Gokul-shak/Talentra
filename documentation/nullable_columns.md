# Talentra — Nullable Columns

Docket rule group 5: every nullable column needs a written reason. The last column says
what an empty value means. Zero, `NA` and empty text are never used for "missing".

These columns appear in most tables and are not repeated below:

| Column | An empty value means |
|---|---|
| `created_by`, `updated_by` | Written by the system, a bulk load, or before sign-in |
| `deleted_at` | Not deleted |


## `master_data`

| Table | Column | An empty value means |
|---|---|---|
| `city` | `latitude` | Coordinates not known |
| `city` | `longitude` | Coordinates not known |
| `city` | `timezone_name` | Not known for every city |
| `country` | `iso_numeric` | Not assigned to every territory |
| `country` | `phone_dial_code` | Not assigned to every territory |
| `country` | `default_currency_code` | Not known |
| `employment_type` | `description` | Optional explanation; the name is enough |
| `industry` | `parent_industry_id` | Top-level industry |
| `industry` | `description` | Optional explanation; the name is enough |
| `job_role` | `description` | Optional explanation; the name is enough |
| `language` | `native_name` | Not recorded for every language |
| `lookup_type` | `description` | Optional explanation; the name is enough |
| `lookup_value` | `description` | Optional explanation; the name is enough |
| `lookup_value_translation` | `translated_description` | The base row has no description, or it is untranslated |
| `qualification` | `level_lookup_value_id` | Not classified |
| `qualification` | `description` | Optional explanation; the name is enough |
| `skill` | `skill_category_id` | Not yet categorised |
| `skill` | `description` | Optional explanation; the name is enough |
| `skill_category` | `parent_skill_category_id` | Top-level category |
| `skill_category` | `description` | Optional explanation; the name is enough |
| `state` | `state_code` | Not every country codes its states |
| `ui_translation_key` | `description` | Optional explanation; the name is enough |
| `work_type` | `description` | Optional explanation; the name is enough |

## `administration`

| Table | Column | An empty value means |
|---|---|---|
| `audit_log` | `actor_user_account_id` | System action, or no signed-in user |
| `audit_log` | `target_record_id` | The refused action created no record |
| `audit_log` | `before_snapshot` | Nothing existed before (insert) |
| `audit_log` | `after_snapshot` | Nothing exists after (delete) |
| `audit_log` | `reason` | The action explains itself |
| `audit_log` | `correlation_id` | The caller supplied none |
| `audit_log` | `ip_address_hash` | Address not available, or erased |
| `consent_record` | `withdrawn_at` | Consent still stands |
| `consent_record` | `ip_address_hash` | Address not available, or erased |
| `permission` | `description` | Optional explanation; the name is enough |
| `role` | `description` | Optional explanation; the name is enough |
| `system_error_log` | `user_account_id` | No signed-in user |
| `system_error_log` | `stack_trace` | The error has none |
| `system_error_log` | `request_context` | No request was involved, or erased |
| `system_error_log` | `correlation_id` | The caller supplied none |
| `system_error_log` | `resolved_at` | Still open |
| `system_error_log` | `resolved_by_user_account_id` | Still open |
| `user_account` | `phone_e164` | The user gave none |
| `user_account` | `preferred_language_id` | No preference; the default language applies |
| `user_account` | `last_login_at` | Never logged in |
| `user_block` | `blocked_user_account_id` | The block is on an organisation |
| `user_block` | `blocked_organisation_id` | The block is on a user |
| `user_block` | `reason` | Optional; the person need not give one |
| `user_block` | `expires_at` | Does not expire |
| `user_credential` | `password_hash` | Signs in through an identity provider |
| `user_credential` | `password_algo` | Signs in through an identity provider |
| `user_credential` | `password_updated_at` | Signs in through an identity provider |
| `user_credential` | `external_idp_provider` | Signs in with a password |
| `user_credential` | `external_idp_subject_ref` | Signs in with a password |
| `user_credential` | `locked_until` | Not locked |
| `user_role` | `expires_at` | Does not expire |

## `organisation`

| Table | Column | An empty value means |
|---|---|---|
| `organisation` | `parent_organisation_id` | Not a subsidiary |
| `organisation` | `industry_id` | Not tied to one industry |
| `organisation` | `company_size_lookup_value_id` | Not disclosed |
| `organisation` | `website_url` | Has none, or not given |
| `organisation` | `founded_year` | Not known |
| `organisation` | `summary` | Optional text |
| `organisation` | `verified_at` | Not verified yet |
| `organisation` | `verified_by_user_account_id` | Not verified yet |
| `organisation_location` | `address_line_2` | Not needed |
| `organisation_location` | `postal_code` | Not used in every country |
| `organisation_member` | `unassigned_at` | Still assigned |
| `organisation_registration` | `issued_date` | Not known |
| `organisation_registration` | `expiry_date` | Does not expire, or not known |
| `organisation_registration` | `verified_at` | Not verified yet |
| `organisation_verification_review` | `previous_status_lookup_value_id` | First review |
| `organisation_verification_review` | `review_notes` | Optional |

## `profile`

| Table | Column | An empty value means |
|---|---|---|
| `assessment` | `skill_id` | Not tied to one skill |
| `assessment` | `passing_score` | The assessment has no pass mark |
| `candidate` | `middle_name` | Many people have none |
| `candidate` | `headline` | Not written, or erased |
| `candidate` | `bio` | Optional; the person may not write one |
| `candidate` | `date_of_birth` | Not disclosed, or erased |
| `candidate` | `gender_lookup_value_id` | Not disclosed, or erased |
| `candidate` | `current_city_id` | Not given, or erased |
| `candidate` | `preferred_work_type_id` | No preference |
| `candidate` | `current_salary_amount` | Not disclosed; never stored as 0 |
| `candidate` | `current_salary_currency` | Set only with an amount |
| `candidate` | `expected_salary_amount` | Not disclosed; never stored as 0 |
| `candidate` | `expected_salary_currency` | Set only with an amount |
| `candidate` | `notice_period_days` | Not given; 0 means available now |
| `candidate` | `deletion_requested_at` | No deletion requested |
| `candidate` | `scheduled_purge_at` | No deletion scheduled, or already erased |
| `candidate` | `content_language_id` | Language not known |
| `candidate_activity_history` | `entity_type` | The activity concerns no other record |
| `candidate_activity_history` | `entity_id` | The activity concerns no other record |
| `candidate_activity_history` | `metadata` | No extra data |
| `candidate_assessment` | `score_obtained` | Not graded yet; never stored as 0 |
| `candidate_assessment` | `percentile` | Provider gives none |
| `candidate_assessment` | `expires_at` | The result does not expire |
| `candidate_assessment` | `certificate_ref` | No certificate issued |
| `candidate_bookmark` | `notes` | Optional comment |
| `candidate_course_enrolment` | `external_course_ref` | Provider gives none |
| `candidate_course_enrolment` | `skill_id` | Not tied to one skill |
| `candidate_course_enrolment` | `completed_at` | Not completed |
| `candidate_education` | `organisation_id` | Personal record, or no organisation involved |
| `candidate_education` | `field_of_study` | General course |
| `candidate_education` | `end_date` | Still in progress, or not known |
| `candidate_education` | `grade_value` | Not disclosed or not graded |
| `candidate_education` | `grade_scale_lookup_value_id` | No grade given |
| `candidate_education` | `description` | Optional explanation; the name is enough |
| `candidate_experience` | `organisation_id` | Personal record, or no organisation involved |
| `candidate_experience` | `job_role_id` | Any role, or not matched to a listed role |
| `candidate_experience` | `city_id` | No fixed place, or not given |
| `candidate_experience` | `end_date` | Still in progress, or not known |
| `candidate_experience` | `description` | Optional explanation; the name is enough |
| `candidate_project` | `role_name` | Not given |
| `candidate_project` | `project_url` | Has none |
| `candidate_project` | `start_date` | Not known |
| `candidate_project` | `end_date` | Still in progress, or not known |
| `candidate_project` | `summary` | Optional text |
| `candidate_qualification` | `credential_ref` | Issuer gives none |
| `candidate_qualification` | `obtained_date` | Not known |
| `candidate_qualification` | `expiry_date` | Does not expire, or not known |
| `candidate_referral` | `referred_candidate_id` | Has not registered yet |
| `candidate_referral` | `converted_at` | Has not registered yet |
| `candidate_resume` | `resume_template_id` | Uploaded file, or template deleted |
| `candidate_resume` | `parsed_summary` | Not parsed, or erased |
| `candidate_resume` | `content_language_id` | Language not known |
| `candidate_skill` | `years_of_experience` | Not given; 0 means none |
| `candidate_skill` | `last_used_year` | Not given |
| `profile_shortlist` | `created_by_user_account_id` | The creator's account was removed |
| `profile_shortlist` | `notes` | Optional comment |
| `profile_view_history` | `viewer_organisation_id` | Viewed as an individual |
| `resume_template` | `description` | Optional explanation; the name is enough |
| `resume_template` | `preview_image_url` | Has none |

## `jobs_applications`

| Table | Column | An empty value means |
|---|---|---|
| `application` | `candidate_resume_id` | No resume attached, or it was deleted |
| `application` | `sourcing_request_id` | Not sourced by a consultant |
| `application` | `cover_note` | Optional text, or erased |
| `application` | `expected_salary_amount` | Not disclosed; never stored as 0 |
| `application` | `expected_salary_currency` | Set only with an amount |
| `application_answer` | `answer_text` | Answered with options (answer_json) |
| `application_answer` | `answer_json` | Answered with text (answer_text) |
| `application_outcome` | `outcome_reason_lookup_value_id` | No reason given |
| `application_outcome` | `actual_joining_date` | Has not joined |
| `application_outcome` | `detailed_notes` | Optional text, or erased |
| `application_shortlist` | `rank_order` | Not ranked |
| `application_shortlist` | `notes` | Optional comment |
| `application_status_history` | `from_status_lookup_value_id` | First status |
| `application_status_history` | `change_reason` | Optional |
| `interview` | `meeting_link_or_location` | Not arranged yet |
| `interview` | `feedback_summary` | Not given yet, or erased |
| `interview` | `rating_score` | Not rated yet; never stored as 0 |
| `interview` | `recommendation_lookup_value_id` | Not given yet |
| `interview_panelist` | `feedback_notes` | Not given yet, or erased |
| `interview_panelist` | `score` | Not scored yet; never stored as 0 |
| `interview_panelist` | `submitted_at` | Not submitted yet |
| `job_offer` | `variable_pay_amount` | No variable pay offered |
| `job_offer` | `offered_joining_date` | Not agreed yet |
| `job_offer` | `offer_expiry_at` | Does not expire |
| `job_offer` | `issued_at` | Not issued yet |
| `job_offer` | `responded_at` | No response yet |
| `job_offer` | `decline_reason` | Not declined, or no reason given |
| `job_posting` | `hiring_manager_user_account_id` | Not assigned |
| `job_posting` | `primary_city_id` | Remote, or no fixed place |
| `job_posting` | `summary` | Optional text |
| `job_posting` | `responsibilities` | Optional; the description is required |
| `job_posting` | `max_experience_months` | No upper limit |
| `job_posting` | `min_salary_amount` | Not disclosed; never stored as 0 |
| `job_posting` | `max_salary_amount` | Not disclosed; never stored as 0 |
| `job_posting` | `salary_currency` | Set only with an amount |
| `job_posting` | `salary_period_lookup_value_id` | Salary not disclosed |
| `job_posting` | `published_at` | Not published yet |
| `job_posting` | `application_deadline` | No deadline |
| `job_posting` | `closed_at` | Still open |
| `job_posting` | `content_language_id` | Language not known |
| `job_recruiter_assignment` | `unassigned_at` | Still assigned |
| `job_required_skill` | `min_proficiency_lookup_value_id` | Any level |
| `job_required_skill` | `min_years_experience` | No minimum |
| `job_search_history` | `user_account_id` | Guest search |
| `job_search_history` | `candidate_id` | Guest, or not a candidate |
| `job_search_history` | `search_query` | Searched by filters only |
| `job_search_history` | `filters_json` | Searched by text only |
| `questionnaire` | `job_posting_id` | Not tied to one job |
| `questionnaire` | `description` | Optional explanation; the name is enough |
| `questionnaire_question` | `options_json` | Question has no options |

## `gig_marketplace`

| Table | Column | An empty value means |
|---|---|---|
| `gig_application` | `proposal_note` | Optional text, or erased |
| `gig_assignment` | `external_fulfilment_provider` | Not handed off yet |
| `gig_assignment` | `external_fulfilment_ref` | Not handed off yet |
| `gig_assignment` | `external_handoff_at` | Not handed off yet |
| `gig_assignment` | `completed_at` | Not completed |
| `gig_earning_reference` | `reconciled_at` | Not reconciled |
| `gig_preference_list` | `reason` | Optional; the person need not give one |
| `gig_rating` | `review_comment` | Optional; the score is required |
| `gig_request` | `organisation_id` | Personal record, or no organisation involved |
| `gig_request` | `city_id` | No fixed place, or not given |
| `gig_request` | `budget_min_amount` | Not disclosed; never stored as 0 |
| `gig_request` | `budget_max_amount` | Not disclosed; never stored as 0 |
| `gig_request` | `content_language_id` | Language not known |
| `gig_service_offering` | `skill_id` | Not tied to one skill |
| `gig_service_offering` | `description` | Optional explanation; the name is enough |
| `gig_service_offering` | `estimated_duration_hours` | Not known |
| `gig_worker_availability` | `notes` | Optional comment |
| `gig_worker_profile` | `candidate_id` | No candidate profile |
| `gig_worker_profile` | `bio` | Optional; the person may not write one |
| `gig_worker_profile` | `base_city_id` | Not given, or erased |
| `gig_worker_profile` | `default_hourly_rate` | Not disclosed; never stored as 0 |
| `gig_worker_profile` | `currency_code` | Set only with a rate |

## `subscriptions`

| Table | Column | An empty value means |
|---|---|---|
| `invoice` | `organisation_id` | Personal record, or no organisation involved |
| `invoice` | `due_at` | Paid at issue |
| `invoice` | `billing_address_summary` | Not required for this buyer |
| `payment_order` | `subscription_id` | Not part of a subscription |
| `payment_order` | `organisation_id` | Personal record, or no organisation involved |
| `payment_order` | `external_gateway_order_ref` | Gateway not called yet |
| `payment_order` | `external_gateway_payment_ref` | Not paid yet |
| `payment_order` | `paid_at` | Not paid yet |
| `plan_entitlement` | `quota_limit` | Unlimited (is_unlimited) |
| `plan_entitlement` | `credit_grant_amount` | The plan grants no credits |
| `profile_download_history` | `candidate_resume_id` | No resume attached, or it was deleted |
| `profile_download_history` | `organisation_id` | Personal record, or no organisation involved |
| `profile_download_history` | `subscription_id` | Not part of a subscription |
| `profile_download_history` | `credit_consumption_id` | No credits charged |
| `refund` | `invoice_id` | No invoice was issued |
| `refund` | `external_gateway_refund_ref` | Not processed yet |
| `refund` | `reason` | Optional; the person need not give one |
| `refund` | `processed_at` | Not processed yet |
| `subscription` | `organisation_id` | Personal record, or no organisation involved |
| `subscription` | `user_account_id` | See owner rule: exactly one owner is set |
| `subscription` | `cancelled_at` | Not cancelled |
| `subscription` | `cancellation_reason` | Not cancelled, or no reason given |
| `subscription_period` | `cancelled_at` | Not cancelled |
| `subscription_plan` | `description` | Optional explanation; the name is enough |
| `wallet` | `organisation_id` | Personal record, or no organisation involved |
| `wallet` | `user_account_id` | See owner rule: exactly one owner is set |
| `wallet_ledger` | `reference_type` | Not caused by another record |
| `wallet_ledger` | `reference_id` | Not caused by another record |
| `wallet_ledger` | `reversal_of_ledger_id` | Not a correction |
| `wallet_ledger` | `description` | Optional explanation; the name is enough |

## `licences`

| Table | Column | An empty value means |
|---|---|---|
| `licence_seat` | `allocated_by_user_account_id` | Allocated by the system |
| `licence_seat` | `revoked_at` | Not revoked |
| `licence_seat` | `revoked_by_user_account_id` | Not revoked, or revoked by the system |
| `login_history` | `user_account_id` | The email matched no account |
| `login_history` | `user_device_id` | Device not recognised |
| `login_history` | `user_session_id` | The login failed |
| `login_history` | `ip_address_hash` | Address not available, or erased |
| `login_history` | `user_agent` | Not sent, or erased |
| `session_revocation_event` | `revoked_by_user_account_id` | Not revoked, or revoked by the system |
| `session_revocation_event` | `notes` | Optional comment |
| `user_device` | `subscription_licence_id` | Personal use without a licence |
| `user_device` | `os_family` | Not detected |
| `user_device` | `last_seen_at` | Not seen since registration |
| `user_device` | `revoked_at` | Not revoked |
| `user_session` | `subscription_licence_id` | Personal use without a licence |
| `user_session` | `licence_seat_id` | Personal use without a licence |
| `user_session` | `user_device_id` | Device not recognised |
| `user_session` | `revoked_at` | Not revoked |
| `user_session` | `revoked_by_user_account_id` | Not revoked, or revoked by the system |
| `user_session` | `revocation_reason_lookup_value_id` | Not revoked, or no reason given |
| `user_session` | `ip_address_hash` | Address not available, or erased |
| `user_session` | `user_agent` | Not sent, or erased |

## `sourcing`

| Table | Column | An empty value means |
|---|---|---|
| `consultant_openness` | `consultant_organisation_id` | Independent consultant |
| `consultant_openness` | `preferred_industries_json` | No preference |
| `consultant_openness` | `max_active_mandates` | No limit stated |
| `consultant_openness` | `notes` | Optional comment |
| `outreach_batch` | `job_posting_id` | Not tied to one job |
| `outreach_batch` | `sourcing_request_id` | Not sourced by a consultant |
| `outreach_batch` | `scheduled_at` | Sent at once, or not scheduled |
| `outreach_batch` | `dispatched_at` | Not sent yet |
| `outreach_recipient` | `sent_at` | Not sent yet |
| `outreach_recipient` | `opened_at` | Not opened |
| `outreach_recipient` | `responded_at` | No response yet |
| `outreach_recipient` | `failure_reason` | Did not fail |
| `sourcing_request` | `consultant_user_account_id` | Open request, not yet taken |
| `sourcing_request` | `consultant_organisation_id` | Independent consultant |
| `sourcing_request` | `commission_terms_summary` | Not agreed yet |
| `sourcing_request` | `target_submission_count` | No target |
| `sourcing_request` | `expires_at` | No closing date |
| `sourcing_request` | `responded_at` | No response yet |
| `sourcing_request` | `decline_reason` | Not declined, or no reason given |
| `sourcing_request_response` | `response_notes` | Optional |
| `sourcing_request_response` | `responded_at` | No response yet |
| `sourcing_shortlist` | `consultant_notes` | Optional text, or erased |

## `notifications`

| Table | Column | An empty value means |
|---|---|---|
| `community_post` | `parent_post_id` | Top-level post |
| `community_post` | `title` | Replies have none |
| `community_post` | `industry_id` | Not tied to one industry |
| `community_post` | `published_at` | Not published yet |
| `community_post` | `content_language_id` | Language not known |
| `job_alert_preference` | `job_role_id` | Any role, or not matched to a listed role |
| `job_alert_preference` | `city_id` | No fixed place, or not given |
| `job_alert_preference` | `work_type_id` | Any |
| `job_alert_preference` | `employment_type_id` | Any |
| `job_alert_preference` | `keywords` | No keywords |
| `job_alert_preference` | `min_salary_amount` | Not disclosed; never stored as 0 |
| `job_alert_preference` | `salary_currency` | Set only with an amount |
| `job_alert_preference` | `last_sent_at` | Never sent |
| `notification_delivery` | `payload_json` | No extra data |
| `notification_delivery` | `external_provider_msg_ref` | In-app, or not sent yet |
| `notification_delivery` | `sent_at` | Not sent yet |
| `notification_delivery` | `read_at` | Not read |
| `notification_delivery` | `failure_reason` | Did not fail |
| `referral_event` | `event_metadata` | No extra data |
| `support_ticket` | `organisation_id` | Personal record, or no organisation involved |
| `support_ticket` | `assigned_admin_user_account_id` | Not assigned yet |
| `support_ticket` | `resolution_summary` | Not resolved, or erased |
| `support_ticket` | `resolved_at` | Still open |
| `support_ticket` | `content_language_id` | Language not known |
| `user_notification_preference` | `digest_frequency_lookup_value_id` | Channel default applies |
| `user_privacy_setting` | `preferred_ui_language_id` | No preference; the default language applies |

## `analytics`

| Table | Column | An empty value means |
|---|---|---|
| `dim_candidate` | `country_name` | Not known in the source |
| `dim_candidate` | `city_name` | Not known in the source |
| `dim_candidate` | `highest_qualification_name` | None recorded |
| `dim_job_posting` | `primary_work_type_name` | None recorded |
| `dim_job_posting` | `min_salary_amount` | Not disclosed; never stored as 0 |
| `dim_job_posting` | `max_salary_amount` | Not disclosed; never stored as 0 |
| `dim_job_posting` | `salary_currency` | Set only with an amount |
| `dim_organisation` | `industry_name` | Not known in the source |
| `dim_organisation` | `company_size_code` | Not known in the source |
| `dim_organisation` | `country_name` | Not known in the source |
| `dim_organisation` | `city_name` | Not known in the source |
| `fact_application_pipeline` | `offered_salary_amount` | No offer at this stage |
| `fact_application_pipeline` | `salary_currency` | Set only with an amount |
| `fact_job_demand` | `avg_time_to_hire_days` | Nobody hired yet, so there is no average |
| `fact_revenue_transaction` | `dim_organisation_id` | The buyer is an individual |
