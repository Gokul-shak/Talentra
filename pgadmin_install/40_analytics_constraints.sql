-- =============================================================================
-- Module 11: analytics — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('analytics', 'dim_date', 'ck_dim_date_bounds', 'CHECK (day_of_week BETWEEN 1 AND 7 AND month_number BETWEEN 1 AND 12 AND quarter_number BETWEEN 1 AND 4)');
SELECT public.fn_ensure_constraint('analytics', 'dim_job_posting', 'ck_dim_job_salary_curr', 'CHECK (((min_salary_amount IS NULL AND max_salary_amount IS NULL) AND salary_currency IS NULL) OR ((min_salary_amount IS NOT NULL OR max_salary_amount IS NOT NULL) AND salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('analytics', 'dim_candidate', 'ck_dim_cand_comp_pct', 'CHECK (profile_completion_score BETWEEN 0.00 AND 100.00 AND total_experience_months >= 0)');
SELECT public.fn_ensure_constraint('analytics', 'fact_job_demand', 'ck_fact_job_dem_nonneg', 'CHECK (open_vacancies_count >= 0 AND applications_received_count >= 0 AND shortlisted_count >= 0 AND interviews_conducted_count >= 0 AND offers_issued_count >= 0 AND hires_count >= 0)');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'ck_fact_app_pipe_sal', 'CHECK ((offered_salary_amount IS NULL AND salary_currency IS NULL) OR (offered_salary_amount IS NOT NULL AND offered_salary_amount >= 0 AND salary_currency ~ ''^[A-Z]{3}$''))');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'ck_fact_app_pipe_outcome', 'CHECK (NOT (is_hired = TRUE AND is_rejected = TRUE))');
SELECT public.fn_ensure_constraint('analytics', 'fact_revenue_transaction', 'ck_fact_rev_amounts', 'CHECK (currency_code ~ ''^[A-Z]{3}$'' AND tax_amount >= 0)');

-- Unique constraints
SELECT public.fn_ensure_constraint('analytics', 'dim_date', 'uq_dim_date_key', 'UNIQUE (date_key)');
SELECT public.fn_ensure_constraint('analytics', 'dim_date', 'uq_dim_date_full_date', 'UNIQUE (full_date)');
SELECT public.fn_ensure_constraint('analytics', 'dim_organisation', 'uq_dim_org_source_id', 'UNIQUE (source_organisation_id)');
SELECT public.fn_ensure_constraint('analytics', 'dim_job_posting', 'uq_dim_job_source_id', 'UNIQUE (source_job_posting_id)');
SELECT public.fn_ensure_constraint('analytics', 'dim_candidate', 'uq_dim_cand_source_id', 'UNIQUE (source_candidate_id)');
SELECT public.fn_ensure_constraint('analytics', 'dim_application_stage', 'uq_dim_app_stage_code', 'UNIQUE (stage_code)');
SELECT public.fn_ensure_constraint('analytics', 'fact_job_demand', 'uq_fact_job_dem_date_job', 'UNIQUE (date_id, dim_job_posting_id)');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'uq_fact_app_pipe_grain', 'UNIQUE (source_application_id, dim_application_stage_id, stage_date_id)');
SELECT public.fn_ensure_constraint('analytics', 'fact_revenue_transaction', 'uq_fact_rev_source_order', 'UNIQUE (source_payment_order_id)');

-- Star-schema internal foreign keys (intentionally NO runtime FKs into OLTP schemas)
SELECT public.fn_ensure_constraint('analytics', 'fact_job_demand', 'fk_fact_job_dem_date', 'FOREIGN KEY (date_id) REFERENCES analytics.dim_date(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_job_demand', 'fk_fact_job_dem_org', 'FOREIGN KEY (dim_organisation_id) REFERENCES analytics.dim_organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_job_demand', 'fk_fact_job_dem_job', 'FOREIGN KEY (dim_job_posting_id) REFERENCES analytics.dim_job_posting(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_applied_dt', 'FOREIGN KEY (applied_date_id) REFERENCES analytics.dim_date(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_stage_dt', 'FOREIGN KEY (stage_date_id) REFERENCES analytics.dim_date(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_org', 'FOREIGN KEY (dim_organisation_id) REFERENCES analytics.dim_organisation(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_job', 'FOREIGN KEY (dim_job_posting_id) REFERENCES analytics.dim_job_posting(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_cand', 'FOREIGN KEY (dim_candidate_id) REFERENCES analytics.dim_candidate(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_application_pipeline', 'fk_fact_app_stage', 'FOREIGN KEY (dim_application_stage_id) REFERENCES analytics.dim_application_stage(id) ON UPDATE CASCADE ON DELETE RESTRICT');

SELECT public.fn_ensure_constraint('analytics', 'fact_revenue_transaction', 'fk_fact_rev_date', 'FOREIGN KEY (transaction_date_id) REFERENCES analytics.dim_date(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('analytics', 'fact_revenue_transaction', 'fk_fact_rev_org', 'FOREIGN KEY (dim_organisation_id) REFERENCES analytics.dim_organisation(id) ON UPDATE CASCADE ON DELETE SET NULL');

-- Triggers
CREATE OR REPLACE TRIGGER trg_dim_date_updated_at BEFORE UPDATE ON analytics.dim_date FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_dim_org_updated_at BEFORE UPDATE ON analytics.dim_organisation FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_dim_job_updated_at BEFORE UPDATE ON analytics.dim_job_posting FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_dim_cand_updated_at BEFORE UPDATE ON analytics.dim_candidate FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_dim_stage_updated_at BEFORE UPDATE ON analytics.dim_application_stage FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_fact_job_dem_updated_at BEFORE UPDATE ON analytics.fact_job_demand FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_fact_app_pipe_updated_at BEFORE UPDATE ON analytics.fact_application_pipeline FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_fact_rev_tx_updated_at BEFORE UPDATE ON analytics.fact_revenue_transaction FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
