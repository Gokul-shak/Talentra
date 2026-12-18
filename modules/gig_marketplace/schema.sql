-- Gig Marketplace Module Schema
-- Covers: Gig requests with windows and pricing, gig worker profiles, availability,
-- gig applications, assignments, handoff references, earnings references
-- from external systems, lists and blacklists for gig workers, ratings
-- Engine: PostgreSQL

-- ============================================================================
-- GIG_REQUEST (Job posting for gig work)
-- ============================================================================
CREATE TABLE gig_request (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    posted_by_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE RESTRICT,
    job_role_id BIGINT NOT NULL REFERENCES master_data.job_role(id) ON DELETE RESTRICT,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    requirements TEXT,
    skills_required JSONB,                           -- Array of skill_ids with proficiency requirements
    employment_type_id BIGINT NOT NULL REFERENCES master_data.employment_type(id) ON DELETE RESTRICT,
    work_type_id BIGINT NOT NULL REFERENCES master_data.work_type(id) ON DELETE RESTRICT,
    -- Gig-specific: time window
    start_window_start TIMESTAMPTZ NOT NULL,         -- Earliest start date/time
    start_window_end TIMESTAMPTZ NOT NULL,           -- Latest start date/time
    end_window_start TIMESTAMPTZ,                    -- Expected end date/time (optional for ongoing)
    end_window_end TIMESTAMPTZ,
    duration_days INTEGER,                           -- Expected duration in days
    -- Pricing
    price_type VARCHAR(20) NOT NULL,                 -- 'fixed', 'hourly', 'daily', 'weekly', 'milestone'
    price_amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    price_negotiable BOOLEAN NOT NULL DEFAULT FALSE,
    milestones JSONB,                                -- For milestone-based: [{name, amount, due_date, description}]
    -- Location
    location_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    location_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    location_address TEXT,
    is_remote BOOLEAN NOT NULL DEFAULT TRUE,
    -- Requirements
    experience_years_min INTEGER DEFAULT 0,
    experience_years_max INTEGER,
    qualifications_required JSONB,                   -- Array of qualification_ids
    certifications_required JSONB,
    -- Publishing
    publish_status VARCHAR(30) NOT NULL DEFAULT 'draft', -- 'draft', 'published', 'paused', 'filled', 'cancelled', 'expired'
    published_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    auto_assign BOOLEAN NOT NULL DEFAULT FALSE,      -- Auto-assign to best match
    max_applications INTEGER,                        -- Limit applications
    -- Fulfillment
    fulfillment_system_reference VARCHAR(100),       -- External system reference
    fulfillment_status VARCHAR(30),                  -- 'pending', 'in_progress', 'completed', 'disputed', 'cancelled'
    -- Metrics
    view_count INTEGER NOT NULL DEFAULT 0,
    application_count INTEGER NOT NULL DEFAULT 0,
    tags JSONB,
    search_vector TSVECTOR,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_gig_window CHECK (start_window_end >= start_window_start),
    CONSTRAINT chk_gig_end_window CHECK (end_window_end IS NULL OR end_window_start IS NULL OR end_window_end >= end_window_start)
);

CREATE INDEX idx_gig_request_org_id ON gig_request(organisation_id);
CREATE INDEX idx_gig_request_posted_by ON gig_request(posted_by_user_id);
CREATE INDEX idx_gig_request_job_role_id ON gig_request(job_role_id);
CREATE INDEX idx_gig_request_publish_status ON gig_request(publish_status);
CREATE INDEX idx_gig_request_start_window ON gig_request(start_window_start, start_window_end);
CREATE INDEX idx_gig_request_search_vector ON gig_request USING GIN(search_vector);
CREATE INDEX idx_gig_request_skills_gin ON gig_request USING GIN(skills_required);

