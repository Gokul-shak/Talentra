-- Talentra Database Schema - Master Migration
-- Run order: Master Data -> Profile -> Jobs/Applications -> Administration -> Organisation
-- -> Gig Marketplace -> Subscriptions/Payments -> Notifications -> Analytics -> Indexes
-- Engine: PostgreSQL 15+

-- ============================================================================
-- EXTENSIONS
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";
CREATE EXTENSION IF NOT EXISTS "btree_gin";
CREATE EXTENSION IF NOT EXISTS "btree_gist";

-- ============================================================================
-- SCHEMAS (Create schemas if not using search_path)
-- ============================================================================
-- Note: Tables use schema prefixes in their definitions
-- This migration assumes all tables are created in the public schema
-- with schema prefixes as part of table names (e.g., master_data.country)

-- ============================================================================
-- MODULE SCHEMAS (Run in dependency order)
-- ============================================================================

-- 1. MASTER DATA (No dependencies)
\ir ../modules/master_data/schema.sql

-- 2. PROFILE (Depends on master_data)
\ir ../modules/profile/schema.sql

-- 3. JOBS_APPLICATIONS (Depends on master_data, profile)
\ir ../modules/jobs_applications/schema.sql

-- 4. ADMINISTRATION (Depends on master_data)
\ir ../modules/administration/schema.sql

-- 5. ORGANISATION (Depends on master_data, administration)
\ir ../modules/organisation/schema.sql

-- 6. GIG_MARKETPLACE (Depends on master_data, organisation, administration, profile)
\ir ../modules/gig_marketplace/schema.sql

-- 7. SUBSCRIPTIONS_PAYMENTS (Depends on master_data, organisation, administration)
\ir ../modules/subscriptions_payments/schema.sql

-- 8. NOTIFICATIONS (Depends on master_data, administration, organisation, profile, jobs_applications)
\ir ../modules/notifications/schema.sql

-- 9. ANALYTICS (Depends on all transactional modules)
\ir ../modules/analytics/schema.sql

-- 10. INDEXES (Additional indexes for performance)
\ir ../indexes/schema.sql

-- ============================================================================
-- SEED DATA (Run after all schemas)
-- ============================================================================

-- Master data seed
\ir ../seed_data/master_data.sql

-- Administration seed
\ir ../seed_data/administration.sql

-- Organisation seed
\ir ../seed_data/organisation.sql

-- Profile seed
\ir ../seed_data/profile.sql

-- ============================================================================
-- VERIFICATION QUERIES
-- ============================================================================

-- Verify table counts
DO $$
DECLARE
    v_count INTEGER;
    v_table TEXT;
