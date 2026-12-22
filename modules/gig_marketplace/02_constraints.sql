-- =============================================================================
-- Module 6: gig_marketplace — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'ck_gig_worker_rate_curr', 'CHECK ((default_hourly_rate IS NULL AND currency_code IS NULL) OR (default_hourly_rate IS NOT NULL AND default_hourly_rate >= 0 AND currency_code ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'ck_gig_worker_rating_rng', 'CHECK (average_rating BETWEEN 0.00 AND 5.00 AND total_completed_gigs >= 0)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_service_offering', 'ck_gig_service_rate', 'CHECK (charge_rate_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'' AND (estimated_duration_hours IS NULL OR estimated_duration_hours > 0))');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_availability', 'ck_gig_avail_window', 'CHECK (available_until > available_from)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'ck_gig_req_window', 'CHECK (end_window_at >= start_window_at)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'ck_gig_req_budget', 'CHECK (currency_code ~ ''^[A-Z]{3}$'' AND (budget_min_amount IS NULL OR budget_min_amount >= 0) AND (budget_max_amount IS NULL OR budget_min_amount IS NULL OR budget_max_amount >= budget_min_amount))');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_application', 'ck_gig_app_rate', 'CHECK (proposed_rate_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'ck_gig_assign_window_rate', 'CHECK (agreed_end_at >= agreed_start_at AND agreed_rate_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_earning_reference', 'ck_gig_earn_amounts', 'CHECK (gross_amount >= 0 AND platform_fee_amount >= 0 AND net_amount >= 0 AND net_amount <= gross_amount AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_rating', 'ck_gig_rating_score_rng', 'CHECK (score BETWEEN 1.00 AND 5.00 AND rater_user_account_id <> ratee_user_account_id)');

-- Unique constraints
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request_skill', 'uq_gig_req_skill_pair', 'UNIQUE (gig_request_id, skill_id)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_earning_reference', 'uq_gig_earn_payout_ref', 'UNIQUE (external_payout_ref)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_preference_list', 'uq_gig_pref_owner_worker', 'UNIQUE (owner_user_account_id, gig_worker_profile_id)');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_rating', 'uq_gig_rating_assign_rater', 'UNIQUE (gig_assignment_id, rater_user_account_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'fk_gig_worker_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'fk_gig_worker_candidate', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'fk_gig_worker_city', 'FOREIGN KEY (base_city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_profile', 'fk_gig_worker_avail_lkp', 'FOREIGN KEY (availability_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_service_offering', 'fk_gig_svc_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_service_offering', 'fk_gig_svc_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_service_offering', 'fk_gig_svc_rate_type', 'FOREIGN KEY (rate_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_availability', 'fk_gig_avail_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_worker_availability', 'fk_gig_avail_type_lkp', 'FOREIGN KEY (availability_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_requester', 'FOREIGN KEY (requester_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_work_type', 'FOREIGN KEY (work_type_id) REFERENCES master_data.work_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_city', 'FOREIGN KEY (city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_pricing_lkp', 'FOREIGN KEY (pricing_model_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request', 'fk_gig_req_status_lkp', 'FOREIGN KEY (status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request_skill', 'fk_gig_req_sk_req', 'FOREIGN KEY (gig_request_id) REFERENCES gig_marketplace.gig_request(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_request_skill', 'fk_gig_req_sk_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_application', 'fk_gig_app_req', 'FOREIGN KEY (gig_request_id) REFERENCES gig_marketplace.gig_request(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_application', 'fk_gig_app_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_application', 'fk_gig_app_status_lkp', 'FOREIGN KEY (status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'fk_gig_assign_req', 'FOREIGN KEY (gig_request_id) REFERENCES gig_marketplace.gig_request(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'fk_gig_assign_app', 'FOREIGN KEY (gig_application_id) REFERENCES gig_marketplace.gig_application(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'fk_gig_assign_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'fk_gig_assign_status_lkp', 'FOREIGN KEY (assignment_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_earning_reference', 'fk_gig_earn_assign', 'FOREIGN KEY (gig_assignment_id) REFERENCES gig_marketplace.gig_assignment(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_earning_reference', 'fk_gig_earn_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_earning_reference', 'fk_gig_earn_status_lkp', 'FOREIGN KEY (settlement_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_preference_list', 'fk_gig_pref_owner', 'FOREIGN KEY (owner_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_preference_list', 'fk_gig_pref_worker', 'FOREIGN KEY (gig_worker_profile_id) REFERENCES gig_marketplace.gig_worker_profile(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_preference_list', 'fk_gig_pref_list_type', 'FOREIGN KEY (list_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_rating', 'fk_gig_rating_assign', 'FOREIGN KEY (gig_assignment_id) REFERENCES gig_marketplace.gig_assignment(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_rating', 'fk_gig_rating_rater', 'FOREIGN KEY (rater_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_rating', 'fk_gig_rating_ratee', 'FOREIGN KEY (ratee_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_gig_worker_prof_updated_at BEFORE UPDATE ON gig_marketplace.gig_worker_profile FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_svc_off_updated_at BEFORE UPDATE ON gig_marketplace.gig_service_offering FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_avail_updated_at BEFORE UPDATE ON gig_marketplace.gig_worker_availability FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_req_updated_at BEFORE UPDATE ON gig_marketplace.gig_request FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_req_skill_updated_at BEFORE UPDATE ON gig_marketplace.gig_request_skill FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_app_updated_at BEFORE UPDATE ON gig_marketplace.gig_application FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_assign_updated_at BEFORE UPDATE ON gig_marketplace.gig_assignment FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_earn_updated_at BEFORE UPDATE ON gig_marketplace.gig_earning_reference FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_pref_updated_at BEFORE UPDATE ON gig_marketplace.gig_preference_list FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_gig_rating_updated_at BEFORE UPDATE ON gig_marketplace.gig_rating FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- A gig worker cannot hold two assignments whose windows overlap (docket B35).
-- Cancelling an assignment means setting deleted_at, which frees the window.
SELECT public.fn_ensure_constraint('gig_marketplace', 'gig_assignment', 'ex_gig_assignment_no_overlap', 'EXCLUDE USING gist (gig_worker_profile_id WITH =, tstzrange(agreed_start_at, agreed_end_at, ''[)'') WITH &&) WHERE (deleted_at IS NULL)');