-- ============================================================================
-- GIG_WORKER_PROFILE (Separate from candidate_profile per PDF)
-- ============================================================================
CREATE TABLE gig_worker_profile (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL UNIQUE REFERENCES administration."user"(id) ON DELETE CASCADE,
    candidate_profile_id BIGINT REFERENCES profile.candidate_profile(id) ON DELETE SET NULL,  -- Link if same person
    display_name TEXT NOT NULL,
    headline VARCHAR(200),
    bio TEXT,
    profile_photo_url TEXT,
    video_intro_url TEXT,
    -- Availability
    availability_status VARCHAR(30) NOT NULL DEFAULT 'available', -- 'available', 'busy', 'unavailable', 'on_break'
    available_from_date DATE,
    available_to_date DATE,
    preferred_hours_per_week INTEGER,
    preferred_timezone VARCHAR(50),
    work_type_preference JSONB,                      -- Preferred work types
    location_preference JSONB,                       -- Preferred cities/countries, remote ok
    -- Rates
    default_hourly_rate NUMERIC(10, 2),
    default_daily_rate NUMERIC(10, 2),
    default_weekly_rate NUMERIC(10, 2),
    currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    rate_negotiable BOOLEAN NOT NULL DEFAULT TRUE,
    minimum_engagement_days INTEGER,
    -- Skills & Expertise
    primary_skill_ids JSONB,                         -- Top skills
    all_skill_ids JSONB,                             -- All skills
    portfolio_urls JSONB,                            -- [{title, url, description}]
    certifications JSONB,
    languages JSONB,                                 -- [{language_id, proficiency}]
    -- Verification & Trust
    identity_verified BOOLEAN NOT NULL DEFAULT FALSE,
    identity_verified_at TIMESTAMPTZ,
    background_check_status VARCHAR(30),             -- 'pending', 'clear', 'failed', 'not_required'
    background_check_at TIMESTAMPTZ,
    -- Metrics
    completion_rate NUMERIC(5, 2) DEFAULT 100.0,     -- Percentage of completed gigs
    on_time_rate NUMERIC(5, 2) DEFAULT 100.0,
    average_rating NUMERIC(3, 2) DEFAULT 0.0,
    total_reviews INTEGER NOT NULL DEFAULT 0,
    total_earnings NUMERIC(14, 2) DEFAULT 0.0,
    total_gigs_completed INTEGER NOT NULL DEFAULT 0,
    response_time_hours NUMERIC(6, 2),               -- Average response time
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,
    suspension_reason TEXT,
    suspended_at TIMESTAMPTZ,
    suspended_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_gig_worker_user_id ON gig_worker_profile(user_id);
CREATE INDEX idx_gig_worker_availability ON gig_worker_profile(availability_status);
CREATE INDEX idx_gig_worker_is_active ON gig_worker_profile(is_active);
CREATE INDEX idx_gig_worker_is_public ON gig_worker_profile(is_public);
CREATE INDEX idx_gig_worker_avg_rating ON gig_worker_profile(average_rating);

-- ============================================================================
-- GIG_WORKER_AVAILABILITY (Detailed schedule)
-- ============================================================================
CREATE TABLE gig_worker_availability (
    id BIGSERIAL PRIMARY KEY,
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    start_datetime TIMESTAMPTZ NOT NULL,
    end_datetime TIMESTAMPTZ NOT NULL,
    recurrence_rule VARCHAR(100),                    -- RRULE for recurring availability
    timezone VARCHAR(50) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'available', -- 'available', 'booked', 'blocked'
    gig_application_id BIGINT,                       -- FK to gig_application if booked
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT chk_availability_time CHECK (end_datetime > start_datetime)
);

CREATE INDEX idx_gig_availability_worker_id ON gig_worker_availability(gig_worker_profile_id);
CREATE INDEX idx_gig_availability_datetime ON gig_worker_availability(start_datetime, end_datetime);

-- ============================================================================
-- GIG_APPLICATION
-- ============================================================================
CREATE TABLE gig_application (
    id BIGSERIAL PRIMARY KEY,
    gig_request_id BIGINT NOT NULL REFERENCES gig_request(id) ON DELETE CASCADE,
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    cover_letter TEXT,
    proposed_rate_amount NUMERIC(10, 2),
    proposed_rate_type VARCHAR(20),                  -- 'hourly', 'daily', 'fixed', 'milestone'
    proposed_currency_id BIGINT REFERENCES master_data.currency(id) ON DELETE SET NULL,
    proposed_start_date TIMESTAMPTZ,
    proposed_end_date TIMESTAMPTZ,
    availability_notes TEXT,
    portfolio_references JSONB,                      -- Specific portfolio items for this gig
    status VARCHAR(30) NOT NULL DEFAULT 'applied',   -- 'applied', 'under_review', 'shortlisted', 'interviewing', 'accepted', 'rejected', 'withdrawn', 'countered'
    previous_status VARCHAR(30),
    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    reviewed_at TIMESTAMPTZ,
    reviewed_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    shortlisted_at TIMESTAMPTZ,
    accepted_at TIMESTAMPTZ,
    rejected_at TIMESTAMPTZ,
    rejected_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    rejection_reason VARCHAR(100),
    withdrawn_at TIMESTAMPTZ,
    matching_score NUMERIC(5, 2),
    matching_details JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_gig_application_request_worker UNIQUE (gig_request_id, gig_worker_profile_id)
);

CREATE INDEX idx_gig_application_request_id ON gig_application(gig_request_id);
CREATE INDEX idx_gig_application_worker_id ON gig_application(gig_worker_profile_id);
CREATE INDEX idx_gig_application_status ON gig_application(status);
CREATE INDEX idx_gig_application_applied_at ON gig_application(applied_at);

-- ============================================================================
-- GIG_ASSIGNMENT (Accepted application -> active gig)
-- ============================================================================
CREATE TABLE gig_assignment (
    id BIGSERIAL PRIMARY KEY,
    gig_application_id BIGINT NOT NULL REFERENCES gig_application(id) ON DELETE CASCADE,
    gig_request_id BIGINT NOT NULL REFERENCES gig_request(id) ON DELETE CASCADE,
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    -- Terms
    agreed_rate_amount NUMERIC(12, 2) NOT NULL,
    agreed_rate_type VARCHAR(20) NOT NULL,           -- 'fixed', 'hourly', 'daily', 'weekly', 'milestone'
    agreed_currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    milestones JSONB,                                -- Agreed milestones with amounts and due dates
    -- Schedule
    start_date TIMESTAMPTZ NOT NULL,
    end_date TIMESTAMPTZ,
    actual_start_date TIMESTAMPTZ,
    actual_end_date TIMESTAMPTZ,
    -- Status
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'paused', 'completed', 'terminated', 'disputed', 'extended'
    status_changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    status_changed_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    -- Fulfillment handoff
    fulfillment_handoff_reference VARCHAR(100),      -- External system reference
    fulfillment_system_name VARCHAR(50),             -- Name of external system
    fulfillment_status VARCHAR(30),                  -- Synced from external system
    fulfillment_synced_at TIMESTAMPTZ,
    -- Earnings (from external system)
    estimated_earnings NUMERIC(14, 2),
    total_earnings NUMERIC(14, 2) DEFAULT 0.0,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    earnings_last_synced_at TIMESTAMPTZ,
    earnings_sync_status VARCHAR(30),                -- 'synced', 'pending', 'failed', 'disputed'
    -- Completion
    completion_percentage NUMERIC(5, 2) DEFAULT 0.0,
    completed_at TIMESTAMPTZ,
    completed_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    termination_reason VARCHAR(100),
    terminated_at TIMESTAMPTZ,
    terminated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    -- Dispute
    dispute_raised BOOLEAN NOT NULL DEFAULT FALSE,
    dispute_raised_at TIMESTAMPTZ,
    dispute_raised_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    dispute_status VARCHAR(30),                      -- 'open', 'in_review', 'resolved', 'escalated'
    dispute_resolution TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_gig_assignment_application_id ON gig_assignment(gig_application_id);
CREATE INDEX idx_gig_assignment_request_id ON gig_assignment(gig_request_id);
CREATE INDEX idx_gig_assignment_worker_id ON gig_assignment(gig_worker_profile_id);
CREATE INDEX idx_gig_assignment_org_id ON gig_assignment(organisation_id);
CREATE INDEX idx_gig_assignment_status ON gig_assignment(status);
CREATE INDEX idx_gig_assignment_fulfillment_ref ON gig_assignment(fulfillment_handoff_reference);

-- ============================================================================
-- GIG_RATING (Post-completion ratings)
-- ============================================================================
CREATE TABLE gig_rating (
    id BIGSERIAL PRIMARY KEY,
    gig_assignment_id BIGINT NOT NULL REFERENCES gig_assignment(id) ON DELETE CASCADE,
    gig_request_id BIGINT NOT NULL REFERENCES gig_request(id) ON DELETE CASCADE,
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    rater_user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE RESTRICT,
    rater_type VARCHAR(30) NOT NULL,                 -- 'organisation', 'client'
    overall_rating INTEGER NOT NULL CHECK (overall_rating >= 1 AND overall_rating <= 5),
    skill_rating INTEGER CHECK (skill_rating >= 1 AND skill_rating <= 5),
    communication_rating INTEGER CHECK (communication_rating >= 1 AND communication_rating <= 5),
    reliability_rating INTEGER CHECK (reliability_rating >= 1 AND reliability_rating <= 5),
    professionalism_rating INTEGER CHECK (professionalism_rating >= 1 AND professionalism_rating <= 5),
    review_text TEXT,
    is_public BOOLEAN NOT NULL DEFAULT TRUE,
    is_anonymous BOOLEAN NOT NULL DEFAULT FALSE,
    response_text TEXT,                              -- Worker's response
    response_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_gig_rating_assignment_rater UNIQUE (gig_assignment_id, rater_user_id)
);

CREATE INDEX idx_gig_rating_assignment_id ON gig_rating(gig_assignment_id);
CREATE INDEX idx_gig_rating_worker_id ON gig_rating(gig_worker_profile_id);
CREATE INDEX idx_gig_rating_overall ON gig_rating(overall_rating);

-- ============================================================================
-- GIG_WORKER_FAVORITE (Requester's favorite workers)
-- ============================================================================
CREATE TABLE gig_worker_favorite (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,  -- Who added to favorites
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    notes TEXT,
    tags JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_gig_favorite_org_worker UNIQUE (organisation_id, gig_worker_profile_id)
);

CREATE INDEX idx_gig_favorite_org_id ON gig_worker_favorite(organisation_id);
CREATE INDEX idx_gig_favorite_worker_id ON gig_worker_favorite(gig_worker_profile_id);

-- ============================================================================
-- GIG_WORKER_BLACKLIST (Requester's blacklisted workers)
-- ============================================================================
CREATE TABLE gig_worker_blacklist (
    id BIGSERIAL PRIMARY KEY,
    organisation_id BIGINT NOT NULL REFERENCES organisation.organisation(id) ON DELETE CASCADE,
    user_id BIGINT NOT NULL REFERENCES administration."user"(id) ON DELETE CASCADE,  -- Who blacklisted
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    reason VARCHAR(100),
    details TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_gig_blacklist_org_worker UNIQUE (organisation_id, gig_worker_profile_id)
);

CREATE INDEX idx_gig_blacklist_org_id ON gig_worker_blacklist(organisation_id);
CREATE INDEX idx_gig_blacklist_worker_id ON gig_worker_blacklist(gig_worker_profile_id);
CREATE INDEX idx_gig_blacklist_is_active ON gig_worker_blacklist(is_active);

-- ============================================================================
-- GIG_EARNINGS_LEDGER (Earnings from external fulfillment system)
-- ============================================================================
CREATE TABLE gig_earnings_ledger (
    id BIGSERIAL PRIMARY KEY,
    gig_assignment_id BIGINT NOT NULL REFERENCES gig_assignment(id) ON DELETE CASCADE,
    gig_worker_profile_id BIGINT NOT NULL REFERENCES gig_worker_profile(id) ON DELETE CASCADE,
    fulfillment_reference VARCHAR(100) NOT NULL,     -- External system transaction ID
    earnings_type VARCHAR(30) NOT NULL,              -- 'base_pay', 'bonus', 'milestone', 'overtime', 'reimbursement', 'penalty', 'adjustment'
    amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    period_start TIMESTAMPTZ,
    period_end TIMESTAMPTZ,
    description TEXT,
    external_metadata JSONB,                         -- Raw data from external system
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'confirmed', 'paid', 'disputed', 'reversed'
    confirmed_at TIMESTAMPTZ,
    paid_at TIMESTAMPTZ,
    payment_reference VARCHAR(100),                  -- Payment gateway reference
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_gig_earnings_assignment_id ON gig_earnings_ledger(gig_assignment_id);
CREATE INDEX idx_gig_earnings_worker_id ON gig_earnings_ledger(gig_worker_profile_id);
CREATE INDEX idx_gig_earnings_fulfillment_ref ON gig_earnings_ledger(fulfillment_reference);
CREATE INDEX idx_gig_earnings_status ON gig_earnings_ledger(status);

-- ============================================================================
-- GIG_MILESTONE (For milestone-based gigs)
-- ============================================================================
CREATE TABLE gig_milestone (
    id BIGSERIAL PRIMARY KEY,
    gig_assignment_id BIGINT NOT NULL REFERENCES gig_assignment(id) ON DELETE CASCADE,
    milestone_number INTEGER NOT NULL,
    title VARCHAR(200) NOT NULL,
    description TEXT,
    amount NUMERIC(12, 2) NOT NULL,
    currency_id BIGINT NOT NULL REFERENCES master_data.currency(id) ON DELETE RESTRICT,
    due_date TIMESTAMPTZ,
    submitted_at TIMESTAMPTZ,
    submitted_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    submission_details TEXT,
    submission_attachments JSONB,
    status VARCHAR(30) NOT NULL DEFAULT 'pending',   -- 'pending', 'submitted', 'under_review', 'approved', 'rejected', 'paid'
    reviewed_at TIMESTAMPTZ,
    reviewed_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    review_notes TEXT,
    approved_at TIMESTAMPTZ,
    paid_at TIMESTAMPTZ,
    payment_reference VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT REFERENCES administration."user"(id) ON DELETE SET NULL,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_gig_milestone_assignment_id ON gig_milestone(gig_assignment_id);
CREATE INDEX idx_gig_milestone_status ON gig_milestone(status);

-- ============================================================================
-- VIEW: ACTIVE_GIG_REQUESTS
-- ============================================================================
CREATE OR REPLACE VIEW active_gig_requests AS
SELECT
    gr.*,
    o.name AS organisation_name,
    jr.name AS job_role_name,
    et.name AS employment_type_name,
    wt.name AS work_type_name,
    c.name AS currency_code
FROM gig_request gr
JOIN organisation.organisation o ON o.id = gr.organisation_id
JOIN master_data.job_role jr ON jr.id = gr.job_role_id
JOIN master_data.employment_type et ON et.id = gr.employment_type_id
JOIN master_data.work_type wt ON wt.id = gr.work_type_id
JOIN master_data.currency c ON c.id = gr.currency_id
WHERE gr.publish_status = 'published'
  AND gr.deleted_at IS NULL
  AND (gr.expires_at IS NULL OR gr.expires_at > NOW())
  AND o.deleted_at IS NULL;

-- ============================================================================
-- VIEW: GIG_WORKER_SUMMARY
-- ============================================================================
CREATE OR REPLACE VIEW gig_worker_summary AS
SELECT
    gwp.*,
    u.email,
    u.phone_e164,
    u.status AS user_status
FROM gig_worker_profile gwp
JOIN administration."user" u ON u.id = gwp.user_id
WHERE gwp.deleted_at IS NULL AND u.deleted_at IS NULL;

-- ============================================================================
-- FUNCTION: UPDATE_GIG_REQUEST_SEARCH_VECTOR
-- ============================================================================
CREATE OR REPLACE FUNCTION update_gig_request_search_vector()
RETURNS TRIGGER AS $$
BEGIN
    NEW.search_vector :=
        setweight(to_tsvector('english', COALESCE(NEW.title, '')), 'A') ||
        setweight(to_tsvector('english', COALESCE(NEW.description, '')), 'B') ||
        setweight(to_tsvector('english', COALESCE(NEW.requirements, '')), 'C');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_gig_req_search_vector
    BEFORE INSERT OR UPDATE ON gig_request
    FOR EACH ROW EXECUTE FUNCTION update_gig_request_search_vector();

-- ============================================================================
-- FUNCTION: CHECK_GIG_WORKER_AVAILABILITY
-- ============================================================================
CREATE OR REPLACE FUNCTION check_gig_worker_availability(
    p_gig_worker_profile_id BIGINT,
    p_start_datetime TIMESTAMPTZ,
    p_end_datetime TIMESTAMPTZ
)
RETURNS BOOLEAN AS $$
DECLARE
    v_conflict_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_conflict_count
    FROM gig_worker_availability gwa
    WHERE gwa.gig_worker_profile_id = p_gig_worker_profile_id
      AND gwa.deleted_at IS NULL
      AND gwa.status IN ('available', 'booked')
      AND gwa.start_datetime < p_end_datetime
      AND gwa.end_datetime > p_start_datetime;

    RETURN v_conflict_count = 0;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: UPDATE_GIG_WORKER_METRICS
-- ============================================================================
CREATE OR REPLACE FUNCTION update_gig_worker_metrics(p_gig_worker_profile_id BIGINT)
RETURNS VOID AS $$
DECLARE
    v_stats RECORD;
BEGIN
    SELECT
        COUNT(*) FILTER (WHERE ga.status = 'completed')::NUMERIC /
        NULLIF(COUNT(*) FILTER (WHERE ga.status IN ('completed', 'terminated')), 0) * 100 AS completion_rate,
        COUNT(*) FILTER (WHERE ga.status = 'completed' AND ga.actual_end_date <= ga.end_date)::NUMERIC /
        NULLIF(COUNT(*) FILTER (WHERE ga.status = 'completed'), 0) * 100 AS on_time_rate,
        AVG(gr.overall_rating)::NUMERIC(3,2) AS avg_rating,
        COUNT(gr.id) AS total_reviews,
        SUM(gel.amount) FILTER (WHERE gel.status = 'confirmed') AS total_earnings,
        COUNT(DISTINCT ga.id) FILTER (WHERE ga.status = 'completed') AS total_gigs_completed
    INTO v_stats
    FROM gig_application ga
    LEFT JOIN gig_assignment gas ON gas.gig_application_id = ga.id
    LEFT JOIN gig_rating gr ON gr.gig_assignment_id = gas.id
    LEFT JOIN gig_earnings_ledger gel ON gel.gig_assignment_id = gas.id
    WHERE ga.gig_worker_profile_id = p_gig_worker_profile_id
      AND ga.deleted_at IS NULL;

    UPDATE gig_worker_profile
    SET
        completion_rate = COALESCE(v_stats.completion_rate, 100.0),
        on_time_rate = COALESCE(v_stats.on_time_rate, 100.0),
        average_rating = COALESCE(v_stats.avg_rating, 0.0),
        total_reviews = COALESCE(v_stats.total_reviews, 0),
        total_earnings = COALESCE(v_stats.total_earnings, 0.0),
        total_gigs_completed = COALESCE(v_stats.total_gigs_completed, 0),
        updated_at = NOW()
    WHERE id = p_gig_worker_profile_id;
END;
$$ LANGUAGE plpgsql;