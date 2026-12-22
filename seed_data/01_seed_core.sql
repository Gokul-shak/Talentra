SET client_encoding = 'UTF8';

-- =============================================================================
-- Talentra — Core Reference Seed Data (Idempotent)
-- Location: seed_data/01_seed_core.sql
-- =============================================================================

-- 1. Languages (English default + multilingual support including RTL Arabic)
INSERT INTO master_data.language (iso_code, name, native_name, is_rtl, is_default, is_active)
VALUES
    ('en', 'English', 'English', FALSE, TRUE, TRUE),
    ('hi', 'Hindi', 'हिन्दी', FALSE, FALSE, TRUE),
    ('ta', 'Tamil', 'தமிழ்', FALSE, FALSE, TRUE),
    ('fr', 'French', 'Français', FALSE, FALSE, TRUE),
    ('ar', 'Arabic', 'العربية', TRUE, FALSE, TRUE)
ON CONFLICT DO NOTHING;

-- 2. Employment Types & Work Types (separate entities)
INSERT INTO master_data.employment_type (code, name, description, sort_order)
VALUES
    ('FULL_TIME', 'Full-Time', 'Standard full-time permanent employment', 1),
    ('PART_TIME', 'Part-Time', 'Part-time employment with reduced hours', 2),
    ('CONTRACT', 'Contract', 'Fixed-term contract engagement', 3),
    ('INTERNSHIP', 'Internship', 'Student or graduate training internship', 4),
    ('APPRENTICE', 'Apprenticeship', 'Structured vocational apprenticeship', 5),
    ('TEMPORARY', 'Temporary', 'Short-term temporary employment', 6)
ON CONFLICT DO NOTHING;

INSERT INTO master_data.work_type (code, name, description, sort_order)
VALUES
    ('ON_SITE', 'On-Site', 'Work performed at employer premises', 1),
    ('REMOTE', 'Remote', 'Work performed fully remotely', 2),
    ('HYBRID', 'Hybrid', 'Mix of on-site and remote work', 3),
    ('FIELD', 'Field', 'Work performed at client or field sites', 4)
ON CONFLICT DO NOTHING;

-- 3. Sample Countries
INSERT INTO master_data.country (iso_alpha2, iso_alpha3, iso_numeric, name, phone_dial_code, default_currency_code)
VALUES
    ('IN', 'IND', '356', 'India', '+91', 'INR'),
    ('US', 'USA', '840', 'United States', '+1', 'USD'),
    ('GB', 'GBR', '826', 'United Kingdom', '+44', 'GBP'),
    ('SG', 'SGP', '702', 'Singapore', '+65', 'SGD'),
    ('AE', 'ARE', '784', 'United Arab Emirates', '+971', 'AED')
ON CONFLICT DO NOTHING;

-- 4. Lookup Types
INSERT INTO master_data.lookup_type (code, name, description, is_system)
VALUES
    ('ACCOUNT_STATUS', 'Account Status', 'User and organisation lifecycle statuses', TRUE),
    ('USER_PERSONA', 'User Persona', 'Primary platform persona types', TRUE),
    ('CREDENTIAL_TYPE', 'Credential Type', 'Authentication credential mechanisms', TRUE),
    ('ORG_TYPE', 'Organisation Type', 'Types of organisations on Talentra', TRUE),
    ('VERIFICATION_STATUS', 'Verification Status', 'KYC and verification workflow statuses', TRUE),
    ('PUBLISHING_STATUS', 'Job Publishing Status', 'Job posting lifecycle states', TRUE),
    ('APPLICATION_STATUS', 'Application Status', 'Hiring pipeline state machine values', TRUE),
    ('OUTCOME_TYPE', 'Application Outcome', 'Final hiring or rejection outcomes', TRUE),
    ('GIG_STATUS', 'Gig Request Status', 'Gig marketplace lifecycle statuses', TRUE),
    ('SUBSCRIPTION_STATUS', 'Subscription Status', 'Commercial subscription statuses', TRUE),
    ('PAYMENT_STATUS', 'Payment Status', 'Payment order statuses', TRUE),
    ('WALLET_ENTRY_TYPE', 'Wallet Ledger Entry Type', 'Immutable wallet ledger transaction categories', TRUE),
    ('LICENCE_STATUS', 'Licence Status', 'Enterprise licence statuses', TRUE),
    ('SEAT_STATUS', 'Licence Seat Status', 'Allocated seat statuses', TRUE),
    ('LOGIN_RESULT', 'Login Attempt Result', 'Authentication attempt outcomes', TRUE),
    ('NOTIFICATION_CHANNEL', 'Notification Channel', 'Outbound notification delivery channels', TRUE)
ON CONFLICT DO NOTHING;

