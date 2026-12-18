-- =============================================================================
-- Module 1: master_data — 03_indexes.sql
-- =============================================================================

-- Partial unique business keys (respect soft delete)
CREATE UNIQUE INDEX IF NOT EXISTS uq_country_iso_alpha2 ON master_data.country (iso_alpha2) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_country_iso_alpha3 ON master_data.country (iso_alpha3) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_state_country_name ON master_data.state (country_id, name) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_city_state_name ON master_data.city (state_id, name) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_skill_category_code ON master_data.skill_category (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_skill_code ON master_data.skill (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_skill_name_lower ON master_data.skill (LOWER(name)) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_qualification_code ON master_data.qualification (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_industry_code ON master_data.industry (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_job_role_code ON master_data.job_role (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_employment_type_code ON master_data.employment_type (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_work_type_code ON master_data.work_type (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_language_iso_code ON master_data.language (iso_code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_language_single_default ON master_data.language (is_default) WHERE is_default = TRUE AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_lookup_type_code ON master_data.lookup_type (code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_lookup_value_type_code ON master_data.lookup_value (lookup_type_id, code) WHERE deleted_at IS NULL;

-- Foreign key & search indexes
CREATE INDEX IF NOT EXISTS idx_state_country_id ON master_data.state (country_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_city_state_id ON master_data.city (state_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_city_name_trgm ON master_data.city USING gin (name gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_skill_category_id ON master_data.skill (skill_category_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_skill_name_trgm ON master_data.skill USING gin (name gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_job_role_industry_ind_id ON master_data.job_role_industry (industry_id);
CREATE INDEX IF NOT EXISTS idx_lookup_value_type_sort ON master_data.lookup_value (lookup_type_id, sort_order) WHERE deleted_at IS NULL AND is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_lkp_val_trans_lang_id ON master_data.lookup_value_translation (language_id);
CREATE INDEX IF NOT EXISTS idx_ui_trans_lang_id ON master_data.ui_translation (language_id);
