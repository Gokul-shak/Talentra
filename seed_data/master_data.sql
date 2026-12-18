-- Master Data Seed Data
-- Run after schema creation
-- Engine: PostgreSQL

-- ============================================================================
-- COUNTRIES (Sample - extend as needed)
-- ============================================================================
INSERT INTO master_data.country (code, name, native_name, phone_code, currency_code, is_active, sort_order) VALUES
('IN', 'India', 'भारत', '+91', 'INR', TRUE, 1),
('US', 'United States', 'United States', '+1', 'USD', TRUE, 2),
('GB', 'United Kingdom', 'United Kingdom', '+44', 'GBP', TRUE, 3),
('CA', 'Canada', 'Canada', '+1', 'CAD', TRUE, 4),
('AU', 'Australia', 'Australia', '+61', 'AUD', TRUE, 5),
('SG', 'Singapore', 'Singapore', '+65', 'SGD', TRUE, 6),
('AE', 'United Arab Emirates', 'الإمارات العربية المتحدة', '+971', 'AED', TRUE, 7),
('DE', 'Germany', 'Deutschland', '+49', 'EUR', TRUE, 8),
('FR', 'France', 'France', '+33', 'EUR', TRUE, 9),
('NL', 'Netherlands', 'Nederland', '+31', 'EUR', TRUE, 10);

-- ============================================================================
-- STATES (India sample)
-- ============================================================================
INSERT INTO master_data.state (country_id, code, name, native_name, is_active, sort_order)
SELECT id, 'MH', 'Maharashtra', 'महाराष्ट्र', TRUE, 1 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'KA', 'Karnataka', 'ಕರ್ನಾಟಕ', TRUE, 2 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'DL', 'Delhi', 'दिल्ली', TRUE, 3 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'TN', 'Tamil Nadu', 'தமிழ்நாடு', TRUE, 4 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'TG', 'Telangana', 'తెలంగాణ', TRUE, 5 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'GJ', 'Gujarat', 'ગુજરાત', TRUE, 6 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'RJ', 'Rajasthan', 'राजस्थान', TRUE, 7 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'UP', 'Uttar Pradesh', 'उत्तर प्रदेश', TRUE, 8 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'WB', 'West Bengal', 'পশ্চিম বঙ্গ', TRUE, 9 FROM master_data.country WHERE code = 'IN'
UNION ALL SELECT id, 'KL', 'Kerala', 'കേരളം', TRUE, 10 FROM master_data.country WHERE code = 'IN';

-- US states sample
INSERT INTO master_data.state (country_id, code, name, is_active, sort_order)
SELECT id, 'CA', 'California', TRUE, 1 FROM master_data.country WHERE code = 'US'
UNION ALL SELECT id, 'NY', 'New York', TRUE, 2 FROM master_data.country WHERE code = 'US'
UNION ALL SELECT id, 'TX', 'Texas', TRUE, 3 FROM master_data.country WHERE code = 'US'
UNION ALL SELECT id, 'FL', 'Florida', TRUE, 4 FROM master_data.country WHERE code = 'US'
UNION ALL SELECT id, 'IL', 'Illinois', TRUE, 5 FROM master_data.country WHERE code = 'US';

-- ============================================================================
-- CITIES (Sample)
-- ============================================================================
INSERT INTO master_data.city (state_id, name, native_name, latitude, longitude, timezone, is_metro, is_active, sort_order)
SELECT s.id, 'Mumbai', 'मुंबई', 19.0760, 72.8777, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'MH'
UNION ALL SELECT s.id, 'Pune', 'पुणे', 18.5204, 73.8567, 'Asia/Kolkata', TRUE, TRUE, 2 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'MH'
UNION ALL SELECT s.id, 'Bangalore', 'ಬೆಂಗಳೂರು', 12.9716, 77.5946, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'KA'
UNION ALL SELECT s.id, 'Mysore', 'ಮೈಸೂರು', 12.2958, 76.6394, 'Asia/Kolkata', FALSE, TRUE, 2 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'KA'
UNION ALL SELECT s.id, 'New Delhi', 'नई दिल्ली', 28.6139, 77.2090, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'DL'
UNION ALL SELECT s.id, 'Chennai', 'சென்னை', 13.0827, 80.2707, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'TN'
UNION ALL SELECT s.id, 'Hyderabad', 'హైదరాబాద్', 17.3850, 78.4867, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'TG'
UNION ALL SELECT s.id, 'Ahmedabad', 'અમદાવાદ', 23.0225, 72.5714, 'Asia/Kolkata', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'IN' AND s.code = 'GJ'
UNION ALL SELECT s.id, 'San Francisco', 'San Francisco', 37.7749, -122.4194, 'America/Los_Angeles', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'US' AND s.code = 'CA'
UNION ALL SELECT s.id, 'New York City', 'New York City', 40.7128, -74.0060, 'America/New_York', TRUE, TRUE, 1 FROM master_data.state s JOIN master_data.country c ON c.id = s.country_id WHERE c.code = 'US' AND s.code = 'NY';

