-- Administration Module Seed Data
-- Run after master_data seed and schema creation
-- Engine: PostgreSQL

-- ============================================================================
-- DEFAULT ROLES (Already inserted via schema, but ensuring they exist)
-- ============================================================================
INSERT INTO administration.role (code, name, description, actor_type, is_system, priority) VALUES
('super_admin', 'Super Administrator', 'Full system access', 'internal', TRUE, 100),
('admin', 'Administrator', 'System administration', 'internal', TRUE, 90),
('account_admin', 'Account Administrator', 'Manages account and users', 'external', TRUE, 80),
('recruiter', 'Recruiter', 'Posts jobs, manages applications', 'external', TRUE, 70),
('employer', 'Employer', 'Views applications, manages hiring', 'external', TRUE, 60),
('consultant', 'Consultant', 'Sources candidates for open requirements', 'external', TRUE, 50),
('candidate', 'Candidate', 'Applies to jobs, manages profile', 'candidate', TRUE, 40),
('placement_officer', 'Placement Officer', 'Campus placement coordination', 'external', TRUE, 30),
('guest', 'Guest', 'Limited read-only access', 'external', TRUE, 10)
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- PERMISSIONS
-- ============================================================================
INSERT INTO administration.permission (code, name, description, resource, action, scope, is_active) VALUES
-- User permissions
('user:create', 'Create User', 'Create new users', 'user', 'create', 'global', TRUE),
('user:read', 'Read User', 'View user details', 'user', 'read', 'own', TRUE),
('user:read:org', 'Read Org Users', 'View users in organisation', 'user', 'read', 'organisation', TRUE),
('user:update', 'Update User', 'Update user details', 'user', 'update', 'own', TRUE),
('user:update:org', 'Update Org Users', 'Update users in organisation', 'user', 'update', 'organisation', TRUE),
('user:delete', 'Delete User', 'Delete users', 'user', 'delete', 'global', TRUE),
('user:manage_roles', 'Manage User Roles', 'Assign/revoke roles', 'user', 'manage_roles', 'organisation', TRUE),
-- Job permissions
('job:create', 'Create Job', 'Post job requirements', 'job', 'create', 'organisation', TRUE),
('job:read', 'Read Job', 'View job details', 'job', 'read', 'global', TRUE),
('job:update', 'Update Job', 'Update job requirements', 'job', 'update', 'organisation', TRUE),
('job:delete', 'Delete Job', 'Delete job requirements', 'job', 'delete', 'organisation', TRUE),
('job:publish', 'Publish Job', 'Publish job requirements', 'job', 'publish', 'organisation', TRUE),
('job:close', 'Close Job', 'Close job requirements', 'job', 'close', 'organisation', TRUE),
-- Application permissions
('application:read', 'Read Application', 'View applications', 'application', 'read', 'organisation', TRUE),
('application:update', 'Update Application', 'Update application status', 'application', 'update', 'organisation', TRUE),
('application:shortlist', 'Shortlist Candidate', 'Shortlist/unsortlist candidates', 'application', 'shortlist', 'organisation', TRUE),
('application:interview', 'Schedule Interview', 'Schedule and manage interviews', 'application', 'interview', 'organisation', TRUE),
('application:offer', 'Extend Offer', 'Create and send offers', 'application', 'offer', 'organisation', TRUE),
('application:hire', 'Hire Candidate', 'Mark candidate as hired', 'application', 'hire', 'organisation', TRUE),
('application:reject', 'Reject Candidate', 'Reject applications', 'application', 'reject', 'organisation', TRUE),
-- Organisation permissions
('organisation:create', 'Create Organisation', 'Create new organisations', 'organisation', 'create', 'global', TRUE),
('organisation:read', 'Read Organisation', 'View organisation details', 'organisation', 'read', 'own', TRUE),
('organisation:update', 'Update Organisation', 'Update organisation details', 'organisation', 'update', 'own', TRUE),
('organisation:manage_users', 'Manage Org Users', 'Invite/remove organisation users', 'organisation', 'manage_users', 'own', TRUE),
('organisation:manage_billing', 'Manage Billing', 'Manage subscriptions and payments', 'organisation', 'manage_billing', 'own', TRUE),
('organisation:view_analytics', 'View Analytics', 'Access analytics dashboards', 'organisation', 'view_analytics', 'own', TRUE),
-- Gig permissions
('gig:create', 'Create Gig', 'Post gig requests', 'gig', 'create', 'organisation', TRUE),
('gig:read', 'Read Gig', 'View gig requests', 'gig', 'read', 'global', TRUE),
('gig:update', 'Update Gig', 'Update gig requests', 'gig', 'update', 'organisation', TRUE),
('gig:apply', 'Apply to Gig', 'Apply to gig requests', 'gig', 'apply', 'global', TRUE),
('gig:assign', 'Assign Gig', 'Assign gig workers', 'gig', 'assign', 'organisation', TRUE),
('gig:rate', 'Rate Gig Worker', 'Rate completed gigs', 'gig', 'rate', 'organisation', TRUE),
-- Candidate permissions
('candidate:profile:read', 'Read Candidate Profile', 'View candidate profiles', 'candidate_profile', 'read', 'global', TRUE),
('candidate:profile:download', 'Download Candidate Profile', 'Download candidate profiles', 'candidate_profile', 'download', 'global', TRUE),
('candidate:profile:update', 'Update Own Profile', 'Update own candidate profile', 'candidate_profile', 'update', 'own', TRUE),
('candidate:apply', 'Apply to Jobs', 'Apply to job requirements', 'candidate', 'apply', 'global', TRUE),
('candidate:manage_alerts', 'Manage Job Alerts', 'Create and manage job alerts', 'candidate', 'manage_alerts', 'own', TRUE),
-- Consultant permissions
('consultant:request', 'Request Sourcing', 'Request candidate sourcing', 'consultant_request', 'create', 'organisation', TRUE),
('consultant:respond', 'Respond to Request', 'Accept/decline sourcing requests', 'consultant_request', 'respond', 'global', TRUE),
('consultant:submit', 'Submit Candidates', 'Submit sourced candidates', 'consultant_request', 'submit', 'global', TRUE),
-- Admin permissions
('admin:user:manage', 'Manage All Users', 'Full user management', 'admin', 'user:manage', 'global', TRUE),
('admin:role:manage', 'Manage Roles', 'Create/update roles and permissions', 'admin', 'role:manage', 'global', TRUE),
('admin:audit:read', 'Read Audit Trail', 'View audit logs', 'admin', 'audit:read', 'global', TRUE),
('admin:system:config', 'System Configuration', 'Configure system settings', 'admin', 'system:config', 'global', TRUE),
-- Billing permissions
('billing:wallet:manage', 'Manage Wallet', 'Recharge and manage wallet', 'billing', 'wallet:manage', 'organisation', TRUE),
('billing:subscription:manage', 'Manage Subscription', 'Upgrade/downgrade/cancel subscription', 'billing', 'subscription:manage', 'organisation', TRUE),
('billing:invoice:read', 'Read Invoices', 'View invoices', 'billing', 'invoice:read', 'organisation', TRUE),
('billing:payment:make', 'Make Payment', 'Initiate payments', 'billing', 'payment:make', 'organisation', TRUE)
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- ROLE_PERMISSIONS
-- ============================================================================
-- Super Admin - all permissions
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
CROSS JOIN administration.permission p
WHERE r.code = 'super_admin' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Admin - most permissions except system config
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code NOT IN ('admin:system:config')
WHERE r.code = 'admin' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Account Admin - organisation scoped
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'user:read:org', 'user:update:org', 'user:manage_roles',
    'job:create', 'job:read', 'job:update', 'job:publish', 'job:close',
    'application:read', 'application:update', 'application:shortlist',
    'application:interview', 'application:offer', 'application:hire', 'application:reject',
    'organisation:read', 'organisation:update', 'organisation:manage_users',
    'organisation:manage_billing', 'organisation:view_analytics',
    'gig:create', 'gig:read', 'gig:update', 'gig:assign', 'gig:rate',
    'candidate:profile:read', 'candidate:profile:download',
    'consultant:request',
    'billing:wallet:manage', 'billing:subscription:manage', 'billing:invoice:read', 'billing:payment:make'
)
WHERE r.code = 'account_admin' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Recruiter
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'job:create', 'job:read', 'job:update', 'job:publish', 'job:close',
    'application:read', 'application:update', 'application:shortlist',
    'application:interview', 'application:offer',
    'candidate:profile:read', 'candidate:profile:download',
    'organisation:read'
)
WHERE r.code = 'recruiter' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Employer
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'job:read',
    'application:read', 'application:shortlist', 'application:interview',
    'application:offer', 'application:hire', 'application:reject',
    'candidate:profile:read', 'candidate:profile:download',
    'organisation:read', 'organisation:view_analytics'
)
WHERE r.code = 'employer' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Consultant
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'gig:read', 'gig:apply',
    'consultant:respond', 'consultant:submit',
    'job:read',
    'candidate:profile:read'
)
WHERE r.code = 'consultant' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Candidate
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'job:read', 'gig:read',
    'candidate:profile:read', 'candidate:profile:update',
    'candidate:apply', 'candidate:manage_alerts',
    'organisation:read'
)
WHERE r.code = 'candidate' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- Placement Officer
INSERT INTO administration.role_permission (role_id, permission_id, granted_by)
SELECT r.id, p.id, NULL
FROM administration.role r
JOIN administration.permission p ON p.code IN (
    'job:read',
    'candidate:profile:read',
    'candidate:apply',
    'application:read'
)
WHERE r.code = 'placement_officer' AND p.is_active
ON CONFLICT (role_id, permission_id) DO NOTHING;

