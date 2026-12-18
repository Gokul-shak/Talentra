-- =============================================================================
-- Module 10: notifications — 03_indexes.sql
-- =============================================================================

CREATE INDEX IF NOT EXISTS idx_job_alert_cand_active ON notifications.job_alert_preference (candidate_id, is_active) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_notif_deliv_user_unread ON notifications.notification_delivery (recipient_user_account_id, created_at DESC) WHERE read_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_comm_post_parent ON notifications.community_post (parent_post_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_comm_post_ind_time ON notifications.community_post (industry_id, published_at DESC) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_support_ticket_status ON notifications.support_ticket (status_lookup_value_id, priority_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_faq_lang_cat_sort ON notifications.faq_entry (language_id, category_lookup_value_id, sort_order) WHERE deleted_at IS NULL AND is_published = TRUE;
CREATE INDEX IF NOT EXISTS idx_referral_event_ref_time ON notifications.referral_event (candidate_referral_id, occurred_at DESC);
