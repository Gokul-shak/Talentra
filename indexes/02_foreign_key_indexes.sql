-- =============================================================================
-- Talentra — Foreign-key indexes
-- Location: indexes/02_foreign_key_indexes.sql
-- Purpose : Support joins, and parent updates and deletes, on foreign keys that no
--           other index starts with. Nullable keys use partial indexes.
--
-- Left out on purpose:
--   *_lookup_value_id, content_language_id  few distinct values; lookups are never deleted
--   created_by, updated_by                  not queried; accounts are erased, not deleted
-- =============================================================================

-- master_data
CREATE INDEX IF NOT EXISTS idx_industry_parent_industry_id ON master_data.industry (parent_industry_id) WHERE parent_industry_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_skill_category_parent_skill_category_id ON master_data.skill_category (parent_skill_category_id) WHERE parent_skill_category_id IS NOT NULL;

-- administration
CREATE INDEX IF NOT EXISTS idx_role_permission_permission_id ON administration.role_permission (permission_id);
CREATE INDEX IF NOT EXISTS idx_system_error_log_resolved_by_user_account_id ON administration.system_error_log (resolved_by_user_account_id) WHERE resolved_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_system_error_log_user_account_id ON administration.system_error_log (user_account_id) WHERE user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_user_account_preferred_language_id ON administration.user_account (preferred_language_id) WHERE preferred_language_id IS NOT NULL;

-- organisation
CREATE INDEX IF NOT EXISTS idx_organisation_verified_by_user_account_id ON organisation.organisation (verified_by_user_account_id) WHERE verified_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_organisation_registration_country_id ON organisation.organisation_registration (country_id);
CREATE INDEX IF NOT EXISTS idx_organisation_verification_review_reviewer_user_account_id ON organisation.organisation_verification_review (reviewer_user_account_id);

