-- =============================================================================
-- Module 5: jobs_applications — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_job_posting_org_ref ON jobs_applications.job_posting (organisation_id, reference_code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_job_rec_assign_active ON jobs_applications.job_recruiter_assignment (job_posting_id, organisation_member_id) WHERE is_active = TRUE;
CREATE UNIQUE INDEX IF NOT EXISTS uq_quest_q_sort_order ON jobs_applications.questionnaire_question (questionnaire_id, sort_order) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_application_job_cand ON jobs_applications.application (job_posting_id, candidate_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_interview_app_round ON jobs_applications.interview (application_id, round_number) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_job_offer_app_ver ON jobs_applications.job_offer (application_id, offer_version) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_job_posting_org_status ON jobs_applications.job_posting (organisation_id, publishing_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_public_feed ON jobs_applications.job_posting (published_at DESC NULLS LAST, created_at DESC, id DESC) INCLUDE (organisation_id, publishing_status_lookup_value_id, application_deadline) WHERE deleted_at IS NULL AND closed_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_posting_role_ind ON jobs_applications.job_posting (job_role_id, industry_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_posting_consultant ON jobs_applications.job_posting (is_open_to_consultants, publishing_status_lookup_value_id) WHERE deleted_at IS NULL AND is_open_to_consultants = TRUE;
CREATE INDEX IF NOT EXISTS idx_job_posting_title_trgm ON jobs_applications.job_posting USING gin (title gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_req_skill_skill_id ON jobs_applications.job_required_skill (skill_id);
CREATE INDEX IF NOT EXISTS idx_job_rec_assign_member ON jobs_applications.job_recruiter_assignment (organisation_member_id) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_application_cand_time ON jobs_applications.application (candidate_id, applied_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_application_job_status ON jobs_applications.application (job_posting_id, current_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_app_st_hist_app_time ON jobs_applications.application_status_history (application_id, changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_interview_schedule ON jobs_applications.interview (scheduled_start_at, interview_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_search_filters_gin ON jobs_applications.job_search_history USING gin (filters_json);
