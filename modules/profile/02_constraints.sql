-- =============================================================================
-- Module 4: profile — 02_constraints.sql
-- =============================================================================

-- Business rule function: Recruiters cannot register candidates on their behalf
CREATE OR REPLACE FUNCTION profile.fn_enforce_candidate_self_reg()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.created_by IS NOT NULL AND NEW.created_by <> NEW.user_account_id THEN
        IF EXISTS (
            SELECT 1
            FROM administration.user_role ur
            JOIN administration.role r ON r.id = ur.role_id
            WHERE ur.user_account_id = NEW.created_by
              AND ur.is_active = TRUE
              AND (ur.expires_at IS NULL OR ur.expires_at > NOW())
              AND r.code IN ('RECRUITER', 'CONSULTANT', 'EMPLOYER_ADMIN')
              AND r.deleted_at IS NULL
        ) THEN
            RAISE EXCEPTION 'Recruiters, employers, or consultants cannot register candidates on their behalf.'
                USING ERRCODE = 'insufficient_privilege';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

-- Business rule function: Blocked parties cannot view the candidate
CREATE OR REPLACE FUNCTION profile.fn_enforce_block_on_prof_view()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_candidate_user_id BIGINT;
BEGIN
    SELECT c.user_account_id INTO v_candidate_user_id
    FROM profile.candidate c
    WHERE c.id = NEW.candidate_id;

    IF EXISTS (
        SELECT 1
        FROM administration.user_block ub
        WHERE ub.blocker_user_account_id = v_candidate_user_id
          AND ub.is_active = TRUE
          AND ub.deleted_at IS NULL
          AND (ub.expires_at IS NULL OR ub.expires_at > NOW())
          AND (
              ub.blocked_user_account_id = NEW.viewer_user_account_id
              OR (NEW.viewer_organisation_id IS NOT NULL AND ub.blocked_organisation_id = NEW.viewer_organisation_id)
          )
    ) THEN
        RAISE EXCEPTION 'Access denied: viewer or organisation is blocked by the candidate.'
            USING ERRCODE = 'insufficient_privilege';
    END IF;
    RETURN NEW;
END;
$$;

-- Email normalization for candidate_referral
CREATE OR REPLACE FUNCTION profile.fn_normalize_referral_email()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.referred_email := LOWER(BTRIM(NEW.referred_email));
    RETURN NEW;
END;
$$;

-- Person names hold up to 150 characters (docket rule group 3). Older installs used 80.
-- 03_indexes.sql recreates the view, which depends on the columns.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'profile' AND table_name = 'candidate'
          AND column_name IN ('first_name', 'middle_name', 'last_name') AND character_maximum_length < 150
    ) THEN
        DROP VIEW IF EXISTS profile.v_active_candidate;
        ALTER TABLE profile.candidate
            ALTER COLUMN first_name TYPE VARCHAR(150),
            ALTER COLUMN middle_name TYPE VARCHAR(150),
            ALTER COLUMN last_name TYPE VARCHAR(150);
    END IF;
END;
$$;

-- Check constraints
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_exp_months_nonneg', 'CHECK (total_experience_months >= 0)');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_notice_nonneg', 'CHECK (notice_period_days IS NULL OR notice_period_days >= 0)');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_comp_score_pct', 'CHECK (profile_completion_score BETWEEN 0.00 AND 100.00)');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_curr_sal_pair', 'CHECK ((current_salary_amount IS NULL AND current_salary_currency IS NULL) OR (current_salary_amount IS NOT NULL AND current_salary_amount >= 0 AND current_salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_exp_sal_pair', 'CHECK ((expected_salary_amount IS NULL AND expected_salary_currency IS NULL) OR (expected_salary_amount IS NOT NULL AND expected_salary_amount >= 0 AND expected_salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'ck_cand_purge_after_req', 'CHECK (scheduled_purge_at IS NULL OR deletion_requested_at IS NULL OR scheduled_purge_at >= deletion_requested_at)');

