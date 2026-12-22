-- =============================================================================
-- Talentra — candidate_lifecycle.sql
-- Purpose : Deletion on request, deletion for inactivity, erasure, data export and
--           log retention (docket rule group 4).
-- Run after audit_triggers.sql. Idempotent. Nothing here runs by itself: schedule
-- administration.fn_run_retention once the retention periods are approved.
--
--   1. profile.fn_request_candidate_deletion   owner or admin; 30-day grace period
--   2. administration.fn_run_retention         admin; erases what is due
--      Delete the returned resume files from object storage, THEN commit. If either
--      step fails, roll back and run it again: the same files are returned.
--
-- Kept after erasure: invoices and ledger (tax law), consent, login history and the
-- audit trail (security evidence), and applications without their personal content.
-- =============================================================================

INSERT INTO master_data.lookup_value (lookup_type_id, code, display_name, sort_order)
SELECT lt.id, v.code, v.display_name, v.sort_order
FROM (VALUES ('ERASE', 'Personal Data Erased', 7), ('EXPORT', 'Personal Data Exported', 8)) AS v(code, display_name, sort_order)
JOIN master_data.lookup_type lt ON lt.code = 'AUDIT_ACTION' AND lt.deleted_at IS NULL
ON CONFLICT DO NOTHING;

-- These tables force row-level security, so the functions' owner needs its own policy.
DO $$
DECLARE
    v_table TEXT;
BEGIN
    FOREACH v_table IN ARRAY ARRAY[
        'administration.user_account', 'profile.candidate', 'profile.candidate_skill', 'profile.candidate_skill_partitioned',
        'jobs_applications.application', 'jobs_applications.application_partitioned'
    ] LOOP
        EXECUTE format('DROP POLICY IF EXISTS lifecycle_owner_policy ON %s', v_table);
        EXECUTE format('CREATE POLICY lifecycle_owner_policy ON %s FOR ALL TO CURRENT_USER USING (TRUE) WITH CHECK (TRUE)', v_table);
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION profile.fn_request_candidate_deletion(p_candidate_id BIGINT)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user BIGINT;
    v_due  TIMESTAMPTZ;
BEGIN
    SELECT user_account_id INTO v_user FROM profile.candidate WHERE id = p_candidate_id AND deleted_at IS NULL;
    PERFORM licences.fn_assert_self_or_admin(v_user);  -- also refuses an unknown candidate
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'Candidate % does not exist.', p_candidate_id USING ERRCODE = 'no_data_found';
    END IF;
    IF EXISTS (SELECT 1 FROM organisation.organisation_member
               WHERE user_account_id = v_user AND is_active AND unassigned_at IS NULL) THEN
        RAISE EXCEPTION 'This user still belongs to an organisation. End the membership first.'
            USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    -- profile.v_active_candidate hides the profile from now on. Clearing both dates
    -- before the due date cancels the request.
    UPDATE profile.candidate
    SET deletion_requested_at = COALESCE(deletion_requested_at, now()),
        scheduled_purge_at = COALESCE(scheduled_purge_at, now() + interval '30 days')
    WHERE id = p_candidate_id
    RETURNING scheduled_purge_at INTO v_due;
    UPDATE licences.user_session
    SET is_active = FALSE, revoked_at = now(), revoked_by_user_account_id = public.fn_app_user_id()
    WHERE user_account_id = v_user AND revoked_at IS NULL;
    RETURN v_due;
END;
$$;

-- Erases one person and returns the storage keys of their resume files.
CREATE OR REPLACE FUNCTION profile.fn_erase_candidate(p_candidate_id BIGINT)
RETURNS TEXT[]
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user  BIGINT;
    v_files TEXT[];
    v_table TEXT;