-- ============================================================================
-- LANGUAGES
-- ============================================================================
INSERT INTO master_data.language (code, name, native_name, rtl, is_active, sort_order) VALUES
('en', 'English', 'English', FALSE, TRUE, 1),
('hi', 'Hindi', 'हिन्दी', FALSE, TRUE, 2),
('ta', 'Tamil', 'தமிழ்', FALSE, TRUE, 3),
('te', 'Telugu', 'తెలుగు', FALSE, TRUE, 4),
('kn', 'Kannada', 'ಕನ್ನಡ', FALSE, TRUE, 5),
('ml', 'Malayalam', 'മലയാളം', FALSE, TRUE, 6),
('gu', 'Gujarati', 'ગુજરાતી', FALSE, TRUE, 7),
('mr', 'Marathi', 'मराठी', FALSE, TRUE, 8),
('bn', 'Bengali', 'বাংলা', FALSE, TRUE, 9),
('pa', 'Punjabi', 'ਪੰਜਾਬੀ', FALSE, TRUE, 10),
('es', 'Spanish', 'Español', FALSE, TRUE, 11),
('fr', 'French', 'Français', FALSE, TRUE, 12),
('de', 'German', 'Deutsch', FALSE, TRUE, 13),
('zh', 'Chinese', '中文', FALSE, TRUE, 14),
('ja', 'Japanese', '日本語', FALSE, TRUE, 15),
('ar', 'Arabic', 'العربية', TRUE, TRUE, 16);

-- ============================================================================
-- CURRENCIES
-- ============================================================================
INSERT INTO master_data.currency (code, name, symbol, minor_unit, is_active) VALUES
('INR', 'Indian Rupee', '₹', 2, TRUE),
('USD', 'US Dollar', '$', 2, TRUE),
('EUR', 'Euro', '€', 2, TRUE),
('GBP', 'British Pound', '£', 2, TRUE),
('CAD', 'Canadian Dollar', 'C$', 2, TRUE),
('AUD', 'Australian Dollar', 'A$', 2, TRUE),
('SGD', 'Singapore Dollar', 'S$', 2, TRUE),
('AED', 'UAE Dirham', 'د.إ', 2, TRUE),
('JPY', 'Japanese Yen', '¥', 0, TRUE),
('CNY', 'Chinese Yuan', '¥', 2, TRUE);

