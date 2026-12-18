-- Subscriptions, Wallet, Payments and Download History Module Schema
-- Covers: Plans, subscription periods, renewals, cancellations, entitlements,
-- payment orders and status, invoices, refunds, wallet balances and history ledger,
-- credit consumption for downloads and outreach, profile download history
-- Engine: PostgreSQL

-- ============================================================================
-- PLAN (Subscription plans)
-- ============================================================================
CREATE TABLE plan (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,                -- 'starter', 'professional', 'enterprise', 'payg'
    name TEXT NOT NULL,
    description TEXT,
    plan_type VARCHAR(30) NOT NULL,                  -- 'subscription', 'payg', 'trial', 'custom'
    billing_cycle VARCHAR(20),                       -- 'monthly', 'quarterly', 'annual', 'one_time'
    price_amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    trial_days INTEGER DEFAULT 0,
    setup_fee_amount NUMERIC(12, 2) DEFAULT 0,
    setup_fee_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    -- Limits/Entitlements
    max_users INTEGER,                               -- NULL = unlimited
    max_devices_per_user INTEGER,
    max_job_postings INTEGER,
    max_applications INTEGER,
    max_profile_downloads INTEGER,
    max_outreach_credits INTEGER,
    max_gig_requests INTEGER,
    max_consultant_requests INTEGER,
    -- Features
    features JSONB,                                  -- Feature flags and configurations
    analytics_access BOOLEAN NOT NULL DEFAULT FALSE,
    api_access BOOLEAN NOT NULL DEFAULT FALSE,
    priority_support BOOLEAN NOT NULL DEFAULT FALSE,
    custom_branding BOOLEAN NOT NULL DEFAULT FALSE,
    sso_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,         -- Visible in plan selection
    sort_order INTEGER NOT NULL DEFAULT 0,
    available_from TIMESTAMPTZ,
    available_until TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_plan_code ON plan(code);
CREATE INDEX idx_plan_is_active ON plan(is_active);
CREATE INDEX idx_plan_is_public ON plan(is_public);

-- ============================================================================
-- PLAN_ENTITLEMENT (Detailed entitlements per plan)
-- ============================================================================
CREATE TABLE plan_entitlement (
    id BIGSERIAL PRIMARY KEY,
    plan_id BIGINT NOT NULL REFERENCES plan(id) ON DELETE CASCADE,
    entitlement_key VARCHAR(100) NOT NULL,           -- 'job_postings', 'profile_downloads', 'api_calls', 'storage_gb'
    entitlement_name TEXT NOT NULL,
    limit_value NUMERIC(12, 2),                      -- NULL = unlimited
    limit_period VARCHAR(20),                        -- 'monthly', 'annual', 'total', 'concurrent'
    overage_allowed BOOLEAN NOT NULL DEFAULT FALSE,
    overage_price_per_unit NUMERIC(10, 4),
    overage_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_plan_entitlement_plan_key UNIQUE (plan_id, entitlement_key)
);

CREATE INDEX idx_plan_entitlement_plan_id ON plan_entitlement(plan_id);

-- ============================================================================
-- SUBSCRIPTION (Active subscription for an organisation/account)
-- ============================================================================
CREATE TABLE subscription (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    plan_id BIGINT NOT NULL REFERENCES plan(id) ON DELETE RESTRICT,
    account_admin_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,  -- Who manages
    -- Status
    status VARCHAR(30) NOT NULL DEFAULT 'trial',     -- 'trial', 'active', 'past_due', 'cancelled', 'expired', 'paused', 'pending_payment'
    status_reason TEXT,
    -- Billing
    billing_cycle VARCHAR(20) NOT NULL,              -- 'monthly', 'quarterly', 'annual'
    price_amount NUMERIC(12, 2) NOT NULL,            -- Locked price at subscription time
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL DEFAULT 1,             -- Number of licences/seats
    -- Dates
    trial_start_at TIMESTAMPTZ,
    trial_end_at TIMESTAMPTZ,
    current_period_start_at TIMESTAMPTZ NOT NULL,
    current_period_end_at TIMESTAMPTZ NOT NULL,
    cancelled_at TIMESTAMPTZ,
    cancel_at_period_end BOOLEAN NOT NULL DEFAULT FALSE,
    paused_at TIMESTAMPTZ,
    pause_reason TEXT,
    -- Renewal
    auto_renew BOOLEAN NOT NULL DEFAULT TRUE,
    renewal_plan_id BIGINT REFERENCES plan(id) ON DELETE SET NULL,  -- For plan changes
    -- Payment
    payment_method_id BIGINT,                        -- FK to payment_method
    last_payment_at TIMESTAMPTZ,
    next_payment_attempt_at TIMESTAMPTZ,
    payment_failure_count INTEGER NOT NULL DEFAULT 0,
    -- Metadata
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_subscription_org_id ON subscription(organisation_id);
CREATE INDEX idx_subscription_plan_id ON subscription(plan_id);
CREATE INDEX idx_subscription_status ON subscription(status);
CREATE INDEX idx_subscription_current_period_end ON subscription(current_period_end_at);

-- ============================================================================
-- SUBSCRIPTION_PERIOD (Historical periods for non-overlapping constraint)
-- ============================================================================
CREATE TABLE subscription_period (
    id BIGSERIAL PRIMARY KEY,
    subscription_id BIGINT NOT NULL REFERENCES subscription(id) ON DELETE CASCADE,
    plan_id BIGINT NOT NULL REFERENCES plan(id) ON DELETE RESTRICT,
    period_start_at TIMESTAMPTZ NOT NULL,
    period_end_at TIMESTAMPTZ NOT NULL,
    price_amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL DEFAULT 1,
    status VARCHAR(30) NOT NULL DEFAULT 'completed', -- 'completed', 'cancelled', 'refunded', 'disputed'
    invoice_id BIGINT,                               -- FK to invoice
    payment_order_id BIGINT,                         -- FK to payment_order
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_period_dates CHECK (period_end_at > period_start_at),
    -- Non-overlapping constraint enforced via exclusion constraint
    CONSTRAINT uq_subscription_period_subscription_dates UNIQUE (subscription_id, period_start_at, period_end_at)
);

-- Exclusion constraint to prevent overlapping periods (PostgreSQL)
ALTER TABLE subscription_period ADD CONSTRAINT subscription_period_no_overlap
    EXCLUDE USING GIST (
        subscription_id WITH =,
        tstzrange(period_start_at, period_end_at) WITH &&
    ) WHERE (deleted_at IS NULL);

CREATE INDEX idx_subscription_period_sub_id ON subscription_period(subscription_id);
CREATE INDEX idx_subscription_period_dates ON subscription_period(period_start_at, period_end_at);

-- ============================================================================
-- WALLET (Credit wallet per organisation)
-- ============================================================================
CREATE TABLE wallet (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL UNIQUE REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    balance NUMERIC(14, 2) NOT NULL DEFAULT 0.00,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    credit_limit NUMERIC(14, 2),                     -- NULL = no limit
    reserved_balance NUMERIC(14, 2) NOT NULL DEFAULT 0.00,  -- Pending transactions
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'frozen', 'closed'
    frozen_reason TEXT,
    frozen_at TIMESTAMPTZ,
    frozen_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    auto_recharge_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    auto_recharge_threshold NUMERIC(14, 2),
    auto_recharge_amount NUMERIC(14, 2),
    auto_recharge_payment_method_id BIGINT,
    last_recharge_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_wallet_org_id ON wallet(organisation_id);
CREATE INDEX idx_wallet_status ON wallet(status);

-- ============================================================================
-- WALLET_LEDGER (Append-only ledger entries)
-- ============================================================================
CREATE TABLE wallet_ledger (
    id BIGSERIAL PRIMARY KEY,
    wallet_id BIGINT NOT NULL REFERENCES wallet(id) ON DELETE CASCADE,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    entry_type VARCHAR(30) NOT NULL,                 -- 'credit', 'debit', 'reservation', 'release', 'adjustment', 'refund', 'recharge', 'consumption', 'transfer_in', 'transfer_out'
    amount NUMERIC(14, 2) NOT NULL,                  -- Positive for credit, negative for debit
    balance_after NUMERIC(14, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    -- References
    reference_type VARCHAR(50),                      -- 'payment_order', 'invoice', 'refund', 'subscription', 'profile_download', 'outreach', 'job_posting', 'gig_request', 'consultant_request', 'manual_adjustment'
    reference_id BIGINT,
    reference_number VARCHAR(100),                   -- Human-readable reference
    -- For corrections (append-only rule)
    original_entry_id BIGINT REFERENCES wallet_ledger(id) ON DELETE SET NULL,
    correction_reason TEXT,
    -- Metadata
    description TEXT,
    metadata JSONB,
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_wallet_ledger_wallet_id ON wallet_ledger(wallet_id);
CREATE INDEX idx_wallet_ledger_org_id ON wallet_ledger(organisation_id);
CREATE INDEX idx_wallet_ledger_entry_type ON wallet_ledger(entry_type);
CREATE INDEX idx_wallet_ledger_reference ON wallet_ledger(reference_type, reference_id);
CREATE INDEX idx_wallet_ledger_created_at ON wallet_ledger(created_at);
CREATE INDEX idx_wallet_ledger_original_entry ON wallet_ledger(original_entry_id);

-- ============================================================================
-- PAYMENT_METHOD
-- ============================================================================
CREATE TABLE payment_method (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    user_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,  -- Who added
    type VARCHAR(30) NOT NULL,                       -- 'card', 'bank_account', 'upi', 'wallet', 'netbanking', 'wallet_balance'
    provider VARCHAR(50),                            -- 'stripe', 'razorpay', 'paypal', 'internal'
    provider_payment_method_id VARCHAR(200),         -- Token/reference from provider
    -- Card details (tokenized)
    card_brand VARCHAR(30),
    card_last4 VARCHAR(4),
    card_exp_month INTEGER,
    card_exp_year INTEGER,
    card_fingerprint VARCHAR(50),
    -- Bank account (tokenized)
    bank_name VARCHAR(100),
    bank_account_last4 VARCHAR(4),
    bank_account_type VARCHAR(20),
    -- UPI
    upi_id VARCHAR(100),
    -- Common
    nickname VARCHAR(100),
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'expired', 'removed', 'failed'
    billing_address JSONB,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_payment_method_org_id ON payment_method(organisation_id);
CREATE INDEX idx_payment_method_is_default ON payment_method(is_default);

-- ============================================================================
-- PAYMENT_ORDER
-- ============================================================================
CREATE TABLE payment_order (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    subscription_id BIGINT REFERENCES subscription(id) ON DELETE SET NULL,
    wallet_id BIGINT REFERENCES wallet(id) ON DELETE SET NULL,
    payment_method_id BIGINT REFERENCES payment_method(id) ON DELETE SET NULL,
    -- Amount
    amount NUMERIC(14, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    fee_amount NUMERIC(14, 2) DEFAULT 0,
    tax_amount NUMERIC(14, 2) DEFAULT 0,
    total_amount NUMERIC(14, 2) NOT NULL,
    -- Purpose
    purpose VARCHAR(50) NOT NULL,                    -- 'subscription_renewal', 'wallet_recharge', 'invoice_payment', 'plan_upgrade', 'overage', 'one_time'
    purpose_reference_id BIGINT,                     -- Invoice, subscription, etc.
    purpose_reference_type VARCHAR(50),
    -- Gateway
    gateway VARCHAR(50) NOT NULL,                    -- 'stripe', 'razorpay', 'paypal', 'manual'
    gateway_order_id VARCHAR(200),
    gateway_payment_id VARCHAR(200),
    gateway_refund_id VARCHAR(200),
    -- Status
    status VARCHAR(30) NOT NULL DEFAULT 'created',   -- 'created', 'pending', 'processing', 'succeeded', 'failed', 'cancelled', 'refunded', 'partially_refunded', 'disputed'
    failure_code VARCHAR(50),
    failure_message TEXT,
    -- Timing
    initiated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at TIMESTAMPTZ,
    settled_at TIMESTAMPTZ,
    refunded_at TIMESTAMPTZ,
    -- Metadata
    metadata JSONB,
    idempotency_key VARCHAR(100) UNIQUE,             -- For idempotent retries
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_payment_order_org_id ON payment_order(organisation_id);
CREATE INDEX idx_payment_order_subscription_id ON payment_order(subscription_id);
CREATE INDEX idx_payment_order_status ON payment_order(status);
CREATE INDEX idx_payment_order_gateway_order_id ON payment_order(gateway_order_id);
CREATE INDEX idx_payment_order_idempotency_key ON payment_order(idempotency_key);
CREATE INDEX idx_payment_order_initiated_at ON payment_order(initiated_at);

-- ============================================================================
-- INVOICE
-- ============================================================================
CREATE TABLE invoice (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    subscription_id BIGINT REFERENCES subscription(id) ON DELETE SET NULL,
    invoice_number VARCHAR(50) NOT NULL UNIQUE,      -- INV-YYYYMMDD-XXXX
    invoice_type VARCHAR(30) NOT NULL,               -- 'subscription', 'recharge', 'overage', 'one_time', 'credit_note'
    status VARCHAR(30) NOT NULL DEFAULT 'draft',     -- 'draft', 'issued', 'sent', 'paid', 'partially_paid', 'overdue', 'cancelled', 'refunded'
    -- Amounts
    subtotal NUMERIC(14, 2) NOT NULL DEFAULT 0,
    tax_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    discount_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    total_amount NUMERIC(14, 2) NOT NULL,
    amount_paid NUMERIC(14, 2) NOT NULL DEFAULT 0,
    amount_due NUMERIC(14, 2) NOT NULL DEFAULT 0,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    -- Dates
    issue_date DATE NOT NULL DEFAULT CURRENT_DATE,
    due_date DATE NOT NULL,
    paid_date DATE,
    cancelled_date DATE,
    -- Billing address snapshot
    billing_address JSONB,
    billing_email VARCHAR(254),
    billing_name TEXT,
    tax_id VARCHAR(100),
    -- Line items
    line_items JSONB NOT NULL,                       -- Array of {description, quantity, unit_price, tax_rate, total}
    -- Payment
    payment_order_id BIGINT REFERENCES payment_order(id) ON DELETE SET NULL,
    -- PDF
    pdf_url TEXT,
    pdf_generated_at TIMESTAMPTZ,
    -- Metadata
    notes TEXT,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_invoice_org_id ON invoice(organisation_id);
CREATE INDEX idx_invoice_subscription_id ON invoice(subscription_id);
CREATE INDEX idx_invoice_status ON invoice(status);
CREATE INDEX idx_invoice_invoice_number ON invoice(invoice_number);
CREATE INDEX idx_invoice_due_date ON invoice(due_date);

-- ============================================================================
-- REFUND
-- ============================================================================
CREATE TABLE refund (
    id BIGSERIAL PRIMARY KEY,
    payment_order_id BIGINT NOT NULL REFERENCES payment_order(id) ON DELETE CASCADE,
    invoice_id BIGINT REFERENCES invoice(id) ON DELETE SET NULL,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    amount NUMERIC(14, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    reason VARCHAR(100) NOT NULL,                    -- 'duplicate', 'fraudulent', 'customer_request', 'service_not_delivered', 'billing_error', 'other'
    reason_details TEXT,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'approved', 'processing', 'succeeded', 'failed', 'cancelled'
    gateway_refund_id VARCHAR(200),
    initiated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    approved_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    processed_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    failed_at TIMESTAMPTZ,
    failure_reason TEXT,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_refund_payment_order_id ON refund(payment_order_id);
CREATE INDEX idx_refund_org_id ON refund(organisation_id);
CREATE INDEX idx_refund_status ON refund(status);

-- ============================================================================
-- PROFILE_DOWNLOAD_HISTORY
-- ============================================================================
CREATE TABLE profile_download_history (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,  -- Recruiter/Employer who downloaded
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    job_requirement_id BIGINT REFERENCES jobs_applications.job_requirement(id) ON DELETE SET NULL,
    application_id BIGINT REFERENCES jobs_applications.application(id) ON DELETE SET NULL,
    download_type VARCHAR(30) NOT NULL,              -- 'full_profile', 'resume', 'contact_info', 'portfolio'
    format VARCHAR(20) NOT NULL DEFAULT 'pdf',       -- 'pdf', 'docx', 'json'
    credits_deducted NUMERIC(10, 2) NOT NULL DEFAULT 0,
    wallet_ledger_id BIGINT REFERENCES wallet_ledger(id) ON DELETE SET NULL,
    ip_address INET,
    user_agent TEXT,
    downloaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_profile_download_org_id ON profile_download_history(organisation_id);
CREATE INDEX idx_profile_download_user_id ON profile_download_history(user_id);
CREATE INDEX idx_profile_download_candidate_id ON profile_download_history(candidate_profile_id);
CREATE INDEX idx_profile_download_job_req_id ON profile_download_history(job_requirement_id);
CREATE INDEX idx_profile_download_downloaded_at ON profile_download_history(downloaded_at);

-- ============================================================================
-- OUTREACH_CREDIT_CONSUMPTION
-- ============================================================================
CREATE TABLE outreach_credit_consumption (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    candidate_profile_id BIGINT REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,
    job_requirement_id BIGINT REFERENCES jobs_applications.job_requirement(id) ON DELETE SET NULL,
    outreach_type VARCHAR(30) NOT NULL,              -- 'email', 'sms', 'whatsapp', 'inmail', 'phone_call', 'bulk_email'
    credits_deducted NUMERIC(10, 2) NOT NULL,
    wallet_ledger_id BIGINT REFERENCES wallet_ledger(id) ON DELETE SET NULL,
    batch_id VARCHAR(100),                           -- For bulk outreach
    recipient_count INTEGER DEFAULT 1,
    status VARCHAR(30) NOT NULL DEFAULT 'completed', -- 'completed', 'failed', 'refunded'
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_outreach_consumption_org_id ON outreach_credit_consumption(organisation_id);
CREATE INDEX idx_outreach_consumption_user_id ON outreach_credit_consumption(user_id);
CREATE INDEX idx_outreach_consumption_created_at ON outreach_credit_consumption(created_at);

-- ============================================================================
-- CREDIT_PACKAGE (Pre-paid credit packages)
-- ============================================================================
CREATE TABLE credit_package (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    credits_amount NUMERIC(12, 2) NOT NULL,
    price_amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    bonus_credits NUMERIC(12, 2) DEFAULT 0,
    validity_days INTEGER,                           -- NULL = no expiry
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- WALLET_RECHARGE (Recharge records)
-- ============================================================================
CREATE TABLE wallet_recharge (
    id BIGSERIAL PRIMARY KEY,
    wallet_id BIGINT NOT NULL REFERENCES wallet(id) ON DELETE CASCADE,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    credit_package_id BIGINT REFERENCES credit_package(id) ON DELETE SET NULL,
    payment_order_id BIGINT NOT NULL REFERENCES payment_order(id) ON DELETE CASCADE,
    credits_amount NUMERIC(12, 2) NOT NULL,
    bonus_credits NUMERIC(12, 2) DEFAULT 0,
    total_credits NUMERIC(12, 2) NOT NULL,           -- credits + bonus
    wallet_ledger_id BIGINT REFERENCES wallet_ledger(id) ON DELETE SET NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'completed', 'failed'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ
);

CREATE INDEX idx_wallet_recharge_wallet_id ON wallet_recharge(wallet_id);
CREATE INDEX idx_wallet_recharge_payment_order_id ON wallet_recharge(payment_order_id);

-- ============================================================================
-- VIEW: ORGANISATION_BILLING_SUMMARY
-- ============================================================================
CREATE OR REPLACE VIEW organisation_billing_summary AS
SELECT
    o.id AS organisation_id,
    o.name AS organisation_name,
    w.balance AS wallet_balance,
    w.currency_id AS wallet_currency_id,
    s.id AS subscription_id,
    s.status AS subscription_status,
    p.name AS plan_name,
    s.current_period_end_at AS subscription_ends_at,
    s.cancel_at_period_end,
    COALESCE(
        (SELECT SUM(amount_due) FROM invoice WHERE organisation_id = o.id AND status IN ('issued', 'sent', 'overdue', 'partially_paid') AND deleted_at IS NULL),
        0
    ) AS total_outstanding,
    COALESCE(
        (SELECT SUM(amount) FROM payment_order WHERE organisation_id = o.id AND status = 'succeeded' AND deleted_at IS NULL),
        0
    ) AS total_paid_lifetime
FROM organisation.organisation o
LEFT JOIN wallet w ON w.organisation_id = o.id
LEFT JOIN subscription s ON s.organisation_id = o.id AND s.deleted_at IS NULL
LEFT JOIN plan p ON p.id = s.plan_id
WHERE o.deleted_at IS NULL;

-- ============================================================================
-- FUNCTION: CREATE_WALLET_LEDGER_ENTRY
-- ============================================================================
CREATE OR REPLACE FUNCTION create_wallet_ledger_entry(
    p_wallet_id BIGINT,
    p_entry_type VARCHAR(30),
    p_amount NUMERIC(14, 2),
    p_currency_id BIGINT,
    p_reference_type VARCHAR(50) DEFAULT NULL,
    p_reference_id BIGINT DEFAULT NULL,
    p_reference_number VARCHAR(100) DEFAULT NULL,
    p_description TEXT DEFAULT NULL,
    p_metadata JSONB DEFAULT NULL,
    p_created_by BIGINT DEFAULT NULL,
    p_original_entry_id BIGINT DEFAULT NULL,
    p_correction_reason TEXT DEFAULT NULL
)
RETURNS BIGINT AS $$
DECLARE
    v_balance_after NUMERIC(14, 2);
    v_ledger_id BIGINT;
    v_organisation_id BIGINT;
BEGIN
    -- Get wallet and current balance
    SELECT organisation_id, balance INTO v_organisation_id, v_balance_after
    FROM wallet WHERE id = p_wallet_id AND deleted_at IS NULL FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Wallet not found: %', p_wallet_id;
    END IF;

    -- Calculate new balance
    v_balance_after := v_balance_after + p_amount;

    IF v_balance_after < 0 THEN
        RAISE EXCEPTION 'Insufficient wallet balance. Current: %, Requested: %', v_balance_after - p_amount, ABS(p_amount);
    END IF;

    -- Insert ledger entry
    INSERT INTO wallet_ledger (
        wallet_id, organisation_id, entry_type, amount, balance_after,
        currency_id, reference_type, reference_id, reference_number,
        description, metadata, created_by, original_entry_id, correction_reason
    ) VALUES (
        p_wallet_id, v_organisation_id, p_entry_type, p_amount, v_balance_after,
        p_currency_id, p_reference_type, p_reference_id, p_reference_number,
        p_description, p_metadata, p_created_by, p_original_entry_id, p_correction_reason
    ) RETURNING id INTO v_ledger_id;

    -- Update wallet balance
    UPDATE wallet
    SET balance = v_balance_after, updated_at = NOW(), updated_by = p_created_by
    WHERE id = p_wallet_id;

    RETURN v_ledger_id;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: PROCESS_SUBSCRIPTION_RENEWAL
-- ============================================================================
CREATE OR REPLACE FUNCTION process_subscription_renewal(p_subscription_id BIGINT)
RETURNS VOID AS $$
DECLARE
    v_sub RECORD;
    v_plan RECORD;
    v_wallet_id BIGINT;
    v_payment_order_id BIGINT;
    v_invoice_id BIGINT;
    v_period_start TIMESTAMPTZ;
    v_period_end TIMESTAMPTZ;
BEGIN
    -- Get subscription details
    SELECT * INTO v_sub FROM subscription WHERE id = p_subscription_id AND deleted_at IS NULL FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Subscription not found';
    END IF;

    IF v_sub.status NOT IN ('active', 'trial', 'past_due') THEN
        RAISE EXCEPTION 'Subscription not in renewable state: %', v_sub.status;
    END IF;

    -- Get plan
    SELECT * INTO v_plan FROM plan WHERE id = v_sub.plan_id AND deleted_at IS NULL;

    -- Calculate new period
    v_period_start := v_sub.current_period_end_at;
    v_period_end := v_period_start + CASE v_sub.billing_cycle
        WHEN 'monthly' THEN INTERVAL '1 month'
        WHEN 'quarterly' THEN INTERVAL '3 months'
        WHEN 'annual' THEN INTERVAL '1 year'
        ELSE INTERVAL '1 month'
    END;

    -- Create subscription period record
    INSERT INTO subscription_period (
        subscription_id, plan_id, period_start_at, period_end_at,
        price_amount, currency_id, quantity, status
    ) VALUES (
        v_sub.id, v_sub.plan_id, v_period_start, v_period_end,
        v_sub.price_amount, v_sub.currency_id, v_sub.quantity, 'pending'
    );

    -- Try to charge wallet first
    SELECT id INTO v_wallet_id FROM wallet WHERE organisation_id = v_sub.organisation_id AND deleted_at IS NULL;

    IF v_wallet_id IS NOT NULL THEN
        BEGIN
            PERFORM create_wallet_ledger_entry(
                v_wallet_id, 'debit', -v_sub.price_amount * v_sub.quantity,
                v_sub.currency_id, 'subscription', v_sub.id,
                'SUB-' || v_sub.id || '-' || TO_CHAR(v_period_start, 'YYYYMMDD'),
                'Subscription renewal for ' || v_plan.name,
                jsonb_build_object('period_start', v_period_start, 'period_end', v_period_end),
                NULL, NULL, NULL
            );

            -- Success - update subscription
            UPDATE subscription
            SET status = 'active',
                current_period_start_at = v_period_start,
                current_period_end_at = v_period_end,
                last_payment_at = NOW(),
                payment_failure_count = 0,
                updated_at = NOW()
            WHERE id = p_subscription_id;

            UPDATE subscription_period
            SET status = 'completed', payment_order_id = NULL
            WHERE subscription_id = p_subscription_id AND period_start_at = v_period_start;

            RETURN;
        EXCEPTION WHEN OTHERS THEN
            -- Wallet payment failed, fall through to payment gateway
            UPDATE subscription_period
            SET status = 'cancelled'
            WHERE subscription_id = p_subscription_id AND period_start_at = v_period_start;
        END;
    END IF;

    -- TODO: Integrate with payment gateway
    -- For now, mark as past_due
    UPDATE subscription
    SET status = 'past_due',
        payment_failure_count = payment_failure_count + 1,
        next_payment_attempt_at = NOW() + INTERVAL '1 day',
        updated_at = NOW()
    WHERE id = p_subscription_id;

    UPDATE subscription_period
    SET status = 'cancelled'
    WHERE subscription_id = p_subscription_id AND period_start_at = v_period_start;
END;
$$ LANGUAGE plpgsql;