BEGIN
    PERFORM licences.fn_assert_self_or_admin(NULL);  -- administrators only
    SELECT user_account_id INTO v_user FROM profile.candidate
    WHERE id = p_candidate_id AND deleted_at IS NULL FOR UPDATE;
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'Candidate % does not exist or is already erased.', p_candidate_id USING ERRCODE = 'no_data_found';
    END IF;
    IF EXISTS (SELECT 1 FROM organisation.organisation_member
               WHERE user_account_id = v_user AND is_active AND unassigned_at IS NULL) THEN
        RAISE EXCEPTION 'User % still belongs to an organisation.', v_user USING ERRCODE = 'object_not_in_prerequisite_state';
    END IF;

    SELECT COALESCE(array_agg(file_storage_key ORDER BY id), '{}') INTO v_files
    FROM profile.candidate_resume WHERE candidate_id = p_candidate_id;

    FOREACH v_table IN ARRAY ARRAY[
        'profile.candidate_contact', 'profile.candidate_education', 'profile.candidate_experience', 'profile.candidate_skill',
        'profile.candidate_skill_partitioned', 'profile.candidate_language', 'profile.candidate_qualification', 'profile.candidate_project',
        'profile.candidate_assessment', 'profile.candidate_course_enrolment', 'profile.profile_completion_snapshot',
        'profile.candidate_activity_history', 'profile.candidate_bookmark', 'profile.profile_shortlist',
        'notifications.job_alert_preference'
    ] LOOP
        EXECUTE format('DELETE FROM %s WHERE candidate_id = $1', v_table) USING p_candidate_id;
    END LOOP;
    DELETE FROM jobs_applications.job_search_history WHERE candidate_id = p_candidate_id OR user_account_id = v_user;
    DELETE FROM notifications.notification_delivery WHERE recipient_user_account_id = v_user;
    DELETE FROM administration.user_credential WHERE user_account_id = v_user;

    UPDATE profile.candidate_resume
    SET title = 'Erased', file_storage_key = 'erased/' || id, parsed_summary = NULL, is_active = FALSE,
        deleted_at = COALESCE(deleted_at, now())
    WHERE candidate_id = p_candidate_id;

    -- Applications stay for hiring statistics, without what the candidate or interviewers wrote.
    UPDATE jobs_applications.application
    SET cover_note = NULL, expected_salary_amount = NULL, expected_salary_currency = NULL WHERE candidate_id = p_candidate_id;
    UPDATE jobs_applications.application_partitioned
    SET cover_note = NULL, expected_salary_amount = NULL, expected_salary_currency = NULL WHERE candidate_id = p_candidate_id;
    DELETE FROM jobs_applications.application_answer x USING jobs_applications.application a
    WHERE a.id = x.application_id AND a.candidate_id = p_candidate_id;
    UPDATE jobs_applications.application_shortlist x SET notes = NULL
    FROM jobs_applications.application a WHERE a.id = x.application_id AND a.candidate_id = p_candidate_id;
    UPDATE jobs_applications.application_outcome x SET detailed_notes = NULL
    FROM jobs_applications.application a WHERE a.id = x.application_id AND a.candidate_id = p_candidate_id;
    UPDATE jobs_applications.interview_panelist x SET feedback_notes = NULL
    FROM jobs_applications.interview i JOIN jobs_applications.application a ON a.id = i.application_id
    WHERE i.id = x.interview_id AND a.candidate_id = p_candidate_id;
    UPDATE jobs_applications.interview x SET feedback_summary = NULL
    FROM jobs_applications.application a WHERE a.id = x.application_id AND a.candidate_id = p_candidate_id;
    UPDATE sourcing.sourcing_shortlist SET consultant_notes = NULL WHERE candidate_id = p_candidate_id;

    -- The same person's gig profile, community content and support requests.
    UPDATE gig_marketplace.gig_application x SET proposal_note = NULL
    FROM gig_marketplace.gig_worker_profile w WHERE w.id = x.gig_worker_profile_id AND w.user_account_id = v_user;
    UPDATE gig_marketplace.gig_service_offering x SET title = 'Erased', description = NULL, is_active = FALSE
    FROM gig_marketplace.gig_worker_profile w WHERE w.id = x.gig_worker_profile_id AND w.user_account_id = v_user;
    UPDATE gig_marketplace.gig_worker_profile
    SET display_title = 'Erased', bio = NULL, base_city_id = NULL, is_active = FALSE, deleted_at = COALESCE(deleted_at, now())
    WHERE user_account_id = v_user;
    UPDATE gig_marketplace.gig_rating SET review_comment = NULL
    WHERE rater_user_account_id = v_user OR ratee_user_account_id = v_user;
    UPDATE notifications.community_post SET title = NULL, body = 'Erased', deleted_at = COALESCE(deleted_at, now())
    WHERE author_user_account_id = v_user;
    UPDATE notifications.support_ticket SET subject = 'Erased', description = 'Erased', resolution_summary = NULL
    WHERE reporter_user_account_id = v_user;
    UPDATE profile.candidate_referral SET referred_email = 'erased.' || id || '@erased.invalid'
    WHERE referred_candidate_id = p_candidate_id OR referrer_user_account_id = v_user;
    UPDATE administration.system_error_log SET request_context = NULL WHERE user_account_id = v_user;
    UPDATE licences.user_session
    SET ip_address_hash = NULL, user_agent = NULL, is_active = FALSE, revoked_at = COALESCE(revoked_at, now())
    WHERE user_account_id = v_user;

    UPDATE profile.candidate
    SET first_name = 'Erased', middle_name = NULL, last_name = 'Erased', headline = NULL, bio = NULL, date_of_birth = NULL,
        gender_lookup_value_id = NULL, current_city_id = NULL, preferred_work_type_id = NULL,
        current_salary_amount = NULL, current_salary_currency = NULL, expected_salary_amount = NULL, expected_salary_currency = NULL,
        notice_period_days = NULL, content_language_id = NULL, is_open_to_work = FALSE,
        deletion_requested_at = COALESCE(deletion_requested_at, now()), scheduled_purge_at = NULL, deleted_at = now()
    WHERE id = p_candidate_id;
    UPDATE administration.user_account
    SET email = 'erased.' || id || '@erased.invalid', phone_e164 = NULL, is_email_verified = FALSE, deleted_at = now()
    WHERE id = v_user;

    PERFORM administration.fn_write_audit('ERASE', 'profile', 'candidate', p_candidate_id, NULL,
        jsonb_build_object('user_account_id', v_user, 'resume_files', cardinality(v_files)));
    RETURN v_files;
