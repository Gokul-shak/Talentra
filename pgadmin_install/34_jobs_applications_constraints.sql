-- =============================================================================
-- Module 5: jobs_applications — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'ck_job_posting_vacancy_pos', 'CHECK (vacancy_count > 0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'ck_job_posting_exp_range', 'CHECK (min_experience_months >= 0 AND (max_experience_months IS NULL OR max_experience_months >= min_experience_months))');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'ck_job_posting_salary_range', 'CHECK (min_salary_amount IS NULL OR max_salary_amount IS NULL OR max_salary_amount >= min_salary_amount)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'ck_job_posting_salary_curr', 'CHECK (((min_salary_amount IS NULL AND max_salary_amount IS NULL) AND salary_currency IS NULL) OR ((min_salary_amount IS NOT NULL OR max_salary_amount IS NOT NULL) AND salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'ck_job_posting_closed_after', 'CHECK (closed_at IS NULL OR published_at IS NULL OR closed_at >= published_at)');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'ck_job_req_skill_years', 'CHECK (min_years_experience IS NULL OR min_years_experience >= 0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_recruiter_assignment', 'ck_job_rec_assign_dates', 'CHECK (unassigned_at IS NULL OR unassigned_at >= assigned_at)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'ck_app_exp_salary_pair', 'CHECK ((expected_salary_amount IS NULL AND expected_salary_currency IS NULL) OR (expected_salary_amount IS NOT NULL AND expected_salary_amount >= 0 AND expected_salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_answer', 'ck_app_ans_nonempty', 'CHECK (answer_text IS NOT NULL OR answer_json IS NOT NULL)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_shortlist', 'ck_app_short_rank_pos', 'CHECK (rank_order IS NULL OR rank_order > 0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'ck_interview_round_pos', 'CHECK (round_number > 0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'ck_interview_window', 'CHECK (scheduled_end_at > scheduled_start_at)');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'ck_interview_rating_range', 'CHECK (rating_score IS NULL OR rating_score BETWEEN 0.0 AND 10.0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview_panelist', 'ck_panelist_score_range', 'CHECK (score IS NULL OR score BETWEEN 0.0 AND 10.0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_offer', 'ck_job_offer_version_pos', 'CHECK (offer_version > 0)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_offer', 'ck_job_offer_salary_curr', 'CHECK (offered_salary_amount >= 0 AND offered_salary_currency ~ ''^[A-Z]{3}$'' AND (variable_pay_amount IS NULL OR variable_pay_amount >= 0))');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_search_history', 'ck_job_search_res_nonneg', 'CHECK (result_count >= 0)');

