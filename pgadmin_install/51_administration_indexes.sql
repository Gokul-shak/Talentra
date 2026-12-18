-- =============================================================================
-- Module 2: administration — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_user_account_email ON administration.user_account (email) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_account_phone ON administration.user_account (phone_e164) WHERE phone_e164 IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_role_code ON administration.role (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_permission_code ON administration.permission (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_cred_acc_type ON administration.user_credential (user_account_id, credential_type_lookup_value_id) WHERE is_active = TRUE;
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_block_user_pair ON administration.user_block (blocker_user_account_id, blocked_user_account_id) WHERE blocked_user_account_id IS NOT NULL AND deleted_at IS NULL AND is_active = TRUE;
CREATE UNIQUE INDEX IF NOT EXISTS uq_user_block_org_pair ON administration.user_block (blocker_user_account_id, blocked_organisation_id) WHERE blocked_organisation_id IS NOT NULL AND deleted_at IS NULL AND is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_user_account_status ON administration.user_account (account_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_user_role_role_id ON administration.user_role (role_id) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_consent_record_user ON administration.consent_record (user_account_id, consent_type_lookup_value_id, granted_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_log_actor ON administration.audit_log (actor_user_account_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_log_target ON administration.audit_log (target_schema_name, target_table_name, target_record_id);
CREATE INDEX IF NOT EXISTS idx_audit_log_correlation ON administration.audit_log (correlation_id) WHERE correlation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_user_block_blocked_user ON administration.user_block (blocked_user_account_id) WHERE is_active = TRUE AND deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_user_block_blocked_org ON administration.user_block (blocked_organisation_id) WHERE is_active = TRUE AND deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_sys_err_log_occurred ON administration.system_error_log (occurred_at DESC, severity_lookup_value_id);