BEGIN
    RAISE NOTICE '=== TABLE VERIFICATION ===';

    -- Master Data
    FOR v_table IN SELECT unnest(ARRAY['country', 'state', 'city', 'language', 'currency', 'industry', 'job_role', 'skill', 'qualification', 'employment_type', 'work_type', 'job_category', 'reference_code', 'ui_translation_key', 'ui_translation', 'salary_benchmark', 'company_rating'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM master_data.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'master_data.%: % rows', v_table, v_count;
    END LOOP;

    -- Profile
    FOR v_table IN SELECT unnest(ARRAY['candidate_profile', 'candidate_contact', 'candidate_address', 'candidate_education', 'candidate_work_experience', 'candidate_skill', 'candidate_language_proficiency', 'resume_template', 'resume_version', 'candidate_project', 'assessment', 'candidate_assessment_score', 'course', 'candidate_course_enrolment', 'profile_completion_rule', 'candidate_profile_view_history', 'candidate_activity_log', 'candidate_shortlist', 'candidate_bookmark', 'referral'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM profile.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'profile.%: % rows', v_table, v_count;
    END LOOP;

    -- Jobs/Applications
    FOR v_table IN SELECT unnest(ARRAY['job_requirement', 'job_position', 'job_questionnaire', 'job_question', 'application', 'application_answer', 'application_status_history', 'interview', 'interview_participant', 'interview_feedback', 'application_offer', 'application_joining', 'candidate_job_search_history', 'candidate_application_history', 'employer_shortlist', 'employer_bookmark', 'job_alert'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM jobs_applications.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'jobs_applications.%: % rows', v_table, v_count;
    END LOOP;

    -- Administration
    FOR v_table IN SELECT unnest(ARRAY['user', 'role', 'permission', 'role_permission', 'user_role', 'session', 'device', 'login_attempt', 'credential', 'consent_record', 'audit_trail', 'blocking_list', 'user_preference'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM administration.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'administration.%: % rows', v_table, v_count;
    END LOOP;

    -- Organisation
    FOR v_table IN SELECT unnest(ARRAY['organisation', 'organisation_location', 'organisation_tax_identifier', 'recruiter_mapping', 'account_administrator', 'organisation_hierarchy', 'organisation_settings', 'organisation_branding', 'organisation_document', 'company_review'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM organisation.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'organisation.%: % rows', v_table, v_count;
    END LOOP;

    -- Gig Marketplace
    FOR v_table IN SELECT unnest(ARRAY['gig_request', 'gig_worker_profile', 'gig_worker_availability', 'gig_application', 'gig_assignment', 'gig_rating', 'gig_worker_favorite', 'gig_worker_blacklist', 'gig_earnings_ledger', 'gig_milestone'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM gig_marketplace.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'gig_marketplace.%: % rows', v_table, v_count;
    END LOOP;

    -- Subscriptions/Payments
    FOR v_table IN SELECT unnest(ARRAY['plan', 'plan_entitlement', 'subscription', 'subscription_period', 'wallet', 'wallet_ledger', 'payment_method', 'payment_order', 'invoice', 'refund', 'profile_download_history', 'outreach_credit_consumption', 'credit_package', 'wallet_recharge'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM subscriptions_payments.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'subscriptions_payments.%: % rows', v_table, v_count;
    END LOOP;

    -- Notifications
    FOR v_table IN SELECT unnest(ARRAY['notification_template', 'notification_template_translation', 'notification_preference', 'job_alert_preference', 'language_preference', 'privacy_setting', 'notification', 'notification_delivery', 'community_post', 'community_post_reaction', 'community_comment', 'community_comment_reaction', 'support_ticket', 'support_ticket_message', 'faq', 'faq_translation', 'referral_event', 'notification_digest'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM notifications.%I WHERE deleted_at IS NULL', v_table) INTO v_count;
        RAISE NOTICE 'notifications.%: % rows', v_table, v_count;
    END LOOP;

    -- Analytics
    FOR v_table IN SELECT unnest(ARRAY['dim_date', 'dim_time', 'dim_candidate', 'dim_organisation', 'dim_job_requirement', 'dim_user', 'dim_gig_worker', 'dim_plan', 'fact_application', 'fact_job_posting', 'fact_profile_view', 'fact_wallet_transaction', 'fact_subscription', 'fact_gig_assignment', 'fact_notification_delivery', 'agg_daily_kpi_summary', 'agg_monthly_org_kpi', 'agg_recruiter_performance', 'agg_candidate_engagement', 'agg_gig_marketplace_kpi'])
    LOOP
        EXECUTE format('SELECT COUNT(*) FROM analytics.%I', v_table) INTO v_count;
        RAISE NOTICE 'analytics.%: % rows', v_table, v_count;
    END LOOP;

    RAISE NOTICE '=== VERIFICATION COMPLETE ===';
END $$;

-- ============================================================================
-- GRANT PERMISSIONS (Adjust for your roles)
-- ============================================================================
-- GRANT USAGE ON SCHEMA public TO talentra_app;
-- GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO talentra_app;
-- GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO talentra_app;
-- GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO talentra_app;

-- ============================================================================
-- COMPLETION MESSAGE
-- ============================================================================
DO $$
BEGIN
    RAISE NOTICE '============================================================';
    RAISE NOTICE 'Talentra Database Schema Migration Complete';
    RAISE NOTICE '============================================================';
    RAISE NOTICE 'Modules deployed:';
    RAISE NOTICE '  - master_data (reference data, enumerations, translations)';
    RAISE NOTICE '  - profile (candidate profiles, skills, experience, resumes)';
    RAISE NOTICE '  - jobs_applications (job postings, applications, pipeline)';
    RAISE NOTICE '  - administration (users, roles, permissions, audit, sessions)';
    RAISE NOTICE '  - organisation (companies, locations, recruiters, hierarchy)';
    RAISE NOTICE '  - gig_marketplace (gig requests, workers, assignments, ratings)';
    RAISE NOTICE '  - subscriptions_payments (plans, subscriptions, wallet, payments)';
    RAISE NOTICE '  - notifications (templates, preferences, deliveries, community)';
    RAISE NOTICE '  - analytics (star schema, dimensions, facts, aggregates)';
    RAISE NOTICE '  - indexes (performance indexes across all modules)';
    RAISE NOTICE '';
    RAISE NOTICE 'Seed data loaded for development/testing';
    RAISE NOTICE 'Queries available in queries/schema.sql';
    RAISE NOTICE '============================================================';
END $$;