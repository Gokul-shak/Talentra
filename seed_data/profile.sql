-- Profile Module Seed Data
-- Run after master_data, administration, organisation seed
-- Engine: PostgreSQL

-- ============================================================================
-- CANDIDATE PROFILE (for candidate@example.com user)
-- ============================================================================
INSERT INTO profile.candidate_profile (
    user_id, first_name, last_name, display_name, date_of_birth,
    gender, nationality_id, headline, summary,
    current_salary_min, current_salary_max, current_currency_id,
    expected_salary_min, expected_salary_max, expected_currency_id,
    notice_period_days, willingness_to_relocate,
    preferred_locations, preferred_job_categories, preferred_employment_types, preferred_work_types,
    profile_completion_score, is_public, is_actively_looking, last_active_at,
    created_by
) VALUES (
    (SELECT id FROM administration."user" WHERE email = 'candidate@example.com'),
    'John', 'Candidate', 'John Candidate', '1995-06-15',
    'male', (SELECT id FROM master_data.country WHERE code = 'IN'),
    'Senior Full Stack Developer | React, Node.js, PostgreSQL',
    'Experienced full stack developer with 6+ years building scalable web applications. Passionate about clean code, system design, and mentoring junior developers. Led multiple projects from conception to production.',
    1800000, 2200000, (SELECT id FROM master_data.currency WHERE code = 'INR'),
    2500000, 3000000, (SELECT id FROM master_data.currency WHERE code = 'INR'),
    60, TRUE,
    '["1", "3"]'::jsonb,  -- Bangalore, New Delhi city IDs
    '["professional_staffing", "permanent"]'::jsonb,
    '["full_time", "remote"]'::jsonb,
    '["remote", "hybrid"]'::jsonb,
    85, TRUE, TRUE, NOW(),
    (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
) ON CONFLICT (user_id) DO NOTHING;

-- ============================================================================
-- CANDIDATE CONTACTS
-- ============================================================================
INSERT INTO profile.candidate_contact (candidate_profile_id, contact_type, value, is_primary, is_verified, verified_at, country_id, display_order, created_by)
SELECT cp.id, 'email', 'john.candidate@example.com', TRUE, TRUE, NOW(), NULL, 1, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_contact (candidate_profile_id, contact_type, value, is_primary, is_verified, verified_at, country_id, display_order, created_by)
SELECT cp.id, 'phone', '+919876543210', TRUE, TRUE, NOW(), (SELECT id FROM master_data.country WHERE code = 'IN'), 1, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_contact (candidate_profile_id, contact_type, value, is_primary, is_verified, country_id, display_order, created_by)
SELECT cp.id, 'linkedin', 'https://linkedin.com/in/johncandidate', FALSE, FALSE, NULL, 1, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_contact (candidate_profile_id, contact_type, value, is_primary, is_verified, country_id, display_order, created_by)
SELECT cp.id, 'github', 'https://github.com/johncandidate', FALSE, FALSE, NULL, 2, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_contact (candidate_profile_id, contact_type, value, is_primary, is_verified, country_id, display_order, created_by)
SELECT cp.id, 'portfolio', 'https://johncandidate.dev', FALSE, FALSE, NULL, 3, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- CANDIDATE ADDRESSES
-- ============================================================================
INSERT INTO profile.candidate_address (candidate_profile_id, address_type, line1, line2, city_id, state_id, country_id, postal_code, is_primary, is_verified, created_by)
SELECT cp.id, 'current', '123 Tech Residency', 'Apt 4B, Whitefield',
    (SELECT id FROM master_data.city WHERE name = 'Bangalore'),
    (SELECT id FROM master_data.state WHERE code = 'KA'),
    (SELECT id FROM master_data.country WHERE code = 'IN'),
    '560066', TRUE, FALSE, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_address (candidate_profile_id, address_type, line1, city_id, state_id, country_id, postal_code, is_primary, is_verified, created_by)
SELECT cp.id, 'permanent', '456 Heritage Lane',
    (SELECT id FROM master_data.city WHERE name = 'Chennai'),
    (SELECT id FROM master_data.state WHERE code = 'TN'),
    (SELECT id FROM master_data.country WHERE code = 'IN'),
    '600001', FALSE, FALSE, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- CANDIDATE EDUCATION
-- ============================================================================
INSERT INTO profile.candidate_education (candidate_profile_id, qualification_id, institution_name, field_of_study, specialization, grade, start_date, end_date, is_current, description, is_verified, display_order, created_by)
SELECT cp.id, q.id, 'Indian Institute of Technology Madras', 'Computer Science', 'Software Engineering', '8.5 CGPA', '2013-07-01', '2017-05-31', FALSE, 'Graduated with honors. Final year project: Real-time collaborative code editor.', FALSE, 1, u.id
FROM profile.candidate_profile cp
JOIN master_data.qualification q ON q.code = 'BTECH'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_education (candidate_profile_id, qualification_id, institution_name, field_of_study, grade, start_date, end_date, is_current, is_verified, display_order, created_by)
SELECT cp.id, q.id, 'St. Joseph High School', 'Science', '95%', '2011-06-01', '2013-03-31', FALSE, FALSE, 2, u.id
FROM profile.candidate_profile cp
JOIN master_data.qualification q ON q.code = 'DIP'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- CANDIDATE WORK EXPERIENCE
-- ============================================================================
INSERT INTO profile.candidate_work_experience (
    candidate_profile_id, company_name, job_role_id, employment_type_id, work_type_id,
    title, description, location_city_id, location_country_id,
    start_date, end_date, is_current,
    salary_min, salary_max, currency_id,
    is_verified, display_order, created_by
) VALUES
-- Current job
(SELECT cp.id FROM profile.candidate_profile cp JOIN administration."user" u ON u.id = cp.user_id WHERE u.email = 'candidate@example.com'),
'TechCorp Solutions',
(SELECT id FROM master_data.job_role WHERE code = 'FSD'),
(SELECT id FROM master_data.employment_type WHERE code = 'full_time'),
(SELECT id FROM master_data.work_type WHERE code = 'hybrid'),
'Senior Full Stack Developer',
'Leading development of core product platform. Architected microservices migration from monolith. Mentoring 4 junior developers. Tech stack: React, TypeScript, Node.js, PostgreSQL, Redis, AWS.',
(SELECT id FROM master_data.city WHERE name = 'Bangalore'),
(SELECT id FROM master_data.country WHERE code = 'IN'),
'2021-03-01', NULL, TRUE,
2000000, 2200000, (SELECT id FROM master_data.currency WHERE code = 'INR'),
FALSE, 1,
(SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
;

INSERT INTO profile.candidate_work_experience (
    candidate_profile_id, company_name, job_role_id, employment_type_id, work_type_id,
    title, description, location_city_id, location_country_id,
    start_date, end_date, is_current,
    salary_min, salary_max, currency_id,
    is_verified, display_order, created_by
) VALUES
-- Previous job
(SELECT cp.id FROM profile.candidate_profile cp JOIN administration."user" u ON u.id = cp.user_id WHERE u.email = 'candidate@example.com'),
'StartupXYZ',
(SELECT id FROM master_data.job_role WHERE code = 'FSE'),
(SELECT id FROM master_data.employment_type WHERE code = 'full_time'),
(SELECT id FROM master_data.work_type WHERE code = 'onsite'),
'Frontend Engineer',
'Built customer-facing web application from scratch. Implemented design system. Improved page load time by 40%. Tech stack: React, Redux, Webpack, Jest.',
(SELECT id FROM master_data.city WHERE name = 'Bangalore'),
(SELECT id FROM master_data.country WHERE code = 'IN'),
'2017-07-01', '2021-02-28', FALSE,
1200000, 1500000, (SELECT id FROM master_data.currency WHERE code = 'INR'),
FALSE, 2,
(SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
;

-- ============================================================================
-- CANDIDATE SKILLS
-- ============================================================================
INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'expert', 6.0, TRUE, 'self_declared', 1, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'javascript'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'expert', 5.5, TRUE, 'self_declared', 2, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'typescript'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'expert', 5.0, TRUE, 'self_declared', 3, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'react'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 5.0, TRUE, 'self_declared', 4, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'nodejs'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 4.0, FALSE, 'self_declared', 5, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'postgresql'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 3.5, FALSE, 'self_declared', 6, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'aws'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'intermediate', 3.0, FALSE, 'self_declared', 7, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'docker'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'intermediate', 2.5, FALSE, 'self_declared', 8, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'kubernetes'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 4.0, FALSE, 'self_declared', 9, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'sql'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'intermediate', 3.0, FALSE, 'self_declared', 10, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'redis'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

-- Soft skills
INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 6.0, FALSE, 'self_declared', 11, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'communication'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 4.0, FALSE, 'self_declared', 12, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'problem-solving'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

INSERT INTO profile.candidate_skill (candidate_profile_id, skill_id, proficiency_level, years_experience, is_primary, source, display_order, created_by)
SELECT cp.id, s.id, 'advanced', 5.0, FALSE, 'self_declared', 13, u.id
FROM profile.candidate_profile cp
JOIN master_data.skill s ON s.code = 'teamwork'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, skill_id) DO NOTHING;

-- ============================================================================
-- CANDIDATE LANGUAGES
-- ============================================================================
INSERT INTO profile.candidate_language_proficiency (candidate_profile_id, language_id, reading_level, writing_level, speaking_level, listening_level, is_native, created_by)
SELECT cp.id, l.id, 'native', 'native', 'native', 'native', TRUE, u.id
FROM profile.candidate_profile cp
JOIN master_data.language l ON l.code = 'en'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, language_id) DO NOTHING;

INSERT INTO profile.candidate_language_proficiency (candidate_profile_id, language_id, reading_level, writing_level, speaking_level, listening_level, is_native, created_by)
SELECT cp.id, l.id, 'native', 'native', 'native', 'native', TRUE, u.id
FROM profile.candidate_profile cp
JOIN master_data.language l ON l.code = 'hi'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, language_id) DO NOTHING;

