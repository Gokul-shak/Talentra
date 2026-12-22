-- =============================================================================
-- Module 9: subscriptions (folder: modules/subscriptions_payments) — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_plan', 'ck_sub_plan_price_limits', 'CHECK (price_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'' AND default_max_users > 0 AND default_max_devices_per_user > 0)');
SELECT public.fn_ensure_constraint('subscriptions', 'plan_entitlement', 'ck_plan_entitlement_quota', 'CHECK ((is_unlimited = TRUE AND quota_limit IS NULL) OR (is_unlimited = FALSE AND (quota_limit IS NULL OR quota_limit >= 0)))');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'ck_sub_owner_present', 'CHECK (organisation_id IS NOT NULL OR user_account_id IS NOT NULL)');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'ck_sub_period_dates', 'CHECK (current_period_end > current_period_start)');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_period', 'ck_sub_period_window', 'CHECK (period_end > period_start)');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'ck_payment_order_amounts', 'CHECK (gross_amount >= 0 AND tax_amount >= 0 AND net_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'ck_invoice_amounts', 'CHECK (subtotal_amount >= 0 AND tax_amount >= 0 AND total_amount >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('subscriptions', 'refund', 'ck_refund_amount_pos', 'CHECK (refund_amount > 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet', 'ck_wallet_single_owner', 'CHECK ((organisation_id IS NOT NULL) <> (user_account_id IS NOT NULL))');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet', 'ck_wallet_balance_nonneg', 'CHECK (cached_balance >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet_ledger', 'ck_wallet_ledger_entry', 'CHECK (amount > 0 AND direction IN (''C'', ''D'') AND balance_after >= 0 AND currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('subscriptions', 'credit_consumption', 'ck_credit_cons_pos', 'CHECK (units_consumed > 0 AND credits_charged > 0 AND currency_code ~ ''^[A-Z]{3}$'')');

-- Unique constraints
SELECT public.fn_ensure_constraint('subscriptions', 'plan_entitlement', 'uq_plan_entitlement_code', 'UNIQUE (subscription_plan_id, entitlement_code)');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'uq_payment_order_ref', 'UNIQUE (order_reference)');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'uq_invoice_payment_order', 'UNIQUE (payment_order_id)');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'uq_invoice_number', 'UNIQUE (invoice_number)');
SELECT public.fn_ensure_constraint('subscriptions', 'refund', 'uq_refund_reference', 'UNIQUE (refund_reference)');
SELECT public.fn_ensure_constraint('subscriptions', 'credit_consumption', 'uq_credit_cons_ledger', 'UNIQUE (wallet_ledger_id)');

-- Exclusion constraint: Non-overlapping active subscription periods per subscription
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_period', 'ex_sub_period_no_overlap', 'EXCLUDE USING gist (subscription_id WITH =, tstzrange(period_start, period_end, ''[)'') WITH &&) WHERE (NOT is_voided)');

