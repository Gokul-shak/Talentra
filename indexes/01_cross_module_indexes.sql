-- =============================================================================
-- Talentra — Cross-Module Composite & Performance Indexes
-- Location: indexes/01_cross_module_indexes.sql
-- Purpose : Optimise multi-table operational and visibility queries.
-- =============================================================================

-- Active candidate discovery excluding deletion-requested records
CREATE INDEX IF NOT EXISTS idx_cand_discoverable_open
    ON profile.candidate (preferred_work_type_id, current_city_id, total_experience_months)
    WHERE deleted_at IS NULL
      AND deletion_requested_at IS NULL
      AND is_open_to_work = TRUE;

-- Active published jobs open to consultants
CREATE INDEX IF NOT EXISTS idx_job_consultant_marketplace
    ON jobs_applications.job_posting (organisation_id, industry_id, published_at DESC)
    WHERE deleted_at IS NULL
      AND is_open_to_consultants = TRUE;

-- Fast lookup of active user blocks during candidate search and outreach
CREATE INDEX IF NOT EXISTS idx_user_block_active_lookup
    ON administration.user_block (blocker_user_account_id, blocked_user_account_id, blocked_organisation_id)
    WHERE is_active = TRUE AND deleted_at IS NULL;

-- Fast lookup for active licence seats and concurrent session checks
CREATE INDEX IF NOT EXISTS idx_user_sess_licence_active
    ON licences.user_session (subscription_licence_id, user_account_id, expires_at)
    WHERE is_active = TRUE AND revoked_at IS NULL;