-- ============================================================================
-- INDUSTRIES (Sample hierarchy)
-- ============================================================================
INSERT INTO master_data.industry (code, name, description, parent_id, level, is_active, sort_order) VALUES
('IT', 'Information Technology', 'Software, hardware, and IT services', NULL, 1, TRUE, 1),
('IT-SOFT', 'Software Development', 'Application and system software', (SELECT id FROM master_data.industry WHERE code = 'IT'), 2, TRUE, 1),
('IT-HARD', 'Hardware & Semiconductors', 'Computer hardware and chips', (SELECT id FROM master_data.industry WHERE code = 'IT'), 2, TRUE, 2),
('IT-SERV', 'IT Services & Consulting', 'Consulting, outsourcing, managed services', (SELECT id FROM master_data.industry WHERE code = 'IT'), 2, TRUE, 3),
('FIN', 'Financial Services', 'Banking, insurance, investment', NULL, 1, TRUE, 2),
('FIN-BANK', 'Banking', 'Commercial and investment banking', (SELECT id FROM master_data.industry WHERE code = 'FIN'), 2, TRUE, 1),
('FIN-INS', 'Insurance', 'Life, health, property insurance', (SELECT id FROM master_data.industry WHERE code = 'FIN'), 2, TRUE, 2),
('FIN-INV', 'Investment Management', 'Asset management, hedge funds', (SELECT id FROM master_data.industry WHERE code = 'FIN'), 2, TRUE, 3),
('HC', 'Healthcare', 'Medical services and products', NULL, 1, TRUE, 3),
('HC-HOSP', 'Hospitals & Clinics', 'Healthcare delivery', (SELECT id FROM master_data.industry WHERE code = 'HC'), 2, TRUE, 1),
('HC-PHARMA', 'Pharmaceuticals', 'Drug manufacturing and research', (SELECT id FROM master_data.industry WHERE code = 'HC'), 2, TRUE, 2),
('EDU', 'Education', 'Schools, universities, edtech', NULL, 1, TRUE, 4),
('MFG', 'Manufacturing', 'Industrial production', NULL, 1, TRUE, 5),
('RET', 'Retail & E-commerce', 'Consumer goods sales', NULL, 1, TRUE, 6),
('TEL', 'Telecommunications', 'Telecom services and equipment', NULL, 1, TRUE, 7),
('MED', 'Media & Entertainment', 'Content, advertising, gaming', NULL, 1, TRUE, 8),
('RE', 'Real Estate', 'Property development and management', NULL, 1, TRUE, 9),
('GOV', 'Government & Public Sector', 'Public administration', NULL, 1, TRUE, 10),
('NON', 'Non-Profit & NGO', 'Charitable organizations', NULL, 1, TRUE, 11);

-- ============================================================================
-- JOB_ROLES (Sample)
-- ============================================================================
INSERT INTO master_data.job_role (code, name, description, industry_id, parent_id, level, is_active, sort_order) VALUES
-- IT Roles
('SWE', 'Software Engineer', 'Develops software applications', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 1),
('FSE', 'Frontend Engineer', 'Specializes in UI/UX development', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), (SELECT id FROM master_data.job_role WHERE code = 'SWE'), 2, TRUE, 1),
('BSE', 'Backend Engineer', 'Specializes in server-side development', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), (SELECT id FROM master_data.job_role WHERE code = 'SWE'), 2, TRUE, 2),
('FSD', 'Full Stack Developer', 'Works on both frontend and backend', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), (SELECT id FROM master_data.job_role WHERE code = 'SWE'), 2, TRUE, 3),
('DEVOP', 'DevOps Engineer', 'CI/CD, infrastructure, automation', (SELECT id FROM master_data.industry WHERE code = 'IT-SERV'), NULL, 1, TRUE, 2),
('DATA', 'Data Scientist', 'ML, analytics, data engineering', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 3),
('MLE', 'ML Engineer', 'Production ML systems', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), (SELECT id FROM master_data.job_role WHERE code = 'DATA'), 2, TRUE, 1),
('QA', 'QA Engineer', 'Testing and quality assurance', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 4),
('PM', 'Product Manager', 'Product strategy and execution', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 5),
('EM', 'Engineering Manager', 'Leads engineering teams', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 6),
('CTO', 'CTO', 'Chief Technology Officer', (SELECT id FROM master_data.industry WHERE code = 'IT'), NULL, 1, TRUE, 7),
-- Finance Roles
('FIN-ANA', 'Financial Analyst', 'Financial planning and analysis', (SELECT id FROM master_data.industry WHERE code = 'FIN-BANK'), NULL, 1, TRUE, 1),
('INV-BANK', 'Investment Banker', 'M&A, capital markets', (SELECT id FROM master_data.industry WHERE code = 'FIN-BANK'), NULL, 1, TRUE, 2),
('ACC', 'Accountant', 'Accounting and compliance', (SELECT id FROM master_data.industry WHERE code = 'FIN'), NULL, 1, TRUE, 3),
-- Sales & Marketing
('SALES', 'Sales Representative', 'Direct sales', NULL, NULL, 1, TRUE, 1),
('BDM', 'Business Development Manager', 'Strategic partnerships', NULL, (SELECT id FROM master_data.job_role WHERE code = 'SALES'), 2, TRUE, 1),
('MKT', 'Marketing Manager', 'Brand and demand generation', NULL, NULL, 1, TRUE, 2),
('GRM', 'Growth Marketer', 'User acquisition and retention', NULL, (SELECT id FROM master_data.job_role WHERE code = 'MKT'), 2, TRUE, 1),
-- HR
('HR', 'HR Generalist', 'Human resources operations', NULL, NULL, 1, TRUE, 1),
('TA', 'Talent Acquisition', 'Recruiting and hiring', NULL, (SELECT id FROM master_data.job_role WHERE code = 'HR'), 2, TRUE, 1),
-- Design
('UXD', 'UX Designer', 'User experience design', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 1),
('UID', 'UI Designer', 'Visual interface design', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 2),
('PD', 'Product Designer', 'End-to-end product design', (SELECT id FROM master_data.industry WHERE code = 'IT-SOFT'), NULL, 1, TRUE, 3);

