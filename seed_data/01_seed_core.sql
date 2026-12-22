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

-- 5b. Lookups used by the remaining modules
INSERT INTO master_data.lookup_type (code, name, description, is_system)
VALUES
    ('AVAILABILITY_STATUS', 'Availability Status', 'Availability Status values', TRUE),
    ('PROFILE_VISIBILITY', 'Profile Visibility', 'Profile Visibility values', TRUE),
    ('REGISTRATION_SOURCE', 'Registration Source', 'Registration Source values', TRUE),
    ('SKILL_PROFICIENCY', 'Skill Proficiency', 'Skill Proficiency values', TRUE),
    ('APPLICATION_SOURCE', 'Application Source', 'Application Source values', TRUE),
    ('COMPANY_SIZE', 'Company Size', 'Company Size values', TRUE),
    ('ORGANISATION_MEMBER_ROLE', 'Organisation Member Role', 'Organisation Member Role values', TRUE),
    ('LOCATION_TYPE', 'Location Type', 'Location Type values', TRUE),
    ('REGISTRATION_TYPE', 'Registration Identifier Type', 'Registration Identifier Type values', TRUE),
    ('CONSENT_TYPE', 'Consent Type', 'Consent Type values', TRUE),
    ('CONSENT_CHANNEL', 'Consent Channel', 'Consent Channel values', TRUE),
    ('BLOCK_SCOPE', 'Block Scope', 'Block Scope values', TRUE),
    ('ERROR_SEVERITY', 'Error Severity', 'Error Severity values', TRUE),
    ('VIEW_SOURCE', 'Profile View Source', 'Profile View Source values', TRUE),
    ('REFERRAL_STATUS', 'Referral Status', 'Referral Status values', TRUE),
    ('GIG_APPLICATION_STATUS', 'Gig Application Status', 'Gig Application Status values', TRUE),
    ('GIG_ASSIGNMENT_STATUS', 'Gig Assignment Status', 'Gig Assignment Status values', TRUE),
    ('GIG_PRICING_MODEL', 'Gig Pricing Model', 'Gig Pricing Model values', TRUE),
    ('GIG_RATE_TYPE', 'Gig Rate Type', 'Gig Rate Type values', TRUE),
    ('GIG_AVAILABILITY_TYPE', 'Gig Availability Type', 'Gig Availability Type values', TRUE),
    ('GIG_LIST_TYPE', 'Gig Preference List Type', 'Gig Preference List Type values', TRUE),
    ('SETTLEMENT_STATUS', 'Settlement Status', 'Settlement Status values', TRUE),
    ('PLAN_AUDIENCE', 'Plan Audience', 'Plan Audience values', TRUE),
    ('BILLING_CYCLE', 'Billing Cycle', 'Billing Cycle values', TRUE),
    ('SUBSCRIPTION_PERIOD_STATUS', 'Subscription Period Status', 'Subscription Period Status values', TRUE),
    ('PAYMENT_ORDER_TYPE', 'Payment Order Type', 'Payment Order Type values', TRUE),
    ('INVOICE_STATUS', 'Invoice Status', 'Invoice Status values', TRUE),
    ('REFUND_STATUS', 'Refund Status', 'Refund Status values', TRUE),
    ('DOWNLOAD_FORMAT', 'Download Format', 'Download Format values', TRUE),
    ('DEVICE_TYPE', 'Device Type', 'Device Type values', TRUE),
    ('REVOCATION_REASON', 'Session Revocation Reason', 'Session Revocation Reason values', TRUE),
    ('SOURCING_REQUEST_STATUS', 'Sourcing Request Status', 'Sourcing Request Status values', TRUE),
    ('SOURCING_SHORTLIST_STATUS', 'Sourcing Shortlist Status', 'Sourcing Shortlist Status values', TRUE),
    ('OUTREACH_BATCH_STATUS', 'Outreach Batch Status', 'Outreach Batch Status values', TRUE),
    ('DELIVERY_STATUS', 'Delivery Status', 'Delivery Status values', TRUE),
    ('NOTIFICATION_TYPE', 'Notification Type', 'Notification Type values', TRUE),
    ('DIGEST_FREQUENCY', 'Digest Frequency', 'Digest Frequency values', TRUE),
    ('POST_TYPE', 'Community Post Type', 'Community Post Type values', TRUE),
    ('MODERATION_STATUS', 'Moderation Status', 'Moderation Status values', TRUE),
    ('REACTION_TYPE', 'Reaction Type', 'Reaction Type values', TRUE),
    ('SUPPORT_CATEGORY', 'Support Category', 'Support Category values', TRUE),
    ('TICKET_PRIORITY', 'Ticket Priority', 'Ticket Priority values', TRUE),
    ('TICKET_STATUS', 'Ticket Status', 'Ticket Status values', TRUE),
    ('REFERRAL_EVENT_TYPE', 'Referral Event Type', 'Referral Event Type values', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order)