-- ============================================================================
-- DEFAULT USER (Super Admin)
-- Password: "Admin@123" (bcrypt hash)
-- ============================================================================
INSERT INTO administration."user" (
    email, password_hash, first_name, last_name, display_name,
    email_verified, phone_verified, status, is_super_admin,
    created_by
) VALUES (
    'admin@talentra.com',
    '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewdBPj/RK.PZvO.S',  -- Admin@123
    'System',
    'Administrator',
    'System Admin',
    TRUE, TRUE, 'active', TRUE,
    NULL
) ON CONFLICT (email) DO NOTHING;

-- Assign super_admin role
INSERT INTO administration.user_role (user_id, role_id, scope_type, granted_by)
SELECT u.id, r.id, 'global', u.id
FROM administration."user" u
JOIN administration.role r ON r.code = 'super_admin'
WHERE u.email = 'admin@talentra.com'
ON CONFLICT (user_id, role_id, organisation_id, scope_type, scope_id) DO NOTHING;

-- ============================================================================
-- SAMPLE ORGANISATION ADMIN USER
-- ============================================================================
INSERT INTO administration."user" (
    email, password_hash, first_name, last_name, display_name,
    email_verified, phone_verified, status,
    created_by
) VALUES (
    'orgadmin@example.com',
    '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewdBPj/RK.PZvO.S',
    'Org',
    'Admin',
    'Org Admin',
    TRUE, TRUE, 'active',
    (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
) ON CONFLICT (email) DO NOTHING;

-- ============================================================================
-- SAMPLE RECRUITER USER
-- ============================================================================
INSERT INTO administration."user" (
    email, password_hash, first_name, last_name, display_name,
    email_verified, phone_verified, status,
    created_by
) VALUES (
    'recruiter@example.com',
    '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewdBPj/RK.PZvO.S',
    'Jane',
    'Recruiter',
    'Jane Recruiter',
    TRUE, TRUE, 'active',
    (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
) ON CONFLICT (email) DO NOTHING;

-- ============================================================================
-- SAMPLE CANDIDATE USER
-- ============================================================================
INSERT INTO administration."user" (
    email, password_hash, first_name, last_name, display_name,
    email_verified, phone_verified, status,
    created_by
) VALUES (
    'candidate@example.com',
    '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewdBPj/RK.PZvO.S',
    'John',
    'Candidate',
    'John Candidate',
    TRUE, TRUE, 'active',
    (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
) ON CONFLICT (email) DO NOTHING;

-- ============================================================================
-- CONSENT RECORDS (Sample)
-- ============================================================================
INSERT INTO administration.consent_record (user_id, consent_type, version, consent_given, consent_method, ip_address)
SELECT u.id, 'terms_of_service', '1.0', TRUE, 'signup', '127.0.0.1'::inet
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT DO NOTHING;

INSERT INTO administration.consent_record (user_id, consent_type, version, consent_given, consent_method, ip_address)
SELECT u.id, 'privacy_policy', '1.0', TRUE, 'signup', '127.0.0.1'::inet
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT DO NOTHING;

INSERT INTO administration.consent_record (user_id, consent_type, version, consent_given, consent_method, ip_address)
SELECT u.id, 'marketing', '1.0', FALSE, 'signup', '127.0.0.1'::inet
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT DO NOTHING;

-- ============================================================================
-- USER PREFERENCES (Sample)
-- ==========================================================================--
INSERT INTO administration.user_preference (user_id, preference_key, preference_value)
SELECT u.id, 'theme', '"light"'::jsonb
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT (user_id, preference_key) DO NOTHING;

INSERT INTO administration.user_preference (user_id, preference_key, preference_value)
SELECT u.id, 'notifications', '{"email": true, "push": true, "sms": false}'::jsonb
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT (user_id, preference_key) DO NOTHING;

INSERT INTO administration.user_preference (user_id, preference_key, preference_value)
SELECT u.id, 'language', '"en"'::jsonb
FROM administration."user" u
WHERE u.email IN ('admin@talentra.com', 'orgadmin@example.com', 'recruiter@example.com', 'candidate@example.com')
ON CONFLICT (user_id, preference_key) DO NOTHING;