SELECT public.fn_ensure_constraint('profile', 'candidate_education', 'ck_cand_edu_dates', 'CHECK (end_date IS NULL OR end_date >= start_date)');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'ck_cand_exp_dates', 'CHECK (end_date IS NULL OR end_date >= start_date)');
SELECT public.fn_ensure_constraint('profile', 'candidate_skill', 'ck_cand_skill_years', 'CHECK (years_of_experience IS NULL OR years_of_experience >= 0)');
SELECT public.fn_ensure_constraint('profile', 'candidate_qualification', 'ck_cand_qual_dates', 'CHECK (expiry_date IS NULL OR obtained_date IS NULL OR expiry_date >= obtained_date)');
SELECT public.fn_ensure_constraint('profile', 'candidate_resume', 'ck_cand_resume_ver_pos', 'CHECK (version_number > 0 AND file_size_bytes > 0)');
SELECT public.fn_ensure_constraint('profile', 'candidate_project', 'ck_cand_proj_dates', 'CHECK (end_date IS NULL OR start_date IS NULL OR end_date >= start_date)');
SELECT public.fn_ensure_constraint('profile', 'assessment', 'ck_assessment_scores', 'CHECK (max_score > 0 AND (passing_score IS NULL OR (passing_score >= 0 AND passing_score <= max_score)))');
SELECT public.fn_ensure_constraint('profile', 'candidate_assessment', 'ck_cand_assess_pct', 'CHECK (percentile IS NULL OR percentile BETWEEN 0.00 AND 100.00)');
SELECT public.fn_ensure_constraint('profile', 'candidate_course_enrolment', 'ck_cand_course_pct', 'CHECK (progress_percent BETWEEN 0.00 AND 100.00)');
SELECT public.fn_ensure_constraint('profile', 'candidate_course_enrolment', 'ck_cand_course_dates', 'CHECK (completed_at IS NULL OR completed_at >= enrolled_at)');
SELECT public.fn_ensure_constraint('profile', 'profile_completion_snapshot', 'ck_prof_comp_score', 'CHECK (overall_score BETWEEN 0.00 AND 100.00)');
SELECT public.fn_ensure_constraint('profile', 'candidate_bookmark', 'ck_cand_bookmark_type', 'CHECK (target_entity_type IN (''JOB_POSTING'', ''GIG_REQUEST'', ''ORGANISATION''))');
SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'ck_cand_ref_email_lower', 'CHECK (referred_email = LOWER(referred_email) AND referred_email ~ ''^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}$'')');
SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'ck_cand_ref_conv_after', 'CHECK (converted_at IS NULL OR converted_at >= referred_at)');

-- Unique constraints
SELECT public.fn_ensure_constraint('profile', 'candidate_skill', 'uq_cand_skill_pair', 'UNIQUE (candidate_id, skill_id)');
SELECT public.fn_ensure_constraint('profile', 'candidate_language', 'uq_cand_lang_pair', 'UNIQUE (candidate_id, language_id)');
SELECT public.fn_ensure_constraint('profile', 'candidate_qualification', 'uq_cand_qual_triplet', 'UNIQUE (candidate_id, qualification_id, issuing_authority)');
SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'uq_cand_referral_code', 'UNIQUE (referral_code)');