SELECT lt.id, v.code, v.display_name, v.sort_order
FROM (VALUES
    ('AVAILABILITY_STATUS', 'IMMEDIATELY', 'Immediately Available', 1), ('AVAILABILITY_STATUS', 'SHORT_NOTICE', 'Short Notice', 2), ('AVAILABILITY_STATUS', 'NOT_LOOKING', 'Not Looking', 3),
    ('PROFILE_VISIBILITY', 'PUBLIC', 'Public', 1), ('PROFILE_VISIBILITY', 'PRIVATE', 'Private', 2), ('PROFILE_VISIBILITY', 'RECRUITERS_ONLY', 'Recruiters Only', 3),
    ('REGISTRATION_SOURCE', 'WEB', 'Web', 1), ('REGISTRATION_SOURCE', 'MOBILE_APP', 'Mobile App', 2), ('REGISTRATION_SOURCE', 'REFERRAL', 'Referral', 3),
    ('SKILL_PROFICIENCY', 'BEGINNER', 'Beginner', 1), ('SKILL_PROFICIENCY', 'INTERMEDIATE', 'Intermediate', 2), ('SKILL_PROFICIENCY', 'ADVANCED', 'Advanced', 3), ('SKILL_PROFICIENCY', 'EXPERT', 'Expert', 4),
    ('APPLICATION_SOURCE', 'DIRECT', 'Direct', 1), ('APPLICATION_SOURCE', 'JOB_BOARD', 'Job Board', 2), ('APPLICATION_SOURCE', 'CONSULTANT', 'Consultant', 3), ('APPLICATION_SOURCE', 'REFERRAL', 'Referral', 4),
    ('COMPANY_SIZE', 'SIZE_1_50', '1-50 employees', 1), ('COMPANY_SIZE', 'SIZE_51_200', '51-200 employees', 2), ('COMPANY_SIZE', 'SIZE_201_500', '201-500 employees', 3), ('COMPANY_SIZE', 'SIZE_501_PLUS', 'More than 500 employees', 4),
    ('ORGANISATION_MEMBER_ROLE', 'ADMIN', 'Admin', 1), ('ORGANISATION_MEMBER_ROLE', 'RECRUITER', 'Recruiter', 2), ('ORGANISATION_MEMBER_ROLE', 'CONSULTANT', 'Consultant', 3),
    ('LOCATION_TYPE', 'HEAD_OFFICE', 'Head Office', 1), ('LOCATION_TYPE', 'BRANCH', 'Branch', 2),
    ('REGISTRATION_TYPE', 'GSTIN', 'GSTIN', 1), ('REGISTRATION_TYPE', 'PAN', 'PAN', 2), ('REGISTRATION_TYPE', 'CIN', 'CIN', 3),
    ('CONSENT_TYPE', 'TERMS', 'Terms', 1), ('CONSENT_TYPE', 'DATA_PROCESSING', 'Data Processing', 2), ('CONSENT_TYPE', 'MARKETING', 'Marketing', 3),
    ('CONSENT_CHANNEL', 'WEB', 'Web', 1), ('CONSENT_CHANNEL', 'MOBILE_APP', 'Mobile App', 2),
    ('BLOCK_SCOPE', 'ALL', 'All', 1), ('BLOCK_SCOPE', 'CONTACT', 'Contact', 2),
    ('ERROR_SEVERITY', 'WARNING', 'Warning', 1), ('ERROR_SEVERITY', 'ERROR', 'Error', 2), ('ERROR_SEVERITY', 'CRITICAL', 'Critical', 3),
    ('VIEW_SOURCE', 'SEARCH', 'Search', 1), ('VIEW_SOURCE', 'APPLICATION', 'Application', 2), ('VIEW_SOURCE', 'SHORTLIST', 'Shortlist', 3),
    ('REFERRAL_STATUS', 'SENT', 'Sent', 1), ('REFERRAL_STATUS', 'CONVERTED', 'Converted', 2), ('REFERRAL_STATUS', 'EXPIRED', 'Expired', 3),
    ('GIG_APPLICATION_STATUS', 'SUBMITTED', 'Submitted', 1), ('GIG_APPLICATION_STATUS', 'ACCEPTED', 'Accepted', 2), ('GIG_APPLICATION_STATUS', 'REJECTED', 'Rejected', 3), ('GIG_APPLICATION_STATUS', 'WITHDRAWN', 'Withdrawn', 4),
    ('GIG_ASSIGNMENT_STATUS', 'CONFIRMED', 'Confirmed', 1), ('GIG_ASSIGNMENT_STATUS', 'IN_PROGRESS', 'In Progress', 2), ('GIG_ASSIGNMENT_STATUS', 'COMPLETED', 'Completed', 3),
    ('GIG_PRICING_MODEL', 'FIXED_PRICE', 'Fixed Price', 1), ('GIG_PRICING_MODEL', 'RATE_BASED', 'Rate Based', 2),
    ('GIG_RATE_TYPE', 'HOURLY', 'Hourly', 1), ('GIG_RATE_TYPE', 'DAILY', 'Daily', 2), ('GIG_RATE_TYPE', 'FIXED', 'Fixed', 3),
    ('GIG_AVAILABILITY_TYPE', 'AVAILABLE', 'Available', 1), ('GIG_AVAILABILITY_TYPE', 'UNAVAILABLE', 'Unavailable', 2),
    ('GIG_LIST_TYPE', 'FAVOURITE', 'Favourite', 1), ('GIG_LIST_TYPE', 'BLACKLIST', 'Blacklist', 2),
    ('SETTLEMENT_STATUS', 'PENDING', 'Pending', 1), ('SETTLEMENT_STATUS', 'SETTLED', 'Settled', 2), ('SETTLEMENT_STATUS', 'FAILED', 'Failed', 3),
    ('PLAN_AUDIENCE', 'CANDIDATE', 'Candidate', 1), ('PLAN_AUDIENCE', 'EMPLOYER', 'Employer', 2), ('PLAN_AUDIENCE', 'CONSULTANT', 'Consultant', 3),
    ('BILLING_CYCLE', 'MONTHLY', 'Monthly', 1), ('BILLING_CYCLE', 'QUARTERLY', 'Quarterly', 2), ('BILLING_CYCLE', 'ANNUAL', 'Annual', 3),
    ('SUBSCRIPTION_PERIOD_STATUS', 'ACTIVE', 'Active', 1), ('SUBSCRIPTION_PERIOD_STATUS', 'COMPLETED', 'Completed', 2), ('SUBSCRIPTION_PERIOD_STATUS', 'CANCELLED', 'Cancelled', 3),
    ('PAYMENT_ORDER_TYPE', 'SUBSCRIPTION', 'Subscription', 1), ('PAYMENT_ORDER_TYPE', 'RENEWAL', 'Renewal', 2), ('PAYMENT_ORDER_TYPE', 'WALLET_TOPUP', 'Wallet Topup', 3),
    ('INVOICE_STATUS', 'ISSUED', 'Issued', 1), ('INVOICE_STATUS', 'PAID', 'Paid', 2), ('INVOICE_STATUS', 'VOID', 'Void', 3),
    ('REFUND_STATUS', 'REQUESTED', 'Requested', 1), ('REFUND_STATUS', 'PROCESSED', 'Processed', 2), ('REFUND_STATUS', 'REJECTED', 'Rejected', 3),
    ('DOWNLOAD_FORMAT', 'PDF', 'PDF', 1), ('DOWNLOAD_FORMAT', 'DOCX', 'DOCX', 2),
    ('DEVICE_TYPE', 'DESKTOP', 'Desktop', 1), ('DEVICE_TYPE', 'MOBILE', 'Mobile', 2), ('DEVICE_TYPE', 'TABLET', 'Tablet', 3),
    ('REVOCATION_REASON', 'USER_LOGOUT', 'User Logout', 1), ('REVOCATION_REASON', 'ADMIN_ACTION', 'Admin Action', 2), ('REVOCATION_REASON', 'DEVICE_LOST', 'Device Lost', 3),
    ('SOURCING_REQUEST_STATUS', 'PENDING', 'Pending', 1), ('SOURCING_REQUEST_STATUS', 'ACCEPTED', 'Accepted', 2), ('SOURCING_REQUEST_STATUS', 'DECLINED', 'Declined', 3), ('SOURCING_REQUEST_STATUS', 'EXPIRED', 'Expired', 4),
    ('SOURCING_SHORTLIST_STATUS', 'SUBMITTED', 'Submitted', 1), ('SOURCING_SHORTLIST_STATUS', 'ACCEPTED', 'Accepted', 2), ('SOURCING_SHORTLIST_STATUS', 'REJECTED', 'Rejected', 3),
    ('OUTREACH_BATCH_STATUS', 'DRAFT', 'Draft', 1), ('OUTREACH_BATCH_STATUS', 'SCHEDULED', 'Scheduled', 2), ('OUTREACH_BATCH_STATUS', 'DISPATCHED', 'Dispatched', 3),
    ('DELIVERY_STATUS', 'QUEUED', 'Queued', 1), ('DELIVERY_STATUS', 'DELIVERED', 'Delivered', 2), ('DELIVERY_STATUS', 'READ', 'Read', 3), ('DELIVERY_STATUS', 'FAILED', 'Failed', 4),
    ('NOTIFICATION_TYPE', 'APPLICATION_UPDATE', 'Application Update', 1), ('NOTIFICATION_TYPE', 'JOB_ALERT', 'Job Alert', 2), ('NOTIFICATION_TYPE', 'SOURCING_REQUEST', 'Sourcing Request', 3), ('NOTIFICATION_TYPE', 'BILLING', 'Billing', 4),
    ('DIGEST_FREQUENCY', 'IMMEDIATE', 'Immediate', 1), ('DIGEST_FREQUENCY', 'DAILY', 'Daily', 2), ('DIGEST_FREQUENCY', 'WEEKLY', 'Weekly', 3),
    ('POST_TYPE', 'DISCUSSION', 'Discussion', 1), ('POST_TYPE', 'QUESTION', 'Question', 2), ('POST_TYPE', 'REPLY', 'Reply', 3),
    ('MODERATION_STATUS', 'PENDING', 'Pending', 1), ('MODERATION_STATUS', 'APPROVED', 'Approved', 2), ('MODERATION_STATUS', 'REJECTED', 'Rejected', 3),
    ('REACTION_TYPE', 'LIKE', 'Like', 1), ('REACTION_TYPE', 'HELPFUL', 'Helpful', 2),
    ('SUPPORT_CATEGORY', 'ACCOUNT', 'Account', 1), ('SUPPORT_CATEGORY', 'BILLING', 'Billing', 2), ('SUPPORT_CATEGORY', 'APPLICATIONS', 'Applications', 3),
    ('TICKET_PRIORITY', 'LOW', 'Low', 1), ('TICKET_PRIORITY', 'NORMAL', 'Normal', 2), ('TICKET_PRIORITY', 'HIGH', 'High', 3),
    ('TICKET_STATUS', 'OPEN', 'Open', 1), ('TICKET_STATUS', 'IN_PROGRESS', 'In Progress', 2), ('TICKET_STATUS', 'RESOLVED', 'Resolved', 3),
    ('REFERRAL_EVENT_TYPE', 'SENT', 'Sent', 1), ('REFERRAL_EVENT_TYPE', 'REGISTERED', 'Registered', 2),
    ('CREDENTIAL_TYPE', 'PASSWORD', 'Password', 1), ('CREDENTIAL_TYPE', 'EXTERNAL_IDP', 'External Identity Provider', 2),
    ('ORG_TYPE', 'COMPANY', 'Company', 1), ('ORG_TYPE', 'CONSULTANCY', 'Consultancy', 2), ('ORG_TYPE', 'INSTITUTE', 'Institute', 3),
    ('VERIFICATION_STATUS', 'PENDING', 'Pending', 1), ('VERIFICATION_STATUS', 'VERIFIED', 'Verified', 2), ('VERIFICATION_STATUS', 'REJECTED', 'Rejected', 3),
    ('PUBLISHING_STATUS', 'DRAFT', 'Draft', 1), ('PUBLISHING_STATUS', 'PUBLISHED', 'Published', 2), ('PUBLISHING_STATUS', 'CLOSED', 'Closed', 3),
    ('OUTCOME_TYPE', 'JOINED', 'Joined', 1), ('OUTCOME_TYPE', 'REJECTED', 'Rejected', 2), ('OUTCOME_TYPE', 'WITHDRAWN', 'Withdrawn', 3),
    ('GIG_STATUS', 'OPEN', 'Open', 1), ('GIG_STATUS', 'ASSIGNED', 'Assigned', 2), ('GIG_STATUS', 'IN_PROGRESS', 'In Progress', 3), ('GIG_STATUS', 'COMPLETED', 'Completed', 4), ('GIG_STATUS', 'CANCELLED', 'Cancelled', 5),
    ('SUBSCRIPTION_STATUS', 'ACTIVE', 'Active', 1), ('SUBSCRIPTION_STATUS', 'EXPIRED', 'Expired', 2), ('SUBSCRIPTION_STATUS', 'CANCELLED', 'Cancelled', 3),
    ('PAYMENT_STATUS', 'PENDING', 'Pending', 1), ('PAYMENT_STATUS', 'SUCCEEDED', 'Succeeded', 2), ('PAYMENT_STATUS', 'FAILED', 'Failed', 3), ('PAYMENT_STATUS', 'REFUNDED', 'Refunded', 4),
    ('LICENCE_STATUS', 'ACTIVE', 'Active', 1), ('LICENCE_STATUS', 'SUSPENDED', 'Suspended', 2), ('LICENCE_STATUS', 'EXPIRED', 'Expired', 3),
    ('SEAT_STATUS', 'ALLOCATED', 'Allocated', 1), ('SEAT_STATUS', 'REVOKED', 'Revoked', 2),
    ('LOGIN_RESULT', 'SUCCESS', 'Success', 1), ('LOGIN_RESULT', 'INVALID_CREDENTIALS', 'Invalid Credentials', 2), ('LOGIN_RESULT', 'LIMIT_EXCEEDED', 'Limit Exceeded', 3)
) AS v(type_code, code, display_name, sort_order)
JOIN master_data.lookup_type lt ON lt.code = v.type_code AND lt.deleted_at IS NULL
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

