-- Organisation Module Seed Data
-- Run after master_data and administration seed
-- Engine: PostgreSQL

-- ============================================================================
-- SAMPLE ORGANISATIONS
-- ============================================================================
INSERT INTO organisation.organisation (
    name, legal_name, trade_name, description, website_url,
    organisation_type, industry_id, company_size_code,
    founded_year, headquarters_city_id, headquarters_state_id, headquarters_country_id,
    headquarters_postal_code, status, verification_status,
    primary_contact_user_id, billing_email, default_currency_id,
    timezone, language_id, created_by
) VALUES
-- Tech Company
('TechCorp Solutions', 'TechCorp Solutions Private Limited', 'TechCorp',
 'Leading software development and IT consulting company',
 'https://techcorp.example.com',
 'employer',
 (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'),
 '51-200',
 2015,
 (SELECT id FROM master_data.city WHERE name = 'Bangalore'),
 (SELECT id FROM master_data.state WHERE code = 'KA'),
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 '560001',
 'active', 'verified',
 (SELECT id FROM administration."user" WHERE email = 'orgadmin@example.com'),
 'billing@techcorp.example.com',
 (SELECT id FROM master_data.currency WHERE code = 'INR'),
 'Asia/Kolkata',
 (SELECT id FROM master_data.language WHERE code = 'en'),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- Staffing Agency
('TalentBridge Staffing', 'TalentBridge Staffing Solutions LLP', 'TalentBridge',
 'Premier staffing and recruitment agency',
 'https://talentbridge.example.com',
 'staffing_firm',
 (SELECT id FROM master_data.industry WHERE code = 'IT-SERV'),
 '11-50',
 2018,
 (SELECT id FROM master_data.city WHERE name = 'Mumbai'),
 (SELECT id FROM master_data.state WHERE code = 'MH'),
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 '400001',
 'active', 'verified',
 (SELECT id FROM administration."user" WHERE email = 'recruiter@example.com'),
 'accounts@talentbridge.example.com',
 (SELECT id FROM master_data.currency WHERE code = 'INR'),
 'Asia/Kolkata',
 (SELECT id FROM master_data.language WHERE code = 'en'),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- US Company
('InnovateInc', 'InnovateInc Corporation', 'InnovateInc',
 'Innovative technology solutions provider',
 'https://innovateinc.example.com',
 'employer',
 (SELECT id FROM master_data.industry WHERE code = 'IT'),
 '201-500',
 2010,
 (SELECT id FROM master_data.city WHERE name = 'San Francisco'),
 (SELECT id FROM master_data.state WHERE code = 'CA'),
 (SELECT id FROM master_data.country WHERE code = 'US'),
 '94102',
 'active', 'verified',
 NULL,
 'billing@innovateinc.example.com',
 (SELECT id FROM master_data.currency WHERE code = 'USD'),
 'America/Los_Angeles',
 (SELECT id FROM master_data.language WHERE code = 'en'),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- Client Company (for managed remote)
('GlobalClient Corp', 'GlobalClient Corporation', 'GlobalClient',
 'Global enterprise client',
 'https://globalclient.example.com',
 'client',
 (SELECT id FROM master_data.industry WHERE code = 'FIN'),
 '10000+',
 2005,
 (SELECT id FROM master_data.city WHERE name = 'New York City'),
 (SELECT id FROM master_data.state WHERE code = 'NY'),
 (SELECT id FROM master_data.country WHERE code = 'US'),
 '10001',
 'active', 'pending',
 NULL,
 'procurement@globalclient.example.com',
 (SELECT id FROM master_data.currency WHERE code = 'USD'),
 'America/New_York',
 (SELECT id FROM master_data.language WHERE code = 'en'),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
)
ON CONFLICT DO NOTHING;

-- ============================================================================
-- ORGANISATION LOCATIONS
-- ============================================================================
INSERT INTO organisation.organisation_location (
    organisation_id, name, location_type, address_line1, address_line2,
    city_id, state_id, country_id, postal_code,
    latitude, longitude, timezone,
    phone_e164, email, contact_person_name, contact_person_role,
    is_primary, is_active, working_days, facilities, created_by
) VALUES
-- TechCorp locations
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 'Head Office', 'headquarters',
 '123 Tech Park, Whitefield', 'Building A, 5th Floor',
 (SELECT id FROM master_data.city WHERE name = 'Bangalore'),
 (SELECT id FROM master_data.state WHERE code = 'KA'),
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 '560066',
 12.9698, 77.7500, 'Asia/Kolkata',
 '+918012345678', 'hr@techcorp.example.com', 'Rajesh Kumar', 'HR Head',
 TRUE, TRUE, '["mon","tue","wed","thu","fri"]'::jsonb,
 '["parking","cafeteria","gym","accessible"]'::jsonb,
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 'Pune Branch', 'branch',
 '456 IT Park, Hinjewadi', 'Phase 1, Block B',
 (SELECT id FROM master_data.city WHERE name = 'Pune'),
 (SELECT id FROM master_data.state WHERE code = 'MH'),
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 '411057',
 18.5912, 73.7389, 'Asia/Kolkata',
 '+912012345678', 'pune@techcorp.example.com', 'Priya Sharma', 'Branch Manager',
 FALSE, TRUE, '["mon","tue","wed","thu","fri"]'::jsonb,
 '["parking","cafeteria","accessible"]'::jsonb,
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- TalentBridge locations
((SELECT id FROM organisation.organisation WHERE name = 'TalentBridge Staffing'),
 'Head Office', 'headquarters',
 '789 Business District, BKC', 'Tower 2, 10th Floor',
 (SELECT id FROM master_data.city WHERE name = 'Mumbai'),
 (SELECT id FROM master_data.state WHERE code = 'MH'),
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 '400051',
 19.0596, 72.8656, 'Asia/Kolkata',
 '+912212345678', 'contact@talentbridge.example.com', 'Amit Patel', 'Director',
 TRUE, TRUE, '["mon","tue","wed","thu","fri","sat"]'::jsonb,
 '["parking","cafeteria","accessible"]'::jsonb,
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- InnovateInc locations
((SELECT id FROM organisation.organisation WHERE name = 'InnovateInc'),
 'Headquarters', 'headquarters',
 '100 Market Street', 'Suite 500',
 (SELECT id FROM master_data.city WHERE name = 'San Francisco'),
 (SELECT id FROM master_data.state WHERE code = 'CA'),
 (SELECT id FROM master_data.country WHERE code = 'US'),
 '94102',
 37.7895, -122.3971, 'America/Los_Angeles',
 '+14151234567', 'hr@innovateinc.example.com', 'Sarah Johnson', 'VP People',
 TRUE, TRUE, '["mon","tue","wed","thu","fri"]'::jsonb,
 '["parking","cafeteria","gym","accessible"]'::jsonb,
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- GlobalClient locations
((SELECT id FROM organisation.organisation WHERE name = 'GlobalClient Corp'),
 'NYC Headquarters', 'headquarters',
 '200 Park Avenue', '40th Floor',
 (SELECT id FROM master_data.city WHERE name = 'New York City'),
 (SELECT id FROM master_data.state WHERE code = 'NY'),
 (SELECT id FROM master_data.country WHERE code = 'US'),
 '10166',
 40.7527, -73.9772, 'America/New_York',
 '+12121234567', 'procurement@globalclient.example.com', 'Michael Chen', 'Procurement Lead',
 TRUE, TRUE, '["mon","tue","wed","thu","fri"]'::jsonb,
 '["parking","cafeteria","gym","accessible"]'::jsonb,
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
)
ON CONFLICT DO NOTHING;

-- ============================================================================
-- ORGANISATION TAX IDENTIFIERS
-- ============================================================================
INSERT INTO organisation.organisation_tax_identifier (
    organisation_id, identifier_type, identifier_value,
    country_id, state_id, issuing_authority,
    issued_date, is_verified, verified_at, verified_by,
    is_primary, status, created_by
) VALUES
-- TechCorp (India)
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 'gstin', '29AAACT1234F1Z5',
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 (SELECT id FROM master_data.state WHERE code = 'KA'),
 'Goods and Services Tax Network',
 '2015-06-15', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 TRUE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 'pan', 'AAACT1234F',
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 NULL,
 'Income Tax Department',
 '2015-01-10', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 FALSE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 'cin', 'U72200KA2015PTC123456',
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 (SELECT id FROM master_data.state WHERE code = 'KA'),
 'Ministry of Corporate Affairs',
 '2015-03-20', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 FALSE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- TalentBridge
((SELECT id FROM organisation.organisation WHERE name = 'TalentBridge Staffing'),
 'gstin', '27AABFT5678G2A6',
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 (SELECT id FROM master_data.state WHERE code = 'MH'),
 'Goods and Services Tax Network',
 '2018-02-01', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 TRUE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TalentBridge Staffing'),
 'pan', 'AABFT5678G',
 (SELECT id FROM master_data.country WHERE code = 'IN'),
 NULL,
 'Income Tax Department',
 '2018-01-15', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 FALSE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- InnovateInc (US)
((SELECT id FROM organisation.organisation WHERE name = 'InnovateInc'),
 'ein', '12-3456789',
 (SELECT id FROM master_data.country WHERE code = 'US'),
 (SELECT id FROM master_data.state WHERE code = 'CA'),
 'Internal Revenue Service',
 '2010-05-01', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 TRUE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- GlobalClient
((SELECT id FROM organisation.organisation WHERE name = 'GlobalClient Corp'),
 'ein', '98-7654321',
 (SELECT id FROM master_data.country WHERE code = 'US'),
 (SELECT id FROM master_data.state WHERE code = 'NY'),
 'Internal Revenue Service',
 '2005-01-15', TRUE, NOW(), (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'),
 TRUE, 'active', (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
)
ON CONFLICT DO NOTHING;

-- ============================================================================
-- RECRUITER MAPPINGS
-- ============================================================================
INSERT INTO organisation.recruiter_mapping (
    organisation_id, user_id, recruiter_type, title, department,
    can_post_jobs, can_view_all_applications, can_manage_team,
    status, invited_by, approved_by, approved_at, created_by
) VALUES
-- TechCorp recruiters
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 (SELECT id FROM administration."user" WHERE email = 'orgadmin@example.com'),
 'internal', 'HR Director', 'Human Resources',
 TRUE, TRUE, TRUE,
 'active', NULL, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'), NOW(),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 (SELECT id FROM administration."user" WHERE email = 'recruiter@example.com'),
 'internal', 'Senior Technical Recruiter', 'Talent Acquisition',
 TRUE, TRUE, FALSE,
 'active', (SELECT id FROM administration."user" WHERE email = 'orgadmin@example.com'),
 (SELECT id FROM administration."user" WHERE email = 'orgadmin@example.com'), NOW(),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
-- TalentBridge recruiters
((SELECT id FROM organisation.organisation WHERE name = 'TalentBridge Staffing'),
 (SELECT id FROM administration."user" WHERE email = 'recruiter@example.com'),
 'internal', 'Lead Recruiter', 'Recruitment',
 TRUE, TRUE, TRUE,
 'active', NULL, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'), NOW(),
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
)
ON CONFLICT (organisation_id, user_id) DO NOTHING;

-- ============================================================================
-- ACCOUNT ADMINISTRATORS
-- ============================================================================
INSERT INTO organisation.account_administrator (
    organisation_id, user_id, admin_level,
    can_manage_users, can_manage_billing, can_manage_subscriptions,
    can_view_analytics, can_manage_integrations,
    invited_by, invited_at, accepted_at, status, created_by
) VALUES
((SELECT id FROM organisation.organisation WHERE name = 'TechCorp Solutions'),
 (SELECT id FROM administration."user" WHERE email = 'orgadmin@example.com'),
 'owner', TRUE, TRUE, TRUE, TRUE, TRUE,
 NULL, NOW(), NOW(), 'active',
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
),
((SELECT id FROM organisation.organisation WHERE name = 'TalentBridge Staffing'),
 (SELECT id FROM administration."user" WHERE email = 'recruiter@example.com'),
 'admin', TRUE, FALSE, FALSE, TRUE, FALSE,
 NULL, NOW(), NOW(), 'active',
 (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
)
ON CONFLICT (organisation_id, user_id) DO NOTHING;

-- ============================================================================
-- ORGANISATION SETTINGS
-- ============================================================================
INSERT INTO organisation.organisation_settings (organisation_id, setting_key, setting_value, setting_type, description, created_by)
SELECT o.id, 'auto_approve_applications', 'false'::jsonb, 'boolean', 'Auto-approve applications', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE u.email = 'admin@talentra.com'
ON CONFLICT (organisation_id, setting_key) DO NOTHING;

INSERT INTO organisation.organisation_settings (organisation_id, setting_key, setting_value, setting_type, description, created_by)
SELECT o.id, 'require_cover_letter', 'false'::jsonb, 'boolean', 'Require cover letter for applications', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE u.email = 'admin@talentra.com'
ON CONFLICT (organisation_id, setting_key) DO NOTHING;

INSERT INTO organisation.organisation_settings (organisation_id, setting_key, setting_value, setting_type, description, created_by)
SELECT o.id, 'default_job_visibility', '"published"'::jsonb, 'string', 'Default job posting visibility', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE u.email = 'admin@talentra.com'
ON CONFLICT (organisation_id, setting_key) DO NOTHING;

INSERT INTO organisation.organisation_settings (organisation_id, setting_key, setting_value, setting_type, description, created_by)
SELECT o.id, 'allow_consultant_sourcing', 'true'::jsonb, 'boolean', 'Allow consultant sourcing requests', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE u.email = 'admin@talentra.com'
ON CONFLICT (organisation_id, setting_key) DO NOTHING;

-- ============================================================================
-- ORGANISATION BRANDING
-- ============================================================================
INSERT INTO organisation.organisation_branding (organisation_id, primary_color, secondary_color, career_site_subdomain, created_by)
SELECT o.id, '#2563EB', '#1E40AF', 'techcorp', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE o.name = 'TechCorp Solutions' AND u.email = 'admin@talentra.com'
ON CONFLICT DO NOTHING;

INSERT INTO organisation.organisation_branding (organisation_id, primary_color, secondary_color, career_site_subdomain, created_by)
SELECT o.id, '#7C3AED', '#5B21B6', 'talentbridge', u.id
FROM organisation.organisation o
CROSS JOIN administration."user" u
WHERE o.name = 'TalentBridge Staffing' AND u.email = 'admin@talentra.com'
ON CONFLICT DO NOTHING;