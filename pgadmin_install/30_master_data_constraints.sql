-- =============================================================================
-- Module 1: master_data — 02_constraints.sql
-- =============================================================================

-- Check constraints
SELECT public.fn_ensure_constraint('master_data', 'country', 'ck_country_iso_alpha2', 'CHECK (iso_alpha2 ~ ''^[A-Z]{2}$'')');
SELECT public.fn_ensure_constraint('master_data', 'country', 'ck_country_iso_alpha3', 'CHECK (iso_alpha3 ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('master_data', 'country', 'ck_country_currency', 'CHECK (default_currency_code IS NULL OR default_currency_code ~ ''^[A-Z]{3}$'')');
SELECT public.fn_ensure_constraint('master_data', 'city', 'ck_city_lat_lon', 'CHECK ((latitude IS NULL OR (latitude BETWEEN -90 AND 90)) AND (longitude IS NULL OR (longitude BETWEEN -180 AND 180)))');
SELECT public.fn_ensure_constraint('master_data', 'skill_category', 'ck_skill_category_no_self', 'CHECK (parent_skill_category_id IS NULL OR parent_skill_category_id <> id)');
SELECT public.fn_ensure_constraint('master_data', 'industry', 'ck_industry_no_self', 'CHECK (parent_industry_id IS NULL OR parent_industry_id <> id)');

-- Unique constraints (non-soft-deleted tables; soft-deleted uniques use partial unique indexes)
SELECT public.fn_ensure_constraint('master_data', 'job_role_industry', 'uq_job_role_industry_pair', 'UNIQUE (job_role_id, industry_id)');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value_translation', 'uq_lkp_val_trans_val_lang', 'UNIQUE (lookup_value_id, language_id)');
SELECT public.fn_ensure_constraint('master_data', 'ui_translation_key', 'uq_ui_translation_key_key', 'UNIQUE (translation_key)');
SELECT public.fn_ensure_constraint('master_data', 'ui_translation', 'uq_ui_translation_key_lang', 'UNIQUE (ui_translation_key_id, language_id)');

-- Foreign keys
SELECT public.fn_ensure_constraint('master_data', 'state', 'fk_state_country', 'FOREIGN KEY (country_id) REFERENCES master_data.country(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'city', 'fk_city_state', 'FOREIGN KEY (state_id) REFERENCES master_data.state(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'skill_category', 'fk_skill_cat_parent', 'FOREIGN KEY (parent_skill_category_id) REFERENCES master_data.skill_category(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'skill', 'fk_skill_skill_category', 'FOREIGN KEY (skill_category_id) REFERENCES master_data.skill_category(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'qualification', 'fk_qual_level_lookup', 'FOREIGN KEY (level_lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'industry', 'fk_industry_parent', 'FOREIGN KEY (parent_industry_id) REFERENCES master_data.industry(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'job_role_industry', 'fk_job_role_ind_role', 'FOREIGN KEY (job_role_id) REFERENCES master_data.job_role(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('master_data', 'job_role_industry', 'fk_job_role_ind_industry', 'FOREIGN KEY (industry_id) REFERENCES master_data.industry(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value', 'fk_lookup_value_type', 'FOREIGN KEY (lookup_type_id) REFERENCES master_data.lookup_type(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value_translation', 'fk_lkp_val_trans_val', 'FOREIGN KEY (lookup_value_id) REFERENCES master_data.lookup_value(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value_translation', 'fk_lkp_val_trans_lang', 'FOREIGN KEY (language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE RESTRICT');
SELECT public.fn_ensure_constraint('master_data', 'ui_translation', 'fk_ui_trans_key', 'FOREIGN KEY (ui_translation_key_id) REFERENCES master_data.ui_translation_key(id) ON UPDATE CASCADE ON DELETE CASCADE');
SELECT public.fn_ensure_constraint('master_data', 'ui_translation', 'fk_ui_trans_lang', 'FOREIGN KEY (language_id) REFERENCES master_data.language(id) ON UPDATE CASCADE ON DELETE RESTRICT');

-- Audit user FKs (SET NULL so user purges do not break reference rows)
SELECT public.fn_ensure_constraint('master_data', 'country', 'fk_country_created_by', 'FOREIGN KEY (created_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'country', 'fk_country_updated_by', 'FOREIGN KEY (updated_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'lookup_type', 'fk_lookup_type_created_by', 'FOREIGN KEY (created_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'lookup_type', 'fk_lookup_type_updated_by', 'FOREIGN KEY (updated_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value', 'fk_lookup_value_created_by', 'FOREIGN KEY (created_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');
SELECT public.fn_ensure_constraint('master_data', 'lookup_value', 'fk_lookup_value_updated_by', 'FOREIGN KEY (updated_by) REFERENCES administration.user_account(id) ON UPDATE CASCADE ON DELETE SET NULL');

-- Triggers for updated_at maintenance
CREATE OR REPLACE TRIGGER trg_country_updated_at BEFORE UPDATE ON master_data.country FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_state_updated_at BEFORE UPDATE ON master_data.state FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_city_updated_at BEFORE UPDATE ON master_data.city FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_skill_category_updated_at BEFORE UPDATE ON master_data.skill_category FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_skill_updated_at BEFORE UPDATE ON master_data.skill FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_qualification_updated_at BEFORE UPDATE ON master_data.qualification FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_industry_updated_at BEFORE UPDATE ON master_data.industry FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_role_updated_at BEFORE UPDATE ON master_data.job_role FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_job_role_industry_updated_at BEFORE UPDATE ON master_data.job_role_industry FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_employment_type_updated_at BEFORE UPDATE ON master_data.employment_type FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_work_type_updated_at BEFORE UPDATE ON master_data.work_type FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_language_updated_at BEFORE UPDATE ON master_data.language FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_lookup_type_updated_at BEFORE UPDATE ON master_data.lookup_type FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_lookup_value_updated_at BEFORE UPDATE ON master_data.lookup_value FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_lkp_val_trans_updated_at BEFORE UPDATE ON master_data.lookup_value_translation FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_ui_trans_key_updated_at BEFORE UPDATE ON master_data.ui_translation_key FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
CREATE OR REPLACE TRIGGER trg_ui_trans_updated_at BEFORE UPDATE ON master_data.ui_translation FOR EACH ROW EXECUTE FUNCTION public.fn_set_updated_at();
