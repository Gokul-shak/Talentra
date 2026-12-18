#!/usr/bin/env python3
"""
Talentra — Synthetic Data Generator for Laptop-Scale Validation
Target: 1M candidates, 100K job postings, 5M applications
Generates data respecting schema constraints, quality issues, and stated distributions.
"""

import random
import sys
import os
import json
import hashlib
from datetime import datetime, timedelta, date
from decimal import Decimal
from faker import Faker
from faker.providers import internet, person, address, company, date_time, lorem
import psycopg2
from psycopg2.extras import execute_batch

# Configuration
TARGET_COUNTS = {
    'candidates': 1_000_000,
    'job_postings': 100_000,
    'applications': 5_000_000,
    'organisations': 5_000,
    'recruiters': 15_000,
    'gig_workers': 100_000,
    'gig_requests': 50_000,
    'gig_assignments': 200_000,
}

BATCH_SIZE = 5000
SEED = 42

random.seed(SEED)
fake = Faker('en_IN')
fake.seed_instance(SEED)

# Quality issue distributions (realistic data quality problems)
QUALITY_ISSUES = {
    'missing_phone': 0.15,
    'missing_address': 0.20,
    'typo_in_skill': 0.08,
    'inconsistent_date_format': 0.05,
    'duplicate_email': 0.02,
    'salary_outlier': 0.03,
    'incomplete_profile': 0.25,
    'ghost_candidate': 0.05,
}

# Distributions from market research
EXPERIENCE_DIST = [
    (0, 1, 0.15), (1, 3, 0.25), (3, 5, 0.20),
    (5, 8, 0.18), (8, 12, 0.12), (12, 20, 0.10)
]
SALARY_BASE_INR = [(200000, 500000), (500000, 1200000), (1200000, 2500000), (2500000, 5000000), (5000000, 8000000)]
JOB_CATEGORIES = ['IT', 'Finance', 'Healthcare', 'Education', 'Manufacturing', 'Retail', 'Consulting']
SKILL_POOL = [
    'Python', 'Java', 'JavaScript', 'React', 'Node.js', 'SQL', 'PostgreSQL', 'AWS',
    'Docker', 'Kubernetes', 'Machine Learning', 'Data Analysis', 'Project Management',
    'Agile', 'Salesforce', 'SAP', 'Tableau', 'PowerBI', 'Excel', 'Communication',
    'Leadership', 'Problem Solving', 'Teamwork', 'Adaptability', 'Fintech', 'HealthTech'
]
CITY_POOL = [
    ('Bangalore', 'Karnataka', 'IN'), ('Mumbai', 'Maharashtra', 'IN'), ('Delhi', 'Delhi', 'IN'),
    ('Hyderabad', 'Telangana', 'IN'), ('Chennai', 'Tamil Nadu', 'IN'), ('Pune', 'Maharashtra', 'IN'),
    ('Kolkata', 'West Bengal', 'IN'), ('Ahmedabad', 'Gujarat', 'IN'), ('Gurgaon', 'Haryana', 'IN'),
    ('Noida', 'Uttar Pradesh', 'IN'), ('Singapore', 'Singapore', 'SG'), ('Dubai', 'Dubai', 'AE'),
    ('London', 'England', 'GB'), ('New York', 'New York', 'US'), ('San Francisco', 'California', 'US')
]

def get_db_connection():
    """Get database connection from environment"""
    return psycopg2.connect(
        host=os.getenv('PGHOST', 'localhost'),
        port=os.getenv('PGPORT', 5432),
        database=os.getenv('PGDATABASE', 'talentra'),
        user=os.getenv('PGUSER', 'postgres'),
        password=os.getenv('PGPASSWORD', 'postgres')
    )

def pick_from_distribution(dist):
    """Pick a value from a (min, max, weight) distribution"""
    r = random.random()
    cum = 0
    for min_v, max_v, weight in dist:
        cum += weight
        if r <= cum:
            return random.randint(min_v, max_v)
    return random.randint(dist[-1][0], dist[-1][1])

def introduce_quality_issue(value, issue_type):
    """Apply realistic data quality issues"""
    if issue_type == 'typo_in_skill' and random.random() < 0.5:
        # Introduce common typos
        typos = {'JavaScript': 'Javascript', 'Machine Learning': 'ML', 'React': 'React.js',
                 'Node.js': 'Node', 'PostgreSQL': 'Postgres', 'Kubernetes': 'K8s'}
        return typos.get(value, value)
    elif issue_type == 'salary_outlier':
        return int(value * random.uniform(0.1, 5.0))
    return value