-- ============================================================================
-- SKILLS (Sample)
-- ============================================================================
INSERT INTO master_data.skill (code, name, description, category, parent_id, is_active, sort_order) VALUES
-- Programming Languages
('python', 'Python', 'General-purpose programming language', 'programming', NULL, TRUE, 1),
('javascript', 'JavaScript', 'Web programming language', 'programming', NULL, TRUE, 2),
('typescript', 'TypeScript', 'Typed superset of JavaScript', 'programming', (SELECT id FROM master_data.skill WHERE code = 'javascript'), TRUE, 1),
('java', 'Java', 'Object-oriented programming language', 'programming', NULL, TRUE, 3),
('go', 'Go', 'Concurrent programming language', 'programming', NULL, TRUE, 4),
('rust', 'Rust', 'Systems programming language', 'programming', NULL, TRUE, 5),
('cpp', 'C++', 'Systems programming language', 'programming', NULL, TRUE, 6),
('csharp', 'C#', '.NET programming language', 'programming', NULL, TRUE, 7),
('php', 'PHP', 'Server-side scripting language', 'programming', NULL, TRUE, 8),
('ruby', 'Ruby', 'Dynamic programming language', 'programming', NULL, TRUE, 9),
('swift', 'Swift', 'iOS/macOS programming language', 'programming', NULL, TRUE, 10),
('kotlin', 'Kotlin', 'JVM/Android programming language', 'programming', NULL, TRUE, 11),
-- Frameworks
('react', 'React', 'Frontend library', 'framework', (SELECT id FROM master_data.skill WHERE code = 'javascript'), TRUE, 1),
('vue', 'Vue.js', 'Progressive frontend framework', 'framework', (SELECT id FROM master_data.skill WHERE code = 'javascript'), TRUE, 2),
('angular', 'Angular', 'Full-featured frontend framework', 'framework', (SELECT id FROM master_data.skill WHERE code = 'typescript'), TRUE, 3),
('nodejs', 'Node.js', 'JavaScript runtime', 'framework', (SELECT id FROM master_data.skill WHERE code = 'javascript'), TRUE, 4),
('django', 'Django', 'Python web framework', 'framework', (SELECT id FROM master_data.skill WHERE code = 'python'), TRUE, 1),
('flask', 'Flask', 'Python microframework', 'framework', (SELECT id FROM master_data.skill WHERE code = 'python'), TRUE, 2),
('spring', 'Spring Boot', 'Java enterprise framework', 'framework', (SELECT id FROM master_data.skill WHERE code = 'java'), TRUE, 1),
('dotnet', '.NET', 'Microsoft development platform', 'framework', (SELECT id FROM master_data.skill WHERE code = 'csharp'), TRUE, 1),
-- Databases
('postgresql', 'PostgreSQL', 'Advanced open-source database', 'database', NULL, TRUE, 1),
('mysql', 'MySQL', 'Popular open-source database', 'database', NULL, TRUE, 2),
('mongodb', 'MongoDB', 'Document database', 'database', NULL, TRUE, 3),
('redis', 'Redis', 'In-memory data store', 'database', NULL, TRUE, 4),
('elasticsearch', 'Elasticsearch', 'Search and analytics engine', 'database', NULL, TRUE, 5),
-- Cloud & DevOps
('aws', 'Amazon Web Services', 'Cloud platform', 'cloud', NULL, TRUE, 1),
('gcp', 'Google Cloud Platform', 'Cloud platform', 'cloud', NULL, TRUE, 2),
('azure', 'Microsoft Azure', 'Cloud platform', 'cloud', NULL, TRUE, 3),
('docker', 'Docker', 'Containerization platform', 'devops', NULL, TRUE, 1),
('kubernetes', 'Kubernetes', 'Container orchestration', 'devops', (SELECT id FROM master_data.skill WHERE code = 'docker'), TRUE, 1),
('terraform', 'Terraform', 'Infrastructure as code', 'devops', NULL, TRUE, 2),
('jenkins', 'Jenkins', 'CI/CD automation', 'devops', NULL, TRUE, 3),
('github-actions', 'GitHub Actions', 'CI/CD platform', 'devops', NULL, TRUE, 4),
-- Data & AI
('machine-learning', 'Machine Learning', 'ML algorithms and models', 'data', NULL, TRUE, 1),
('deep-learning', 'Deep Learning', 'Neural networks', 'data', (SELECT id FROM master_data.skill WHERE code = 'machine-learning'), TRUE, 1),
('nlp', 'Natural Language Processing', 'Text processing', 'data', (SELECT id FROM master_data.skill WHERE code = 'machine-learning'), TRUE, 2),
('computer-vision', 'Computer Vision', 'Image processing', 'data', (SELECT id FROM master_data.skill WHERE code = 'machine-learning'), TRUE, 3),
('pandas', 'Pandas', 'Data manipulation library', 'data', (SELECT id FROM master_data.skill WHERE code = 'python'), TRUE, 1),
('sql', 'SQL', 'Structured Query Language', 'data', NULL, TRUE, 2),
('spark', 'Apache Spark', 'Big data processing', 'data', NULL, TRUE, 3),
-- Soft Skills
('communication', 'Communication', 'Verbal and written communication', 'soft', NULL, TRUE, 1),
('leadership', 'Leadership', 'Team leadership and management', 'soft', NULL, TRUE, 2),
('problem-solving', 'Problem Solving', 'Analytical thinking', 'soft', NULL, TRUE, 3),
('teamwork', 'Teamwork', 'Collaboration', 'soft', NULL, TRUE, 4),
('adaptability', 'Adaptability', 'Learning agility', 'soft', NULL, TRUE, 5),
-- Domain
('fintech', 'FinTech', 'Financial technology domain knowledge', 'domain', NULL, TRUE, 1),
('healthtech', 'HealthTech', 'Healthcare technology', 'domain', NULL, TRUE, 2),
('edtech', 'EdTech', 'Education technology', 'domain', NULL, TRUE, 3),
('ecommerce', 'E-commerce', 'Online retail', 'domain', NULL, TRUE, 4);