INSERT INTO profile.candidate_language_proficiency (candidate_profile_id, language_id, reading_level, writing_level, speaking_level, listening_level, is_native, created_by)
SELECT cp.id, l.id, 'professional', 'professional', 'fluent', 'fluent', FALSE, u.id
FROM profile.candidate_profile cp
JOIN master_data.language l ON l.code = 'ta'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, language_id) DO NOTHING;

-- ============================================================================
-- RESUME TEMPLATE
-- ============================================================================
INSERT INTO profile.resume_template (code, name, description, structure, is_default, is_active, created_by)
VALUES (
    'standard', 'Standard Professional', 'Clean professional resume template',
    '{"sections": [{"id": "header", "type": "header", "required": true}, {"id": "summary", "type": "text", "required": false}, {"id": "experience", "type": "experience", "required": true}, {"id": "education", "type": "education", "required": true}, {"id": "skills", "type": "skills", "required": true}, {"id": "projects", "type": "projects", "required": false}]}'::jsonb,
    TRUE, TRUE,
    (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')
) ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- RESUME VERSION
-- ============================================================================
INSERT INTO profile.resume_version (candidate_profile_id, template_id, version_number, title, content, is_default, is_active, created_by)
SELECT cp.id, rt.id, 1, 'Senior Full Stack Developer Resume',
    '{"header": {"name": "John Candidate", "title": "Senior Full Stack Developer", "contacts": [{"type": "email", "value": "john.candidate@example.com"}, {"type": "phone", "value": "+91-98765-43210"}, {"type": "linkedin", "value": "linkedin.com/in/johncandidate"}, {"type": "github", "value": "github.com/johncandidate"}]}, "summary": "Experienced full stack developer with 6+ years building scalable web applications...", "experience": [{"company": "TechCorp Solutions", "title": "Senior Full Stack Developer", "startDate": "2021-03", "endDate": "Present", "description": "Leading development of core product platform. Architected microservices migration from monolith. Mentoring 4 junior developers."}, {"company": "StartupXYZ", "title": "Frontend Engineer", "startDate": "2017-07", "endDate": "2021-02", "description": "Built customer-facing web application from scratch. Implemented design system. Improved page load time by 40%."}], "education": [{"institution": "IIT Madras", "degree": "B.Tech Computer Science", "startDate": "2013", "endDate": "2017", "grade": "8.5 CGPA"}], "skills": {"programming": ["JavaScript", "TypeScript", "Python", "Go"], "frontend": ["React", "TypeScript", "Redux", "Webpack"], "backend": ["Node.js", "Express", "PostgreSQL", "Redis"], "devops": ["AWS", "Docker", "Kubernetes", "Terraform"], "soft": ["Communication", "Problem Solving", "Leadership"]}, "projects": [{"name": "Real-time Collaborative Editor", "role": "Lead Developer", "description": "Built a real-time collaborative code editor using WebRTC and Operational Transformation", "technologies": ["React", "Node.js", "WebRTC", "PostgreSQL"]}]}'::jsonb,
    TRUE, TRUE, u.id
FROM profile.candidate_profile cp
JOIN profile.resume_template rt ON rt.code = 'standard'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT (candidate_profile_id, version_number) DO NOTHING;

-- ============================================================================
-- CANDIDATE PROJECTS
-- ============================================================================
INSERT INTO profile.candidate_project (candidate_profile_id, resume_version_id, name, description, role, start_date, end_date, project_url, repository_url, technologies, outcome, visibility, display_order, created_by)
SELECT cp.id, rv.id, 'Real-time Collaborative Code Editor',
    'Built a real-time collaborative code editor enabling multiple developers to edit code simultaneously with conflict resolution',
    'Lead Developer', '2020-01-01', '2020-06-30',
    'https://github.com/johncandidate/collab-editor', 'https://github.com/johncandidate/collab-editor',
    '["react", "nodejs", "postgresql", "websocket"]'::jsonb,
    'Supported 50+ concurrent users with sub-100ms latency. Used Operational Transformation for conflict resolution.',
    'public', 1, u.id
FROM profile.candidate_profile cp
JOIN profile.resume_version rv ON rv.candidate_profile_id = cp.id
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_project (candidate_profile_id, resume_version_id, name, description, role, start_date, end_date, project_url, repository_url, technologies, outcome, visibility, display_order, created_by)
SELECT cp.id, rv.id, 'E-commerce Platform Redesign',
    'Complete redesign and rebuild of legacy e-commerce platform with modern architecture',
    'Frontend Lead', '2019-03-01', '2019-12-31',
    NULL, 'https://github.com/johncandidate/ecommerce-redesign',
    '["react", "typescript", "redux", "webpack", "jest"]'::jsonb,
    'Improved conversion rate by 25%. Reduced page load time from 4s to 1.2s. Achieved 95+ Lighthouse score.',
    'public', 2, u.id
FROM profile.candidate_profile cp
JOIN profile.resume_version rv ON rv.candidate_profile_id = cp.id
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- ASSESSMENTS
-- ============================================================================
INSERT INTO profile.assessment (code, name, description, provider, category, duration_minutes, max_score, passing_score, is_active, created_by)
VALUES
('react-advanced', 'Advanced React Assessment', 'Advanced React patterns, hooks, performance', 'Talentra', 'technical', 60, 100, 70, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('nodejs-backend', 'Node.js Backend Development', 'Node.js, Express, databases, testing', 'Talentra', 'technical', 90, 100, 70, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('system-design', 'System Design Fundamentals', 'Scalability, reliability, trade-offs', 'Talentra', 'technical', 120, 100, 60, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('aws-certified', 'AWS Cloud Practitioner', 'AWS core services, pricing, security', 'AWS', 'certification', 90, 1000, 700, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'))
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- CANDIDATE ASSESSMENT SCORES
-- ============================================================================
INSERT INTO profile.candidate_assessment_score (candidate_profile_id, assessment_id, score, max_score, percentile, badge, taken_at, certificate_url, metadata, created_by)
SELECT cp.id, a.id, 92, 100, 95.5, 'gold', NOW() - INTERVAL '3 months', 'https://certificates.talentra.com/react-advanced-john.pdf',
    '{"sections": {"components": 95, "hooks": 90, "performance": 92, "testing": 88}, "time_taken_minutes": 45}'::jsonb, u.id
FROM profile.candidate_profile cp
JOIN profile.assessment a ON a.code = 'react-advanced'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_assessment_score (candidate_profile_id, assessment_id, score, max_score, percentile, badge, taken_at, metadata, created_by)
SELECT cp.id, a.id, 88, 100, 89.0, 'silver', NOW() - INTERVAL '2 months',
    '{"sections": {"express": 90, "databases": 85, "testing": 88, "security": 89}, "time_taken_minutes": 75}'::jsonb, u.id
FROM profile.candidate_profile cp
JOIN profile.assessment a ON a.code = 'nodejs-backend'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_assessment_score (candidate_profile_id, assessment_id, score, max_score, percentile, badge, taken_at, metadata, created_by)
SELECT cp.id, a.id, 85, 100, 82.0, 'silver', NOW() - INTERVAL '1 month',
    '{"sections": {"scalability": 88, "reliability": 82, "tradeoffs": 85}, "time_taken_minutes": 100}'::jsonb, u.id
FROM profile.candidate_profile cp
JOIN profile.assessment a ON a.code = 'system-design'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- COURSES
-- ============================================================================
INSERT INTO profile.course (code, name, description, provider, category, duration_hours, level, skills_covered, is_active, created_by)
VALUES
('k8s-fundamentals', 'Kubernetes Fundamentals', 'Core Kubernetes concepts and operations', 'Talentra Academy', 'devops', 20, 'intermediate', '["kubernetes", "docker", "containerization"]'::jsonb, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('aws-solutions-architect', 'AWS Solutions Architect Associate', 'Designing distributed systems on AWS', 'Talentra Academy', 'cloud', 40, 'intermediate', '["aws", "cloud-architecture", "networking"]'::jsonb, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('ml-engineering', 'ML Engineering Practices', 'Production ML pipelines and MLOps', 'Talentra Academy', 'data', 30, 'advanced', '["machine-learning", "deep-learning", "mlops"]'::jsonb, TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'))
ON CONFLICT (code) DO NOTHING;

-- ============================================================================
-- CANDIDATE COURSE ENROLMENTS
-- ============================================================================
INSERT INTO profile.candidate_course_enrolment (candidate_profile_id, course_id, status, enrolled_at, started_at, completed_at, progress_percentage, score, certificate_url, created_by)
SELECT cp.id, c.id, 'completed', NOW() - INTERVAL '4 months', NOW() - INTERVAL '4 months', NOW() - INTERVAL '3 months', 100, 94, 'https://certificates.talentra.com/k8s-john.pdf', u.id
FROM profile.candidate_profile cp
JOIN profile.course c ON c.code = 'k8s-fundamentals'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

INSERT INTO profile.candidate_course_enrolment (candidate_profile_id, course_id, status, enrolled_at, started_at, progress_percentage, created_by)
SELECT cp.id, c.id, 'in_progress', NOW() - INTERVAL '1 month', NOW() - INTERVAL '3 weeks', 60, u.id
FROM profile.candidate_profile cp
JOIN profile.course c ON c.code = 'aws-solutions-architect'
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- JOB ALERTS
-- ============================================================================
INSERT INTO profile.job_alert (candidate_profile_id, name, frequency, filters_json, is_active, created_by)
SELECT cp.id, 'Senior Full Stack Roles', 'daily',
    '{"job_categories": ["professional_staffing", "permanent"], "job_roles": ["FSD", "FSE", "BSE"], "locations": ["Bangalore", "Remote"], "salary_min": 2000000, "work_types": ["remote", "hybrid"]}'::jsonb,
    TRUE, u.id
FROM profile.candidate_profile cp
JOIN administration."user" u ON u.id = cp.user_id
WHERE u.email = 'candidate@example.com'
ON CONFLICT DO NOTHING;

-- ============================================================================
-- PROFILE COMPLETION RULES
-- ============================================================================
INSERT INTO profile.profile_completion_rule (code, name, description, section, weight, is_mandatory, validation_query, is_active, created_by)
VALUES
('basic_info', 'Basic Information', 'First name, last name, headline', 'basic_info', 15, TRUE, 'first_name IS NOT NULL AND last_name IS NOT NULL AND headline IS NOT NULL', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('contact', 'Verified Contact', 'At least one verified contact method', 'contact', 15, TRUE, 'EXISTS (SELECT 1 FROM profile.candidate_contact WHERE candidate_profile_id = cp.id AND is_verified AND deleted_at IS NULL)', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('education', 'Education', 'At least one education entry', 'education', 10, FALSE, 'EXISTS (SELECT 1 FROM profile.candidate_education WHERE candidate_profile_id = cp.id AND deleted_at IS NULL)', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('experience', 'Work Experience', 'At least one work experience', 'experience', 20, TRUE, 'EXISTS (SELECT 1 FROM profile.candidate_work_experience WHERE candidate_profile_id = cp.id AND deleted_at IS NULL)', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('skills', 'Skills (3+)', 'At least 3 skills declared', 'skills', 15, TRUE, '(SELECT COUNT(*) FROM profile.candidate_skill WHERE candidate_profile_id = cp.id AND deleted_at IS NULL) >= 3', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('projects', 'Projects', 'At least one project', 'projects', 10, FALSE, 'EXISTS (SELECT 1 FROM profile.candidate_project WHERE candidate_profile_id = cp.id AND deleted_at IS NULL)', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com')),
('resume', 'Resume', 'At least one active resume', 'resume', 15, FALSE, 'EXISTS (SELECT 1 FROM profile.resume_version WHERE candidate_profile_id = cp.id AND is_active AND deleted_at IS NULL)', TRUE, (SELECT id FROM administration."user" WHERE email = 'admin@talentra.com'))
ON CONFLICT (code) DO NOTHING;