-- 5. Core Lookup Values (Default-language display_name)
WITH lt AS (SELECT id, code FROM master_data.lookup_type WHERE deleted_at IS NULL)
INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order, is_default)
SELECT lt.id, v.code, v.display_name, v.sort_order, v.is_default
FROM lt
JOIN (VALUES
    ('ACCOUNT_STATUS', 'PENDING_VERIFICATION', 'Pending Verification', 1, FALSE),
    ('ACCOUNT_STATUS', 'ACTIVE', 'Active', 2, TRUE),
    ('ACCOUNT_STATUS', 'SUSPENDED', 'Suspended', 3, FALSE),
    ('ACCOUNT_STATUS', 'DEACTIVATED', 'Deactivated', 4, FALSE),

    ('USER_PERSONA', 'CANDIDATE', 'Candidate', 1, TRUE),
    ('USER_PERSONA', 'EMPLOYER', 'Employer', 2, FALSE),
    ('USER_PERSONA', 'RECRUITER', 'Recruiter', 3, FALSE),
    ('USER_PERSONA', 'CONSULTANT', 'Consultant', 4, FALSE),
    ('USER_PERSONA', 'PLACEMENT_OFFICER', 'Placement Officer', 5, FALSE),
    ('USER_PERSONA', 'GIG_WORKER', 'Gig Worker', 6, FALSE),
    ('USER_PERSONA', 'ADMIN', 'Administrator', 7, FALSE),

    ('APPLICATION_STATUS', 'SUBMITTED', 'Submitted', 1, TRUE),
    ('APPLICATION_STATUS', 'SCREENING', 'Screening', 2, FALSE),
    ('APPLICATION_STATUS', 'SHORTLISTED', 'Shortlisted', 3, FALSE),
    ('APPLICATION_STATUS', 'INTERVIEW_SCHEDULED', 'Interview Scheduled', 4, FALSE),
    ('APPLICATION_STATUS', 'INTERVIEW_COMPLETED', 'Interview Completed', 5, FALSE),
    ('APPLICATION_STATUS', 'OFFER_EXTENDED', 'Offer Extended', 6, FALSE),
    ('APPLICATION_STATUS', 'OFFER_ACCEPTED', 'Offer Accepted', 7, FALSE),
    ('APPLICATION_STATUS', 'JOINED', 'Joined', 8, FALSE),
    ('APPLICATION_STATUS', 'REJECTED', 'Rejected', 9, FALSE),
    ('APPLICATION_STATUS', 'WITHDRAWN', 'Withdrawn', 10, FALSE),

    ('WALLET_ENTRY_TYPE', 'CREDIT_TOPUP', 'Credit Top-Up', 1, FALSE),
    ('WALLET_ENTRY_TYPE', 'DEBIT_CONSUMPTION', 'Credit Consumption', 2, FALSE),
    ('WALLET_ENTRY_TYPE', 'REFUND_CREDIT', 'Refund Credit', 3, FALSE),
    ('WALLET_ENTRY_TYPE', 'ADJUSTMENT_REVERSAL', 'Reversal Adjustment', 4, FALSE),

    ('NOTIFICATION_CHANNEL', 'IN_APP', 'In-App', 1, TRUE),
    ('NOTIFICATION_CHANNEL', 'EMAIL', 'Email', 2, FALSE),
    ('NOTIFICATION_CHANNEL', 'SMS', 'SMS', 3, FALSE),
    ('NOTIFICATION_CHANNEL', 'PUSH', 'Push Notification', 4, FALSE)
) AS v(type_code, code, display_name, sort_order, is_default)
  ON lt.code = v.type_code
ON CONFLICT DO NOTHING;

-- 6. RBAC Roles
INSERT INTO administration.role (code, name, description, is_system)
VALUES
    ('CANDIDATE', 'Candidate', 'Job seeker managing own profile and applications', TRUE),
    ('EMPLOYER_ADMIN', 'Employer Administrator', 'Organisation owner managing billing, licences, and jobs', TRUE),
    ('RECRUITER', 'Recruiter', 'Company-scoped recruiter managing assigned job requisitions', TRUE),
    ('CONSULTANT', 'Consultant', 'External sourcing consultant working on open mandates', TRUE),
    ('PLACEMENT_OFFICER', 'Placement Officer', 'Campus or institute placement coordinator', TRUE),
    ('GIG_WORKER', 'Gig Worker', 'Freelance/gig service provider', TRUE),
    ('PLATFORM_ADMIN', 'Platform Administrator', 'Talentra system administrator', TRUE)
ON CONFLICT DO NOTHING;

-- 7. Analytics Dimension Seeds (Application Stages + 2026 Calendar Year)
INSERT INTO analytics.dim_application_stage (stage_code, stage_name, stage_order, is_terminal, is_positive_outcome)
VALUES
    ('SUBMITTED', 'Submitted', 1, FALSE, FALSE),
    ('SCREENING', 'Screening', 2, FALSE, FALSE),
    ('SHORTLISTED', 'Shortlisted', 3, FALSE, FALSE),
    ('INTERVIEW_SCHEDULED', 'Interview Scheduled', 4, FALSE, FALSE),
    ('INTERVIEW_COMPLETED', 'Interview Completed', 5, FALSE, FALSE),
    ('OFFER_EXTENDED', 'Offer Extended', 6, FALSE, FALSE),
    ('OFFER_ACCEPTED', 'Offer Accepted', 7, FALSE, TRUE),
    ('JOINED', 'Joined', 8, TRUE, TRUE),
    ('REJECTED', 'Rejected', 9, TRUE, FALSE),
    ('WITHDRAWN', 'Withdrawn', 10, TRUE, FALSE)
ON CONFLICT (stage_code) DO NOTHING;

INSERT INTO analytics.dim_date (
    date_key, full_date, day_of_week, day_name, week_of_year,
    month_number, month_name, quarter_number, year_number, is_weekend
)
SELECT
    TO_CHAR(d, 'YYYYMMDD')::INTEGER AS date_key,
    d::DATE AS full_date,
    EXTRACT(ISODOW FROM d)::SMALLINT AS day_of_week,
    TO_CHAR(d, 'FMDay') AS day_name,
    EXTRACT(WEEK FROM d)::SMALLINT AS week_of_year,
    EXTRACT(MONTH FROM d)::SMALLINT AS month_number,
    TO_CHAR(d, 'FMMonth') AS month_name,
    EXTRACT(QUARTER FROM d)::SMALLINT AS quarter_number,
    EXTRACT(YEAR FROM d)::SMALLINT AS year_number,
    (EXTRACT(ISODOW FROM d) IN (6, 7)) AS is_weekend
FROM generate_series('2026-01-01'::DATE, '2026-12-31'::DATE, INTERVAL '1 day') AS d
ON CONFLICT (full_date) DO NOTHING;
