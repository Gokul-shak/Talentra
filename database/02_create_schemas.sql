-- =============================================================================
-- Talentra — 02_create_schemas.sql
-- Target RDBMS : PostgreSQL 19
-- Purpose      : Idempotent creation of all 11 bounded module schemas.
--                Non-destructive: preserves all existing schemas and data.
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS master_data;
CREATE SCHEMA IF NOT EXISTS administration;
CREATE SCHEMA IF NOT EXISTS organisation;
CREATE SCHEMA IF NOT EXISTS profile;
CREATE SCHEMA IF NOT EXISTS jobs_applications;
CREATE SCHEMA IF NOT EXISTS gig_marketplace;
CREATE SCHEMA IF NOT EXISTS licences;
CREATE SCHEMA IF NOT EXISTS sourcing;
CREATE SCHEMA IF NOT EXISTS subscriptions;
CREATE SCHEMA IF NOT EXISTS notifications;
CREATE SCHEMA IF NOT EXISTS analytics;

COMMENT ON SCHEMA master_data IS 'Reference taxonomies, geography, skills, job roles, lookup enumerations, and UI translations.';
COMMENT ON SCHEMA administration IS 'User accounts, credentials, RBAC roles/permissions, consent, audit trail, blocking lists, and error logs.';
COMMENT ON SCHEMA organisation IS 'Organisations, hierarchy, locations, tokenised registrations, members, and verification reviews.';
COMMENT ON SCHEMA profile IS 'Candidate profiles, education, experience, skills, resumes, assessments, courses, views, bookmarks, and referrals.';
COMMENT ON SCHEMA jobs_applications IS 'Job requirements, positions, questionnaires, applications, status transitions, interviews, offers, and outcomes.';
COMMENT ON SCHEMA gig_marketplace IS 'Dedicated gig worker profiles, service offerings, availability, requests, bids, assignments, external handoffs, and ratings.';
COMMENT ON SCHEMA licences IS 'Subscription licences, seat allocations, devices, canonical active sessions, login history, and revocation events.';
COMMENT ON SCHEMA sourcing IS 'Consultant sourcing mandates, openness, responses, bulk outreach campaigns, and sourcing shortlists.';
COMMENT ON SCHEMA subscriptions IS 'Plans, entitlements, subscriptions, non-overlapping periods, payment orders, invoices, refunds, wallets, and downloads.';
COMMENT ON SCHEMA notifications IS 'Notification and job alert preferences, privacy settings, delivery logs, community posts, tickets, FAQs, and referral events.';
COMMENT ON SCHEMA analytics IS 'Decoupled dimensional star schema (dimensions, facts, and materialized views) for analytical reporting.';