-- ============================================================================
-- QUALIFICATIONS
-- ============================================================================
INSERT INTO master_data.qualification (code, name, description, level, field_of_study, duration_months, is_active, sort_order) VALUES
('BE', 'Bachelor of Engineering', 'Undergraduate engineering degree', 'bachelor', 'Engineering', 48, TRUE, 1),
('BTECH', 'Bachelor of Technology', 'Undergraduate technology degree', 'bachelor', 'Technology', 48, TRUE, 2),
('BSC', 'Bachelor of Science', 'Undergraduate science degree', 'bachelor', 'Science', 36, TRUE, 3),
('BCA', 'Bachelor of Computer Applications', 'Undergraduate computer applications', 'bachelor', 'Computer Applications', 36, TRUE, 4),
('ME', 'Master of Engineering', 'Graduate engineering degree', 'master', 'Engineering', 24, TRUE, 5),
('MTECH', 'Master of Technology', 'Graduate technology degree', 'master', 'Technology', 24, TRUE, 6),
('MSC', 'Master of Science', 'Graduate science degree', 'master', 'Science', 24, TRUE, 7),
('MCA', 'Master of Computer Applications', 'Graduate computer applications', 'master', 'Computer Applications', 24, TRUE, 8),
('MBA', 'Master of Business Administration', 'Graduate business degree', 'master', 'Business Administration', 24, TRUE, 9),
('PHD', 'Doctor of Philosophy', 'Doctoral research degree', 'doctorate', 'Research', 60, TRUE, 10),
('DIP', 'Diploma', 'Diploma certificate', 'diploma', 'Various', 36, TRUE, 11),
('CERT', 'Certification', 'Professional certification', 'certification', 'Various', 6, TRUE, 12);