-- 6b. Permissions. These describe intent for the application; the database itself enforces
-- access with grants and row-level security (database/rls_policies.sql).
INSERT INTO administration.permission (code, module_code, resource_name, action_name)
VALUES
    ('USER_MANAGE', 'ADMINISTRATION', 'user_account', 'MANAGE'),
    ('AUDIT_READ', 'ADMINISTRATION', 'audit_log', 'READ'),
    ('ORGANISATION_MANAGE', 'ORGANISATION', 'organisation', 'MANAGE'),
    ('PROFILE_MANAGE_OWN', 'PROFILE', 'candidate', 'MANAGE_OWN'),
    ('PROFILE_DOWNLOAD', 'PROFILE', 'candidate', 'DOWNLOAD'),
    ('JOB_MANAGE', 'JOBS', 'job_posting', 'MANAGE'),
    ('APPLICATION_SUBMIT', 'JOBS', 'application', 'SUBMIT'),
    ('APPLICATION_REVIEW', 'JOBS', 'application', 'REVIEW'),
    ('SOURCING_RESPOND', 'SOURCING', 'sourcing_request', 'RESPOND'),
    ('GIG_REQUEST', 'GIG', 'gig_request', 'MANAGE'),
    ('GIG_APPLY', 'GIG', 'gig_application', 'SUBMIT'),
    ('BILLING_MANAGE', 'SUBSCRIPTIONS', 'subscription', 'MANAGE')
