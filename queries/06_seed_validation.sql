-- Talentra — Seeded data against the docket's Section 5 rules (docket B66).
-- Each query returns one number: how many records or objects break the rule.
-- Run and recorded by scripts/run_query_set.py.

-- name: Seed | Tables without any rows
SELECT count(*) FROM pg_class c JOIN pg_attribute a ON a.attrelid = c.oid AND a.attname = 'created_by'
WHERE c.relkind = 'r' AND NOT c.relispartition
  AND (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM (SELECT 1 FROM %s LIMIT 1) x', c.oid::REGCLASS), FALSE, TRUE, '')))[1]::TEXT = '0';

-- name: Seed | Shortfall against 1M profiles, 100,000 jobs and 5M applications
SELECT GREATEST(1000000 - (SELECT count(*) FROM profile.candidate), 0) + GREATEST(100000 - (SELECT count(*) FROM jobs_applications.job_posting), 0)
     + GREATEST(5000000 - (SELECT count(*) FROM jobs_applications.application), 0);

-- name: Seed | Applications made before the job was published
SELECT count(*) FROM jobs_applications.application a JOIN jobs_applications.job_posting j ON j.id = a.job_posting_id WHERE a.applied_at < j.published_at;

-- name: Seed | Applications whose last status change is before they were made
SELECT count(*) FROM jobs_applications.application WHERE last_status_changed_at < applied_at;

-- name: Seed | Applications without status history
SELECT (SELECT count(*) FROM jobs_applications.application) - (SELECT count(DISTINCT application_id) FROM jobs_applications.application_status_history);

-- name: 1 | Table or column names that are not snake_case
SELECT count(*) FROM information_schema.columns WHERE table_schema IN (SELECT schema_name FROM information_schema.schemata WHERE schema_name !~ '^(pg_|information_schema|public|monitoring)')
  AND (table_name !~ '^[a-z][a-z0-9_]*$' OR column_name !~ '^[a-z][a-z0-9_]*$');

-- name: 2 | Constraints that exist but were never validated
SELECT count(*) FROM pg_constraint WHERE NOT convalidated;

-- name: 2 | Jobs whose minimum exceeds their maximum
SELECT count(*) FROM jobs_applications.job_posting WHERE min_salary_amount > max_salary_amount OR min_experience_months > max_experience_months;

-- name: 3 | Email addresses not lowercase or too long
SELECT count(*) FROM administration.user_account WHERE email::TEXT <> lower(email::TEXT) OR length(email::TEXT) > 254;

-- name: 3 | Phone numbers not in E.164 format
SELECT count(*) FROM administration.user_account WHERE phone_e164 !~ '^\+[1-9][0-9]{6,14}$';

-- name: 3 | Money amounts without a currency
SELECT (SELECT count(*) FROM profile.candidate WHERE (expected_salary_amount IS NOT NULL AND expected_salary_currency IS NULL) OR (current_salary_amount IS NOT NULL AND current_salary_currency IS NULL))
     + (SELECT count(*) FROM jobs_applications.job_posting WHERE COALESCE(min_salary_amount, max_salary_amount) IS NOT NULL AND salary_currency IS NULL)
     + (SELECT count(*) FROM jobs_applications.application WHERE expected_salary_amount IS NOT NULL AND expected_salary_currency IS NULL);

-- name: 3 | Scores outside 0 to 100
SELECT count(*) FROM profile.candidate WHERE profile_completion_score NOT BETWEEN 0 AND 100;

-- name: 4 | Business tables missing an audit column
SELECT count(*) FROM pg_class c WHERE c.relkind = 'r' AND NOT c.relispartition
  AND c.relnamespace IN (SELECT relnamespace FROM pg_class x JOIN pg_attribute a ON a.attrelid = x.oid AND a.attname = 'created_by' WHERE x.relkind = 'r')
  AND 4 <> (SELECT count(*) FROM pg_attribute a WHERE a.attrelid = c.oid AND a.attname IN ('created_at', 'created_by', 'updated_at', 'updated_by'));

-- name: 4 | Rows updated before they were created (candidates, jobs, applications)
SELECT (SELECT count(*) FROM profile.candidate WHERE updated_at < created_at) + (SELECT count(*) FROM jobs_applications.job_posting WHERE updated_at < created_at)
     + (SELECT count(*) FROM jobs_applications.application WHERE updated_at < created_at);

-- name: 5 | Names, headlines or titles that use a placeholder for "missing"
SELECT (SELECT count(*) FROM profile.candidate WHERE lower(btrim(first_name)) IN ('', 'na', 'n/a', 'null') OR lower(btrim(last_name)) IN ('', 'na', 'n/a', 'null') OR lower(btrim(headline)) IN ('', 'na', 'n/a', 'null'))
     + (SELECT count(*) FROM jobs_applications.job_posting WHERE lower(btrim(title)) IN ('', 'na', 'n/a', 'null'));

-- name: 5 | Salaries of zero used for "not disclosed"
SELECT (SELECT count(*) FROM profile.candidate WHERE expected_salary_amount = 0) + (SELECT count(*) FROM jobs_applications.job_posting WHERE max_salary_amount = 0);

-- name: 6 | Email addresses outside reserved test domains (possible real people)
SELECT count(*) FROM administration.user_account WHERE email::TEXT !~ '@([a-z0-9-]+\.)*example(\.test|\.com|\.org)?$';

-- name: 6 | Tax identifiers stored without a mask
SELECT count(*) FROM organisation.organisation_registration WHERE identifier_masked NOT LIKE '%*%' AND identifier_masked !~* 'x{3,}';

-- name: 7 | Database encoding other than UTF-8
SELECT count(*) FROM pg_database WHERE datname = current_database() AND pg_encoding_to_char(encoding) <> 'UTF8';

-- name: 7 | Name scripts missing from the seed (Devanagari, Tamil, Arabic, accented Latin)
SELECT count(*) FROM unnest(ARRAY['[ऀ-ॿ]', '[஀-௿]', '[؀-ۿ]', '[À-ÿ]']) AS s(pattern)
WHERE NOT EXISTS (SELECT 1 FROM profile.candidate c WHERE c.last_name ~ s.pattern OR c.first_name ~ s.pattern);

-- name: 8 | Views and materialised views without the v_ or mv_ prefix
SELECT count(*) FROM pg_class c WHERE relkind IN ('v', 'm') AND relnamespace::REGNAMESPACE::TEXT !~ '^(pg_|information_schema|public)'
  AND relname !~ CASE relkind WHEN 'm' THEN '^mv_' ELSE '^v_' END;

-- name: 9 | Users with more active sessions than allowed devices
SELECT count(*) FROM (SELECT 1 FROM licences.user_session s JOIN licences.subscription_licence l ON l.id = s.subscription_licence_id
    WHERE s.is_active AND s.revoked_at IS NULL AND s.expires_at > now() GROUP BY l.id, s.user_account_id HAVING count(*) > l.max_active_sessions_per_user) x;

-- name: 10 | Wallet balances that differ from the ledger
SELECT count(*) FROM monitoring.v_wallet_integrity;

-- name: 10 | Overlapping subscription periods
SELECT count(*) FROM subscriptions.subscription_period a JOIN subscriptions.subscription_period b ON b.subscription_id = a.subscription_id AND b.id > a.id
  AND tstzrange(a.period_start, a.period_end) && tstzrange(b.period_start, b.period_end) WHERE NOT a.is_voided AND NOT b.is_voided;