-- Foreign keys
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_plan', 'fk_sub_plan_audience_lkp', 'FOREIGN KEY (target_audience_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_plan', 'fk_sub_plan_cycle_lkp', 'FOREIGN KEY (billing_cycle_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'plan_entitlement', 'fk_plan_ent_plan', 'FOREIGN KEY (subscription_plan_id) REFERENCES subscriptions.subscription_plan(id) ON UPDATE CASCADE ON DELETE CASCADE');

SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'fk_sub_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'fk_sub_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'fk_sub_plan', 'FOREIGN KEY (subscription_plan_id) REFERENCES subscriptions.subscription_plan(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription', 'fk_sub_status_lkp', 'FOREIGN KEY (subscription_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'subscription_period', 'fk_sub_period_sub', 'FOREIGN KEY (subscription_id) REFERENCES subscriptions.subscription(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'subscription_period', 'fk_sub_period_status_lkp', 'FOREIGN KEY (period_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'fk_pay_order_sub', 'FOREIGN KEY (subscription_id) REFERENCES subscriptions.subscription(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'fk_pay_order_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'fk_pay_order_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'fk_pay_order_type_lkp', 'FOREIGN KEY (order_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'payment_order', 'fk_pay_order_status_lkp', 'FOREIGN KEY (payment_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'fk_invoice_pay_order', 'FOREIGN KEY (payment_order_id) REFERENCES subscriptions.payment_order(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'fk_invoice_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'fk_invoice_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'invoice', 'fk_invoice_status_lkp', 'FOREIGN KEY (invoice_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'refund', 'fk_refund_pay_order', 'FOREIGN KEY (payment_order_id) REFERENCES subscriptions.payment_order(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'refund', 'fk_refund_invoice', 'FOREIGN KEY (invoice_id) REFERENCES subscriptions.invoice(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'refund', 'fk_refund_status_lkp', 'FOREIGN KEY (refund_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'wallet', 'fk_wallet_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet', 'fk_wallet_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'wallet_ledger', 'fk_wallet_led_wallet', 'FOREIGN KEY (wallet_id) REFERENCES subscriptions.wallet(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet_ledger', 'fk_wallet_led_type_lkp', 'FOREIGN KEY (entry_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'wallet_ledger', 'fk_wallet_led_reversal', 'FOREIGN KEY (reversal_of_ledger_id) REFERENCES subscriptions.wallet_ledger(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'credit_consumption', 'fk_cred_cons_wallet', 'FOREIGN KEY (wallet_id) REFERENCES subscriptions.wallet(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'credit_consumption', 'fk_cred_cons_ledger', 'FOREIGN KEY (wallet_ledger_id) REFERENCES subscriptions.wallet_ledger(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'credit_consumption', 'fk_cred_cons_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_resume', 'FOREIGN KEY (candidate_resume_id) REFERENCES profile.candidate_resume(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_user', 'FOREIGN KEY (downloaded_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_sub', 'FOREIGN KEY (subscription_id) REFERENCES subscriptions.subscription(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_cred', 'FOREIGN KEY (credit_consumption_id) REFERENCES subscriptions.credit_consumption(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('subscriptions', 'profile_download_history', 'fk_prof_dl_fmt_lkp', 'FOREIGN KEY (download_format_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_sub_plan_updated_at BEFORE UPDATE ON subscriptions.subscription_plan FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_plan_ent_updated_at BEFORE UPDATE ON subscriptions.plan_entitlement FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_subscription_updated_at BEFORE UPDATE ON subscriptions.subscription FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_sub_period_updated_at BEFORE UPDATE ON subscriptions.subscription_period FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_payment_order_updated_at BEFORE UPDATE ON subscriptions.payment_order FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_invoice_updated_at BEFORE UPDATE ON subscriptions.invoice FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_refund_updated_at BEFORE UPDATE ON subscriptions.refund FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_wallet_updated_at BEFORE UPDATE ON subscriptions.wallet FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_credit_cons_updated_at BEFORE UPDATE ON subscriptions.credit_consumption FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_prof_dl_updated_at BEFORE UPDATE ON subscriptions.profile_download_history FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- Strict append-only immutability on wallet_ledger
CREATE OR REPLACE TRIGGER trg_wallet_ledger_append_only
    BEFORE UPDATE OR DELETE ON subscriptions.wallet_ledger
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();

-- Append-only profile download history (docket rule group 10). Direct changes are refused;
-- foreign-key actions (depth > 0), such as clearing a deleted resume, still work. A candidate
-- with download history cannot be deleted: fk_prof_dl_cand is ON DELETE RESTRICT.
CREATE OR REPLACE TRIGGER trg_prof_dl_append_only
    BEFORE UPDATE OR DELETE ON subscriptions.profile_download_history
    FOR EACH ROW WHEN (pg_trigger_depth() = 0)
    EXECUTE FUNCTION public.fn_prevent_append_only_mutation();
