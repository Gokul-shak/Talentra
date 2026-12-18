-- =============================================================================
-- Module 7: licences — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_sub_licence_key ON licences.subscription_licence (licence_key_code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_lic_seat_active_user ON licences.licence_seat (subscription_licence_id, user_account_id) WHERE revoked_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_device_active_fp ON licences.user_device (user_account_id, device_fingerprint_hash) WHERE revoked_at IS NULL AND is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_sub_lic_org_sub ON licences.subscription_licence (organisation_id, subscription_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_lic_seat_user ON licences.licence_seat (user_account_id) WHERE revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_user_session_active_user ON licences.user_session (user_account_id, expires_at) WHERE is_active = TRUE AND revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_login_hist_user_time ON licences.login_history (user_account_id, attempted_at DESC);
CREATE INDEX IF NOT EXISTS idx_login_hist_email_time ON licences.login_history (LOWER(attempted_email), attempted_at DESC);
