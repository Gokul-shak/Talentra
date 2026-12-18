-- Profile Module Schema
-- Covers: Candidate identity and contact, education, work experience, skills, languages,
-- resume versions and templates, profile projects, assessments and scores,
-- course enrolments, profile completion scoring, profile view history,
-- candidate activity log, shortlist and bookmark history, referral tracking
-- Engine: PostgreSQL

-- ============================================================================
-- CANDIDATE_PROFILE (Core identity - links to administration.user)
-- ============================================================================
CREATE TABLE candidate_profile (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE,                  -- FK to administration.user (added later)
    first_name TEXT NOT NULL,
    middle_name TEXT,
    last_name TEXT,
    display_name TEXT,                               -- Computed or preferred display name
    date_of_birth DATE,
    gender VARCHAR(20),                              -- 'male', 'female', 'non_binary', 'prefer_not_to_say', 'other'
    marital_status VARCHAR(20),
    nationality_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    national_id_type VARCHAR(50),                    -- e.g., 'passport', 'aadhaar', 'ssn', 'national_id'
    national_id_encrypted TEXT,                      -- Encrypted/tokenized sensitive identifier
    national_id_verified BOOLEAN NOT NULL DEFAULT FALSE,
    national_id_verified_at TIMESTAMPTZ,
    headline VARCHAR(200),                           -- Professional headline
    summary TEXT,                                    -- Professional summary / bio
    current_salary_min NUMERIC(12, 2),
    current_salary_max NUMERIC(12, 2),
    current_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    expected_salary_min NUMERIC(12, 2),
    expected_salary_max NUMERIC(12, 2),
    expected_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    notice_period_days INTEGER,
    willingness_to_relocate BOOLEAN NOT NULL DEFAULT FALSE,
    preferred_locations JSONB,                       -- Array of city_ids or custom locations
    preferred_job_categories JSONB,                  -- Array of job_category codes
    preferred_employment_types JSONB,                -- Array of employment_type codes
    preferred_work_types JSONB,                      -- Array of work_type codes
    profile_completion_score INTEGER NOT NULL DEFAULT 0 CHECK (profile_completion_score >= 0 AND profile_completion_score <= 100),
    profile_completion_updated_at TIMESTAMPTZ,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,         -- Visible to recruiters/employers
    is_actively_looking BOOLEAN NOT NULL DEFAULT TRUE,
    last_active_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_candidate_profile_user_id ON candidate_profile(user_id);
CREATE INDEX idx_candidate_profile_is_public ON candidate_profile(is_public);
CREATE INDEX idx_candidate_profile_is_actively_looking ON candidate_profile(is_actively_looking);
CREATE INDEX idx_candidate_profile_last_active_at ON candidate_profile(last_active_at);
CREATE INDEX idx_candidate_profile_completion_score ON candidate_profile(profile_completion_score);

-- ============================================================================
-- CANDIDATE_CONTACT
-- ============================================================================
CREATE TABLE candidate_contact (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    contact_type VARCHAR(20) NOT NULL,               -- 'email', 'phone', 'whatsapp', 'linkedin', 'portfolio', 'github', 'other'
    value TEXT NOT NULL,                             -- Email, phone in E.164, URL, etc.
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT,
    country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,  -- For phone numbers
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_candidate_contact_profile_type_primary UNIQUE (candidate_profile_id, contact_type, is_primary) DEFERRABLE INITIALLY DEFERRED
);

CREATE INDEX idx_candidate_contact_profile_id ON candidate_contact(candidate_profile_id);
CREATE INDEX idx_candidate_contact_type ON candidate_contact(contact_type);
CREATE INDEX idx_candidate_contact_is_verified ON candidate_contact(is_verified);

-- ============================================================================
-- CANDIDATE_ADDRESS
-- ============================================================================
CREATE TABLE candidate_address (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    address_type VARCHAR(20) NOT NULL,               -- 'current', 'permanent', 'preferred', 'mailing'
    line1 TEXT NOT NULL,
    line2 TEXT,
    city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    state_id BIGINT REFERENCES master_data.state(id) ON DELETE SET NULL,
    country_id BIGINT NOT NULL REFERENCES master_data.country(id) ON DELETE RESTRICT,
    postal_code VARCHAR(20),
    latitude DECIMAL(10, 8),
    longitude DECIMAL(11, 8),
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_candidate_address_profile_id ON candidate_address(candidate_profile_id);
CREATE INDEX idx_candidate_address_type ON candidate_address(address_type);

-- ============================================================================
-- CANDIDATE_EDUCATION
-- ============================================================================
CREATE TABLE candidate_education (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    qualification_id BIGINT REFERENCES master_data.qualification(id) ON DELETE SET NULL,
    institution_name TEXT NOT NULL,
    field_of_study VARCHAR(100),
    specialization VARCHAR(100),
    grade VARCHAR(20),                               -- GPA, percentage, class, CGPA
    start_date DATE NOT NULL,
    end_date DATE,
    is_current BOOLEAN NOT NULL DEFAULT FALSE,
    description TEXT,                                -- Thesis, projects, achievements
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_education_dates CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE INDEX idx_candidate_education_profile_id ON candidate_education(candidate_profile_id);
CREATE INDEX idx_candidate_education_qualification_id ON candidate_education(qualification_id);

-- ============================================================================
-- CANDIDATE_WORK_EXPERIENCE
-- ============================================================================
CREATE TABLE candidate_work_experience (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    company_name TEXT NOT NULL,
    company_organisation_id BIGINT,                  -- FK to organisation.organisation (added later)
    job_role_id BIGINT REFERENCES master_data.job_role(id) ON DELETE SET NULL,
    employment_type_id BIGINT REFERENCES master_data.employment_type(id) ON DELETE SET NULL,
    work_type_id BIGINT REFERENCES master_data.work_type(id) ON DELETE SET NULL,
    title VARCHAR(150) NOT NULL,
    description TEXT,
    location_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    location_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    start_date DATE NOT NULL,
    end_date DATE,
    is_current BOOLEAN NOT NULL DEFAULT FALSE,
    salary_min NUMERIC(12, 2),
    salary_max NUMERIC(12, 2),
    currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    reporting_manager_name TEXT,
    reporting_manager_contact_id BIGINT,             -- FK to candidate_contact (if on platform)
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_work_exp_dates CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE INDEX idx_candidate_work_exp_profile_id ON candidate_work_experience(candidate_profile_id);
CREATE INDEX idx_candidate_work_exp_company ON candidate_work_experience(company_name);
CREATE INDEX idx_candidate_work_exp_job_role_id ON candidate_work_experience(job_role_id);
CREATE INDEX idx_candidate_work_exp_is_current ON candidate_work_experience(is_current);

-- ============================================================================
-- CANDIDATE_SKILL
-- ============================================================================
CREATE TABLE candidate_skill (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    skill_id BIGINT NOT NULL REFERENCES master_data.skill(id) ON DELETE CASCADE,
    proficiency_level VARCHAR(20),                   -- 'beginner', 'intermediate', 'advanced', 'expert'
    years_experience NUMERIC(4, 1),                  -- e.g., 3.5
    last_used_date DATE,
    is_primary BOOLEAN NOT NULL DEFAULT FALSE,       -- Top skills
    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
    verified_at TIMESTAMPTZ,
    verified_by BIGINT,
    source VARCHAR(30),                              -- 'self_declared', 'assessment', 'endorsed', 'inferred'
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_candidate_skill_profile_skill UNIQUE (candidate_profile_id, skill_id)
);

CREATE INDEX idx_candidate_skill_profile_id ON candidate_skill(candidate_profile_id);
CREATE INDEX idx_candidate_skill_skill_id ON candidate_skill(skill_id);
CREATE INDEX idx_candidate_skill_is_primary ON candidate_skill(is_primary);

-- ============================================================================
-- CANDIDATE_LANGUAGE_PROFICIENCY
-- ============================================================================
CREATE TABLE candidate_language_proficiency (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    language_id BIGINT NOT NULL REFERENCES master_data.language(id) ON DELETE CASCADE,
    reading_level VARCHAR(20),                       -- 'native', 'fluent', 'professional', 'conversational', 'basic'
    writing_level VARCHAR(20),
    speaking_level VARCHAR(20),
    listening_level VARCHAR(20),
    certification_name VARCHAR(100),                 -- e.g., 'IELTS', 'TOEFL', 'DELF'
    certification_score VARCHAR(20),
    certification_date DATE,
    is_native BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_candidate_lang_profile_lang UNIQUE (candidate_profile_id, language_id)
);

CREATE INDEX idx_candidate_lang_profile_id ON candidate_language_proficiency(candidate_profile_id);

-- ============================================================================
-- RESUME_TEMPLATE
-- ============================================================================
CREATE TABLE resume_template (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    structure JSONB NOT NULL,                        -- Section definitions, ordering, styling
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- RESUME_VERSION
-- ============================================================================
CREATE TABLE resume_version (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    template_id BIGINT REFERENCES resume_template(id) ON DELETE SET NULL,
    version_number INTEGER NOT NULL DEFAULT 1,
    title VARCHAR(200),
    content JSONB NOT NULL,                          -- Structured resume data
    rendered_pdf_url TEXT,                           -- S3/Storage URL for generated PDF
    rendered_html TEXT,                              -- HTML version
    file_size_bytes BIGINT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_resume_version_profile_version UNIQUE (candidate_profile_id, version_number)
);

CREATE INDEX idx_resume_version_profile_id ON resume_version(candidate_profile_id);
CREATE INDEX idx_resume_version_is_default ON resume_version(is_default);

-- ============================================================================
-- CANDIDATE_PROJECT
-- ============================================================================
CREATE TABLE candidate_project (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    resume_version_id BIGINT REFERENCES resume_version(id) ON DELETE SET NULL,
    name VARCHAR(200) NOT NULL,
    description TEXT,
    role VARCHAR(100),
    start_date DATE NOT NULL,
    end_date DATE,
    is_current BOOLEAN NOT NULL DEFAULT FALSE,
    project_url TEXT,
    repository_url TEXT,
    technologies JSONB,                              -- Array of skill_ids or technology names
    team_size INTEGER,
    outcome TEXT,                                    -- Results, metrics, impact
    visibility VARCHAR(20) NOT NULL DEFAULT 'public', -- 'public', 'private', 'connections_only'
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_project_dates CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE INDEX idx_candidate_project_profile_id ON candidate_project(candidate_profile_id);

-- ============================================================================
-- ASSESSMENT
-- ============================================================================
CREATE TABLE assessment (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    provider VARCHAR(100),                           -- Internal or third-party
    category VARCHAR(50),                            -- 'aptitude', 'technical', 'psychometric', 'language', 'domain'
    duration_minutes INTEGER,
    max_score NUMERIC(6, 2),
    passing_score NUMERIC(6, 2),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- CANDIDATE_ASSESSMENT_SCORE
-- ============================================================================
CREATE TABLE candidate_assessment_score (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    assessment_id BIGINT NOT NULL REFERENCES assessment(id) ON DELETE CASCADE,
    score NUMERIC(6, 2) NOT NULL,
    max_score NUMERIC(6, 2) NOT NULL,
    percentile NUMERIC(5, 2),                        -- Percentile among test takers
    badge VARCHAR(50),                               -- e.g., 'gold', 'silver', 'bronze', 'certified'
    taken_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    certificate_url TEXT,
    metadata JSONB,                                  -- Section-wise scores, time taken, etc.
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_candidate_assessment_profile_id ON candidate_assessment_score(candidate_profile_id);
CREATE INDEX idx_candidate_assessment_assessment_id ON candidate_assessment_score(assessment_id);

-- ============================================================================
-- COURSE
-- ============================================================================
CREATE TABLE course (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    provider VARCHAR(100),
    category VARCHAR(50),
    duration_hours NUMERIC(6, 1),
    level VARCHAR(20),                               -- 'beginner', 'intermediate', 'advanced'
    skills_covered JSONB,                            -- Array of skill_ids
    certificate_template_url TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- CANDIDATE_COURSE_ENROLMENT
-- ============================================================================
CREATE TABLE candidate_course_enrolment (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    course_id BIGINT NOT NULL REFERENCES course(id) ON DELETE CASCADE,
    status VARCHAR(30) NOT NULL DEFAULT 'enrolled',  -- 'enrolled', 'in_progress', 'completed', 'dropped', 'certified'
    enrolled_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    progress_percentage INTEGER NOT NULL DEFAULT 0 CHECK (progress_percentage >= 0 AND progress_percentage <= 100),
    score NUMERIC(5, 2),
    certificate_url TEXT,
    certificate_issued_at TIMESTAMPTZ,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_candidate_course_profile_id ON candidate_course_enrolment(candidate_profile_id);
CREATE INDEX idx_candidate_course_course_id ON candidate_course_enrolment(course_id);
CREATE INDEX idx_candidate_course_status ON candidate_course_enrolment(status);

-- ============================================================================
-- PROFILE_COMPLETION_RULE
-- ============================================================================
CREATE TABLE profile_completion_rule (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT,
    section VARCHAR(50) NOT NULL,                    -- 'basic_info', 'contact', 'education', 'experience', 'skills', 'projects', 'resume'
    weight INTEGER NOT NULL DEFAULT 10,              -- Weight out of 100
    is_mandatory BOOLEAN NOT NULL DEFAULT FALSE,
    validation_query TEXT,                           -- SQL or expression to validate completion
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- CANDIDATE_PROFILE_VIEW_HISTORY
-- ============================================================================
CREATE TABLE candidate_profile_view_history (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    viewer_user_id BIGINT NOT NULL,                  -- FK to administration.user (recruiter/employer)
    viewer_type VARCHAR(30) NOT NULL,                -- 'recruiter', 'employer', 'consultant', 'admin'
    viewer_organisation_id BIGINT,                   -- FK to organisation.organisation
    job_requirement_id BIGINT,                       -- FK to jobs_applications.job_requirement (if viewed from job context)
    viewed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    view_duration_seconds INTEGER,
    sections_viewed JSONB,                           -- Which sections were viewed
    credit_deducted NUMERIC(10, 2) DEFAULT 0,        -- Credits consumed for this view
    ip_address INET,
    user_agent TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_profile_view_candidate_id ON candidate_profile_view_history(candidate_profile_id);
CREATE INDEX idx_profile_view_viewer_id ON candidate_profile_view_history(viewer_user_id);
CREATE INDEX idx_profile_view_viewed_at ON candidate_profile_view_history(viewed_at);
CREATE INDEX idx_profile_view_job_req_id ON candidate_profile_view_history(job_requirement_id);

-- ============================================================================
-- CANDIDATE_ACTIVITY_LOG
-- ============================================================================
CREATE TABLE candidate_activity_log (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    activity_type VARCHAR(50) NOT NULL,              -- 'login', 'profile_update', 'resume_upload', 'resume_download', 'job_apply', 'job_save', 'assessment_taken', 'course_enrolled', 'skill_added', 'preference_changed'
    activity_subtype VARCHAR(50),
    description TEXT,
    metadata JSONB,                                  -- Flexible payload: field changes, file info, etc.
    ip_address INET,
    user_agent TEXT,
    device_id VARCHAR(100),                          -- FK to administration.device
    session_id BIGINT,                               -- FK to administration.session
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_candidate_activity_profile_id ON candidate_activity_log(candidate_profile_id);
CREATE INDEX idx_candidate_activity_type ON candidate_activity_log(activity_type);
CREATE INDEX idx_candidate_activity_created_at ON candidate_activity_log(created_at);
CREATE INDEX idx_candidate_activity_device_id ON candidate_activity_log(device_id);

-- ============================================================================
-- CANDIDATE_SHORTLIST (Candidate's saved jobs)
-- ============================================================================
CREATE TABLE candidate_shortlist (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    job_requirement_id BIGINT NOT NULL,              -- FK to jobs_applications.job_requirement
    notes TEXT,
    tags JSONB,                                      -- Custom tags
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_candidate_shortlist_profile_job UNIQUE (candidate_profile_id, job_requirement_id)
);

CREATE INDEX idx_candidate_shortlist_profile_id ON candidate_shortlist(candidate_profile_id);
CREATE INDEX idx_candidate_shortlist_job_req_id ON candidate_shortlist(job_requirement_id);

-- ============================================================================
-- CANDIDATE_BOOKMARK (Candidate's bookmarked employers/companies)
-- ============================================================================
CREATE TABLE candidate_bookmark (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    organisation_id BIGINT NOT NULL,                 -- FK to organisation.organisation
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_candidate_bookmark_profile_org UNIQUE (candidate_profile_id, organisation_id)
);

CREATE INDEX idx_candidate_bookmark_profile_id ON candidate_bookmark(candidate_profile_id);

-- ============================================================================
-- REFERRAL
-- ============================================================================
CREATE TABLE referral (
    id BIGSERIAL PRIMARY KEY,
    referrer_candidate_profile_id BIGINT NOT NULL REFERENCES candidate_profile(id) ON DELETE CASCADE,
    referred_candidate_profile_id BIGINT REFERENCES candidate_profile(id) ON DELETE SET NULL,  -- Null if referred candidate not yet on platform
    referred_email TEXT,                             -- Email of referred person (if not on platform)
    referred_phone TEXT,                             -- Phone in E.164
    job_requirement_id BIGINT,                       -- FK to jobs_applications.job_requirement (if job-specific)
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'signed_up', 'applied', 'hired', 'rejected', 'expired'
    referral_code VARCHAR(20) NOT NULL UNIQUE,
    reward_credits NUMERIC(10, 2) DEFAULT 0,
    reward_paid_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_referral_referrer_id ON referral(referrer_candidate_profile_id);
CREATE INDEX idx_referral_referred_id ON referral(referred_candidate_profile_id);
CREATE INDEX idx_referral_status ON referral(status);
CREATE INDEX idx_referral_code ON referral(referral_code);

-- ============================================================================
-- VIEW: CANDIDATE_PROFILE_SUMMARY
-- ============================================================================
CREATE OR REPLACE VIEW candidate_profile_summary AS
SELECT
    cp.id,
    cp.user_id,
    cp.first_name,
    cp.last_name,
    cp.display_name,
    cp.headline,
    cp.profile_completion_score,
    cp.is_public,
    cp.is_actively_looking,
    cp.last_active_at,
    COUNT(DISTINCT ce.id) AS education_count,
    COUNT(DISTINCT cwe.id) AS work_experience_count,
    COUNT(DISTINCT cs.id) AS skill_count,
    COUNT(DISTINCT rv.id) AS resume_count,
    MAX(rv.created_at) AS latest_resume_at
FROM candidate_profile cp
LEFT JOIN candidate_education ce ON ce.candidate_profile_id = cp.id AND ce.deleted_at IS NULL
LEFT JOIN candidate_work_experience cwe ON cwe.candidate_profile_id = cp.id AND cwe.deleted_at IS NULL
LEFT JOIN candidate_skill cs ON cs.candidate_profile_id = cp.id AND cs.deleted_at IS NULL
LEFT JOIN resume_version rv ON rv.candidate_profile_id = cp.id AND rv.deleted_at IS NULL
WHERE cp.deleted_at IS NULL
GROUP BY cp.id, cp.user_id, cp.first_name, cp.last_name, cp.display_name, cp.headline, cp.profile_completion_score, cp.is_public, cp.is_actively_looking, cp.last_active_at;

-- ============================================================================
-- FUNCTION: CALCULATE_PROFILE_COMPLETION
-- ============================================================================
CREATE OR REPLACE FUNCTION calculate_profile_completion(p_candidate_profile_id BIGINT)
RETURNS INTEGER AS $$
DECLARE
    v_score INTEGER := 0;
    v_total_weight INTEGER := 0;
    v_rule RECORD;
BEGIN
    FOR v_rule IN SELECT * FROM profile_completion_rule WHERE is_active AND deleted_at IS NULL LOOP
        v_total_weight := v_total_weight + v_rule.weight;
        -- Execute validation query for each rule
        -- This is a simplified version; real implementation would evaluate the validation_query
        IF v_rule.section = 'basic_info' THEN
            IF EXISTS (SELECT 1 FROM candidate_profile WHERE id = p_candidate_profile_id AND first_name IS NOT NULL AND last_name IS NOT NULL AND headline IS NOT NULL) THEN
                v_score := v_score + v_rule.weight;
            END IF;
        ELSIF v_rule.section = 'contact' THEN
            IF EXISTS (SELECT 1 FROM candidate_contact WHERE candidate_profile_id = p_candidate_profile_id AND is_verified AND deleted_at IS NULL) THEN
                v_score := v_score + v_rule.weight;
            END IF;
        ELSIF v_rule.section = 'education' THEN
            IF EXISTS (SELECT 1 FROM candidate_education WHERE candidate_profile_id = p_candidate_profile_id AND deleted_at IS NULL) THEN
                v_score := v_score + v_rule.weight;
            END IF;
        ELSIF v_rule.section = 'experience' THEN
            IF EXISTS (SELECT 1 FROM candidate_work_experience WHERE candidate_profile_id = p_candidate_profile_id AND deleted_at IS NULL) THEN
                v_score := v_score + v_rule.weight;
            END IF;
        ELSIF v_rule.section = 'skills' THEN
            IF (SELECT COUNT(*) FROM candidate_skill WHERE candidate_profile_id = p_candidate_profile_id AND deleted_at IS NULL) >= 3 THEN
                v_score := v_score + v_rule.weight;
            END IF;
        ELSIF v_rule.section = 'resume' THEN
            IF EXISTS (SELECT 1 FROM resume_version WHERE candidate_profile_id = p_candidate_profile_id AND is_active AND deleted_at IS NULL) THEN
                v_score := v_score + v_rule.weight;
            END IF;
        END IF;
    END LOOP;

    IF v_total_weight > 0 THEN
        RETURN ROUND(v_score * 100.0 / v_total_weight);
    END IF;
    RETURN 0;
END;
$$ LANGUAGE plpgsql;