ON CONFLICT DO NOTHING;

INSERT INTO administration.role_permission (role_id, permission_id)
SELECT r.id, p.id
FROM (VALUES
    ('PLATFORM_ADMIN', ARRAY['USER_MANAGE', 'AUDIT_READ', 'ORGANISATION_MANAGE', 'PROFILE_MANAGE_OWN', 'PROFILE_DOWNLOAD', 'JOB_MANAGE', 'APPLICATION_SUBMIT', 'APPLICATION_REVIEW', 'SOURCING_RESPOND', 'GIG_REQUEST', 'GIG_APPLY', 'BILLING_MANAGE']),
    ('CANDIDATE', ARRAY['PROFILE_MANAGE_OWN', 'APPLICATION_SUBMIT']),
    ('EMPLOYER_ADMIN', ARRAY['ORGANISATION_MANAGE', 'PROFILE_DOWNLOAD', 'JOB_MANAGE', 'APPLICATION_REVIEW', 'GIG_REQUEST', 'BILLING_MANAGE']),
    ('RECRUITER', ARRAY['PROFILE_DOWNLOAD', 'JOB_MANAGE', 'APPLICATION_REVIEW', 'GIG_REQUEST']),
    ('CONSULTANT', ARRAY['SOURCING_RESPOND', 'PROFILE_DOWNLOAD']),
    ('GIG_WORKER', ARRAY['GIG_APPLY', 'PROFILE_MANAGE_OWN'])
) AS v(role_code, permission_codes)
JOIN administration.role r ON r.code = v.role_code AND r.deleted_at IS NULL
JOIN administration.permission p ON p.code = ANY (v.permission_codes) AND p.deleted_at IS NULL
ON CONFLICT DO NOTHING;

-- 7. Analytics Dimension Seeds (Application Stages + 2025-2027 Calendar)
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
FROM generate_series('2025-01-01'::DATE, '2027-12-31'::DATE, INTERVAL '1 day') AS d
ON CONFLICT (full_date) DO NOTHING;
