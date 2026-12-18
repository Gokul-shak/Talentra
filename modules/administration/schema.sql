-- Administration Module Schema
-- Covers: Users, credentials, roles, permissions, sessions (identity only),
-- audit trail, consent records, blocking lists for candidates, employers,
-- recruiters and consultants
-- Engine: PostgreSQL

-- ============================================================================
-- USER (Core identity for all actors)
-- ============================================================================
CREATE TABLE "user" (
    id BIGSERIAL PRIMARY KEY,
    email VARCHAR(254) NOT NULL UNIQUE,
    email_lower VARCHAR(254) GENERATED ALWAYS AS (LOWER(email)) STORED,
    phone_e164 VARCHAR(20),                          -- E.164 format, unique where it identifies account
    phone_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    password_hash TEXT NOT NULL,                     -- bcrypt/argon2 hash
    password_changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    password_reset_token TEXT,
    password_reset_expires_at TIMESTAMPTZ,
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    email_verified_at TIMESTAMPTZ,
    phone_verified BOOLEAN NOT NULL DEFAULT FALSE,
    phone_verified_at TIMESTAMPTZ,
    first_name TEXT NOT NULL,
    last_name TEXT,
    display_name TEXT,
    avatar_url TEXT,
    timezone VARCHAR(50) DEFAULT 'UTC',
    language_id BIGINT REFERENCES master_data.language(id) ON DELETE SET NULL,
    status VARCHAR(30) NOT NULL DEFAULT 'active',    -- 'active', 'inactive', 'suspended', 'pending_verification', 'deleted'
    status_reason TEXT,
    last_login_at TIMESTAMPTZ,
    last_login_ip INET,
    failed_login_attempts INTEGER NOT NULL DEFAULT 0,
    locked_until TIMESTAMPTZ,
    mfa_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    mfa_secret TEXT,                                 -- Encrypted TOTP secret
    backup_codes TEXT[],                             -- Encrypted backup codes
    must_change_password BOOLEAN NOT NULL DEFAULT FALSE,
    is_super_admin BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_user_email_lower ON "user"(email_lower);
CREATE INDEX idx_user_phone ON "user"(phone_e164);
CREATE INDEX idx_user_status ON "user"(status);
CREATE INDEX idx_user_is_super_admin ON "user"(is_super_admin);

-- ============================================================================
-- ROLE
-- ============================================================================
CREATE TABLE role (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(50) NOT NULL UNIQUE,                -- 'super_admin', 'admin', 'account_admin', 'recruiter', 'employer', 'consultant', 'candidate', 'placement_officer', 'guest'
    name TEXT NOT NULL,
    description TEXT,
    actor_type VARCHAR(30) NOT NULL,                 -- 'internal', 'external', 'candidate'
    is_system BOOLEAN NOT NULL DEFAULT FALSE,        -- System roles cannot be deleted
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    priority INTEGER NOT NULL DEFAULT 0,             -- For role hierarchy
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- PERMISSION
-- ============================================================================
CREATE TABLE permission (
    id BIGSERIAL PRIMARY KEY,
    code VARCHAR(100) NOT NULL UNIQUE,               -- 'user:create', 'job:read', 'application:update', etc.
    name TEXT NOT NULL,
    description TEXT,
    resource VARCHAR(50) NOT NULL,                   -- 'user', 'job', 'application', 'organisation', etc.
    action VARCHAR(30) NOT NULL,                     -- 'create', 'read', 'update', 'delete', 'execute'
    scope VARCHAR(30) DEFAULT 'own',                 -- 'own', 'organisation', 'global'
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_permission_resource_action ON permission(resource, action);

-- ============================================================================
-- ROLE_PERMISSION
-- ============================================================================
CREATE TABLE role_permission (
    id BIGSERIAL PRIMARY KEY,
    role_id BIGINT NOT NULL REFERENCES role(id) ON DELETE CASCADE,
    permission_id BIGINT NOT NULL REFERENCES permission(id) ON DELETE CASCADE,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    granted_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    expires_at TIMESTAMPTZ,                          -- For temporary permissions
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_role_permission UNIQUE (role_id, permission_id)
);

-- ============================================================================
-- USER_ROLE
-- ============================================================================
CREATE TABLE user_role (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    role_id BIGINT NOT NULL REFERENCES role(id) ON DELETE CASCADE,
    organisation_id BIGINT,                          -- FK to organisation.organisation (for org-scoped roles)
    scope_type VARCHAR(30) DEFAULT 'global',         -- 'global', 'organisation', 'account'
    scope_id BIGINT,                                 -- For account-scoped roles
    granted_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    granted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_user_role_user_role_org UNIQUE (user_id, role_id, organisation_id, scope_type, scope_id)
);

CREATE INDEX idx_user_role_user_id ON user_role(user_id);
CREATE INDEX idx_user_role_organisation_id ON user_role(organisation_id);
CREATE INDEX idx_user_role_is_active ON user_role(is_active);

-- ============================================================================
-- SESSION
-- ============================================================================
CREATE TABLE session (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    device_id BIGINT REFERENCES device(id) ON DELETE SET NULL,
    session_token_hash TEXT NOT NULL,                -- Hashed session token
    refresh_token_hash TEXT,                         -- Hashed refresh token
    ip_address INET,
    user_agent TEXT,
    location_country_id BIGINT REFERENCES master_data.country(id) ON DELETE SET NULL,
    location_city_id BIGINT REFERENCES master_data.city(id) ON DELETE SET NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',    -- 'active', 'expired', 'revoked', 'revoked_security'
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_activity_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    revoked_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    revoked_reason VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_session_user_id ON session(user_id);
CREATE INDEX idx_session_device_id ON session(device_id);
CREATE INDEX idx_session_token_hash ON session(session_token_hash);
CREATE INDEX idx_session_status ON session(status);
CREATE INDEX idx_session_expires_at ON session(expires_at);

-- ============================================================================
-- DEVICE
-- ============================================================================
CREATE TABLE device (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    device_identifier VARCHAR(200) NOT NULL,         -- Hardware ID, fingerprint, or FCM/APNS token
    device_type VARCHAR(30),                         -- 'mobile', 'desktop', 'tablet', 'web'
    device_name VARCHAR(100),                        -- User-friendly name
    platform VARCHAR(50),                            -- 'iOS', 'Android', 'Windows', 'macOS', 'Linux', 'Web'
    platform_version VARCHAR(30),
    app_version VARCHAR(30),
    push_token TEXT,                                 -- For push notifications
    is_trusted BOOLEAN NOT NULL DEFAULT FALSE,
    trusted_at TIMESTAMPTZ,
    last_used_at TIMESTAMPTZ,
    last_ip INET,
    status VARCHAR(20) NOT NULL DEFAULT 'active',    -- 'active', 'revoked', 'expired'
    revoked_at TIMESTAMPTZ,
    revoked_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    revoked_reason VARCHAR(100),
    login_count INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_device_user_id ON device(user_id);
CREATE INDEX idx_device_identifier ON device(device_identifier);
CREATE INDEX idx_device_status ON device(status);

-- ============================================================================
-- LOGIN_ATTEMPT
-- ============================================================================
CREATE TABLE login_attempt (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    email_or_phone TEXT,                             -- For failed attempts before user lookup
    ip_address INET,
    user_agent TEXT,
    success BOOLEAN NOT NULL,
    failure_reason VARCHAR(100),                     -- 'invalid_credentials', 'account_locked', 'mfa_failed', 'device_limit_exceeded', 'suspended'
    device_id BIGINT REFERENCES device(id) ON DELETE SET NULL,
    session_id BIGINT REFERENCES session(id) ON DELETE SET NULL,
    mfa_method VARCHAR(30),                          -- 'totp', 'sms', 'email', 'backup_code'
    risk_score INTEGER,                              -- 0-100
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_login_attempt_user_id ON login_attempt(user_id);
CREATE INDEX idx_login_attempt_ip ON login_attempt(ip_address);
CREATE INDEX idx_login_attempt_created_at ON login_attempt(created_at);
CREATE INDEX idx_login_attempt_success ON login_attempt(success);

-- ============================================================================
-- CREDENTIAL (API keys, OAuth tokens, etc.)
-- ============================================================================
CREATE TABLE credential (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    credential_type VARCHAR(30) NOT NULL,            -- 'api_key', 'oauth_token', 'webhook_secret', 'ssh_key', 'password'
    provider VARCHAR(50),                            -- 'google', 'linkedin', 'github', 'internal'
    external_id VARCHAR(200),                        -- Provider's user ID
    name VARCHAR(100),                               -- User-defined name
    secret_hash TEXT NOT NULL,                       -- Hashed secret
    scopes TEXT[],                                   -- OAuth scopes
    expires_at TIMESTAMPTZ,
    last_used_at TIMESTAMPTZ,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    revoked_at TIMESTAMPTZ,
    revoked_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_credential_user_type_provider_ext UNIQUE (user_id, credential_type, provider, external_id)
);

CREATE INDEX idx_credential_user_id ON credential(user_id);
CREATE INDEX idx_credential_type ON credential(credential_type);

-- ============================================================================
-- CONSENT_RECORD
-- ============================================================================
CREATE TABLE consent_record (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    consent_type VARCHAR(50) NOT NULL,               -- 'terms_of_service', 'privacy_policy', 'marketing', 'data_processing', 'third_party_sharing', 'background_check'
    version VARCHAR(20) NOT NULL,                    -- Version of the consent document
    consent_given BOOLEAN NOT NULL,
    consent_method VARCHAR(30),                      -- 'explicit_click', 'signup', 'settings_update', 'api'
    ip_address INET,
    user_agent TEXT,
    witness_user_id BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    withdrawn_at TIMESTAMPTZ,
    withdrawn_by BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    withdrawal_method VARCHAR(30),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX idx_consent_user_id ON consent_record(user_id);
CREATE INDEX idx_consent_type ON consent_record(consent_type);
CREATE INDEX idx_consent_given ON consent_record(consent_given);

-- ============================================================================
-- AUDIT_TRAIL (Append-only)
-- ============================================================================
CREATE TABLE audit_trail (
    id BIGSERIAL PRIMARY KEY,
    event_type VARCHAR(100) NOT NULL,                -- 'user.login', 'user.create', 'job.create', 'application.status_change', etc.
    event_category VARCHAR(30) NOT NULL,             -- 'auth', 'data_access', 'data_modification', 'admin', 'security', 'billing'
    actor_user_id BIGINT REFERENCES "user"(id) ON DELETE SET NULL,
    actor_type VARCHAR(30),                          -- 'user', 'system', 'api', 'scheduled_job'
    actor_ip INET,
    actor_user_agent TEXT,
    actor_session_id BIGINT REFERENCES session(id) ON DELETE SET NULL,
    target_type VARCHAR(50),                         -- 'user', 'job_requirement', 'application', 'organisation', etc.
    target_id BIGINT,
    target_organisation_id BIGINT,                   -- For org-scoped auditing
    action VARCHAR(50) NOT NULL,                     -- 'create', 'read', 'update', 'delete', 'export', 'login', 'logout'
    description TEXT,
    old_values JSONB,                                -- For updates/deletes
    new_values JSONB,                                -- For creates/updates
    changed_fields TEXT[],                           -- Array of field names changed
    risk_level VARCHAR(20) DEFAULT 'low',            -- 'low', 'medium', 'high', 'critical'
    compliance_tags TEXT[],                          -- 'gdpr', 'ccpa', 'sox', 'pci'
    correlation_id UUID,                             -- For tracing related events
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Partition by month for performance
CREATE INDEX idx_audit_trail_actor_user_id ON audit_trail(actor_user_id);
CREATE INDEX idx_audit_trail_target ON audit_trail(target_type, target_id);
CREATE INDEX idx_audit_trail_event_type ON audit_trail(event_type);
CREATE INDEX idx_audit_trail_created_at ON audit_trail(created_at);
CREATE INDEX idx_audit_trail_organisation_id ON audit_trail(target_organisation_id);
CREATE INDEX idx_audit_trail_correlation_id ON audit_trail(correlation_id);

-- ============================================================================
-- BLOCKING_LIST (Candidate blocks employer/recruiter/consultant)
-- ============================================================================
CREATE TABLE blocking_list (
    id BIGSERIAL PRIMARY KEY,
    blocker_user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    blocker_type VARCHAR(30) NOT NULL,               -- 'candidate'
    blocked_user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    blocked_type VARCHAR(30) NOT NULL,               -- 'employer', 'recruiter', 'consultant'
    blocked_organisation_id BIGINT,                  -- FK to organisation.organisation (optional, block entire org)
    reason VARCHAR(100),
    notes TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_blocking_list_blocker_blocked UNIQUE (blocker_user_id, blocked_user_id, blocked_organisation_id)
);

CREATE INDEX idx_blocking_list_blocker ON blocking_list(blocker_user_id);
CREATE INDEX idx_blocking_list_blocked ON blocking_list(blocked_user_id);
CREATE INDEX idx_blocking_list_org ON blocking_list(blocked_organisation_id);
CREATE INDEX idx_blocking_list_is_active ON blocking_list(is_active);

-- ============================================================================
-- USER_PREFERENCE
-- ============================================================================
CREATE TABLE user_preference (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES "user"(id) ON DELETE CASCADE,
    preference_key VARCHAR(100) NOT NULL,
    preference_value JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by BIGINT,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT uq_user_preference_user_key UNIQUE (user_id, preference_key)
);

CREATE INDEX idx_user_preference_user_id ON user_preference(user_id);

-- ============================================================================
-- VIEW: USER_WITH_ROLES
-- ============================================================================
CREATE OR REPLACE VIEW user_with_roles AS
SELECT
    u.id,
    u.email,
    u.first_name,
    u.last_name,
    u.display_name,
    u.status,
    u.is_super_admin,
    u.last_login_at,
    jsonb_agg(
        jsonb_build_object(
            'role_id', r.id,
            'role_code', r.code,
            'role_name', r.name,
            'organisation_id', ur.organisation_id,
            'scope_type', ur.scope_type,
            'is_active', ur.is_active
        )
    ) FILTER (WHERE r.id IS NOT NULL) AS roles
FROM "user" u
LEFT JOIN user_role ur ON ur.user_id = u.id AND ur.is_active AND ur.deleted_at IS NULL
LEFT JOIN role r ON r.id = ur.role_id AND r.is_active AND r.deleted_at IS NULL
WHERE u.deleted_at IS NULL
GROUP BY u.id, u.email, u.first_name, u.last_name, u.display_name, u.status, u.is_super_admin, u.last_login_at;

-- ============================================================================
-- FUNCTION: CHECK_USER_PERMISSION
-- ============================================================================
CREATE OR REPLACE FUNCTION check_user_permission(
    p_user_id BIGINT,
    p_permission_code VARCHAR(100),
    p_organisation_id BIGINT DEFAULT NULL,
    p_scope_type VARCHAR(30) DEFAULT 'global',
    p_scope_id BIGINT DEFAULT NULL
)
RETURNS BOOLEAN AS $$
DECLARE
    v_has_permission BOOLEAN := FALSE;
BEGIN
    -- Super admin has all permissions
    IF EXISTS (SELECT 1 FROM "user" WHERE id = p_user_id AND is_super_admin AND deleted_at IS NULL) THEN
        RETURN TRUE;
    END IF;

    -- Check direct role permissions
    SELECT TRUE INTO v_has_permission
    FROM user_role ur
    JOIN role_permission rp ON rp.role_id = ur.role_id
    JOIN permission p ON p.id = rp.permission_id
    WHERE ur.user_id = p_user_id
      AND ur.is_active
      AND ur.deleted_at IS NULL
      AND (ur.expires_at IS NULL OR ur.expires_at > NOW())
      AND rp.deleted_at IS NULL
      AND p.code = p_permission_code
      AND p.is_active
      AND p.deleted_at IS NULL
      AND (
          (p.scope = 'global' AND ur.scope_type = 'global')
          OR (p.scope = 'organisation' AND ur.organisation_id = p_organisation_id)
          OR (p.scope = 'own' AND ur.scope_type = 'own' AND ur.scope_id = p_scope_id)
      )
    LIMIT 1;

    RETURN COALESCE(v_has_permission, FALSE);
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- FUNCTION: LOG_AUDIT_EVENT
-- ============================================================================
CREATE OR REPLACE FUNCTION log_audit_event(
    p_event_type VARCHAR(100),
    p_event_category VARCHAR(30),
    p_actor_user_id BIGINT,
    p_actor_type VARCHAR(30),
    p_target_type VARCHAR(50),
    p_target_id BIGINT,
    p_action VARCHAR(50),
    p_description TEXT,
    p_old_values JSONB DEFAULT NULL,
    p_new_values JSONB DEFAULT NULL,
    p_changed_fields TEXT[] DEFAULT NULL,
    p_risk_level VARCHAR(20) DEFAULT 'low',
    p_metadata JSONB DEFAULT NULL
)
RETURNS VOID AS $$
BEGIN
    INSERT INTO audit_trail (
        event_type, event_category, actor_user_id, actor_type,
        target_type, target_id, action, description,
        old_values, new_values, changed_fields,
        risk_level, metadata
    ) VALUES (
        p_event_type, p_event_category, p_actor_user_id, p_actor_type,
        p_target_type, p_target_id, p_action, p_description,
        p_old_values, p_new_values, p_changed_fields,
        p_risk_level, p_metadata
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- TRIGGER: AUDIT_USER_CHANGES
-- ============================================================================
CREATE OR REPLACE FUNCTION audit_user_changes()
RETURNS TRIGGER AS $$
DECLARE
    v_changed_fields TEXT[];
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM log_audit_event(
            'user.create', 'data_modification', NEW.created_by, 'user',
            'user', NEW.id, 'create', 'User created',
            NULL, to_jsonb(NEW), NULL, 'low', NULL
        );
    ELSIF TG_OP = 'UPDATE' THEN
        v_changed_fields := ARRAY(
            SELECT column_name
            FROM information_schema.columns
            WHERE table_name = 'user'
            AND column_name NOT IN ('updated_at', 'updated_by', 'password_hash', 'password_changed_at')
            AND (NEW.column_name IS DISTINCT FROM OLD.column_name)
        );
        IF array_length(v_changed_fields, 1) > 0 THEN
            PERFORM log_audit_event(
                'user.update', 'data_modification', NEW.updated_by, 'user',
                'user', NEW.id, 'update', 'User updated',
                to_jsonb(OLD), to_jsonb(NEW), v_changed_fields, 'low', NULL
            );
        END IF;
    ELSIF TG_OP = 'DELETE' THEN
        PERFORM log_audit_event(
            'user.delete', 'data_modification', OLD.updated_by, 'user',
            'user', OLD.id, 'delete', 'User deleted',
            to_jsonb(OLD), NULL, NULL, 'medium', NULL
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_audit_user_changes
    AFTER INSERT OR UPDATE OR DELETE ON "user"
    FOR EACH ROW EXECUTE FUNCTION audit_user_changes();

-- ============================================================================
-- DEFAULT ROLES (Seed data)
-- ============================================================================
INSERT INTO role (code, name, description, actor_type, is_system, priority) VALUES
('super_admin', 'Super Administrator', 'Full system access', 'internal', TRUE, 100),
('admin', 'Administrator', 'System administration', 'internal', TRUE, 90),
('account_admin', 'Account Administrator', 'Manages account and users', 'external', TRUE, 80),
('recruiter', 'Recruiter', 'Posts jobs, manages applications', 'external', TRUE, 70),
('employer', 'Employer', 'Views applications, manages hiring', 'external', TRUE, 60),
('consultant', 'Consultant', 'Sources candidates for open requirements', 'external', TRUE, 50),
('candidate', 'Candidate', 'Applies to jobs, manages profile', 'candidate', TRUE, 40),
('placement_officer', 'Placement Officer', 'Campus placement coordination', 'external', TRUE, 30),
('guest', 'Guest', 'Limited read-only access', 'external', TRUE, 10);