-- Composite & standard unique constraints
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'uq_job_posting_id_org', 'UNIQUE (id, organisation_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_work_type', 'uq_job_work_type_pair', 'UNIQUE (job_posting_id, work_type_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_location', 'uq_job_location_pair', 'UNIQUE (job_posting_id, city_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'uq_job_req_skill_pair', 'UNIQUE (job_posting_id, skill_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_qualification', 'uq_job_req_qual_pair', 'UNIQUE (job_posting_id, qualification_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'uq_application_id_job', 'UNIQUE (id, job_posting_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_answer', 'uq_app_ans_app_q', 'UNIQUE (application_id, questionnaire_question_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_shortlist', 'uq_app_shortlist_stage', 'UNIQUE (application_id, shortlist_stage_lookup_value_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview_panelist', 'uq_interview_panel_user', 'UNIQUE (interview_id, user_account_id)');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_outcome', 'uq_app_outcome_app', 'UNIQUE (application_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_hiring_mgr', 'FOREIGN KEY (hiring_manager_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_role', 'FOREIGN KEY (job_role_id) REFERENCES master_data.job_role(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_industry', 'FOREIGN KEY (industry_id) REFERENCES master_data.industry(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_emp_type', 'FOREIGN KEY (employment_type_id) REFERENCES master_data.employment_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_city', 'FOREIGN KEY (primary_city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_sal_period', 'FOREIGN KEY (salary_period_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_posting', 'fk_job_post_pub_status', 'FOREIGN KEY (publishing_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_work_type', 'fk_job_wt_posting', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_work_type', 'fk_job_wt_work_type', 'FOREIGN KEY (work_type_id) REFERENCES master_data.work_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_location', 'fk_job_loc_posting', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_location', 'fk_job_loc_city', 'FOREIGN KEY (city_id) REFERENCES master_data.city(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'fk_job_req_skill_post', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'fk_job_req_skill_skill', 'FOREIGN KEY (skill_id) REFERENCES master_data.skill(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'fk_job_req_skill_lvl', 'FOREIGN KEY (requirement_level_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_skill', 'fk_job_req_skill_prof', 'FOREIGN KEY (min_proficiency_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_qualification', 'fk_job_req_qual_post', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_required_qualification', 'fk_job_req_qual_qual', 'FOREIGN KEY (qualification_id) REFERENCES master_data.qualification(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Composite FKs guarantee recruiters can ONLY be assigned to jobs belonging to their own company
SELECT public.fn_ensure_constraint('jobs_applications', 'job_recruiter_assignment', 'fk_job_rec_post_org', 'FOREIGN KEY (job_posting_id, organisation_id) REFERENCES jobs_applications.job_posting(id, organisation_id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_recruiter_assignment', 'fk_job_rec_member_org', 'FOREIGN KEY (organisation_member_id, organisation_id) REFERENCES organisation.organisation_member(id, organisation_id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'questionnaire', 'fk_quest_org', 'FOREIGN KEY (organisation_id) REFERENCES organisation.organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'questionnaire', 'fk_quest_job_post', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'questionnaire_question', 'fk_quest_q_quest', 'FOREIGN KEY (questionnaire_id) REFERENCES jobs_applications.questionnaire(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'questionnaire_question', 'fk_quest_q_type_lkp', 'FOREIGN KEY (question_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_job_posting', 'FOREIGN KEY (job_posting_id) REFERENCES jobs_applications.job_posting(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_candidate', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_resume', 'FOREIGN KEY (candidate_resume_id) REFERENCES profile.candidate_resume(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_source_lkp', 'FOREIGN KEY (application_source_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_sourcing_req', 'FOREIGN KEY (sourcing_request_id) REFERENCES sourcing.sourcing_request(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'application', 'fk_app_curr_status_lkp', 'FOREIGN KEY (current_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'application_answer', 'fk_app_ans_app', 'FOREIGN KEY (application_id) REFERENCES jobs_applications.application(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_answer', 'fk_app_ans_question', 'FOREIGN KEY (questionnaire_question_id) REFERENCES jobs_applications.questionnaire_question(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'application_status_history', 'fk_app_st_hist_app', 'FOREIGN KEY (application_id) REFERENCES jobs_applications.application(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_status_history', 'fk_app_st_hist_from', 'FOREIGN KEY (from_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_status_history', 'fk_app_st_hist_to', 'FOREIGN KEY (to_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_status_history', 'fk_app_st_hist_actor', 'FOREIGN KEY (changed_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'application_shortlist', 'fk_app_short_app_job', 'FOREIGN KEY (application_id, job_posting_id) REFERENCES jobs_applications.application(id, job_posting_id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_shortlist', 'fk_app_short_actor', 'FOREIGN KEY (shortlisted_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_shortlist', 'fk_app_short_stage_lkp', 'FOREIGN KEY (shortlist_stage_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'fk_interview_app', 'FOREIGN KEY (application_id) REFERENCES jobs_applications.application(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'fk_interview_type_lkp', 'FOREIGN KEY (interview_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'fk_interview_status_lkp', 'FOREIGN KEY (interview_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview', 'fk_interview_rec_lkp', 'FOREIGN KEY (recommendation_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'interview_panelist', 'fk_panelist_interview', 'FOREIGN KEY (interview_id) REFERENCES jobs_applications.interview(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview_panelist', 'fk_panelist_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'interview_panelist', 'fk_panelist_role_lkp', 'FOREIGN KEY (role_in_panel_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_offer', 'fk_job_offer_app', 'FOREIGN KEY (application_id) REFERENCES jobs_applications.application(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_offer', 'fk_job_offer_status_lkp', 'FOREIGN KEY (offer_status_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'application_outcome', 'fk_app_out_app', 'FOREIGN KEY (application_id) REFERENCES jobs_applications.application(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_outcome', 'fk_app_out_type_lkp', 'FOREIGN KEY (outcome_type_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_outcome', 'fk_app_out_reason_lkp', 'FOREIGN KEY (outcome_reason_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('jobs_applications', 'application_outcome', 'fk_app_out_recorder', 'FOREIGN KEY (recorded_by_user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('jobs_applications', 'job_search_history', 'fk_job_search_user', 'FOREIGN KEY (user_account_id) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('jobs_applications', 'job_search_history', 'fk_job_search_cand', 'FOREIGN KEY (candidate_id) REFERENCES profile.candidate(id) ON UPDATE CASCADE ON DELETE SET NULL');

-- Triggers
CREATE OR REPLACE TRIGGER trg_job_posting_updated_at BEFORE UPDATE ON jobs_applications.job_posting FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_work_type_updated_at BEFORE UPDATE ON jobs_applications.job_work_type FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_location_updated_at BEFORE UPDATE ON jobs_applications.job_location FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_req_skill_updated_at BEFORE UPDATE ON jobs_applications.job_required_skill FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_req_qual_updated_at BEFORE UPDATE ON jobs_applications.job_required_qualification FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_rec_assign_updated_at BEFORE UPDATE ON jobs_applications.job_recruiter_assignment FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_questionnaire_updated_at BEFORE UPDATE ON jobs_applications.questionnaire FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_quest_question_updated_at BEFORE UPDATE ON jobs_applications.questionnaire_question FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_application_updated_at BEFORE UPDATE ON jobs_applications.application FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_app_answer_updated_at BEFORE UPDATE ON jobs_applications.application_answer FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_app_shortlist_updated_at BEFORE UPDATE ON jobs_applications.application_shortlist FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_interview_updated_at BEFORE UPDATE ON jobs_applications.interview FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_panelist_updated_at BEFORE UPDATE ON jobs_applications.interview_panelist FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_offer_updated_at BEFORE UPDATE ON jobs_applications.job_offer FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_app_outcome_updated_at BEFORE UPDATE ON jobs_applications.application_outcome FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_search_updated_at BEFORE UPDATE ON jobs_applications.job_search_history FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();

-- Strict append-only immutability on application_status_history
CREATE OR REPLACE TRIGGER trg_app_status_hist_append_only
    BEFORE UPDATE OR DELETE ON jobs_applications.application_status_history
    FOR EACH ROW EXECUTE FUNCTION public.fn_prevent_append_only_mutation();
