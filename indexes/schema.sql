-- Consolidated Indexes for All Modules
-- This file contains additional indexes beyond those defined in each module
-- Engine: PostgreSQL

-- ============================================================================
-- MASTER DATA MODULE INDEXES
-- ============================================================================
-- Already defined inline in master_data/schema.sql

-- ============================================================================
-- PROFILE MODULE INDEXES
-- ============================================================================
-- Composite indexes for common query patterns
CREATE INDEX IF NOT EXISTS idx_candidate_profile_search
    ON profile.candidate_profile USING GIN (
        to_tsvector('english',
            COALESCE(first_name, '') || ' ' ||
            COALESCE(last_name, '') || ' ' ||
            COALESCE(headline, '') || ' ' ||
            COALESCE(summary, '')
        )
    ) WHERE deleted_at IS NULL AND is_public;

CREATE INDEX IF NOT EXISTS idx_candidate_skill_composite
    ON profile.candidate_skill (candidate_profile_id, proficiency_level, years_experience DESC)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_candidate_work_exp_composite
    ON profile.candidate_work_experience (candidate_profile_id, is_current DESC, end_date DESC NULLS FIRST)
    WHERE deleted_at IS NULL;

-- Partial indexes for active candidates
CREATE INDEX IF NOT EXISTS idx_candidate_profile_active_looking
    ON profile.candidate_profile (last_active_at DESC)
    WHERE deleted_at IS NULL AND is_actively_looking AND is_public;

-- ============================================================================
-- JOBS_APPLICATIONS MODULE INDEXES
-- ============================================================================
-- Composite index for job search
CREATE INDEX IF NOT EXISTS idx_job_requirement_search_composite
    ON jobs_applications.job_requirement (publish_status, job_category_id, job_role_id, employment_type_id, work_type_id, published_at DESC)
    WHERE deleted_at IS NULL;

-- Index for applications by recruiter
CREATE INDEX IF NOT EXISTS idx_application_recruiter_status
    ON jobs_applications.application (job_requirement_id, status, applied_at DESC)
    WHERE deleted_at IS NULL;

-- Index for candidate applications
CREATE INDEX IF NOT EXISTS idx_application_candidate_status_date
    ON jobs_applications.application (candidate_profile_id, status, applied_at DESC)
    WHERE deleted_at IS NULL;

-- Interview scheduling indexes
CREATE INDEX IF NOT EXISTS idx_interview_scheduled_pending
    ON jobs_applications.interview (scheduled_at, status)
    WHERE status IN ('scheduled', 'rescheduled') AND deleted_at IS NULL;

-- ============================================================================
-- ADMINISTRATION MODULE INDEXES
-- ============================================================================
-- Session management
CREATE INDEX IF NOT EXISTS idx_session_active_user_device
    ON administration.session (user_id, device_id, status)
    WHERE status = 'active';

-- Login attempts for rate limiting
CREATE INDEX IF NOT EXISTS idx_login_attempt_rate_limit
    ON administration.login_attempt (ip_address, created_at DESC)
    WHERE created_at > NOW() - INTERVAL '1 hour';

CREATE INDEX IF NOT EXISTS idx_login_attempt_user_rate_limit
    ON administration.login_attempt (user_id, created_at DESC)
    WHERE created_at > NOW() - INTERVAL '1 hour';

-- Audit trail partitioning by month (handled by pg_partman or manual)
CREATE INDEX IF NOT EXISTS idx_audit_trail_monthly
    ON administration.audit_trail (date_trunc('month', created_at), event_category);

-- ============================================================================
-- ORGANISATION MODULE INDEXES
-- ============================================================================
-- Recruiter mapping lookups
CREATE INDEX IF NOT EXISTS idx_recruiter_mapping_active_org
    ON organisation.recruiter_mapping (organisation_id, status)
    WHERE status = 'active' AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_recruiter_mapping_user_active
    ON organisation.recruiter_mapping (user_id, status)
    WHERE status = 'active' AND deleted_at IS NULL;

-- Organisation hierarchy queries
CREATE INDEX IF NOT EXISTS idx_org_hierarchy_depth
    ON organisation.organisation_hierarchy (ancestor_id, depth);

-- ============================================================================
-- GIG_MARKETPLACE MODULE INDEXES
-- ============================================================================
-- Gig search indexes
CREATE INDEX IF NOT EXISTS idx_gig_request_search_composite
    ON gig_marketplace.gig_request (publish_status, job_role_id, work_type_id, start_window_start, price_amount)
    WHERE deleted_at IS NULL AND publish_status = 'published';