-- ============================================================================
-- EMPLOYMENT_TYPES
-- ============================================================================
INSERT INTO master_data.employment_type (code, name, description, is_gig, is_active, sort_order) VALUES
('full_time', 'Full Time', 'Permanent full-time employment', FALSE, TRUE, 1),
('part_time', 'Part Time', 'Permanent part-time employment', FALSE, TRUE, 2),
('contract', 'Contract', 'Fixed-term contract employment', FALSE, TRUE, 3),
('internship', 'Internship', 'Temporary training position', FALSE, TRUE, 4),
('apprentice', 'Apprentice', 'Apprenticeship program', FALSE, TRUE, 5),
('gig', 'Gig / Project', 'Short-term project-based work', TRUE, TRUE, 6),
('freelance', 'Freelance', 'Independent contractor', TRUE, TRUE, 7),
('consultant', 'Consultant', 'Advisory/consulting engagement', TRUE, TRUE, 8),
('remote', 'Remote', 'Full-time remote position', FALSE, TRUE, 9);

-- ============================================================================
-- WORK_TYPES
-- ============================================================================
INSERT INTO master_data.work_type (code, name, description, is_active, sort_order) VALUES
('onsite', 'On-site', 'Work from office location', TRUE, 1),
('remote', 'Remote', 'Work from anywhere', TRUE, 2),
('hybrid', 'Hybrid', 'Mix of office and remote', TRUE, 3);

-- ============================================================================
-- JOB_CATEGORIES
-- ============================================================================
INSERT INTO master_data.job_category (code, name, description, is_active, sort_order) VALUES
('gig', 'Gig & Project Work', 'Short-duration project-based work', TRUE, 1),
('general_staffing', 'General Staffing', 'Blue/grey collar, semi-white collar contract roles', TRUE, 2),
('professional_staffing', 'Professional Staffing', 'White collar IT and non-IT contract roles', TRUE, 3),
('permanent', 'Permanent Full-Time', 'Permanent full-time roles', TRUE, 4),
('apprentice', 'Apprentice Hiring', 'Apprenticeship programs', TRUE, 5),
('campus', 'Campus & Fresher Hiring', 'Entry-level campus recruitment', TRUE, 6),
('consultant_marketplace', 'Consultant Marketplace', 'Freelance recruiters sourcing candidates', TRUE, 7),
('managed_remote', 'Managed Remote Workforce', 'Managed remote team requests', TRUE, 8);

-- ============================================================================
-- REFERENCE_CODES (Enumeration values)
-- ============================================================================
-- Application Status
INSERT INTO master_data.reference_code (domain, code, display_name, description, language_id, is_active, sort_order)
SELECT 'application_status', 'applied', 'Applied', 'Candidate has applied', l.id, TRUE, 1 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'under_review', 'Under Review', 'Application being reviewed', l.id, TRUE, 2 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'shortlisted', 'Shortlisted', 'Candidate shortlisted', l.id, TRUE, 3 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'interview_scheduled', 'Interview Scheduled', 'Interview scheduled', l.id, TRUE, 4 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'interviewed', 'Interviewed', 'Interview completed', l.id, TRUE, 5 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'offer_extended', 'Offer Extended', 'Offer sent to candidate', l.id, TRUE, 6 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'offer_accepted', 'Offer Accepted', 'Candidate accepted offer', l.id, TRUE, 7 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'offer_declined', 'Offer Declined', 'Candidate declined offer', l.id, TRUE, 8 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'joined', 'Joined', 'Candidate joined', l.id, TRUE, 9 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'rejected', 'Rejected', 'Application rejected', l.id, TRUE, 10 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'withdrawn', 'Withdrawn', 'Candidate withdrew', l.id, TRUE, 11 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'application_status', 'disqualified', 'Disqualified', 'Candidate disqualified', l.id, TRUE, 12 FROM master_data.language l WHERE l.code = 'en';

-- Verification Status
INSERT INTO master_data.reference_code (domain, code, display_name, language_id, is_active, sort_order)
SELECT 'verification_status', 'unverified', 'Unverified', l.id, TRUE, 1 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'verification_status', 'pending', 'Pending', l.id, TRUE, 2 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'verification_status', 'verified', 'Verified', l.id, TRUE, 3 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'verification_status', 'rejected', 'Rejected', l.id, TRUE, 4 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'verification_status', 'expired', 'Expired', l.id, TRUE, 5 FROM master_data.language l WHERE l.code = 'en';