END;
$$;

-- Everything held about one candidate, as JSON. Lookup ids are replaced by their codes;
-- secrets, hashes and other people's private notes are left out.
CREATE OR REPLACE FUNCTION profile.fn_export_candidate(p_candidate_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_user   BIGINT;
    v_result JSONB := '{}';
    v_rows   JSONB;
    s        RECORD;
BEGIN
    SELECT user_account_id INTO v_user FROM profile.candidate WHERE id = p_candidate_id AND deleted_at IS NULL;
    PERFORM licences.fn_assert_self_or_admin(v_user);
    IF v_user IS NULL THEN
        RAISE EXCEPTION 'Candidate % does not exist.', p_candidate_id USING ERRCODE = 'no_data_found';
    END IF;

    FOR s IN
        SELECT * FROM (VALUES
            ('administration.user_account', 'id', v_user), ('administration.consent_record', 'user_account_id', v_user),
            ('administration.user_block', 'blocker_user_account_id', v_user),
            ('profile.candidate', 'id', p_candidate_id), ('profile.candidate_contact', 'candidate_id', p_candidate_id),
            ('profile.candidate_education', 'candidate_id', p_candidate_id), ('profile.candidate_experience', 'candidate_id', p_candidate_id),
            ('profile.candidate_skill', 'candidate_id', p_candidate_id), ('profile.candidate_language', 'candidate_id', p_candidate_id),
            ('profile.candidate_qualification', 'candidate_id', p_candidate_id), ('profile.candidate_resume', 'candidate_id', p_candidate_id),
            ('profile.candidate_project', 'candidate_id', p_candidate_id), ('profile.candidate_assessment', 'candidate_id', p_candidate_id),
            ('profile.candidate_course_enrolment', 'candidate_id', p_candidate_id), ('profile.candidate_bookmark', 'candidate_id', p_candidate_id),
            ('profile.candidate_activity_history', 'candidate_id', p_candidate_id), ('profile.profile_view_history', 'candidate_id', p_candidate_id),
            ('jobs_applications.application', 'candidate_id', p_candidate_id), ('jobs_applications.job_search_history', 'candidate_id', p_candidate_id),
            ('gig_marketplace.gig_worker_profile', 'user_account_id', v_user),
            ('licences.user_device', 'user_account_id', v_user), ('licences.login_history', 'user_account_id', v_user),
            ('subscriptions.subscription', 'user_account_id', v_user), ('subscriptions.payment_order', 'user_account_id', v_user),
            ('subscriptions.invoice', 'user_account_id', v_user), ('subscriptions.profile_download_history', 'candidate_id', p_candidate_id),
            ('notifications.user_privacy_setting', 'user_account_id', v_user), ('notifications.user_notification_preference', 'user_account_id', v_user),
            ('notifications.job_alert_preference', 'candidate_id', p_candidate_id), ('notifications.notification_delivery', 'recipient_user_account_id', v_user),
            ('notifications.community_post', 'author_user_account_id', v_user), ('notifications.support_ticket', 'reporter_user_account_id', v_user)
        ) AS v(table_name, key_column, key_value)
    LOOP
        EXECUTE format($q$
            SELECT jsonb_agg((
                SELECT jsonb_object_agg(replace(e.key, '_lookup_value_id', ''), COALESCE(to_jsonb(lv.code), e.value))
                FROM jsonb_each(to_jsonb(t)) e
                LEFT JOIN master_data.lookup_value lv
                  ON e.key LIKE '%%\_lookup\_value\_id' AND lv.id = CASE WHEN e.key LIKE '%%\_lookup\_value\_id' THEN (e.value #>> '{}')::BIGINT END
                WHERE e.key NOT LIKE '%%\_hash' AND e.key NOT IN ('created_by', 'updated_by', 'file_storage_key')
            ) ORDER BY t.id)
            FROM %s t WHERE t.%I = $1$q$, s.table_name, s.key_column)
        INTO v_rows USING s.key_value;
        IF v_rows IS NOT NULL THEN
            v_result := v_result || jsonb_build_object(split_part(s.table_name, '.', 2), v_rows);
        END IF;
    END LOOP;

    PERFORM administration.fn_write_audit('EXPORT', 'profile', 'candidate', p_candidate_id, NULL, NULL);
    RETURN v_result;
END;
$$;

-- One batch of retention work; repeat until every count is 0.
CREATE OR REPLACE FUNCTION administration.fn_run_retention(
    p_log_age INTERVAL DEFAULT interval '90 days',
    p_inactive_age INTERVAL DEFAULT interval '24 months',
    p_batch_size INTEGER DEFAULT 1000,
    OUT inactive_scheduled BIGINT,    -- tell these candidates: they have 30 days to return
    OUT candidates_erased BIGINT,
    OUT candidates_failed BIGINT,     -- see administration.system_error_log
    OUT notifications_deleted BIGINT,
    OUT error_logs_deleted BIGINT,
    OUT resume_files TEXT[]           -- delete from object storage, then commit
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
    v_id BIGINT;
BEGIN
    PERFORM licences.fn_assert_self_or_admin(NULL);
    candidates_erased := 0;
    candidates_failed := 0;
    resume_files := '{}';

    -- Erase what was already due, before scheduling anything new.
    FOR v_id IN
        SELECT id FROM profile.candidate
        WHERE scheduled_purge_at <= now() AND deleted_at IS NULL
        ORDER BY scheduled_purge_at LIMIT p_batch_size
    LOOP
        BEGIN
            resume_files := resume_files || profile.fn_erase_candidate(v_id);
            candidates_erased := candidates_erased + 1;
        EXCEPTION WHEN OTHERS THEN  -- one bad record must not stop the others
            candidates_failed := candidates_failed + 1;
            INSERT INTO administration.system_error_log (severity_lookup_value_id, module_code, error_code, error_message)
            SELECT lv.id, 'PROFILE', 'ERASURE_FAILED', format('Candidate %s: %s', v_id, left(SQLERRM, 1000))
            FROM master_data.lookup_value lv JOIN master_data.lookup_type lt ON lt.id = lv.lookup_type_id
            WHERE lt.code = 'ERROR_SEVERITY' AND lv.code = 'ERROR';
        END;
    END LOOP;

    UPDATE profile.candidate SET deletion_requested_at = now(), scheduled_purge_at = now() + interval '30 days'
    WHERE id IN (
        SELECT c.id FROM profile.candidate c
        WHERE c.last_active_at < now() - p_inactive_age AND c.deletion_requested_at IS NULL AND c.deleted_at IS NULL
          AND NOT EXISTS (SELECT 1 FROM organisation.organisation_member om
                          WHERE om.user_account_id = c.user_account_id AND om.is_active AND om.unassigned_at IS NULL)
        LIMIT p_batch_size);
    GET DIAGNOSTICS inactive_scheduled = ROW_COUNT;

    DELETE FROM notifications.notification_delivery WHERE id IN (
        SELECT id FROM notifications.notification_delivery WHERE created_at < now() - p_log_age LIMIT p_batch_size);
    GET DIAGNOSTICS notifications_deleted = ROW_COUNT;
    DELETE FROM administration.system_error_log WHERE id IN (
        SELECT id FROM administration.system_error_log WHERE occurred_at < now() - p_log_age LIMIT p_batch_size);
    GET DIAGNOSTICS error_logs_deleted = ROW_COUNT;
END;
$$;

REVOKE ALL ON FUNCTION profile.fn_request_candidate_deletion(BIGINT), profile.fn_erase_candidate(BIGINT),
    profile.fn_export_candidate(BIGINT), administration.fn_run_retention(INTERVAL, INTERVAL, INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION profile.fn_request_candidate_deletion(BIGINT), profile.fn_erase_candidate(BIGINT),
    profile.fn_export_candidate(BIGINT), administration.fn_run_retention(INTERVAL, INTERVAL, INTEGER) TO talentra_app;
