-- Analytics Layer and Reporting Marts Module Schema
-- Covers: Star schema, dimensions, facts, aggregates for KPIs
-- Engine: PostgreSQL

-- ============================================================================
-- DIMENSION: DATE
-- ============================================================================
CREATE TABLE dim_date (
    date_key DATE PRIMARY KEY,
    year INTEGER NOT NULL,
    quarter INTEGER NOT NULL CHECK (quarter BETWEEN 1 AND 4),
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    month_name VARCHAR(20) NOT NULL,
    week_of_year INTEGER NOT NULL CHECK (week_of_year BETWEEN 1 AND 53),
    day_of_year INTEGER NOT NULL CHECK (day_of_year BETWEEN 1 AND 366),
    day_of_month INTEGER NOT NULL CHECK (day_of_month BETWEEN 1 AND 31),
    day_of_week INTEGER NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),  -- 0 = Sunday
    day_name VARCHAR(20) NOT NULL,
    is_weekend BOOLEAN NOT NULL,
    is_holiday BOOLEAN NOT NULL DEFAULT FALSE,
    holiday_name VARCHAR(100),
    fiscal_year INTEGER,
    fiscal_quarter INTEGER,
    fiscal_month INTEGER,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_dim_date_year_month ON dim_date(year, month);
CREATE INDEX idx_dim_date_fiscal ON dim_date(fiscal_year, fiscal_quarter);