-- Worker availability search
CREATE INDEX IF NOT EXISTS idx_gig_worker_availability_search
    ON gig_marketplace.gig_worker_availability (gig_worker_profile_id, start_datetime, end_datetime, status)
    WHERE deleted_at IS NULL AND status = 'available';

-- Application matching
CREATE INDEX IF NOT EXISTS idx_gig_application_matching
    ON gig_marketplace.gig_application (gig_request_id, matching_score DESC, status)
    WHERE deleted_at IS NULL;

-- ============================================================================
-- SUBSCRIPTIONS_PAYMENTS MODULE INDEXES
-- ============================================================================
-- Payment order lookups
CREATE INDEX IF NOT EXISTS idx_payment_order_gateway_status
    ON subscriptions_payments.payment_order (gateway, status, initiated_at DESC)
    WHERE deleted_at IS NULL;

-- Invoice aging
CREATE INDEX IF NOT EXISTS idx_invoice_aging
    ON subscriptions_payments.invoice (organisation_id, status, due_date)
    WHERE status IN ('issued', 'sent', 'overdue', 'partially_paid') AND deleted_at IS NULL;

-- Wallet ledger for reconciliation
CREATE INDEX IF NOT EXISTS idx_wallet_ledger_reconciliation
    ON subscriptions_payments.wallet_ledger (organisation_id, entry_type, created_at DESC)
    WHERE deleted_at IS NULL;

-- ============================================================================
-- NOTIFICATIONS MODULE INDEXES
-- ============================================================================
-- Notification delivery retry queue
CREATE INDEX IF NOT EXISTS idx_notif_delivery_retry_queue
    ON notifications.notification_delivery (next_retry_at, retry_count, status)
    WHERE status = 'pending' AND retry_count < max_retries;

-- User notifications unread
CREATE INDEX IF NOT EXISTS idx_notification_unread_user
    ON notifications.notification (recipient_user_id, created_at DESC)
    WHERE is_read = FALSE AND deleted_at IS NULL AND (expires_at IS NULL OR expires_at > NOW());

-- ============================================================================
-- ANALYTICS MODULE INDEXES
-- ============================================================================
-- Fact table partitioning indexes (if using pg_partman)
CREATE INDEX IF NOT EXISTS idx_fact_application_monthly
    ON analytics.fact_application (date_trunc('month', applied_at), organisation_key);

CREATE INDEX IF NOT EXISTS idx_fact_job_posting_monthly
    ON analytics.fact_job_posting (date_trunc('month', published_at), organisation_key);

-- ============================================================================
-- SPECIALIZED INDEXES FOR PERFORMANCE
-- ============================================================================
-- BRIN indexes for large time-series tables (if using PostgreSQL 13+)
-- CREATE INDEX IF NOT EXISTS idx_audit_trail_brin ON administration.audit_trail USING BRIN (created_at);
-- CREATE INDEX IF NOT EXISTS idx_wallet_ledger_brin ON subscriptions_payments.wallet_ledger USING BRIN (created_at);

-- Covering indexes for common queries (PostgreSQL 11+)
CREATE INDEX IF NOT EXISTS idx_application_covering
    ON jobs_applications.application (job_requirement_id, status)
    INCLUDE (candidate_profile_id, applied_at, matching_score)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_notification_covering
    ON notifications.notification (recipient_user_id, is_read)
    INCLUDE (template_id, subject, created_at, priority)
    WHERE deleted_at IS NULL;

-- ============================================================================
-- FUNCTION-BASED INDEXES
-- ============================================================================
-- For case-insensitive email search
CREATE INDEX IF NOT EXISTS idx_user_email_lower_gin
    ON administration."user" USING GIN (email_lower gin_trgm_ops);

-- For JSONB skills search
CREATE INDEX IF NOT EXISTS idx_gig_request_skills_gin
    ON gig_marketplace.gig_request USING GIN (skills_required);

-- For JSONB tags search
CREATE INDEX IF NOT EXISTS idx_job_req_tags_gin
    ON jobs_applications.job_requirement USING GIN (tags);

-- ============================================================================
-- STATISTICS TARGETS (Run after data load)
-- ============================================================================
-- ALTER TABLE administration.audit_trail ALTER COLUMN created_at SET STATISTICS 1000;
-- ALTER TABLE jobs_applications.application ALTER COLUMN status SET STATISTICS 500;
-- ALTER TABLE subscriptions_payments.wallet_ledger ALTER COLUMN entry_type SET STATISTICS 500;