-- Foreign keys
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_user_account', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_gender_lkp', 'FOREIGN KEY (gender_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_current_city', 'FOREIGN KEY (current_city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_pref_work_type', 'FOREIGN KEY (preferred_work_type_id) REFERENCES master_data.work_type(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_avail_lkp', 'FOREIGN KEY (availability_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_vis_lkp', 'FOREIGN KEY (profile_visibility_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate', 'fk_cand_reg_src_lkp', 'FOREIGN KEY (registration_source_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_contact', 'fk_cand_contact_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_contact', 'fk_cand_contact_type', 'FOREIGN KEY (contact_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_education', 'fk_cand_edu_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_education', 'fk_cand_edu_qual', 'FOREIGN KEY (qualification_id) REFERENCES master_data.qualification(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_education', 'fk_cand_edu_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_education', 'fk_cand_edu_grade_lkp', 'FOREIGN KEY (grade_scale_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_role', 'FOREIGN KEY (job_role_id) REFERENCES master_data.job_role(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_emp_type', 'FOREIGN KEY (employment_type_id) REFERENCES master_data.employment_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_work_type', 'FOREIGN KEY (work_type_id) REFERENCES master_data.work_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_experience', 'fk_cand_exp_city', 'FOREIGN KEY (city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('profile', 'candidate_skill', 'fk_cand_skill_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_skill', 'fk_cand_skill_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_skill', 'fk_cand_skill_prof_lkp', 'FOREIGN KEY (proficiency_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_language', 'fk_cand_lang_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_language', 'fk_cand_lang_lang', 'FOREIGN KEY (language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_language', 'fk_cand_lang_prof_lkp', 'FOREIGN KEY (proficiency_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_qualification', 'fk_cand_qual_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_qualification', 'fk_cand_qual_qual', 'FOREIGN KEY (qualification_id) REFERENCES master_data.qualification(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_resume', 'fk_cand_resume_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_resume', 'fk_cand_resume_tmpl', 'FOREIGN KEY (resume_template_id) REFERENCES profile.resume_template(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('profile', 'candidate_project', 'fk_cand_proj_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'assessment', 'fk_assessment_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_assessment', 'fk_cand_assess_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_assessment', 'fk_cand_assess_assess', 'FOREIGN KEY (assessment_id) REFERENCES profile.assessment(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_assessment', 'fk_cand_assess_status', 'FOREIGN KEY (attempt_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_course_enrolment', 'fk_cand_course_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_course_enrolment', 'fk_cand_course_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_course_enrolment', 'fk_cand_course_status', 'FOREIGN KEY (enrolment_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'profile_completion_snapshot', 'fk_prof_comp_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'profile_view_history', 'fk_prof_view_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'profile_view_history', 'fk_prof_view_viewer', 'FOREIGN KEY (viewer_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'profile_view_history', 'fk_prof_view_org', 'FOREIGN KEY (viewer_organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'profile_view_history', 'fk_prof_view_src_lkp', 'FOREIGN KEY (view_source_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_activity_history', 'fk_cand_act_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'candidate_activity_history', 'fk_cand_act_type_lkp', 'FOREIGN KEY (activity_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('profile', 'candidate_bookmark', 'fk_cand_bkmk_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'profile_shortlist', 'fk_prof_short_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'profile_shortlist', 'fk_prof_short_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('profile', 'profile_shortlist', 'fk_prof_short_creator', 'FOREIGN KEY (created_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'fk_cand_ref_referrer', 'FOREIGN KEY (referrer_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'fk_cand_ref_referred', 'FOREIGN KEY (referred_candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('profile', 'candidate_referral', 'fk_cand_ref_status_lkp', 'FOREIGN KEY (referral_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Triggers
CREATE OR REPLACE TRIGGER trg_candidate_self_reg BEFORE INSERT ON profile.candidate FOR EACH ROW EXECUTE FUNCTION profile.fn_enforce_candidate_self_reg();
CREATE OR REPLACE TRIGGER trg_prof_view_block_guard BEFORE INSERT ON profile.profile_view_history FOR EACH ROW EXECUTE FUNCTION profile.fn_enforce_block_on_prof_view();
CREATE OR REPLACE TRIGGER trg_cand_ref_norm_email BEFORE INSERT OR UPDATE ON profile.candidate_referral FOR EACH ROW EXECUTE FUNCTION profile.fn_normalize_referral_email();

CREATE OR REPLACE TRIGGER trg_candidate_updated_at BEFORE UPDATE ON profile.candidate FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_contact_updated_at BEFORE UPDATE ON profile.candidate_contact FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_edu_updated_at BEFORE UPDATE ON profile.candidate_education FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_exp_updated_at BEFORE UPDATE ON profile.candidate_experience FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_skill_updated_at BEFORE UPDATE ON profile.candidate_skill FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_lang_updated_at BEFORE UPDATE ON profile.candidate_language FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_qual_updated_at BEFORE UPDATE ON profile.candidate_qualification FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_resume_tmpl_updated_at BEFORE UPDATE ON profile.resume_template FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_resume_updated_at BEFORE UPDATE ON profile.candidate_resume FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_project_updated_at BEFORE UPDATE ON profile.candidate_project FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_assessment_updated_at BEFORE UPDATE ON profile.assessment FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_assess_updated_at BEFORE UPDATE ON profile.candidate_assessment FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_course_updated_at BEFORE UPDATE ON profile.candidate_course_enrolment FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_prof_comp_snap_updated_at BEFORE UPDATE ON profile.profile_completion_snapshot FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_prof_view_updated_at BEFORE UPDATE ON profile.profile_view_history FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_act_updated_at BEFORE UPDATE ON profile.candidate_activity_history FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_bookmark_updated_at BEFORE UPDATE ON profile.candidate_bookmark FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_prof_shortlist_updated_at BEFORE UPDATE ON profile.profile_shortlist FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_cand_referral_updated_at BEFORE UPDATE ON profile.candidate_referral FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- Append-only profile view history (docket rule group 10). Direct changes are refused;
-- foreign-key actions (depth > 0), such as erasing a candidate, still work.
CREATE OR REPLACE TRIGGER trg_prof_view_append_only
    BEFORE UPDATE OR DELETE ON profile.profile_view_history
    FOR EACH ROW WHEN (pg_trigger_depth() = 0)
    EXECUTE FUNCTION public.fn_prevent_append_only_mutation();
