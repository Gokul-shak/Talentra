-- Jobs and Applications Module Schema
-- Covers: Job requirements, positions, questionnaires, publish state, applications,
-- status pipeline, shortlists, interviews, offers, joins, rejections,
-- candidate job search and application history
-- Engine: PostgreSQL

-- ============================================================================
-- JOB_REQUIREMENT (Core job posting entity)
-- ============================================================================
CREATE TABLE job_requirement (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL,                 -- FK to organisation.organisation
    posted_by_user_id BIGINT NOT NULL,               -- FK to administration.user (recruiter/hiring manager)
    job_category_id BIGINT NOT NULL REFERENCES master_data.job_category(id) ON DELETE RESTRICT,
    job_role_id BIGINT NOT NULL REFERENCES master_data.job_role(id) ON DELETE RESTRICT,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,                       -- Unbounded text justified for job descriptions
    responsibilities TEXT,
    requirements TEXT,
    nice_to_have TEXT,
    employment_type_id BIGINT NOT NULL REFERENCES master_data.employment_type(id) ON DELETE RESTRICT,
    work_type_id BIGINT NOT NULL REFERENCES master_data.work_type(id) ON DELETE RESTRICT,
    experience_years_min INTEGER NOT NULL DEFAULT 0,
    experience_years_max INTEGER,
    salary_min NUMERIC(12, 2),
    salary_max NUMERIC(12, 2),
    currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    salary_period VARCHAR(20) DEFAULT 'annual',      -- 'hourly', 'daily', 'monthly', 'annual'
    salary_negotiable BOOLEAN NOT NULL DEFAULT TRUE,
    positions_count INTEGER NOT NULL DEFAULT 1 CHECK (positions_count > 0),
    locations JSONB NOT NULL,                        -- Array of {city_id, country_id, is_remote, address_line}
    department VARCHAR(100),
    hiring_manager_user_id BIGINT,                   -- FK to administration.user
    publish_status VARCHAR(30) NOT NULL DEFAULT 'draft', -- 'draft', 'pending_approval', 'published', 'paused', 'closed', 'cancelled', 'expired'
    is_consultant_open BOOLEAN NOT NULL DEFAULT FALSE,
    consultant_fee_type VARCHAR(20),                 -- 'percentage', 'fixed', 'tiered'
    consultant_fee_value NUMERIC(10, 2),
    consultant_fee_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    application_deadline TIMESTAMPTZ,
    published_at TIMESTAMPTZ,
    closed_at TIMESTAMPTZ,
    close_reason VARCHAR(50),                        -- 'filled', 'cancelled', 'expired', 'budget_cut', 'role_changed'
    auto_reject_after_days INTEGER,                  -- Auto-reject applications after N days
    allow_remote BOOLEAN NOT NULL DEFAULT FALSE,
    visa_sponsorship BOOLEAN NOT NULL DEFAULT FALSE,
    is_confidential BOOLEAN NOT NULL DEFAULT FALSE,
    internal_job_code VARCHAR(50),
    source VARCHAR(50),                              -- 'direct', 'referral', 'agency', 'job_board', 'career_site'
    tags JSONB,                                      -- Custom tags for filtering
    search_vector TSVECTOR,                          -- For full-text search
    view_count INTEGER NOT NULL DEFAULT 0,
    application_count INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_req_organisation_id ON job_requirement(organisation_id);
CREATE INDEX idx_job_req_posted_by ON job_requirement(posted_by_user_id);
CREATE INDEX idx_job_req_job_role_id ON job_requirement(job_role_id);
CREATE INDEX idx_job_req_job_category_id ON job_requirement(job_category_id);
CREATE INDEX idx_job_req_publish_status ON job_requirement(publish_status);
CREATE INDEX idx_job_req_is_consultant_open ON job_requirement(is_consultant_open);
CREATE INDEX idx_job_req_published_at ON job_requirement(published_at);
CREATE INDEX idx_job_req_search_vector ON job_requirement USING GIN(search_vector);
CREATE INDEX idx_job_req_locations_gin ON job_requirement USING GIN(locations);

-- ============================================================================
-- JOB_POSITION (Individual position within a job requirement)
-- ============================================================================
CREATE TABLE job_position (
    id BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    position_number INTEGER NOT NULL DEFAULT 1,
    title VARCHAR(200),
    status VARCHAR(30) NOT NULL DEFAULT 'open',      -- 'open', 'filled', 'on_hold', 'cancelled'
    assigned_recruiter_user_id BIGINT,               -- FK to administration.user
    filled_at TIMESTAMPTZ,
    filled_by_candidate_profile_id BIGINT,           -- FK to profile.candidate_profile
    offer_id BIGINT,                                 -- FK to application_offer
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_job_position_req_number UNIQUE (job_requirement_id, position_number)
);

CREATE INDEX idx_job_position_req_id ON job_position(job_requirement_id);
CREATE INDEX idx_job_position_status ON job_position(status);

-- ============================================================================
-- JOB_QUESTIONNAIRE
-- ============================================================================
CREATE TABLE job_questionnaire (
    id BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    title VARCHAR(200) NOT NULL,
    description TEXT,
    is_mandatory BOOLEAN NOT NULL DEFAULT TRUE,
    time_limit_minutes INTEGER,
    passing_score NUMERIC(5, 2),
    display_order INTEGER NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_questionnaire_req_id ON job_questionnaire(job_requirement_id);

-- ============================================================================
-- JOB_QUESTION
-- ============================================================================
CREATE TABLE job_question (
    id BIGSERIAL PRIMARY KEY,
    questionnaire_id BIGINT NOT NULL REFERENCES job_questionnaire(id) ON DELETE CASCADE,
    question_text TEXT NOT NULL,
    question_type VARCHAR(30) NOT NULL,              -- 'single_choice', 'multiple_choice', 'text', 'textarea', 'numeric', 'date', 'file_upload', 'video', 'code'
    options JSONB,                                   -- For choice questions: [{value, label, score}]
    correct_answer JSONB,                            -- For auto-graded questions
    max_score NUMERIC(5, 2) NOT NULL DEFAULT 1,
    is_mandatory BOOLEAN NOT NULL DEFAULT TRUE,
    display_order INTEGER NOT NULL DEFAULT 0,
    validation_rules JSONB,                          -- Regex, min/max, file types, etc.
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_question_questionnaire_id ON job_question(questionnaire_id);

-- ============================================================================
-- APPLICATION
-- ============================================================================
CREATE TABLE application (
    id BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    job_position_id BIGINT REFERENCES job_position(id) ON DELETE SET NULL,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    resume_version_id BIGINT REFERENCES profile.resume_version(id) ON DELETE SET NULL,
    cover_letter TEXT,
    status VARCHAR(30) NOT NULL DEFAULT 'applied',   -- 'applied', 'under_review', 'shortlisted', 'interview_scheduled', 'interviewed', 'offer_extended', 'offer_accepted', 'offer_declined', 'joined', 'rejected', 'withdrawn', 'disqualified'
    previous_status VARCHAR(30),
    status_changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    status_changed_by BIGINT,                        -- FK to administration.user
    source VARCHAR(50),                              -- 'direct', 'referral', 'sourced', 'consultant', 'job_board', 'career_site', 'agency'
    referral_id BIGINT REFERENCES profile.referral(id) ON DELETE SET NULL,
    consultant_request_id BIGINT,                    -- FK to sourcing.consultant_request
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    reviewed_at TIMESTAMPTZ,
    reviewed_by BIGINT,                              -- FK to administration.user
    shortlisted_at TIMESTAMPTZ,
    shortlisted_by BIGINT,
    disqualified_at TIMESTAMPTZ,
    disqualified_by BIGINT,
    disqualification_reason VARCHAR(100),
    is_withdrawn BOOLEAN NOT NULL DEFAULT FALSE,
    withdrawn_at TIMESTAMPTZ,
    withdrawn_reason TEXT,
    matching_score NUMERIC(5, 2),                    -- AI/algorithmic match score
    matching_details JSONB,                          -- Skill match, experience match, etc.
    tags JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_application_job_candidate UNIQUE (job_requirement_id, candidate_profile_id)
);

CREATE INDEX idx_application_job_req_id ON application(job_requirement_id);
CREATE INDEX idx_application_candidate_id ON application(candidate_profile_id);
CREATE INDEX idx_application_status ON application(status);
CREATE INDEX idx_application_applied_at ON application(applied_at);
CREATE INDEX idx_application_job_position_id ON application(job_position_id);
CREATE INDEX idx_application_matching_score ON application(matching_score);

-- ============================================================================
-- APPLICATION_ANSWER
-- ============================================================================
CREATE TABLE application_answer (
    id BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    question_id BIGINT NOT NULL REFERENCES job_question(id) ON DELETE CASCADE,
    answer_text TEXT,
    answer_json JSONB,                               -- For structured answers (multiple choice selections, file refs, etc.)
    score NUMERIC(5, 2),
    graded_by BIGINT,                                -- FK to administration.user
    graded_at TIMESTAMPTZ,
    is_auto_graded BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_application_answer_app_question UNIQUE (application_id, question_id)
);

CREATE INDEX idx_application_answer_application_id ON application_answer(application_id);

-- ============================================================================
-- APPLICATION_STATUS_HISTORY
-- ============================================================================
CREATE TABLE application_status_history (
    id BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    from_status VARCHAR(30),
    to_status VARCHAR(30) NOT NULL,
    changed_by BIGINT NOT NULL,                      -- FK to administration.user
    change_reason VARCHAR(100),
    notes TEXT,
    metadata JSONB,                                  -- Additional context
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_app_status_hist_application_id ON application_status_history(application_id);
CREATE INDEX idx_app_status_hist_created_at ON application_status_history(created_at);

-- ============================================================================
-- INTERVIEW
-- ============================================================================
CREATE TABLE interview (
    id BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    round_number INTEGER NOT NULL DEFAULT 1,
    round_name VARCHAR(100),                         -- 'Phone Screen', 'Technical', 'HR', 'Final'
    interview_type VARCHAR(30) NOT NULL,             -- 'phone', 'video', 'onsite', 'take_home', 'assessment'
    scheduled_at TIMESTAMPTZ NOT NULL,
    duration_minutes INTEGER NOT NULL DEFAULT 60,
    timezone VARCHAR(50) NOT NULL,
    meeting_link TEXT,
    meeting_id VARCHAR(100),                         -- External meeting system ID
    status VARCHAR(30) NOT NULL DEFAULT 'scheduled', -- 'scheduled', 'rescheduled', 'completed', 'cancelled', 'no_show', 'candidate_declined'
    location_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    location_address TEXT,
    feedback_deadline TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_interview_application_id ON interview(application_id);
CREATE INDEX idx_interview_scheduled_at ON interview(scheduled_at);
CREATE INDEX idx_interview_status ON interview(status);

-- ============================================================================
-- INTERVIEW_PARTICIPANT
-- ============================================================================
CREATE TABLE interview_participant (
    id BIGSERIAL PRIMARY KEY,
    interview_id BIGINT NOT NULL REFERENCES interview(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL,                         -- FK to administration.user (interviewer)
    role VARCHAR(30) NOT NULL DEFAULT 'interviewer', -- 'interviewer', 'coordinator', 'observer', 'hiring_manager'
    is_required BOOLEAN NOT NULL DEFAULT TRUE,
    confirmation_status VARCHAR(20) DEFAULT 'pending', -- 'pending', 'confirmed', 'declined', 'tentative'
    feedback_submitted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_interview_participant_interview_id ON interview_participant(interview_id);
CREATE INDEX idx_interview_participant_user_id ON interview_participant(user_id);

-- ============================================================================
-- INTERVIEW_FEEDBACK
-- ============================================================================
CREATE TABLE interview_feedback (
    id BIGSERIAL PRIMARY KEY,
    interview_id BIGINT NOT NULL REFERENCES interview(id) ON DELETE CASCADE,
    participant_id BIGINT NOT NULL REFERENCES interview_participant(id) ON DELETE CASCADE,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    overall_rating INTEGER CHECK (overall_rating >= 1 AND overall_rating <= 5),
    recommendation VARCHAR(30),                      -- 'strong_hire', 'hire', 'no_decision', 'no_hire', 'strong_no_hire'
    strengths TEXT,
    weaknesses TEXT,
    detailed_feedback JSONB,                         -- Per-competency ratings
    hiring_decision VARCHAR(30),                     -- 'proceed', 'reject', 'additional_round'
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_interview_feedback_interview_id ON interview_feedback(interview_id);
CREATE INDEX idx_interview_feedback_application_id ON interview_feedback(application_id);

-- ============================================================================
-- APPLICATION_OFFER
-- ============================================================================
CREATE TABLE application_offer (
    id BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    job_position_id BIGINT REFERENCES job_position(id) ON DELETE SET NULL,
    offer_version INTEGER NOT NULL DEFAULT 1,
    salary_offered NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    salary_period VARCHAR(20) NOT NULL DEFAULT 'annual',
    bonus_structure TEXT,
    equity_details TEXT,
    benefits_summary TEXT,
    joining_date DATE,
    offer_expires_at TIMESTAMPTZ NOT NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'draft',     -- 'draft', 'sent', 'viewed', 'accepted', 'declined', 'countered', 'expired', 'withdrawn'
    sent_at TIMESTAMPTZ,
    viewed_at TIMESTAMPTZ,
    responded_at TIMESTAMPTZ,
    response_notes TEXT,
    counter_offer_details JSONB,
    approved_by BIGINT,                              -- FK to administration.user (hiring manager/HR head)
    approved_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_application_offer_application_id ON application_offer(application_id);
CREATE INDEX idx_application_offer_status ON application_offer(status);

-- ============================================================================
-- APPLICATION_JOINING
-- ============================================================================
CREATE TABLE application_joining (
    id BIGSERIAL PRIMARY KEY,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    offer_id BIGINT NOT NULL REFERENCES application_offer(id) ON DELETE CASCADE,
    actual_joining_date DATE,
    expected_joining_date DATE,
    joining_status VARCHAR(30) NOT NULL DEFAULT 'pending', -- 'pending', 'joined', 'deferred', 'no_show', 'cancelled'
    background_check_status VARCHAR(30),             -- 'pending', 'clear', 'failed', 'waived'
    background_check_completed_at TIMESTAMPTZ,
    documents_submitted BOOLEAN NOT NULL DEFAULT FALSE,
    documents_verified BOOLEAN NOT NULL DEFAULT FALSE,
    onboarding_initiated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_application_joining_application_id ON application_joining(application_id);

-- ============================================================================
-- CANDIDATE_JOB_SEARCH_HISTORY
-- ============================================================================
CREATE TABLE candidate_job_search_history (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    search_query TEXT,
    filters_json JSONB,                              -- All applied filters
    results_count INTEGER NOT NULL DEFAULT 0,
    page_number INTEGER NOT NULL DEFAULT 1,
    clicked_job_requirement_id BIGINT,               -- FK to job_requirement
    clicked_at TIMESTAMPTZ,
    session_id VARCHAR(100),                         -- FK to administration.session
    ip_address INET,
    user_agent TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_job_search_candidate_id ON candidate_job_search_history(candidate_profile_id);
CREATE INDEX idx_job_search_created_at ON candidate_job_search_history(created_at);

-- ============================================================================
-- CANDIDATE_APPLICATION_HISTORY
-- ============================================================================
CREATE TABLE candidate_application_history (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    application_id BIGINT NOT NULL REFERENCES application(id) ON DELETE CASCADE,
    action VARCHAR(30) NOT NULL,                     -- 'applied', 'withdrawn', 'viewed_status', 'interview_scheduled', 'interview_completed', 'offer_received', 'offer_accepted', 'offer_declined', 'joined'
    action_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_app_hist_candidate_id ON candidate_application_history(candidate_profile_id);
CREATE INDEX idx_app_hist_application_id ON candidate_application_history(application_id);
CREATE INDEX idx_app_hist_action_at ON candidate_application_history(action_at);

-- ============================================================================
-- EMPLOYER_SHORTLIST (Employer/Recruiter shortlisted candidates)
-- ============================================================================
CREATE TABLE employer_shortlist (
    id BIGSERIAL PRIMARY KEY,
    job_requirement_id BIGINT NOT NULL REFERENCES job_requirement(id) ON DELETE CASCADE,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    added_by_user_id BIGINT NOT NULL,                -- FK to administration.user
    notes TEXT,
    rating INTEGER CHECK (rating >= 1 AND rating <= 5),
    tags JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_employer_shortlist_job_candidate UNIQUE (job_requirement_id, candidate_profile_id)
);

CREATE INDEX idx_employer_shortlist_job_req_id ON employer_shortlist(job_requirement_id);
CREATE INDEX idx_employer_shortlist_candidate_id ON employer_shortlist(candidate_profile_id);

-- ============================================================================
-- EMPLOYER_BOOKMARK (Employer/Recruiter bookmarked candidates)
-- ============================================================================
CREATE TABLE employer_bookmark (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL,                         -- FK to administration.user
    organisation_id BIGINT NOT NULL,                 -- FK to organisation.organisation
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    notes TEXT,
    tags JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_employer_bookmark_user_candidate UNIQUE (user_id, candidate_profile_id)
);

CREATE INDEX idx_employer_bookmark_user_id ON employer_bookmark(user_id);
CREATE INDEX idx_employer_bookmark_candidate_id ON employer_bookmark(candidate_profile_id);

-- ============================================================================
-- JOB_ALERT (Candidate job alerts)
-- ============================================================================
CREATE TABLE job_alert (
    id BIGSERIAL PRIMARY KEY,
    candidate_profile_id BIGINT NOT NULL REFERENCES profile.candidate_profile(id) ON DELETE CASCADE,
    name VARCHAR(100) NOT NULL,
    frequency VARCHAR(20) NOT NULL DEFAULT 'daily',  -- 'instant', 'daily', 'weekly'
    filters_json JSONB NOT NULL,                     -- Search criteria
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    last_sent_at TIMESTAMPTZ,
    last_results_count INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_job_alert_candidate_id ON job_alert(candidate_profile_id);
CREATE INDEX idx_job_alert_is_active ON job_alert(is_active);

-- ============================================================================
-- VIEW: ACTIVE_JOB_REQUIREMENTS
-- ============================================================================
CREATE OR REPLACE VIEW active_job_requirements AS
SELECT
    jr.*,
    o.name AS organisation_name,
    jc.name AS job_category_name,
    jr.name AS job_role_name,
    et.name AS employment_type_name,
    wt.name AS work_type_name
FROM job_requirement jr
JOIN organisation.organisation o ON o.id = jr.organisation_id
JOIN master_data.job_category jc ON jc.id = jr.job_category_id
JOIN master_data.job_role jr2 ON jr2.id = jr.job_role_id
JOIN master_data.employment_type et ON et.id = jr.employment_type_id
JOIN master_data.work_type wt ON wt.id = jr.work_type_id
WHERE jr.publish_status = 'published'
  AND jr.deleted_at IS NULL
  AND (jr.application_deadline IS NULL OR jr.application_deadline > NOW())
  AND o.deleted_at IS NULL;

-- ============================================================================
-- VIEW: APPLICATION_PIPELINE_SUMMARY
-- ============================================================================
CREATE OR REPLACE VIEW application_pipeline_summary AS
SELECT
    jr.id AS job_requirement_id,
    jr.title AS job_title,
    COUNT(a.id) AS total_applications,
    COUNT(CASE WHEN a.status = 'applied' THEN 1 END) AS applied_count,
    COUNT(CASE WHEN a.status = 'under_review' THEN 1 END) AS under_review_count,
    COUNT(CASE WHEN a.status = 'shortlisted' THEN 1 END) AS shortlisted_count,
    COUNT(CASE WHEN a.status IN ('interview_scheduled', 'interviewed') THEN 1 END) AS interview_count,
    COUNT(CASE WHEN a.status = 'offer_extended' THEN 1 END) AS offer_extended_count,
    COUNT(CASE WHEN a.status = 'offer_accepted' THEN 1 END) AS offer_accepted_count,
    COUNT(CASE WHEN a.status = 'joined' THEN 1 END) AS joined_count,
    COUNT(CASE WHEN a.status = 'rejected' THEN 1 END) AS rejected_count,
    COUNT(CASE WHEN a.status = 'withdrawn' THEN 1 END) AS withdrawn_count
FROM job_requirement jr
LEFT JOIN application a ON a.job_requirement_id = jr.id AND a.deleted_at IS NULL
WHERE jr.deleted_at IS NULL
GROUP BY jr.id, jr.title;

-- ============================================================================
-- FUNCTION: UPDATE_JOB_REQUIREMENT_SEARCH_VECTOR
-- ============================================================================
CREATE OR REPLACE FUNCTION update_job_requirement_search_vector()
RETURNS TRIGGER AS $$
BEGIN
    NEW.search_vector :=
        setweight(to_tsvector('english', COALESCE(NEW.title, '')), 'A') ||
        setweight(to_tsvector('english', COALESCE(NEW.description, '')), 'B') ||
        setweight(to_tsvector('english', COALESCE(NEW.requirements, '')), 'C') ||
        setweight(to_tsvector('english', COALESCE(NEW.responsibilities, '')), 'C');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_job_req_search_vector
    BEFORE INSERT OR UPDATE ON job_requirement
    FOR EACH ROW EXECUTE FUNCTION update_job_requirement_search_vector();

-- ============================================================================
-- FUNCTION: UPDATE_APPLICATION_COUNTS
-- ============================================================================
CREATE OR REPLACE FUNCTION update_application_counts()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE job_requirement
        SET application_count = application_count + 1
        WHERE id = NEW.job_requirement_id;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE job_requirement
        SET application_count = application_count - 1
        WHERE id = OLD.job_requirement_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_application_counts
    AFTER INSERT OR DELETE ON application
    FOR EACH ROW EXECUTE FUNCTION update_application_counts();

-- ============================================================================
-- FUNCTION: AUTO_UPDATE_APPLICATION_STATUS
-- ============================================================================
CREATE OR REPLACE FUNCTION auto_update_application_status()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NEW.status = 'applied' THEN
        NEW.status_changed_at := NOW();
        NEW.previous_status := NULL;
    ELSIF TG_OP = 'UPDATE' AND NEW.status != OLD.status THEN
        NEW.status_changed_at := NOW();
        NEW.previous_status := OLD.status;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_auto_update_app_status
    BEFORE INSERT OR UPDATE ON application
    FOR EACH ROW EXECUTE FUNCTION auto_update_application_status();