def generate_skills(experience_years):
    """Generate realistic skill set based on experience"""
    num_skills = min(len(SKILL_POOL), max(3, experience_years // 2 + random.randint(0, 3)))
    skills = random.sample(SKILL_POOL, num_skills)
    # Add quality issues
    return [introduce_quality_issue(s, 'typo_in_skill') for s in skills]

def generate_candidate_batch(conn, batch_size, start_id):
    """Generate a batch of candidate profiles with quality issues"""
    cur = conn.cursor()

    # Pre-fetch reference data
    cur.execute("SELECT id, iso_alpha2 FROM master_data.country WHERE deleted_at IS NULL")
    countries = cur.fetchall()

    cur.execute("SELECT id, code FROM master_data.employment_type WHERE deleted_at IS NULL")
    emp_types = cur.fetchall()

    cur.execute("SELECT id, code FROM master_data.work_type WHERE deleted_at IS NULL")
    work_types = cur.fetchall()

    cur.execute("SELECT id FROM master_data.skill WHERE deleted_at IS NULL")
    skill_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT id FROM master_data.language WHERE deleted_at IS NULL")
    language_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT id FROM analytics.dim_date WHERE full_date BETWEEN '1990-01-01' AND '2010-12-31' ORDER BY random() LIMIT 1000")
    dob_pool = [r[0] for r in cur.fetchall()]  # Using date_key as proxy

    candidates = []
    for i in range(batch_size):
        cid = start_id + i
        exp_years = pick_from_distribution(EXPERIENCE_DIST)
        salary_band = SALARY_BASE_INR[min(exp_years // 5, len(SALARY_BASE_INR) - 1)]
        current_salary = random.randint(*salary_band)
        expected_salary = int(current_salary * random.uniform(1.0, 1.5))

        # Quality issues
        has_phone = random.random() > QUALITY_ISSUES['missing_phone']
        has_address = random.random() > QUALITY_ISSUES['missing_address']
        is_ghost = random.random() < QUALITY_ISSUES['ghost_candidate']
        is_incomplete = random.random() < QUALITY_ISSUES['incomplete_profile']

        first_name = fake.first_name()
        last_name = fake.last_name()
        email = f"{first_name.lower()}.{last_name.lower()}{cid}@example.com"
        phone = fake.phone_number() if has_phone else None

        city, state, country_code = random.choice(CITY_POOL)
        country = next((c for c in countries if c[1] == country_code), countries[0])

        # Calculate profile completion
        completion = 100
        if not has_phone: completion -= 10
        if not has_address: completion -= 10
        if is_incomplete: completion -= random.randint(10, 30)
        completion = max(0, completion)

        candidates.append((
            email,  # user_account.email
            fake.sha256(),  # password_hash (dummy)
            first_name,
            last_name,
            phone,
            country[0],  # country_id
            f"{fake.street_address()}, {city}, {state}" if has_address else None,
            date.today() - timedelta(days=random.randint(0, 365*5)),  # created_at ~ 5 years
        ))

    # Batch insert user_account
    execute_batch(cur, """
        INSERT INTO administration.user_account (email, password_hash, first_name, last_name, phone_e164,
                                                  default_country_id, address_line, created_at)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT (email) DO UPDATE SET updated_at = NOW()
        RETURNING id
    """, candidates)

    user_ids = [row[0] for row in cur.fetchall()]

    # Insert candidate profiles
    candidate_profiles = []
    for idx, uid in enumerate(user_ids):
        cid = start_id + idx
        exp_years = pick_from_distribution(EXPERIENCE_DIST)
        salary_band = SALARY_BASE_INR[min(exp_years // 5, len(SALARY_BASE_INR) - 1)]
        current_salary = random.randint(*salary_band)
        expected_salary = int(current_salary * random.uniform(1.0, 1.5))

        completion = 100
        if not has_phone: completion -= 10
        if not has_address: completion -= 10
        if is_incomplete: completion -= random.randint(10, 30)
        completion = max(0, completion)

        candidate_profiles.append((
            uid,
            f"{fake.job()} | {', '.join(generate_skills(exp_years)[:3])}",
            fake.text(max_nb_chars=500),
            exp_years,
            current_salary if random.random() > QUALITY_ISSUES['salary_outlier'] else introduce_quality_issue(current_salary, 'salary_outlier'),
            expected_salary,
            'INR',
            random.randint(15, 90),
            random.choice([True, False]),
            json.dumps([{'city': c[0], 'state': c[1], 'country': c[2]} for c in random.sample(CITY_POOL, k=random.randint(1, 3))]),
            completion,
            random.choice([True, False]),
            date.today() - timedelta(days=random.randint(0, 30))
        ))

    execute_batch(cur, """
        INSERT INTO profile.candidate (user_account_id, headline, summary, total_experience_years,
                                        current_salary_min, expected_salary_min, salary_currency,
                                        notice_period_days, willing_to_relocate, preferred_locations,
                                        profile_completion_score, is_actively_looking, last_active_at)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT (user_account_id) DO UPDATE SET updated_at = NOW()
        RETURNING id
    """, candidate_profiles)

    candidate_ids = [row[0] for row in cur.fetchall()]

    # Insert skills for candidates
    skill_rows = []
    for cand_id in candidate_ids:
        exp_years = pick_from_distribution(EXPERIENCE_DIST)
        skills = generate_skills(exp_years)
        for skill_name in skills:
            cur.execute("SELECT id FROM master_data.skill WHERE name ILIKE %s AND deleted_at IS NULL LIMIT 1", (skill_name,))
            skill_row = cur.fetchone()
            if skill_row:
                skill_rows.append((
                    cand_id, skill_row[0],
                    random.choice(['BEGINNER', 'INTERMEDIATE', 'ADVANCED', 'EXPERT']),
                    random.randint(1, exp_years + 1),
                    random.choice([True, False])
                ))

    if skill_rows:
        execute_batch(cur, """
            INSERT INTO profile.candidate_skill (candidate_id, skill_id, proficiency_level, years_experience, is_primary)
            VALUES (%s, %s, %s, %s, %s)
            ON CONFLICT DO NOTHING
        """, skill_rows)

    conn.commit()
    cur.close()
    return candidate_ids

def generate_organisations_batch(conn, batch_size):
    """Generate organisations with recruiters"""
    cur = conn.cursor()

    cur.execute("SELECT id FROM master_data.country WHERE deleted_at IS NULL")
    countries = cur.fetchall()

    cur.execute("SELECT id FROM master_data.industry WHERE deleted_at IS NULL")
    industries = cur.fetchall()

    orgs = []
    for _ in range(batch_size):
        org_name = fake.company()
        orgs.append((
            org_name,
            fake.catch_phrase(),
            random.choice(industries)[0] if industries else None,
            random.choice(['STARTUP', 'SME', 'ENTERPRISE']),
            random.choice(countries)[0],
            f"{fake.street_address()}, {fake.city()}",
            fake.email(),
            fake.phone_number(),
            fake.url()
        ))

    execute_batch(cur, """
        INSERT INTO organisation.organisation (name, description, industry_id, org_size_category,
                                                country_id, address_line, contact_email, contact_phone, website)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
        RETURNING id
    """, orgs)

    org_ids = [row[0] for row in cur.fetchall()]

    # Create recruiters for each org
    recruiter_rows = []
    for org_id in org_ids:
        num_recruiters = random.randint(1, 5)
        for _ in range(num_recruiters):
            first = fake.first_name()
            last = fake.last_name()
            email = f"{first.lower()}.{last.lower()}.{org_id}@recruiter.example.com"
            recruiter_rows.append((
                org_id, email, fake.sha256(), first, last,
                fake.phone_number(), 'RECRUITER', True
            ))

    if recruiter_rows:
        execute_batch(cur, """
            INSERT INTO administration.user_account (email, password_hash, first_name, last_name, phone_e164,
                                                      default_country_id, persona_type, is_active)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
            ON CONFLICT (email) DO NOTHING
        """, recruiter_rows)

    conn.commit()
    cur.close()
    return org_ids

def generate_job_postings_batch(conn, org_ids, batch_size, start_id):
    """Generate job postings"""
    cur = conn.cursor()

    cur.execute("SELECT id FROM master_data.employment_type WHERE deleted_at IS NULL")
    emp_types = cur.fetchall()
    cur.execute("SELECT id FROM master_data.work_type WHERE deleted_at IS NULL")
    work_types = cur.fetchall()
    cur.execute("SELECT id FROM master_data.skill WHERE deleted_at IS NULL")
    skill_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT id FROM master_data.city WHERE deleted_at IS NULL")
    city_ids = [r[0] for r in cur.fetchall()]

    job_rows = []
    for i in range(batch_size):
        org_id = random.choice(org_ids)
        exp_min = random.randint(0, 10)
        exp_max = exp_min + random.randint(0, 5)
        salary_min = random.randint(300000, 2000000)
        salary_max = salary_min + random.randint(0, 1500000)

        job_rows.append((
            org_id,
            fake.job(),
            fake.text(max_nb_chars=2000),
            random.choice(emp_types)[0],
            random.choice(work_types)[0],
            exp_min, exp_max,
            salary_min, salary_max,
            'INR',
            json.dumps([{'city_id': c, 'type': 'PRIMARY'} for c in random.sample(city_ids, k=random.randint(1, 3))]),
            random.choice(skill_ids) if skill_ids else None,
            random.choice(['PUBLISHED', 'DRAFT', 'CLOSED']),
            date.today() - timedelta(days=random.randint(0, 365)),
            date.today() + timedelta(days=random.randint(30, 365))
        ))

    execute_batch(cur, """
        INSERT INTO jobs_applications.job_posting (organisation_id, title, description, employment_type_id,
                                                    work_type_id, min_experience_years, max_experience_years,
                                                    salary_min, salary_max, salary_currency, locations,
                                                    primary_skill_id, publishing_status, published_at, expires_at)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT DO NOTHING
        RETURNING id
    """, job_rows)

    job_ids = [row[0] for row in cur.fetchall()]
    conn.commit()
    cur.close()
    return job_ids

def generate_applications_batch(conn, candidate_ids, job_ids, batch_size):
    """Generate applications linking candidates to jobs"""
    cur = conn.cursor()

    statuses = ['SUBMITTED', 'SCREENING', 'SHORTLISTED', 'INTERVIEW_SCHEDULED',
                'INTERVIEW_COMPLETED', 'OFFER_EXTENDED', 'OFFER_ACCEPTED',
                'JOINED', 'REJECTED', 'WITHDRAWN']
    status_weights = [0.25, 0.15, 0.15, 0.10, 0.08, 0.07, 0.06, 0.05, 0.05, 0.04]

    app_rows = []
    for _ in range(batch_size):
        cand_id = random.choice(candidate_ids)
        job_id = random.choice(job_ids)
        status = random.choices(statuses, weights=status_weights)[0]
        applied_at = date.today() - timedelta(days=random.randint(0, 365))

        app_rows.append((
            job_id, cand_id, status, applied_at,
            fake.text(max_nb_chars=500),  # cover_letter
            random.choice(['DIRECT', 'REFERRAL', 'JOB_BOARD', 'LINKEDIN', 'COMPANY_SITE']),
            None,  # resume_id
            0.0,  # matching_score
            None  # referred_by
        ))

    execute_batch(cur, """
        INSERT INTO jobs_applications.application (job_posting_id, candidate_id, current_status_code,
                                                    applied_at, cover_letter, source_channel,
                                                    resume_id, matching_score, referred_by)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT DO NOTHING
    """, app_rows)

    conn.commit()
    cur.close()

def generate_gig_data(conn, candidate_ids, org_ids, batch_size):
    """Generate gig marketplace data"""
    cur = conn.cursor()

    # Select subset as gig workers
    gig_worker_ids = random.sample(candidate_ids, min(batch_size, len(candidate_ids)))

    cur.execute("SELECT id FROM master_data.skill WHERE deleted_at IS NULL")
    skill_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT id FROM master_data.city WHERE deleted_at IS NULL")
    city_ids = [r[0] for r in cur.fetchall()]

    # Gig requests
    gig_requests = []
    for _ in range(batch_size // 2):
        org_id = random.choice(org_ids)
        gig_requests.append((
            org_id,
            fake.job(),
            fake.text(max_nb_chars=1000),
            json.dumps(random.sample(skill_ids, k=random.randint(3, 8)) if skill_ids else []),
            random.randint(5000, 50000),
            random.choice(['HOURLY', 'DAILY', 'FIXED', 'MILESTONE']),
            date.today() + timedelta(days=random.randint(1, 30)),
            date.today() + timedelta(days=random.randint(31, 180)),
            random.choice(city_ids) if city_ids else None,
            random.choice(['OPEN', 'IN_PROGRESS', 'FILLED', 'CLOSED']),
            date.today() - timedelta(days=random.randint(0, 60))
        ))

    execute_batch(cur, """
        INSERT INTO gig_marketplace.gig_request (organisation_id, title, description, required_skills,
                                                  budget_amount, pricing_model, start_window_at, end_window_at,
                                                  city_id, status, published_at)
        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT DO NOTHING
        RETURNING id
    """, gig_requests)

    gig_ids = [row[0] for row in cur.fetchall()]

    # Gig assignments
    assignments = []
    for gw_id in gig_worker_ids:
        if gig_ids and random.random() < 0.3:
            assignments.append((
                random.choice(gig_ids), gw_id,
                random.choice(['ASSIGNED', 'IN_PROGRESS', 'COMPLETED', 'DISPUTED']),
                date.today() - timedelta(days=random.randint(0, 180)),
                date.today() + timedelta(days=random.randint(0, 90)),
                random.randint(10000, 200000)
            ))

    if assignments:
        execute_batch(cur, """
            INSERT INTO gig_marketplace.gig_assignment (gig_request_id, gig_worker_profile_id, status,
                                                         started_at, expected_end_at, agreed_amount)
            VALUES (%s, %s, %s, %s, %s, %s)
            ON CONFLICT DO NOTHING
        """, assignments)

    conn.commit()
    cur.close()

def main():
    """Main generation pipeline"""
    print(f"Connecting to database...")
    conn = get_db_connection()

    try:
        # Clear existing data (optional - comment out for append mode)
        # print("Clearing existing data...")
        # cur = conn.cursor()
        # cur.execute("TRUNCATE TABLE jobs_applications.application, jobs_applications.job_posting, "
        #             "profile.candidate_skill, profile.candidate, administration.user_account, "
        #             "organisation.organisation, gig_marketplace.gig_assignment, gig_marketplace.gig_request CASCADE")
        # conn.commit()

        print("Generating organisations and recruiters...")
        org_ids = []
        for i in range(0, TARGET_COUNTS['organisations'], BATCH_SIZE):
            batch = min(BATCH_SIZE, TARGET_COUNTS['organisations'] - i)
            org_ids.extend(generate_organisations_batch(conn, batch))
            print(f"  Created {len(org_ids)} organisations")

        print("Generating candidates...")
        candidate_ids = []
        for i in range(0, TARGET_COUNTS['candidates'], BATCH_SIZE):
            batch = min(BATCH_SIZE, TARGET_COUNTS['candidates'] - i)
            new_ids = generate_candidate_batch(conn, batch, i)
            candidate_ids.extend(new_ids)
            if len(candidate_ids) % 100000 == 0:
                print(f"  Created {len(candidate_ids)} candidates")

        print("Generating job postings...")
        job_ids = []
        for i in range(0, TARGET_COUNTS['job_postings'], BATCH_SIZE):
            batch = min(BATCH_SIZE, TARGET_COUNTS['job_postings'] - i)
            job_ids.extend(generate_job_postings_batch(conn, org_ids, batch, i))
            if len(job_ids) % 20000 == 0:
                print(f"  Created {len(job_ids)} job postings")

        print("Generating applications...")
        for i in range(0, TARGET_COUNTS['applications'], BATCH_SIZE):
            batch = min(BATCH_SIZE, TARGET_COUNTS['applications'] - i)
            generate_applications_batch(conn, candidate_ids, job_ids, batch)
            if i % 500000 == 0:
                print(f"  Created {i + batch} applications")

        print("Generating gig marketplace data...")
        generate_gig_data(conn, candidate_ids, org_ids, TARGET_COUNTS['gig_requests'])

        print("\n✅ Data generation complete!")
        print(f"   Candidates: {len(candidate_ids)}")
        print(f"   Organisations: {len(org_ids)}")
        print(f"   Job postings: {len(job_ids)}")
        print(f"   Applications: {TARGET_COUNTS['applications']}")

    finally:
        conn.close()

if __name__ == '__main__':
    main()