-- Payment Status
INSERT INTO master_data.reference_code (domain, code, display_name, language_id, is_active, sort_order)
SELECT 'payment_status', 'created', 'Created', l.id, TRUE, 1 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'pending', 'Pending', l.id, TRUE, 2 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'processing', 'Processing', l.id, TRUE, 3 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'succeeded', 'Succeeded', l.id, TRUE, 4 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'failed', 'Failed', l.id, TRUE, 5 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'cancelled', 'Cancelled', l.id, TRUE, 6 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'refunded', 'Refunded', l.id, TRUE, 7 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'partially_refunded', 'Partially Refunded', l.id, TRUE, 8 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'payment_status', 'disputed', 'Disputed', l.id, TRUE, 9 FROM master_data.language l WHERE l.code = 'en';

-- Subscription Status
INSERT INTO master_data.reference_code (domain, code, display_name, language_id, is_active, sort_order)
SELECT 'subscription_status', 'trial', 'Trial', l.id, TRUE, 1 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'active', 'Active', l.id, TRUE, 2 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'past_due', 'Past Due', l.id, TRUE, 3 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'cancelled', 'Cancelled', l.id, TRUE, 4 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'expired', 'Expired', l.id, TRUE, 5 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'paused', 'Paused', l.id, TRUE, 6 FROM master_data.language l WHERE l.code = 'en'
UNION ALL SELECT 'subscription_status', 'pending_payment', 'Pending Payment', l.id, TRUE, 7 FROM master_data.language l WHERE l.code = 'en';

-- ============================================================================
-- UI_TRANSLATION_KEYS (Sample)
-- ============================================================================
INSERT INTO master_data.ui_translation_key (key, context, description) VALUES
('button.submit', 'forms', 'Submit button label'),
('button.cancel', 'forms', 'Cancel button label'),
('button.save', 'forms', 'Save button label'),
('button.delete', 'forms', 'Delete button label'),
('button.edit', 'forms', 'Edit button label'),
('label.first_name', 'forms', 'First name field label'),
('label.last_name', 'forms', 'Last name field label'),
('label.email', 'forms', 'Email field label'),
('label.phone', 'forms', 'Phone field label'),
('label.password', 'forms', 'Password field label'),
('label.confirm_password', 'forms', 'Confirm password field label'),
('message.required_field', 'validation', 'Required field error message'),
('message.invalid_email', 'validation', 'Invalid email error message'),
('message.invalid_phone', 'validation', 'Invalid phone error message'),
('page.login.title', 'auth', 'Login page title'),
('page.register.title', 'auth', 'Register page title'),
('page.dashboard.title', 'dashboard', 'Dashboard page title'),
('nav.jobs', 'navigation', 'Jobs navigation item'),
('nav.profile', 'navigation', 'Profile navigation item'),
('nav.applications', 'navigation', 'Applications navigation item'),
('nav.settings', 'navigation', 'Settings navigation item');

-- ============================================================================
-- UI_TRANSLATIONS (English)
-- ============================================================================
INSERT INTO master_data.ui_translation (translation_key_id, language_id, value, is_approved)
SELECT utk.id, l.id,
    CASE utk.key
        WHEN 'button.submit' THEN 'Submit'
        WHEN 'button.cancel' THEN 'Cancel'
        WHEN 'button.save' THEN 'Save'
        WHEN 'button.delete' THEN 'Delete'
        WHEN 'button.edit' THEN 'Edit'
        WHEN 'label.first_name' THEN 'First Name'
        WHEN 'label.last_name' THEN 'Last Name'
        WHEN 'label.email' THEN 'Email'
        WHEN 'label.phone' THEN 'Phone'
        WHEN 'label.password' THEN 'Password'
        WHEN 'label.confirm_password' THEN 'Confirm Password'
        WHEN 'message.required_field' THEN 'This field is required'
        WHEN 'message.invalid_email' THEN 'Please enter a valid email address'
        WHEN 'message.invalid_phone' THEN 'Please enter a valid phone number'
        WHEN 'page.login.title' THEN 'Sign In to Talentra'
        WHEN 'page.register.title' THEN 'Create Your Account'
        WHEN 'page.dashboard.title' THEN 'Dashboard'
        WHEN 'nav.jobs' THEN 'Jobs'
        WHEN 'nav.profile' THEN 'Profile'
        WHEN 'nav.applications' THEN 'Applications'
        WHEN 'nav.settings' THEN 'Settings'
    END,
    TRUE
FROM master_data.ui_translation_key utk
CROSS JOIN master_data.language l
WHERE l.code = 'en';