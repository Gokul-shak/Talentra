-- Master Data Module Schema
-- Covers: Cities, states, countries, skills, qualifications, industries, job roles, employment types, work types, languages, reference codes, UI translation keys
-- Engine: PostgreSQL

-- ============================================================================
-- COUNTRY
-- ============================================================================
CREATE TABLE country (
    id BIGSERIAL PRIMARY KEY,
    code CHAR(2) NOT NULL UNIQUE,                    -- ISO 3166-1 alpha-2
    name TEXT NOT NULL,                              -- English name
    native_name TEXT,                                -- Name in native script
    phone_code VARCHAR(10) NOT NULL,                 -- E.164 country calling code
    currency_code CHAR(3),                           -- ISO 4217
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_country_code ON country(code);
CREATE INDEX idx_country_is_active ON country(is_active);

-- ============================================================================
-- STATE / PROVINCE
-- ============================================================================
CREATE TABLE state (
    id BIGSERIAL PRIMARY KEY,
    country_id BIGINT NOT NULL REFERENCES country(id) ON DELETE RESTRICT,
    code VARCHAR(10) NOT NULL,                       -- ISO 3166-2 subdivision code
    name TEXT NOT NULL,
    native_name TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_state_country_code UNIQUE (country_id, code)
);

CREATE INDEX idx_state_country_id ON state(country_id);
CREATE INDEX idx_state_is_active ON state(is_active);

-- ============================================================================
-- CITY
-- ============================================================================
CREATE TABLE city (
    id BIGSERIAL PRIMARY KEY,
    state_id BIGINT NOT NULL REFERENCES state(id) ON DELETE RESTRICT,
    name TEXT NOT NULL,
    native_name TEXT,
    latitude DECIMAL(10, 8),                         -- WGS84, 8 decimal places ~ 1.1mm
    longitude DECIMAL(11, 8),
    timezone VARCHAR(50),                            -- IANA timezone identifier
    is_metro BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_city_state_id ON city(state_id);
CREATE INDEX idx_city_is_active ON city(is_active);
CREATE INDEX idx_city_is_metro ON city(is_metro);

-- ============================================================================
-- LANGUAGE
-- ============================================================================
CREATE TABLE language (
    id BIGSERIAL PRIMARY KEY,
    code CHAR(2) NOT NULL UNIQUE,                    -- ISO 639-1
    name TEXT NOT NULL,                              -- English name
    native_name TEXT,                                -- Name in the language itself
    rtl BOOLEAN NOT NULL DEFAULT FALSE,              -- Right-to-left script
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_language_code ON language(code);
CREATE INDEX idx_language_is_active ON language(is_active);

-- ============================================================================
-- CURRENCY
-- ============================================================================
CREATE TABLE currency (
    id BIGSERIAL PRIMARY KEY,
    code CHAR(3) NOT NULL UNIQUE,                    -- ISO 4217
    name TEXT NOT NULL,
    symbol VARCHAR(10),
    minor_unit INTEGER NOT NULL DEFAULT 2,           -- Decimal places
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- INDUSTRY
-- ============================================================================
CREATE TABLE industry (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(20) NOT NULL UNIQUE,                -- e.g., NAICS or custom
    name TEXT NOT NULL,
    description TEXT,
    parent_id BIGINT REFERENCES industry(id) ON DELETE SET NULL,
    level INTEGER NOT NULL DEFAULT 1,                -- Hierarchy level
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_industry_parent_id ON industry(parent_id);
CREATE INDEX idx_industry_is_active ON industry(is_active);

-- ============================================================================
-- JOB_ROLE
-- ============================================================================
CREATE TABLE job_role (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(20) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    industry_id BIGINT REFERENCES industry(id) ON DELETE SET NULL,
    parent_id BIGINT REFERENCES job_role(id) ON DELETE SET NULL,
    level INTEGER NOT NULL DEFAULT 1,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_role_industry_id ON job_role(industry_id);
CREATE INDEX idx_job_role_parent_id ON job_role(parent_id);
CREATE INDEX idx_job_role_is_active ON job_role(is_active);

-- ============================================================================
-- SKILL
-- ============================================================================
CREATE TABLE skill (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,                -- e.g., "python", "project-management"
    name TEXT NOT NULL,
    description TEXT,
    category VARCHAR(50),                            -- e.g., "programming", "soft", "domain"
    parent_id BIGINT REFERENCES skill(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_skill_category ON skill(category);
CREATE INDEX idx_skill_parent_id ON skill(parent_id);
CREATE INDEX idx_skill_is_active ON skill(is_active);

-- ============================================================================
-- QUALIFICATION
-- ============================================================================
CREATE TABLE qualification (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    level VARCHAR(20),                               -- e.g., "diploma", "bachelor", "master", "doctorate", "certification"
    field_of_study VARCHAR(100),
    duration_months INTEGER,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_qualification_level ON qualification(level);
CREATE INDEX idx_qualification_is_active ON qualification(is_active);

-- ============================================================================
-- EMPLOYMENT_TYPE
-- ============================================================================
CREATE TABLE employment_type (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(30) NOT NULL UNIQUE,                -- e.g., "full_time", "part_time", "contract", "internship", "apprentice", "gig"
    name TEXT NOT NULL,
    description TEXT,
    is_gig BOOLEAN NOT NULL DEFAULT FALSE,           -- Distinguishes gig from traditional employment
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- WORK_TYPE
-- ============================================================================
CREATE TABLE work_type (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(30) NOT NULL UNIQUE,                -- e.g., "onsite", "remote", "hybrid"
    name TEXT NOT NULL,
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- JOB_CATEGORY
-- ============================================================================
CREATE TABLE job_category (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(30) NOT NULL UNIQUE,                -- e.g., "gig", "general_staffing", "professional_staffing", "permanent", "apprentice", "campus", "consultant_marketplace", "managed_remote"
    name TEXT NOT NULL,
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- REFERENCE_CODE (Generic lookup for enumerations)
-- ============================================================================
CREATE TABLE reference_code (
    id BIGSERIAL PRIMARY KEY,
    domain VARCHAR(50) NOT NULL,                     -- e.g., "application_status", "verification_status", "payment_status"
    code VARCHAR(50) NOT NULL,
    display_name TEXT NOT NULL,
    description TEXT,
    language_id BIGINT REFERENCES language(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    parent_code VARCHAR(50),                         -- For hierarchical codes
    metadata JSONB,                                  -- Additional attributes
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_reference_code_domain_code_lang UNIQUE (domain, code, language_id)
);

CREATE INDEX idx_reference_code_domain ON reference_code(domain);
CREATE INDEX idx_reference_code_is_active ON reference_code(is_active);
CREATE INDEX idx_reference_code_language_id ON reference_code(language_id);

-- ============================================================================
-- UI_TRANSLATION_KEY
-- ============================================================================
CREATE TABLE ui_translation_key (
    id BIGSERIAL PRIMARY KEY,
    key VARCHAR(200) NOT NULL UNIQUE,                -- e.g., "button.submit", "label.first_name"
    context VARCHAR(100),                            -- Module or screen context
    description TEXT,                                -- Context for translators
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_ui_translation_key_context ON ui_translation_key(context);

-- ============================================================================
-- UI_TRANSLATION
-- ============================================================================
CREATE TABLE ui_translation (
    id BIGSERIAL PRIMARY KEY,
    translation_key_id BIGINT NOT NULL REFERENCES ui_translation_key(id) ON DELETE CASCADE,
    language_id BIGINT NOT NULL REFERENCES language(id) ON DELETE CASCADE,
    value TEXT NOT NULL,
    is_approved BOOLEAN NOT NULL DEFAULT FALSE,
    approved_by BIGINT,
    approved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_ui_translation_key_lang UNIQUE (translation_key_id, language_id)
);

CREATE INDEX idx_ui_translation_language_id ON ui_translation(language_id);
CREATE INDEX idx_ui_translation_is_approved ON ui_translation(is_approved);

-- ============================================================================
-- SALARY_BENCHMARK (Tier 3 - Optional)
-- ============================================================================
CREATE TABLE salary_benchmark (
    id BIGSERIAL PRIMARY KEY,
    job_role_id BIGINT NOT NULL REFERENCES job_role(id) ON DELETE CASCADE,
    city_id BIGINT REFERENCES city(id) ON DELETE SET NULL,
    country_id BIGINT NOT NULL REFERENCES country(id) ON DELETE CASCADE,
    experience_years_min INTEGER NOT NULL DEFAULT 0,
    experience_years_max INTEGER,
    percentile_25 NUMERIC(12, 2),
    percentile_50 NUMERIC(12, 2),
    percentile_75 NUMERIC(12, 2),
    percentile_90 NUMERIC(12, 2),
    currency_id BIGINT NOT NULL REFERENCES currency(id) ON DELETE RESTRICT,
    period VARCHAR(20) NOT NULL DEFAULT 'annual',    -- 'hourly', 'monthly', 'annual'
    source VARCHAR(100),                             -- Data source attribution
    source_url TEXT,
    collected_at DATE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_salary_benchmark_job_role ON salary_benchmark(job_role_id);
CREATE INDEX idx_salary_benchmark_city ON salary_benchmark(city_id);
CREATE INDEX idx_salary_benchmark_country ON salary_benchmark(country_id);
CREATE INDEX idx_salary_benchmark_is_active ON salary_benchmark(is_active);

-- ============================================================================
-- COMPANY_RATING (Tier 3 - Optional)
-- ============================================================================
CREATE TABLE company_rating (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL,                 -- References organisation.organisation (FK added later)
    overall_rating NUMERIC(3, 2) NOT NULL CHECK (overall_rating >= 0 AND overall_rating <= 5),
    culture_rating NUMERIC(3, 2) CHECK (culture_rating >= 0 AND culture_rating <= 5),
    compensation_rating NUMERIC(3, 2) CHECK (compensation_rating >= 0 AND compensation_rating <= 5),
    work_life_balance_rating NUMERIC(3, 2) CHECK (work_life_balance_rating >= 0 AND work_life_balance_rating <= 5),
    management_rating NUMERIC(3, 2) CHECK (management_rating >= 0 AND management_rating <= 5),
    review_count INTEGER NOT NULL DEFAULT 0,
    source VARCHAR(100) NOT NULL,                    -- e.g., "glassdoor", "ambitionbox"
    source_url TEXT,
    collected_at DATE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_company_rating_organisation_id ON company_rating(organisation_id);
CREATE INDEX idx_company_rating_is_active ON company_rating(is_active);

-- ============================================================================
-- VIEW: ACTIVE_LOCATION_HIERARCHY
-- ============================================================================
CREATE OR REPLACE VIEW active_location_hierarchy AS
SELECT
    c.id AS country_id,
    c.code AS country_code,
    c.name AS country_name,
    c.phone_code,
    s.id AS state_id,
    s.code AS state_code,
    s.name AS state_name,
    ci.id AS city_id,
    ci.name AS city_name,
    ci.latitude,
    ci.longitude,
    ci.timezone,
    ci.is_metro
FROM country c
JOIN state s ON s.country_id = c.id AND s.is_active AND s.deleted_at IS NULL
JOIN city ci ON ci.state_id = s.id AND ci.is_active AND ci.deleted_at IS NULL
WHERE c.is_active AND c.deleted_at IS NULL;

-- ============================================================================
-- VIEW: ACTIVE_JOB_ROLES_WITH_INDUSTRY
-- ============================================================================
CREATE OR REPLACE VIEW active_job_roles_with_industry AS
SELECT
    jr.id,
    jr.code,
    jr.name,
    jr.description,
    jr.level,
    i.id AS industry_id,
    i.code AS industry_code,
    i.name AS industry_name
FROM job_role jr
LEFT JOIN industry i ON i.id = jr.industry_id AND i.is_active AND i.deleted_at IS NULL
WHERE jr.is_active AND jr.deleted_at IS NULL;