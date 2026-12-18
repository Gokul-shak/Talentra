-- Organisation and Account Module Schema
-- Covers: Employer and client organisations, company details, locations,
-- tax and registration identifiers, verification status, recruiter mapping,
-- account administrators, account status, organisation hierarchy
-- Engine: PostgreSQL

-- ============================================================================
-- ORGANISATION (Core company/entity)
-- ============================================================================
CREATE TABLE organisation (
    id BIGSERIAL PRIMARY KEY,
    parent_organisation_id BIGINT REFERENCES organisation(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    legal_name TEXT,
    trade_name TEXT,
    description TEXT,
    website_url TEXT,
    logo_url TEXT,
    organisation_type VARCHAR(30) NOT NULL,          -- 'employer', 'client', 'agency', 'consultancy', 'educational_institute', 'government', 'non_profit', 'staffing_firm'
    industry_id BIGINT REFERENCES master_data.industry(id) ON DELETE SET NULL,
    company_size_code VARCHAR(20),                   -- '1-10', '11-50', '51-200', '201-500', '501-1000', '1001-5000', '5001-10000', '10000+'
    founded_year INTEGER,
    headquarters_address TEXT,
    headquarters_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    headquarters_state_id BIGINT REFERENCES master_data.state(id) ON DELETE SET NULL,
    headquarters_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    headquarters_postal_code VARCHAR(20),
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'inactive', 'suspended', 'pending_verification', 'blacklisted', 'deleted'
    status_reason TEXT,
    verification_status VARCHAR(30) NOT NULL DEFAULT 'unverified', -- 'unverified', 'pending', 'verified', 'rejected', 'expired'
    verified_at TIMESTAMPTZ,
    verified_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    verification_notes TEXT,
    tax_id VARCHAR(100),                             -- GSTIN, EIN, VAT, etc.
    tax_id_type VARCHAR(30),                         -- 'gstin', 'ein', 'vat', 'pan', 'cin', 'crn'
    tax_id_verified BOOLEAN NOT NULL DEFAULT FALSE,
    tax_id_verified_at TIMESTAMPTZ,
    registration_number VARCHAR(100),                -- Company registration number
    registration_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    registration_date DATE,
    primary_contact_user_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    billing_email VARCHAR(254),
    billing_phone VARCHAR(50),
    billing_address TEXT,
    billing_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    billing_state_id BIGINT REFERENCES master_data.state(id) ON DELETE SET NULL,
    billing_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    billing_postal_code VARCHAR(20),
    default_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    timezone VARCHAR(50) DEFAULT 'UTC',
    language_id BIGINT REFERENCES master_data.language(id) ON DELETE SET NULL,
    settings JSONB,                                  -- Custom settings, feature flags
    metadata JSONB,                                  -- Additional data
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_organisation_parent_id ON organisation(parent_organisation_id);
CREATE INDEX idx_organisation_type ON organisation(organisation_type);
CREATE INDEX idx_organisation_status ON organisation(status);
CREATE INDEX idx_organisation_verification_status ON organisation(verification_status);
CREATE INDEX idx_organisation_industry_id ON organisation(industry_id);
CREATE INDEX idx_organisation_primary_contact ON organisation(primary_contact_user_id);

-- ============================================================================
-- ORGANISATION_LOCATION
-- ============================================================================
CREATE TABLE organisation_location (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,                      -- 'Head Office', 'Branch - Bangalore', 'Remote Hub'
    location_type VARCHAR(30) NOT NULL DEFAULT 'office', -- 'headquarters', 'office', 'branch', 'warehouse', 'remote_hub', 'coworking', 'other'
    address_line1 TEXT NOT NULL,
    address_line2 TEXT,
    city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    state_id BIGINT REFERENCES master_data.state(id) ON DELETE SET NULL,
    country_id BIGINT NOT NULL REFERENCES master_data.country(id) ON DELETE RESTRICT,
    postal_code VARCHAR(20),
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    timezone VARCHAR(50),
    phone_e164 VARCHAR(20),
    email VARCHAR(254),
    contact_person_name TEXT,
    contact_person_role VARCHAR(100),
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    opens_at TIME,                                   -- Local time
    closes_at TIME,
    working_days JSONB,                              -- ["mon", "tue", "wed", "thu", "fri"]
    capacity INTEGER,
    facilities JSONB,                                -- ["parking", "cafeteria", "gym", "accessible"]
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_org_location_org_id ON organisation_location(organisation_id);
CREATE INDEX idx_org_location_city_id ON organisation_location(city_id);
CREATE INDEX idx_org_location_is_primary ON organisation_location(is_primary);

-- ============================================================================
-- ORGANISATION_TAX_IDENTIFIER
-- ============================================================================
CREATE TABLE organisation_tax_identifier (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    identifier_type VARCHAR(30) NOT NULL,            -- 'gstin', 'pan', 'tan', 'cin', 'ein', 'vat', 'vat_eu', 'gst_state', 'professional_tax'
    identifier_value VARCHAR(100) NOT NULL,
    country_id BIGINT NOT NULL REFERENCES master_data.country(id) ON DELETE RESTRICT,
    state_id BIGINT REFERENCES master_data.state(id) ON DELETE SET NULL,  -- For state-specific IDs like GSTIN
    issuing_authority VARCHAR(100),
    issued_date DATE,
    expiry_date DATE,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    verification_document_url TEXT,
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'expired', 'revoked', 'suspended'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_org_tax_id_org_type_country UNIQUE (organisation_id, identifier_type, country_id, state_id)
);

CREATE INDEX idx_org_tax_id_org_id ON organisation_tax_identifier(organisation_id);
CREATE INDEX idx_org_tax_id_type ON organisation_tax_identifier(identifier_type);

-- ============================================================================
-- RECRUITER_MAPPING (Recruiters mapped to organisations)
-- ============================================================================
CREATE TABLE recruiter_mapping (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    recruiter_type VARCHAR(30) NOT NULL DEFAULT 'internal', -- 'internal', 'agency', 'freelance', 'consultant'
    agency_name TEXT,                                -- If agency/freelance
    agency_organisation_id BIGINT REFERENCES organisation(id) ON DELETE SET NULL,
    title VARCHAR(100),
    department VARCHAR(100),
    permissions JSONB,                               -- Custom permissions beyond role
    can_post_jobs BOOLEAN NOT NULL DEFAULT TRUE,
    can_view_all_applications BOOLEAN NOT NULL DEFAULT FALSE,
    can_manage_team BOOLEAN NOT NULL DEFAULT FALSE,
    assigned_job_categories JSONB,                   -- Restricted job categories
    assigned_locations JSONB,                        -- Restricted locations
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'inactive', 'suspended', 'pending_approval'
    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    left_at TIMESTAMPTZ,
    invited_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    approved_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_recruiter_mapping_org_user UNIQUE (organisation_id, user_id)
);

CREATE INDEX idx_recruiter_mapping_org_id ON recruiter_mapping(organisation_id);
CREATE INDEX idx_recruiter_mapping_user_id ON recruiter_mapping(user_id);
CREATE INDEX idx_recruiter_mapping_status ON recruiter_mapping(status);

-- ============================================================================
-- ACCOUNT_ADMINISTRATOR
-- ============================================================================
CREATE TABLE account_administrator (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,
    admin_level VARCHAR(30) NOT NULL DEFAULT 'admin', -- 'owner', 'admin', 'billing_admin', 'hr_admin', 'recruiter_admin'
    permissions JSONB,                               -- Granular permissions
    can_manage_users BOOLEAN NOT NULL DEFAULT TRUE,
    can_manage_billing BOOLEAN NOT NULL DEFAULT FALSE,
    can_manage_subscriptions BOOLEAN NOT NULL DEFAULT FALSE,
    can_view_analytics BOOLEAN NOT NULL DEFAULT TRUE,
    can_manage_integrations BOOLEAN NOT NULL DEFAULT FALSE,
    invited_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    invited_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    accepted_at TIMESTAMPTZ,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'active', 'revoked', 'expired'
    revoked_at TIMESTAMPTZ,
    revoked_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    revoked_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_account_admin_org_user UNIQUE (organisation_id, user_id)
);

CREATE INDEX idx_account_admin_org_id ON account_administrator(organisation_id);
CREATE INDEX idx_account_admin_user_id ON account_administrator(user_id);

-- ============================================================================
-- ORGANISATION_HIERARCHY (Closure table for efficient hierarchy queries)
-- ============================================================================
CREATE TABLE organisation_hierarchy (
    id BIGSERIAL PRIMARY KEY,
    ancestor_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    descendant_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    depth INTEGER NOT NULL,                          -- 0 = self, 1 = direct child, etc.
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_org_hierarchy_ancestor_descendant UNIQUE (ancestor_id, descendant_id)
);

CREATE INDEX idx_org_hierarchy_ancestor ON organisation_hierarchy(ancestor_id);
CREATE INDEX idx_org_hierarchy_descendant ON organisation_hierarchy(descendant_id);

-- ============================================================================
-- ORGANISATION_SETTINGS
-- ============================================================================
CREATE TABLE organisation_settings (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    setting_key VARCHAR(100) NOT NULL,
    setting_value JSONB NOT NULL,
    setting_type VARCHAR(30),                        -- 'json', 'string', 'number', 'boolean', 'encrypted'
    description TEXT,
    is_system BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_org_settings_org_key UNIQUE (organisation_id, setting_key)
);

CREATE INDEX idx_org_settings_org_id ON organisation_settings(organisation_id);

-- ============================================================================
-- ORGANISATION_BRANDING
-- ============================================================================
CREATE TABLE organisation_branding (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    primary_color VARCHAR(7),                        -- Hex color
    secondary_color VARCHAR(7),
    logo_url TEXT,
    logo_dark_url TEXT,
    favicon_url TEXT,
    career_site_subdomain VARCHAR(50) UNIQUE,        -- company.talentra.com
    career_site_custom_domain VARCHAR(100),
    career_site_theme JSONB,                         -- Theme configuration
    email_template_header TEXT,
    email_template_footer TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- ORGANISATION_DOCUMENT
-- ============================================================================
CREATE TABLE organisation_document (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    document_type VARCHAR(50) NOT NULL,              -- 'incorporation_certificate', 'tax_registration', 'address_proof', 'authorization_letter', 'msme_certificate', 'iso_certificate', 'other'
    document_name VARCHAR(200) NOT NULL,
    file_url TEXT NOT NULL,
    file_size_bytes BIGINT,
    mime_type VARCHAR(100),
    issued_by VARCHAR(100),
    issued_date DATE,
    expiry_date DATE,
    verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'expired', 'rejected', 'archived'
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_org_doc_org_id ON organisation_document(organisation_id);
CREATE INDEX idx_org_doc_type ON organisation_document(document_type);

-- ============================================================================
-- COMPANY_REVIEW (Tier 3 - Optional)
-- ============================================================================
CREATE TABLE company_review (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation(id) ON DELETE CASCADE,
    reviewer_user_id BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,  -- Null for anonymous
    reviewer_type VARCHAR(30),                       -- 'employee', 'former_employee', 'candidate', 'contractor'
    overall_rating INTEGER NOT NULL CHECK (overall_rating >= 1 AND overall_rating <= 5),
    culture_rating INTEGER CHECK (culture_rating >= 1 AND culture_rating <= 5),
    compensation_rating INTEGER CHECK (compensation_rating >= 1 AND compensation_rating <= 5),
    work_life_balance_rating INTEGER CHECK (work_life_balance_rating >= 1 AND work_life_balance_rating <= 5),
    management_rating INTEGER CHECK (management_rating >= 1 AND management_rating <= 5),
    pros TEXT,
    cons TEXT,
    advice_to_management TEXT,
    is_anonymous BOOLEAN NOT NULL DEFAULT TRUE,
    is_verified_employee BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(30) NOT NULL DEFAULT 'published', -- 'published', 'pending', 'rejected', 'flagged', 'removed'
    helpful_count INTEGER NOT NULL DEFAULT 0,
    not_helpful_count INTEGER NOT NULL DEFAULT 0,
    employer_response TEXT,
    employer_response_at TIMESTAMPTZ,
    employer_response_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_company_review_org_id ON company_review(organisation_id);
CREATE INDEX idx_company_review_status ON company_review(status);

-- ============================================================================
-- VIEW: ACTIVE_ORGANISATIONS_WITH_RECRUITERS
-- ============================================================================
CREATE OR REPLACE VIEW active_organisations_with_recruiters AS
SELECT
    o.id,
    o.name,
    o.legal_name,
    o.organisation_type,
    o.industry_id,
    i.name AS industry_name,
    o.company_size_code,
    o.verification_status,
    o.status,
    jsonb_agg(
        jsonb_build_object(
            'user_id', rm.user_id,
            'email', u.email,
            'first_name', u.first_name,
            'last_name', u.last_name,
            'recruiter_type', rm.recruiter_type,
            'title', rm.title,
            'can_post_jobs', rm.can_post_jobs
        )
    ) FILTER (WHERE rm.user_id IS NOT NULL) AS recruiters
FROM organisation o
LEFT JOIN master_data.industry i ON i.id = o.industry_id
LEFT JOIN recruiter_mapping rm ON rm.organisation_id = o.id AND rm.status = 'active' AND rm.deleted_at IS NULL
LEFT JOIN administration."user" u ON u.id = rm.user_id AND u.deleted_at IS NULL
WHERE o.status = 'active' AND o.deleted_at IS NULL
GROUP BY o.id, o.name, o.legal_name, o.organisation_type, o.industry_id, i.name, o.company_size_code, o.verification_status, o.status;

-- ============================================================================
-- FUNCTION: MAINTAIN_ORGANISATION_HIERARCHY
-- ============================================================================
CREATE OR REPLACE FUNCTION maintain_organisation_hierarchy()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        -- Self-reference
        INSERT INTO organisation_hierarchy (ancestor_id, descendant_id, depth)
        VALUES (NEW.id, NEW.id, 0);

        -- Ancestors
        IF NEW.parent_organisation_id IS NOT NULL THEN
            INSERT INTO organisation_hierarchy (ancestor_id, descendant_id, depth)
            SELECT ancestor_id, NEW.id, depth + 1
            FROM organisation_hierarchy
            WHERE descendant_id = NEW.parent_organisation_id;
        END IF;
    ELSIF TG_OP = 'UPDATE' AND NEW.parent_organisation_id IS DISTINCT FROM OLD.parent_organisation_id THEN
        -- Remove old hierarchy
        DELETE FROM organisation_hierarchy
        WHERE descendant_id = NEW.id AND ancestor_id != NEW.id;

        -- Self-reference
        INSERT INTO organisation_hierarchy (ancestor_id, descendant_id, depth)
        VALUES (NEW.id, NEW.id, 0);

        -- New ancestors
        IF NEW.parent_organisation_id IS NOT NULL THEN
            INSERT INTO organisation_hierarchy (ancestor_id, descendant_id, depth)
            SELECT ancestor_id, NEW.id, depth + 1
            FROM organisation_hierarchy
            WHERE descendant_id = NEW.parent_organisation_id;
        END IF;
    ELSIF TG_OP = 'DELETE' THEN
        DELETE FROM organisation_hierarchy WHERE descendant_id = OLD.id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_maintain_org_hierarchy
    AFTER INSERT OR UPDATE OR DELETE ON organisation
    FOR EACH ROW EXECUTE FUNCTION maintain_organisation_hierarchy();

-- ============================================================================
-- FUNCTION: GET_ORGANISATION_DESCENDANTS
-- ============================================================================
CREATE OR REPLACE FUNCTION get_organisation_descendants(p_organisation_id BIGINT)
RETURNS TABLE (descendant_id BIGINT, depth INTEGER) AS $$
BEGIN
    RETURN QUERY
    SELECT oh.descendant_id, oh.depth
    FROM organisation_hierarchy oh
    WHERE oh.ancestor_id = p_organisation_id AND oh.depth > 0
    ORDER BY oh.depth;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: GET_ORGANISATION_ANCESTORS
-- ============================================================================
CREATE OR REPLACE FUNCTION get_organisation_ancestors(p_organisation_id BIGINT)
RETURNS TABLE (ancestor_id BIGINT, depth INTEGER) AS $$
BEGIN
    RETURN QUERY
    SELECT oh.ancestor_id, oh.depth
    FROM organisation_hierarchy oh
    WHERE oh.descendant_id = p_organisation_id AND oh.depth > 0
    ORDER BY oh.depth;
END;
$$ LANGUAGE plpgsql;