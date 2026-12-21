-- =============================================================================
-- Module 4: profile — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_candidate_user_account_id ON profile.candidate (user_account_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_resume_template_code ON profile.resume_template (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_cand_resume_version ON profile.candidate_resume (candidate_id, version_number) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_cand_resume_single_default ON profile.candidate_resume (candidate_id) WHERE is_default = TRUE AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_assessment_code ON profile.assessment (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_cand_bookmark_target ON profile.candidate_bookmark (candidate_id, target_entity_type, target_entity_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_prof_shortlist_org_cand ON profile.profile_shortlist (organisation_id, candidate_id, shortlist_name) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_candidate_city_open ON profile.candidate (current_city_id, is_open_to_work) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_headline_trgm ON profile.candidate USING gin (headline gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_candidate_purge_due ON profile.candidate (scheduled_purge_at) WHERE scheduled_purge_at IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_cand_edu_cand_id ON profile.candidate_education (candidate_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_cand_exp_cand_id ON profile.candidate_experience (candidate_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_cand_skill_skill_id ON profile.candidate_skill (skill_id, proficiency_lookup_value_id);
CREATE INDEX IF NOT EXISTS idx_cand_skill_skill_candidate ON profile.candidate_skill (skill_id, candidate_id);
CREATE INDEX IF NOT EXISTS idx_cand_lang_lang_id ON profile.candidate_language (language_id);
CREATE INDEX IF NOT EXISTS idx_cand_assess_cand ON profile.candidate_assessment (candidate_id, assessment_id);
CREATE INDEX IF NOT EXISTS idx_prof_view_cand_time ON profile.profile_view_history (candidate_id, viewed_at DESC);
CREATE INDEX IF NOT EXISTS idx_cand_act_cand_time ON profile.candidate_activity_history (candidate_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_cand_ref_referrer ON profile.candidate_referral (referrer_user_account_id);

-- Active discoverable candidate view (excludes soft-deleted and deletion-requested profiles)
CREATE OR REPLACE VIEW profile.v_active_candidate AS
SELECT
    c.id,
    c.user_account_id,
    c.first_name,
    c.last_name,
    c.headline,
    c.current_city_id,
    c.preferred_work_type_id,
    c.total_experience_months,
    c.expected_salary_amount,
    c.expected_salary_currency,
    c.notice_period_days,
    c.availability_status_lookup_value_id,
    c.is_open_to_work,
    c.profile_visibility_lookup_value_id,
    c.profile_completion_score,
    c.last_active_at
FROM profile.candidate c
WHERE c.deleted_at IS NULL
  AND c.deletion_requested_at IS NULL;
