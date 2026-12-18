-- =============================================================================
-- Module 8: sourcing — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_sourcing_short_req_cand ON sourcing.sourcing_shortlist (sourcing_request_id, candidate_id) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_sourcing_req_job_status ON sourcing.sourcing_request (job_posting_id, request_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_sourcing_req_consultant ON sourcing.sourcing_request (consultant_user_account_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_cons_openness_open ON sourcing.consultant_openness (is_open_to_requests) WHERE is_open_to_requests = TRUE;
CREATE INDEX IF NOT EXISTS idx_outreach_batch_org ON sourcing.outreach_batch (organisation_id, created_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_outreach_rec_cand ON sourcing.outreach_recipient (candidate_id, delivery_status_lookup_value_id);
CREATE INDEX IF NOT EXISTS idx_sourcing_short_job ON sourcing.sourcing_shortlist (job_posting_id, shortlist_status_lookup_value_id) WHERE deleted_at IS NULL;
