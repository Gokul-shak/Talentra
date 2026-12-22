-- =============================================================================
-- Module 9: subscriptions (folder: modules/subscriptions_payments) — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_subscription_plan_code ON subscriptions.subscription_plan (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_org ON subscriptions.wallet (organisation_id) WHERE organisation_id IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_user ON subscriptions.wallet (user_account_id) WHERE user_account_id IS NOT NULL AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_subscription_org ON subscriptions.subscription (organisation_id, subscription_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_subscription_user ON subscriptions.subscription (user_account_id, subscription_status_lookup_value_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_sub_period_sub_id ON subscriptions.subscription_period (subscription_id, period_start);
CREATE INDEX IF NOT EXISTS idx_pay_order_user_time ON subscriptions.payment_order (user_account_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_pay_order_status ON subscriptions.payment_order (payment_status_lookup_value_id);
CREATE INDEX IF NOT EXISTS idx_wallet_ledger_wallet_time ON subscriptions.wallet_ledger (wallet_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_prof_dl_cand_time ON subscriptions.profile_download_history (candidate_id, downloaded_at DESC);
CREATE INDEX IF NOT EXISTS idx_prof_dl_org_time ON subscriptions.profile_download_history (organisation_id, downloaded_at DESC) WHERE organisation_id IS NOT NULL;

-- Idempotency: a gateway event delivered twice cannot be recorded or credited twice.
CREATE UNIQUE INDEX IF NOT EXISTS uq_pay_order_gateway_payment
    ON subscriptions.payment_order (external_gateway_name, external_gateway_payment_ref)
    WHERE external_gateway_payment_ref IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_refund_gateway_ref
    ON subscriptions.refund (external_gateway_refund_ref)
    WHERE external_gateway_refund_ref IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_wallet_ledger_payment_credit
    ON subscriptions.wallet_ledger (reference_id, entry_type_lookup_value_id)
    WHERE reference_type = 'PAYMENT_ORDER' AND direction = 'C';
