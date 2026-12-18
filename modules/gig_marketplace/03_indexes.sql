-- =============================================================================
-- Module 6: gig_marketplace — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_gig_worker_user ON gig_marketplace.gig_worker_profile (user_account_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_gig_worker_cand ON gig_marketplace.gig_worker_profile (candidate_id) WHERE candidate_id IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_gig_app_req_worker ON gig_marketplace.gig_application (gig_request_id, gig_worker_profile_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_gig_assign_app ON gig_marketplace.gig_assignment (gig_application_id) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_gig_worker_city_active ON gig_marketplace.gig_worker_profile (base_city_id, is_active) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_gig_svc_worker ON gig_marketplace.gig_service_offering (gig_worker_profile_id) WHERE deleted_at IS NULL AND is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_gig_avail_worker_win ON gig_marketplace.gig_worker_availability (gig_worker_profile_id, available_from, available_until);
CREATE INDEX IF NOT EXISTS idx_gig_req_status_win ON gig_marketplace.gig_request (status_lookup_value_id, start_window_at) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_gig_req_title_trgm ON gig_marketplace.gig_request USING gin (title gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_gig_assign_worker ON gig_marketplace.gig_assignment (gig_worker_profile_id, assignment_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_gig_earn_worker ON gig_marketplace.gig_earning_reference (gig_worker_profile_id, settlement_status_lookup_value_id);
