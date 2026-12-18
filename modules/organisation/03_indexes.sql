-- =============================================================================
-- Module 3: organisation — 03_indexes.sql
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS uq_org_legal_name_type ON organisation.organisation (LOWER(legal_name), organisation_type_lookup_value_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_org_loc_single_primary ON organisation.organisation_location (organisation_id) WHERE is_primary = TRUE AND deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_org_reg_type_country ON organisation.organisation_registration (organisation_id, identifier_type_lookup_value_id, country_id) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_org_member_active_pair ON organisation.organisation_member (organisation_id, user_account_id) WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_org_parent_id ON organisation.organisation (parent_organisation_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_org_industry_id ON organisation.organisation (industry_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_org_display_name_trgm ON organisation.organisation USING gin (display_name gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_org_location_city_id ON organisation.organisation_location (city_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_org_member_user_id ON organisation.organisation_member (user_account_id) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_org_verif_rev_org_id ON organisation.organisation_verification_review (organisation_id, reviewed_at DESC);