-- ============================================================================
-- DIMENSION: TIME (for intraday analytics)
-- ============================================================================
CREATE TABLE dim_time (
    time_key TIME PRIMARY KEY,
    hour INTEGER NOT NULL CHECK (hour BETWEEN 0 AND 23),
    minute INTEGER NOT NULL CHECK (minute BETWEEN 0 AND 59),
    second INTEGER NOT NULL CHECK (second BETWEEN 0 AND 59),
    hour_12 INTEGER NOT NULL CHECK (hour_12 BETWEEN 1 AND 12),
    am_pm VARCHAR(2) NOT NULL,
    time_label VARCHAR(10) NOT NULL,               -- 'HH:MM AM/PM'
    is_business_hour BOOLEAN NOT NULL DEFAULT TRUE,
    shift VARCHAR(20),                             -- 'morning', 'afternoon', 'evening', 'night'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================================
-- DIMENSION: CANDIDATE
-- ============================================================================
CREATE TABLE dim_candidate (
    candidate_key BIGSERIAL PRIMARY KEY,
    candidate_id BIGINT NOT NULL UNIQUE,           -- FK to profile.candidate_profile
    user_id BIGINT NOT NULL,
    first_name TEXT,
    last_name TEXT,
    email VARCHAR(254),
    phone_e164 VARCHAR(20),
    date_of_birth DATE,
    gender VARCHAR(20),
    nationality_country_id BIGINT,
    current_country_id BIGINT,
    current_city_id BIGINT,
    experience_years_total INTEGER,
    highest_qualification_level VARCHAR(50),
    primary_skill_category VARCHAR(50),
    profile_completion_score INTEGER,
    is_actively_looking BOOLEAN,
    registration_date DATE,
    last_active_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE,
    scd_hash VARCHAR(64)                           -- For SCD Type 2 change detection
);

CREATE INDEX idx_dim_candidate_candidate_id ON dim_candidate(candidate_id);
CREATE INDEX idx_dim_candidate_current ON dim_candidate(is_current) WHERE is_current;
CREATE INDEX idx_dim_candidate_registration_date ON dim_candidate(registration_date);
CREATE INDEX idx_dim_candidate_skills ON dim_candidate(primary_skill_category);

-- ============================================================================
-- DIMENSION: ORGANISATION
-- ============================================================================
CREATE TABLE dim_organisation (
    organisation_key BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL UNIQUE,        -- FK to organisation.organisation
    name TEXT NOT NULL,
    legal_name TEXT,
    organisation_type VARCHAR(30),
    industry_id BIGINT,
    industry_name TEXT,
    company_size_code VARCHAR(20),
    country_id BIGINT,
    country_code CHAR(2),
    state_id BIGINT,
    city_id BIGINT,
    verification_status VARCHAR(30),
    status VARCHAR(30),
    founded_year INTEGER,
    registration_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE,
    scd_hash VARCHAR(64)
);

CREATE INDEX idx_dim_organisation_org_id ON dim_organisation(organisation_id);
CREATE INDEX idx_dim_organisation_current ON dim_organisation(is_current) WHERE is_current;
CREATE INDEX idx_dim_organisation_industry ON dim_organisation(industry_id);
CREATE INDEX idx_dim_organisation_country ON dim_organisation(country_id);

-- ============================================================================
-- DIMENSION: JOB_REQUIREMENT
-- ============================================================================
CREATE TABLE dim_job_requirement (
    job_requirement_key BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL UNIQUE,     -- FK to jobs_applications.job_requirement
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    job_category_id BIGINT,
    job_category_name TEXT,
    job_role_id BIGINT,
    job_role_name TEXT,
    employment_type_id BIGINT,
    employment_type_name TEXT,
    work_type_id BIGINT,
    work_type_name TEXT,
    experience_years_min INTEGER,
    experience_years_max INTEGER,
    salary_min NUMERIC(12, 2),
    salary_max NUMERIC(12, 2),
    currency_id BIGINT,
    publish_status VARCHAR(30),
    is_consultant_open BOOLEAN,
    posted_date DATE,
    published_date DATE,
    closed_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE,
    scd_hash VARCHAR(64)
);

CREATE INDEX idx_dim_job_req_job_req_id ON dim_job_requirement(job_requirement_id);
CREATE INDEX idx_dim_job_req_current ON dim_job_requirement(is_current) WHERE is_current;
CREATE INDEX idx_dim_job_req_published_date ON dim_job_requirement(published_date);
CREATE INDEX idx_dim_job_req_org_key ON dim_job_requirement(organisation_key);

-- ============================================================================
-- DIMENSION: USER (Internal users - recruiters, admins, etc.)
-- ============================================================================
CREATE TABLE dim_user (
    user_key BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE,                -- FK to administration.user
    email VARCHAR(254),
    first_name TEXT,
    last_name TEXT,
    role_codes TEXT[],                             -- Array of role codes
    organisation_id BIGINT,
    organisation_name TEXT,
    is_super_admin BOOLEAN,
    status VARCHAR(30),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_dim_user_user_id ON dim_user(user_id);
CREATE INDEX idx_dim_user_current ON dim_user(is_current) WHERE is_current;
CREATE INDEX idx_dim_user_org_id ON dim_user(organisation_id);

-- ============================================================================
-- DIMENSION: GIG_WORKER
-- ============================================================================
CREATE TABLE dim_gig_worker (
    gig_worker_key BIGSERIAL PRIMARY KEY,
    gig_worker_id BIGINT NOT NULL UNIQUE,          -- FK to gig_marketplace.gig_worker_profile
    user_id BIGINT NOT NULL,
    candidate_profile_id BIGINT,
    display_name TEXT,
    primary_skills TEXT[],
    availability_status VARCHAR(30),
    average_rating NUMERIC(3, 2),
    total_gigs_completed INTEGER,
    total_earnings NUMERIC(14, 2),
    completion_rate NUMERIC(5, 2),
    is_active BOOLEAN,
    is_public BOOLEAN,
    registration_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX idx_dim_gig_worker_gig_worker_id ON dim_gig_worker(gig_worker_id);
CREATE INDEX idx_dim_gig_worker_current ON dim_gig_worker(is_current) WHERE is_current;

-- ============================================================================
-- DIMENSION: PLAN
-- ============================================================================
CREATE TABLE dim_plan (
    plan_key BIGSERIAL PRIMARY KEY,
    plan_id BIGINT NOT NULL UNIQUE,                -- FK to subscriptions_payments.plan
    code VARCHAR(50),
    name TEXT,
    plan_type VARCHAR(30),
    billing_cycle VARCHAR(20),
    price_amount NUMERIC(12, 2),
    currency_id BIGINT,
    is_active BOOLEAN,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_from TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    valid_to TIMESTAMPTZ,
    is_current BOOLEAN NOT NULL DEFAULT TRUE
);

-- ============================================================================
-- FACT: APPLICATION
-- ============================================================================
CREATE TABLE fact_application (
    application_key BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL UNIQUE,         -- FK to jobs_applications.application
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    time_key TIME REFERENCES dim_time(time_key),
    candidate_key BIGINT NOT NULL REFERENCES dim_candidate(candidate_key),
    job_requirement_key BIGINT NOT NULL REFERENCES dim_job_requirement(job_requirement_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    recruiter_user_key BIGINT REFERENCES dim_user(user_key),
    status VARCHAR(30) NOT NULL,
    previous_status VARCHAR(30),
    source VARCHAR(50),
    matching_score NUMERIC(5, 2),
    applied_at TIMESTAMPTZ NOT NULL,
    status_changed_at TIMESTAMPTZ,
    reviewed_at TIMESTAMPTZ,
    shortlisted_at TIMESTAMPTZ,
    interviewed_at TIMESTAMPTZ,
    offered_at TIMESTAMPTZ,
    accepted_at TIMESTAMPTZ,
    joined_at TIMESTAMPTZ,
    rejected_at TIMESTAMPTZ,
    withdrawn_at TIMESTAMPTZ,
    time_to_review_hours NUMERIC(8, 2),
    time_to_shortlist_hours NUMERIC(8, 2),
    time_to_offer_hours NUMERIC(8, 2),
    time_to_join_hours NUMERIC(8, 2),
    is_shortlisted BOOLEAN GENERATED ALWAYS AS (status = 'shortlisted') STORED,
    is_interviewed BOOLEAN GENERATED ALWAYS AS (status = 'interviewed') STORED,
    is_offered BOOLEAN GENERATED ALWAYS AS (status = 'offer_extended') STORED,
    is_hired BOOLEAN GENERATED ALWAYS AS (status = 'joined') STORED,
    is_rejected BOOLEAN GENERATED ALWAYS AS (status = 'rejected') STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_app_date_key ON fact_application(date_key);
CREATE INDEX idx_fact_app_candidate_key ON fact_application(candidate_key);
CREATE INDEX idx_fact_app_job_req_key ON fact_application(job_requirement_key);
CREATE INDEX idx_fact_app_org_key ON fact_application(organisation_key);
CREATE INDEX idx_fact_app_status ON fact_application(status);
CREATE INDEX idx_fact_app_applied_at ON fact_application(applied_at);

-- ============================================================================
-- FACT: JOB_POSTING
-- ============================================================================
CREATE TABLE fact_job_posting (
    job_posting_key BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL UNIQUE,
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    recruiter_user_key BIGINT REFERENCES dim_user(user_key),
    job_category_id BIGINT,
    job_role_id BIGINT,
    employment_type_id BIGINT,
    work_type_id BIGINT,
    publish_status VARCHAR(30),
    positions_count INTEGER,
    view_count INTEGER DEFAULT 0,
    application_count INTEGER DEFAULT 0,
    hire_count INTEGER DEFAULT 0,
    posted_at TIMESTAMPTZ,
    published_at TIMESTAMPTZ,
    closed_at TIMESTAMPTZ,
    time_to_fill_days NUMERIC(6, 2),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_job_posting_date_key ON fact_job_posting(date_key);
CREATE INDEX idx_fact_job_posting_org_key ON fact_job_posting(organisation_key);
CREATE INDEX idx_fact_job_posting_published_at ON fact_job_posting(published_at);

-- ============================================================================
-- FACT: PROFILE_VIEW
-- ============================================================================
CREATE TABLE fact_profile_view (
    profile_view_key BIGSERIAL PRIMARY KEY,
    view_id BIGINT NOT NULL UNIQUE,                -- FK to profile.candidate_profile_view_history
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    time_key TIME REFERENCES dim_time(time_key),
    candidate_key BIGINT NOT NULL REFERENCES dim_candidate(candidate_key),
    viewer_user_key BIGINT REFERENCES dim_user(user_key),
    viewer_organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    job_requirement_key BIGINT REFERENCES dim_job_requirement(job_requirement_key),
    viewer_type VARCHAR(30),
    view_duration_seconds INTEGER,
    credits_deducted NUMERIC(10, 2),
    viewed_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_profile_view_date_key ON fact_profile_view(date_key);
CREATE INDEX idx_fact_profile_view_candidate_key ON fact_profile_view(candidate_key);
CREATE INDEX idx_fact_profile_view_viewer_org_key ON fact_profile_view(viewer_organisation_key);
CREATE INDEX idx_fact_profile_view_viewed_at ON fact_profile_view(viewed_at);

-- ============================================================================
-- FACT: WALLET_TRANSACTION
-- ============================================================================
CREATE TABLE fact_wallet_transaction (
    transaction_key BIGSERIAL PRIMARY KEY,
    ledger_id BIGINT NOT NULL UNIQUE,              -- FK to subscriptions_payments.wallet_ledger
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    time_key TIME REFERENCES dim_time(time_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    entry_type VARCHAR(30) NOT NULL,
    amount NUMERIC(14, 2) NOT NULL,
    balance_after NUMERIC(14, 2) NOT NULL,
    currency_id BIGINT,
    reference_type VARCHAR(50),
    reference_id BIGINT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_wallet_txn_date_key ON fact_wallet_transaction(date_key);
CREATE INDEX idx_fact_wallet_txn_org_key ON fact_wallet_transaction(organisation_key);
CREATE INDEX idx_fact_wallet_txn_entry_type ON fact_wallet_transaction(entry_type);

-- ============================================================================
-- FACT: SUBSCRIPTION
-- ============================================================================
CREATE TABLE fact_subscription (
    subscription_key BIGSERIAL PRIMARY KEY,
    subscription_id BIGINT NOT NULL UNIQUE,
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    plan_key BIGINT REFERENCES dim_plan(plan_key),
    status VARCHAR(30),
    billing_cycle VARCHAR(20),
    price_amount NUMERIC(12, 2),
    currency_id BIGINT,
    quantity INTEGER,
    period_start_date DATE,
    period_end_date DATE,
    trial_end_date DATE,
    cancelled_date DATE,
    mrr NUMERIC(12, 2),                            -- Monthly Recurring Revenue
    arr NUMERIC(12, 2),                            -- Annual Recurring Revenue
    is_trial BOOLEAN,
    is_active BOOLEAN,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_subscription_date_key ON fact_subscription(date_key);
CREATE INDEX idx_fact_subscription_org_key ON fact_subscription(organisation_key);
CREATE INDEX idx_fact_subscription_status ON fact_subscription(status);

-- ============================================================================
-- FACT: GIG_ASSIGNMENT
-- ============================================================================
CREATE TABLE fact_gig_assignment (
    gig_assignment_key BIGSERIAL PRIMARY KEY,
    gig_assignment_id BIGINT NOT NULL UNIQUE,
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    gig_worker_key BIGINT REFERENCES dim_gig_worker(gig_worker_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    job_role_id BIGINT,
    status VARCHAR(30),
    agreed_rate_amount NUMERIC(12, 2),
    agreed_rate_type VARCHAR(20),
    currency_id BIGINT,
    start_date DATE,
    end_date DATE,
    actual_start_date DATE,
    actual_end_date DATE,
    estimated_earnings NUMERIC(14, 2),
    total_earnings NUMERIC(14, 2),
    completion_percentage NUMERIC(5, 2),
    rating_overall NUMERIC(3, 2),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_gig_assignment_date_key ON fact_gig_assignment(date_key);
CREATE INDEX idx_fact_gig_assignment_worker_key ON fact_gig_assignment(gig_worker_key);
CREATE INDEX idx_fact_gig_assignment_org_key ON fact_gig_assignment(organisation_key);
CREATE INDEX idx_fact_gig_assignment_status ON fact_gig_assignment(status);

-- ============================================================================
-- FACT: NOTIFICATION_DELIVERY
-- ============================================================================
CREATE TABLE fact_notification_delivery (
    delivery_key BIGSERIAL PRIMARY KEY,
    delivery_id BIGINT NOT NULL UNIQUE,
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    time_key TIME REFERENCES dim_time(time_key),
    template_code VARCHAR(100),
    channel VARCHAR(30),
    provider VARCHAR(50),
    recipient_user_key BIGINT REFERENCES dim_user(user_key),
    status VARCHAR(30),
    sent_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    opened_at TIMESTAMPTZ,
    clicked_at TIMESTAMPTZ,
    cost NUMERIC(10, 6),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_fact_notif_delivery_date_key ON fact_notification_delivery(date_key);
CREATE INDEX idx_fact_notif_delivery_channel ON fact_notification_delivery(channel);
CREATE INDEX idx_fact_notif_delivery_status ON fact_notification_delivery(status);

-- ============================================================================
-- AGGREGATE: DAILY_KPI_SUMMARY
-- ============================================================================
CREATE TABLE agg_daily_kpi_summary (
    date_key DATE NOT NULL REFERENCES dim_date(date_key),
    -- Candidate metrics
    new_candidates INTEGER NOT NULL DEFAULT 0,
    active_candidates INTEGER NOT NULL DEFAULT 0,
    candidates_with_applications INTEGER NOT NULL DEFAULT 0,
    -- Job metrics
    new_job_postings INTEGER NOT NULL DEFAULT 0,
    active_job_postings INTEGER NOT NULL DEFAULT 0,
    filled_job_postings INTEGER NOT NULL DEFAULT 0,
    -- Application metrics
    total_applications INTEGER NOT NULL DEFAULT 0,
    applications_shortlisted INTEGER NOT NULL DEFAULT 0,
    applications_interviewed INTEGER NOT NULL DEFAULT 0,
    applications_offered INTEGER NOT NULL DEFAULT 0,
    applications_hired INTEGER NOT NULL DEFAULT 0,
    applications_rejected INTEGER NOT NULL DEFAULT 0,
    applications_withdrawn INTEGER NOT NULL DEFAULT 0,
    -- Conversion rates
    shortlist_rate NUMERIC(5, 2),
    interview_rate NUMERIC(5, 2),
    offer_rate NUMERIC(5, 2),
    hire_rate NUMERIC(5, 2),
    -- Time metrics (in hours)
    avg_time_to_review_hours NUMERIC(8, 2),
    avg_time_to_shortlist_hours NUMERIC(8, 2),
    avg_time_to_offer_hours NUMERIC(8, 2),
    avg_time_to_hire_days NUMERIC(6, 2),
    -- Revenue metrics
    new_subscriptions INTEGER NOT NULL DEFAULT 0,
    cancelled_subscriptions INTEGER NOT NULL DEFAULT 0,
    mrr NUMERIC(14, 2) DEFAULT 0,
    arr NUMERIC(14, 2) DEFAULT 0,
    wallet_recharges NUMERIC(14, 2) DEFAULT 0,
    wallet_consumption NUMERIC(14, 2) DEFAULT 0,
    -- Gig metrics
    new_gig_requests INTEGER NOT NULL DEFAULT 0,
    active_gig_assignments INTEGER NOT NULL DEFAULT 0,
    completed_gig_assignments INTEGER NOT NULL DEFAULT 0,
    gig_earnings NUMERIC(14, 2) DEFAULT 0,
    -- Notification metrics
    notifications_sent INTEGER NOT NULL DEFAULT 0,
    notifications_delivered INTEGER NOT NULL DEFAULT 0,
    notifications_opened INTEGER NOT NULL DEFAULT 0,
    notifications_clicked INTEGER NOT NULL DEFAULT 0,
    -- Platform metrics
    active_users INTEGER NOT NULL DEFAULT 0,
    active_organisations INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (date_key)
);

-- ============================================================================
-- AGGREGATE: MONTHLY_ORG_KPI
-- ============================================================================
CREATE TABLE agg_monthly_org_kpi (
    year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    organisation_key BIGINT NOT NULL REFERENCES dim_organisation(organisation_key),
    -- Job metrics
    job_postings_created INTEGER NOT NULL DEFAULT 0,
    job_postings_active INTEGER NOT NULL DEFAULT 0,
    job_postings_filled INTEGER NOT NULL DEFAULT 0,
    -- Application metrics
    applications_received INTEGER NOT NULL DEFAULT 0,
    applications_shortlisted INTEGER NOT NULL DEFAULT 0,
    applications_interviewed INTEGER NOT NULL DEFAULT 0,
    applications_hired INTEGER NOT NULL DEFAULT 0,
    -- Recruiter metrics
    active_recruiters INTEGER NOT NULL DEFAULT 0,
    applications_per_recruiter NUMERIC(8, 2),
    -- Profile view/download
    profile_views INTEGER NOT NULL DEFAULT 0,
    profile_downloads INTEGER NOT NULL DEFAULT 0,
    outreach_credits_used NUMERIC(12, 2) DEFAULT 0,
    -- Subscription
    subscription_status VARCHAR(30),
    plan_code VARCHAR(50),
    mrr NUMERIC(12, 2) DEFAULT 0,
    -- Wallet
    wallet_recharges NUMERIC(14, 2) DEFAULT 0,
    wallet_consumption NUMERIC(14, 2) DEFAULT 0,
    wallet_balance NUMERIC(14, 2) DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (year, month, organisation_key)
);

CREATE INDEX idx_agg_monthly_org_kpi_org ON agg_monthly_org_kpi(organisation_key);
CREATE INDEX idx_agg_monthly_org_kpi_year_month ON agg_monthly_org_kpi(year, month);

-- ============================================================================
-- AGGREGATE: RECRUITER_PERFORMANCE
-- ============================================================================
CREATE TABLE agg_recruiter_performance (
    year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    user_key BIGINT NOT NULL REFERENCES dim_user(user_key),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    jobs_posted INTEGER NOT NULL DEFAULT 0,
    applications_reviewed INTEGER NOT NULL DEFAULT 0,
    applications_shortlisted INTEGER NOT NULL DEFAULT 0,
    interviews_conducted INTEGER NOT NULL DEFAULT 0,
    offers_extended INTEGER NOT NULL DEFAULT 0,
    hires_made INTEGER NOT NULL DEFAULT 0,
    avg_time_to_review_hours NUMERIC(8, 2),
    avg_time_to_shortlist_hours NUMERIC(8, 2),
    shortlist_rate NUMERIC(5, 2),
    interview_to_offer_rate NUMERIC(5, 2),
    offer_acceptance_rate NUMERIC(5, 2),
    profile_downloads INTEGER NOT NULL DEFAULT 0,
    outreach_sent INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (year, month, user_key)
);

-- ============================================================================
-- AGGREGATE: CANDIDATE_ENGAGEMENT
-- ============================================================================
CREATE TABLE agg_candidate_engagement (
    year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    candidate_key BIGINT NOT NULL REFERENCES dim_candidate(candidate_key),
    logins INTEGER NOT NULL DEFAULT 0,
    profile_views_received INTEGER NOT NULL DEFAULT 0,
    profile_downloads_received INTEGER NOT NULL DEFAULT 0,
    applications_submitted INTEGER NOT NULL DEFAULT 0,
    applications_shortlisted INTEGER NOT NULL DEFAULT 0,
    interviews_attended INTEGER NOT NULL DEFAULT 0,
    offers_received INTEGER NOT NULL DEFAULT 0,
    jobs_saved INTEGER NOT NULL DEFAULT 0,
    job_alerts_triggered INTEGER NOT NULL DEFAULT 0,
    assessments_completed INTEGER NOT NULL DEFAULT 0,
    courses_completed INTEGER NOT NULL DEFAULT 0,
    profile_completion_score_avg NUMERIC(5, 2),
    last_active_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (year, month, candidate_key)
);

-- ============================================================================
-- AGGREGATE: GIG_MARKETPLACE_KPI
-- ============================================================================
CREATE TABLE agg_gig_marketplace_kpi (
    year INTEGER NOT NULL,
    month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
    organisation_key BIGINT REFERENCES dim_organisation(organisation_key),
    gig_requests_posted INTEGER NOT NULL DEFAULT 0,
    gig_requests_filled INTEGER NOT NULL DEFAULT 0,
    gig_applications_received INTEGER NOT NULL DEFAULT 0,
    gig_assignments_started INTEGER NOT NULL DEFAULT 0,
    gig_assignments_completed INTEGER NOT NULL DEFAULT 0,
    gig_assignments_disputed INTEGER NOT NULL DEFAULT 0,
    total_gig_spend NUMERIC(14, 2) DEFAULT 0,
    avg_gig_rate NUMERIC(10, 2),
    avg_time_to_fill_days NUMERIC(6, 2),
    avg_worker_rating NUMERIC(3, 2),
    active_gig_workers INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (year, month, organisation_key)
);

-- ============================================================================
-- MATERIALIZED VIEW: MV_DAILY_KPI (Refreshed periodically)
-- ============================================================================
CREATE MATERIALIZED VIEW mv_daily_kpi AS
SELECT * FROM agg_daily_kpi_summary
ORDER BY date_key DESC;

CREATE UNIQUE INDEX idx_mv_daily_kpi_date ON mv_daily_kpi(date_key);

-- ============================================================================
-- MATERIALIZED VIEW: MV_MONTHLY_ORG_KPI
-- ============================================================================
CREATE MATERIALIZED VIEW mv_monthly_org_kpi AS
SELECT * FROM agg_monthly_org_kpi
ORDER BY year DESC, month DESC, organisation_key;

CREATE UNIQUE INDEX idx_mv_monthly_org_kpi_pk ON mv_monthly_org_kpi(year, month, organisation_key);

-- ============================================================================
-- FUNCTION: REFRESH_DAILY_KPI
-- ============================================================================
CREATE OR REPLACE FUNCTION refresh_daily_kpi(p_date DATE DEFAULT CURRENT_DATE)
RETURNS VOID AS $$
DECLARE
    v_kpi RECORD;
BEGIN
    -- Aggregate from fact tables for the given date
    INSERT INTO agg_daily_kpi_summary (date_key)
    VALUES (p_date)
    ON CONFLICT (date_key) DO UPDATE SET
        new_candidates = EXCLUDED.new_candidates,
        active_candidates = EXCLUDED.active_candidates,
        candidates_with_applications = EXCLUDED.candidates_with_applications,
        new_job_postings = EXCLUDED.new_job_postings,
        active_job_postings = EXCLUDED.active_job_postings,
        filled_job_postings = EXCLUDED.filled_job_postings,
        total_applications = EXCLUDED.total_applications,
        applications_shortlisted = EXCLUDED.applications_shortlisted,
        applications_interviewed = EXCLUDED.applications_interviewed,
        applications_offered = EXCLUDED.applications_offered,
        applications_hired = EXCLUDED.applications_hired,
        applications_rejected = EXCLUDED.applications_rejected,
        applications_withdrawn = EXCLUDED.applications_withdrawn,
        shortlist_rate = EXCLUDED.shortlist_rate,
        interview_rate = EXCLUDED.interview_rate,
        offer_rate = EXCLUDED.offer_rate,
        hire_rate = EXCLUDED.hire_rate,
        avg_time_to_review_hours = EXCLUDED.avg_time_to_review_hours,
        avg_time_to_shortlist_hours = EXCLUDED.avg_time_to_shortlist_hours,
        avg_time_to_offer_hours = EXCLUDED.avg_time_to_offer_hours,
        avg_time_to_hire_days = EXCLUDED.avg_time_to_hire_days,
        new_subscriptions = EXCLUDED.new_subscriptions,
        cancelled_subscriptions = EXCLUDED.cancelled_subscriptions,
        mrr = EXCLUDED.mrr,
        arr = EXCLUDED.arr,
        wallet_recharges = EXCLUDED.wallet_recharges,
        wallet_consumption = EXCLUDED.wallet_consumption,
        new_gig_requests = EXCLUDED.new_gig_requests,
        active_gig_assignments = EXCLUDED.active_gig_assignments,
        completed_gig_assignments = EXCLUDED.completed_gig_assignments,
        gig_earnings = EXCLUDED.gig_earnings,
        notifications_sent = EXCLUDED.notifications_sent,
        notifications_delivered = EXCLUDED.notifications_delivered,
        notifications_opened = EXCLUDED.notifications_opened,
        notifications_clicked = EXCLUDED.notifications_clicked,
        active_users = EXCLUDED.active_users,
        active_organisations = EXCLUDED.active_organisations,
        updated_at = NOW();

    -- Refresh materialized view
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_daily_kpi;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: REFRESH_MONTHLY_ORG_KPI
-- ============================================================================
CREATE OR REPLACE FUNCTION refresh_monthly_org_kpi(p_year INTEGER, p_month INTEGER)
RETURNS VOID AS $$
BEGIN
    -- Aggregate from fact tables for the given month
    INSERT INTO agg_monthly_org_kpi (year, month, organisation_key)
    SELECT p_year, p_month, o.organisation_key
    FROM dim_organisation o
    WHERE o.is_current AND o.deleted_at IS NULL
    ON CONFLICT (year, month, organisation_key) DO UPDATE SET
        job_postings_created = EXCLUDED.job_postings_created,
        job_postings_active = EXCLUDED.job_postings_active,
        job_postings_filled = EXCLUDED.job_postings_filled,
        applications_received = EXCLUDED.applications_received,
        applications_shortlisted = EXCLUDED.applications_shortlisted,
        applications_interviewed = EXCLUDED.applications_interviewed,
        applications_hired = EXCLUDED.applications_hired,
        active_recruiters = EXCLUDED.active_recruiters,
        applications_per_recruiter = EXCLUDED.applications_per_recruiter,
        profile_views = EXCLUDED.profile_views,
        profile_downloads = EXCLUDED.profile_downloads,
        outreach_credits_used = EXCLUDED.outreach_credits_used,
        subscription_status = EXCLUDED.subscription_status,
        plan_code = EXCLUDED.plan_code,
        mrr = EXCLUDED.mrr,
        wallet_recharges = EXCLUDED.wallet_recharges,
        wallet_consumption = EXCLUDED.wallet_consumption,
        wallet_balance = EXCLUDED.wallet_balance,
        updated_at = NOW();

    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_org_kpi;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- VIEW: KPI_DASHBOARD_SUMMARY
-- ============================================================================
CREATE OR REPLACE VIEW kpi_dashboard_summary AS
SELECT
    -- Current period (last 30 days)
    (SELECT SUM(total_applications) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '30 days') AS applications_30d,
    (SELECT SUM(applications_hired) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '30 days') AS hires_30d,
    (SELECT SUM(new_job_postings) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '30 days') AS jobs_posted_30d,
    (SELECT SUM(new_candidates) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '30 days') AS new_candidates_30d,
    (SELECT mrr FROM agg_daily_kpi_summary WHERE date_key = CURRENT_DATE - INTERVAL '1 day') AS current_mrr,
    -- Previous period (30 days before that)
    (SELECT SUM(total_applications) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '60 days' AND date_key < CURRENT_DATE - INTERVAL '30 days') AS applications_prev_30d,
    (SELECT SUM(applications_hired) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '60 days' AND date_key < CURRENT_DATE - INTERVAL '30 days') AS hires_prev_30d,
    -- Growth rates
    CASE
        WHEN (SELECT SUM(total_applications) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '60 days' AND date_key < CURRENT_DATE - INTERVAL '30 days') > 0
        THEN ROUND(
            ((SELECT SUM(total_applications) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '30 days')::NUMERIC /
             (SELECT SUM(total_applications) FROM agg_daily_kpi_summary WHERE date_key >= CURRENT_DATE - INTERVAL '60 days' AND date_key < CURRENT_DATE - INTERVAL '30 days')::NUMERIC - 1) * 100, 2)
        ELSE NULL
    END AS applications_growth_pct,
    -- Active counts
    (SELECT active_candidates FROM agg_daily_kpi_summary WHERE date_key = CURRENT_DATE - INTERVAL '1 day') AS active_candidates,
    (SELECT active_job_postings FROM agg_daily_kpi_summary WHERE date_key = CURRENT_DATE - INTERVAL '1 day') AS active_jobs,
    (SELECT active_organisations FROM agg_daily_kpi_summary WHERE date_key = CURRENT_DATE - INTERVAL '1 day') AS active_orgs;