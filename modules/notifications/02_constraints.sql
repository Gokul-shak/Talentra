-- =============================================================================
-- Module 10: notifications — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'ck_job_alert_sal_curr', 'CHECK ((min_salary_amount IS NULL AND salary_currency IS NULL) OR (min_salary_amount IS NOT NULL AND min_salary_amount >= 0 AND salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('notifications', 'community_post', 'ck_comm_post_no_self_parent', 'CHECK (parent_post_id IS NULL OR parent_post_id <> id)');
SELECT public.fn_ensure_constraint('notifications', 'notification_delivery', 'ck_notif_deliv_read_after', 'CHECK (read_at IS NULL OR sent_at IS NULL OR read_at >= sent_at)');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'ck_support_ticket_resolved_after', 'CHECK (resolved_at IS NULL OR resolved_at >= created_at)');

-- Unique constraints
SELECT public.fn_ensure_constraint('notifications', 'user_notification_preference', 'uq_user_notif_pref_triplet', 'UNIQUE (user_account_id, notification_type_lookup_value_id, channel_lookup_value_id)');
SELECT public.fn_ensure_constraint('notifications', 'user_privacy_setting', 'uq_user_privacy_user', 'UNIQUE (user_account_id)');
SELECT public.fn_ensure_constraint('notifications', 'community_reaction', 'uq_comm_react_post_user_type', 'UNIQUE (community_post_id, user_account_id, reaction_type_lookup_value_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('notifications', 'user_notification_preference', 'fk_notif_pref_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'user_notification_preference', 'fk_notif_pref_type_lkp', 'FOREIGN KEY (notification_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'user_notification_preference', 'fk_notif_pref_chan_lkp', 'FOREIGN KEY (channel_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'user_notification_preference', 'fk_notif_pref_digest_lkp', 'FOREIGN KEY (digest_frequency_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_role', 'FOREIGN KEY (job_role_id) REFERENCES master_data.job_role(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_city', 'FOREIGN KEY (city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_work_type', 'FOREIGN KEY (work_type_id) REFERENCES master_data.work_type(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_emp_type', 'FOREIGN KEY (employment_type_id) REFERENCES master_data.employment_type(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'job_alert_preference', 'fk_job_alert_freq_lkp', 'FOREIGN KEY (frequency_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'user_privacy_setting', 'fk_user_priv_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'user_privacy_setting', 'fk_user_priv_lang', 'FOREIGN KEY (preferred_ui_language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('notifications', 'notification_delivery', 'fk_notif_deliv_user', 'FOREIGN KEY (recipient_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'notification_delivery', 'fk_notif_deliv_type_lkp', 'FOREIGN KEY (notification_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'notification_delivery', 'fk_notif_deliv_chan_lkp', 'FOREIGN KEY (channel_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'notification_delivery', 'fk_notif_deliv_stat_lkp', 'FOREIGN KEY (delivery_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'community_post', 'fk_comm_post_author', 'FOREIGN KEY (author_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'community_post', 'fk_comm_post_parent', 'FOREIGN KEY (parent_post_id) REFERENCES notifications.community_post(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'community_post', 'fk_comm_post_type_lkp', 'FOREIGN KEY (post_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'community_post', 'fk_comm_post_industry', 'FOREIGN KEY (industry_id) REFERENCES master_data.industry(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'community_post', 'fk_comm_post_mod_lkp', 'FOREIGN KEY (moderation_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'community_reaction', 'fk_comm_react_post', 'FOREIGN KEY (community_post_id) REFERENCES notifications.community_post(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'community_reaction', 'fk_comm_react_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'community_reaction', 'fk_comm_react_type_lkp', 'FOREIGN KEY (reaction_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_reporter', 'FOREIGN KEY (reporter_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_assignee', 'FOREIGN KEY (assigned_admin_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_cat_lkp', 'FOREIGN KEY (category_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_prio_lkp', 'FOREIGN KEY (priority_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'support_ticket', 'fk_ticket_stat_lkp', 'FOREIGN KEY (status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'faq_entry', 'fk_faq_cat_lkp', 'FOREIGN KEY (category_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('notifications', 'faq_entry', 'fk_faq_language', 'FOREIGN KEY (language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('notifications', 'referral_event', 'fk_ref_evt_referral', 'FOREIGN KEY (candidate_referral_id) REFERENCES profile.candidate_referral(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('notifications', 'referral_event', 'fk_ref_evt_type_lkp', 'FOREIGN KEY (event_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_user_notif_pref_updated_at BEFORE UPDATE ON notifications.user_notification_preference FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_alert_pref_updated_at BEFORE UPDATE ON notifications.job_alert_preference FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_user_priv_set_updated_at BEFORE UPDATE ON notifications.user_privacy_setting FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_notif_deliv_updated_at BEFORE UPDATE ON notifications.notification_delivery FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_comm_post_updated_at BEFORE UPDATE ON notifications.community_post FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_comm_react_updated_at BEFORE UPDATE ON notifications.community_reaction FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_support_ticket_updated_at BEFORE UPDATE ON notifications.support_ticket FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_faq_entry_updated_at BEFORE UPDATE ON notifications.faq_entry FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_referral_event_updated_at BEFORE UPDATE ON notifications.referral_event FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