-- profile
CREATE INDEX IF NOT EXISTS idx_assessment_skill_id ON profile.assessment (skill_id) WHERE skill_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_assessment_assessment_id ON profile.candidate_assessment (assessment_id);
CREATE INDEX IF NOT EXISTS idx_candidate_contact_candidate_id ON profile.candidate_contact (candidate_id);
CREATE INDEX IF NOT EXISTS idx_candidate_course_enrolment_candidate_id ON profile.candidate_course_enrolment (candidate_id);
CREATE INDEX IF NOT EXISTS idx_candidate_course_enrolment_skill_id ON profile.candidate_course_enrolment (skill_id) WHERE skill_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_education_organisation_id ON profile.candidate_education (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_education_qualification_id ON profile.candidate_education (qualification_id);
CREATE INDEX IF NOT EXISTS idx_candidate_experience_city_id ON profile.candidate_experience (city_id) WHERE city_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_experience_employment_type_id ON profile.candidate_experience (employment_type_id);
CREATE INDEX IF NOT EXISTS idx_candidate_experience_job_role_id ON profile.candidate_experience (job_role_id) WHERE job_role_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_experience_organisation_id ON profile.candidate_experience (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_experience_work_type_id ON profile.candidate_experience (work_type_id);
CREATE INDEX IF NOT EXISTS idx_candidate_project_candidate_id ON profile.candidate_project (candidate_id);
CREATE INDEX IF NOT EXISTS idx_candidate_qualification_qualification_id ON profile.candidate_qualification (qualification_id);
CREATE INDEX IF NOT EXISTS idx_candidate_referral_referred_candidate_id ON profile.candidate_referral (referred_candidate_id) WHERE referred_candidate_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_resume_resume_template_id ON profile.candidate_resume (resume_template_id) WHERE resume_template_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_completion_snapshot_candidate_id ON profile.profile_completion_snapshot (candidate_id);
CREATE INDEX IF NOT EXISTS idx_profile_shortlist_candidate_id ON profile.profile_shortlist (candidate_id);
CREATE INDEX IF NOT EXISTS idx_profile_shortlist_created_by_user_account_id ON profile.profile_shortlist (created_by_user_account_id) WHERE created_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_view_history_viewer_organisation_id ON profile.profile_view_history (viewer_organisation_id) WHERE viewer_organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_view_history_viewer_user_account_id ON profile.profile_view_history (viewer_user_account_id);

-- jobs_applications
CREATE INDEX IF NOT EXISTS idx_application_candidate_resume_id ON jobs_applications.application (candidate_resume_id) WHERE candidate_resume_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_application_sourcing_request_id ON jobs_applications.application (sourcing_request_id) WHERE sourcing_request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_application_answer_questionnaire_question_id ON jobs_applications.application_answer (questionnaire_question_id);
CREATE INDEX IF NOT EXISTS idx_application_outcome_recorded_by_user_account_id ON jobs_applications.application_outcome (recorded_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_application_shortlist_shortlisted_by_user_account_id ON jobs_applications.application_shortlist (shortlisted_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_application_status_history_changed_by_user_account_id ON jobs_applications.application_status_history (changed_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_interview_panelist_user_account_id ON jobs_applications.interview_panelist (user_account_id);
CREATE INDEX IF NOT EXISTS idx_job_location_city_id ON jobs_applications.job_location (city_id);
CREATE INDEX IF NOT EXISTS idx_job_posting_employment_type_id ON jobs_applications.job_posting (employment_type_id);
CREATE INDEX IF NOT EXISTS idx_job_posting_hiring_manager_user_account_id ON jobs_applications.job_posting (hiring_manager_user_account_id) WHERE hiring_manager_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_posting_industry_id ON jobs_applications.job_posting (industry_id);
CREATE INDEX IF NOT EXISTS idx_job_posting_primary_city_id ON jobs_applications.job_posting (primary_city_id) WHERE primary_city_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_required_qualification_qualification_id ON jobs_applications.job_required_qualification (qualification_id);
CREATE INDEX IF NOT EXISTS idx_job_search_history_candidate_id ON jobs_applications.job_search_history (candidate_id) WHERE candidate_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_search_history_user_account_id ON jobs_applications.job_search_history (user_account_id) WHERE user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_work_type_work_type_id ON jobs_applications.job_work_type (work_type_id);
CREATE INDEX IF NOT EXISTS idx_questionnaire_job_posting_id ON jobs_applications.questionnaire (job_posting_id) WHERE job_posting_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_questionnaire_organisation_id ON jobs_applications.questionnaire (organisation_id);

-- gig_marketplace
CREATE INDEX IF NOT EXISTS idx_gig_application_gig_worker_profile_id ON gig_marketplace.gig_application (gig_worker_profile_id);
CREATE INDEX IF NOT EXISTS idx_gig_assignment_gig_request_id ON gig_marketplace.gig_assignment (gig_request_id);
CREATE INDEX IF NOT EXISTS idx_gig_earning_reference_gig_assignment_id ON gig_marketplace.gig_earning_reference (gig_assignment_id);
CREATE INDEX IF NOT EXISTS idx_gig_preference_list_gig_worker_profile_id ON gig_marketplace.gig_preference_list (gig_worker_profile_id);
CREATE INDEX IF NOT EXISTS idx_gig_rating_ratee_user_account_id ON gig_marketplace.gig_rating (ratee_user_account_id);
CREATE INDEX IF NOT EXISTS idx_gig_rating_rater_user_account_id ON gig_marketplace.gig_rating (rater_user_account_id);
CREATE INDEX IF NOT EXISTS idx_gig_request_city_id ON gig_marketplace.gig_request (city_id) WHERE city_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_gig_request_organisation_id ON gig_marketplace.gig_request (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_gig_request_requester_user_account_id ON gig_marketplace.gig_request (requester_user_account_id);
CREATE INDEX IF NOT EXISTS idx_gig_request_work_type_id ON gig_marketplace.gig_request (work_type_id);
CREATE INDEX IF NOT EXISTS idx_gig_request_skill_skill_id ON gig_marketplace.gig_request_skill (skill_id);
CREATE INDEX IF NOT EXISTS idx_gig_service_offering_skill_id ON gig_marketplace.gig_service_offering (skill_id) WHERE skill_id IS NOT NULL;

-- subscriptions
CREATE INDEX IF NOT EXISTS idx_credit_consumption_user_account_id ON subscriptions.credit_consumption (user_account_id);
CREATE INDEX IF NOT EXISTS idx_credit_consumption_wallet_id ON subscriptions.credit_consumption (wallet_id);
CREATE INDEX IF NOT EXISTS idx_invoice_organisation_id ON subscriptions.invoice (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_invoice_user_account_id ON subscriptions.invoice (user_account_id);
CREATE INDEX IF NOT EXISTS idx_payment_order_organisation_id ON subscriptions.payment_order (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_payment_order_subscription_id ON subscriptions.payment_order (subscription_id) WHERE subscription_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_download_history_candidate_resume_id ON subscriptions.profile_download_history (candidate_resume_id) WHERE candidate_resume_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_download_history_credit_consumption_id ON subscriptions.profile_download_history (credit_consumption_id) WHERE credit_consumption_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_profile_download_history_downloaded_by_user_account_id ON subscriptions.profile_download_history (downloaded_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_profile_download_history_subscription_id ON subscriptions.profile_download_history (subscription_id) WHERE subscription_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_refund_invoice_id ON subscriptions.refund (invoice_id) WHERE invoice_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_refund_payment_order_id ON subscriptions.refund (payment_order_id);
CREATE INDEX IF NOT EXISTS idx_subscription_subscription_plan_id ON subscriptions.subscription (subscription_plan_id);
CREATE INDEX IF NOT EXISTS idx_wallet_ledger_reversal_of_ledger_id ON subscriptions.wallet_ledger (reversal_of_ledger_id) WHERE reversal_of_ledger_id IS NOT NULL;

-- licences
CREATE INDEX IF NOT EXISTS idx_licence_seat_allocated_by_user_account_id ON licences.licence_seat (allocated_by_user_account_id) WHERE allocated_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_licence_seat_revoked_by_user_account_id ON licences.licence_seat (revoked_by_user_account_id) WHERE revoked_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_login_history_user_device_id ON licences.login_history (user_device_id) WHERE user_device_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_login_history_user_session_id ON licences.login_history (user_session_id) WHERE user_session_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_session_revocation_event_revoked_by_user_account_id ON licences.session_revocation_event (revoked_by_user_account_id) WHERE revoked_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_session_revocation_event_user_session_id ON licences.session_revocation_event (user_session_id);
CREATE INDEX IF NOT EXISTS idx_subscription_licence_subscription_id ON licences.subscription_licence (subscription_id);
CREATE INDEX IF NOT EXISTS idx_user_device_subscription_licence_id ON licences.user_device (subscription_licence_id) WHERE subscription_licence_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_user_session_licence_seat_id ON licences.user_session (licence_seat_id) WHERE licence_seat_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_user_session_revoked_by_user_account_id ON licences.user_session (revoked_by_user_account_id) WHERE revoked_by_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_user_session_user_device_id ON licences.user_session (user_device_id) WHERE user_device_id IS NOT NULL;

-- sourcing
CREATE INDEX IF NOT EXISTS idx_consultant_openness_consultant_organisation_id ON sourcing.consultant_openness (consultant_organisation_id) WHERE consultant_organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_outreach_batch_created_by_user_account_id ON sourcing.outreach_batch (created_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_outreach_batch_job_posting_id ON sourcing.outreach_batch (job_posting_id) WHERE job_posting_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_outreach_batch_sourcing_request_id ON sourcing.outreach_batch (sourcing_request_id) WHERE sourcing_request_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_outreach_recipient_recipient_user_account_id ON sourcing.outreach_recipient (recipient_user_account_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_request_consultant_organisation_id ON sourcing.sourcing_request (consultant_organisation_id) WHERE consultant_organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_sourcing_request_organisation_id ON sourcing.sourcing_request (organisation_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_request_requested_by_user_account_id ON sourcing.sourcing_request (requested_by_user_account_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_request_response_consultant_user_account_id ON sourcing.sourcing_request_response (consultant_user_account_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_shortlist_candidate_id ON sourcing.sourcing_shortlist (candidate_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_shortlist_submitted_by_user_account_id ON sourcing.sourcing_shortlist (submitted_by_user_account_id);

-- notifications
CREATE INDEX IF NOT EXISTS idx_community_post_author_user_account_id ON notifications.community_post (author_user_account_id);
CREATE INDEX IF NOT EXISTS idx_community_reaction_user_account_id ON notifications.community_reaction (user_account_id);
CREATE INDEX IF NOT EXISTS idx_job_alert_preference_city_id ON notifications.job_alert_preference (city_id) WHERE city_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_alert_preference_employment_type_id ON notifications.job_alert_preference (employment_type_id) WHERE employment_type_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_alert_preference_job_role_id ON notifications.job_alert_preference (job_role_id) WHERE job_role_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_job_alert_preference_work_type_id ON notifications.job_alert_preference (work_type_id) WHERE work_type_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_support_ticket_assigned_admin_user_account_id ON notifications.support_ticket (assigned_admin_user_account_id) WHERE assigned_admin_user_account_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_support_ticket_organisation_id ON notifications.support_ticket (organisation_id) WHERE organisation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_support_ticket_reporter_user_account_id ON notifications.support_ticket (reporter_user_account_id);
CREATE INDEX IF NOT EXISTS idx_user_privacy_setting_preferred_ui_language_id ON notifications.user_privacy_setting (preferred_ui_language_id) WHERE preferred_ui_language_id IS NOT NULL;

-- analytics
CREATE INDEX IF NOT EXISTS idx_fact_application_pipeline_applied_date_id ON analytics.fact_application_pipeline (applied_date_id);
CREATE INDEX IF NOT EXISTS idx_fact_application_pipeline_dim_application_stage_id ON analytics.fact_application_pipeline (dim_application_stage_id);
CREATE INDEX IF NOT EXISTS idx_fact_application_pipeline_dim_candidate_id ON analytics.fact_application_pipeline (dim_candidate_id);
CREATE INDEX IF NOT EXISTS idx_fact_application_pipeline_dim_job_posting_id ON analytics.fact_application_pipeline (dim_job_posting_id);
CREATE INDEX IF NOT EXISTS idx_fact_job_demand_dim_job_posting_id ON analytics.fact_job_demand (dim_job_posting_id);
CREATE INDEX IF NOT EXISTS idx_fact_revenue_transaction_dim_organisation_id ON analytics.fact_revenue_transaction (dim_organisation_id) WHERE dim_organisation_id IS NOT NULL;
