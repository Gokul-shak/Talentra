-- =============================================================================
-- Talentra — analytics_refresh.sql
-- Purpose : Load the analytics star schema from the live tables, then refresh the
--           three report views.
-- Run after modules/analytics and 01_seed_core.sql. Idempotent.
--
--   SELECT * FROM analytics.fn_refresh_reports();
--
-- Schedule it nightly: scripts/schedule_report_refresh.ps1 on Windows, or cron:
--   0 2 * * *  psql -w -d talentra -v ON_ERROR_STOP=1 -c "SELECT * FROM analytics.fn_refresh_reports()"
--
-- Only applications with status history are loaded, because the funnel needs the date
-- of each step. Running it twice on one day replaces that day's job snapshot.
-- =============================================================================

CREATE OR REPLACE FUNCTION analytics.fn_refresh_reports()
RETURNS TABLE (report_name TEXT, row_count BIGINT)
LANGUAGE plpgsql
SET search_path = pg_catalog
-- Fail rather than load a partial result if the caller is subject to row-level security.
SET row_security = off
AS $$
DECLARE
    v_missing TEXT;
BEGIN
    -- One run at a time; the lock ends with the transaction.
    PERFORM pg_advisory_xact_lock(hashtext('analytics.fn_refresh_reports'));

    SELECT string_agg(DISTINCT lv.code, ', ') INTO v_missing
    FROM jobs_applications.application_status_history h
    JOIN master_data.lookup_value lv ON lv.id = h.to_status_lookup_value_id
    WHERE NOT EXISTS (SELECT 1 FROM analytics.dim_application_stage s WHERE s.stage_code = lv.code);
    IF v_missing IS NOT NULL THEN
        RAISE EXCEPTION 'Application statuses missing from analytics.dim_application_stage: %', v_missing;
    END IF;

    -- Keep the calendar filled from the last date to the end of next year.
    INSERT INTO analytics.dim_date
        (date_key, full_date, day_of_week, day_name, week_of_year, month_number, month_name, quarter_number, year_number, is_weekend)
    SELECT to_char(d, 'YYYYMMDD')::INTEGER, d::DATE, extract(ISODOW FROM d), to_char(d, 'FMDay'), extract(WEEK FROM d),
           extract(MONTH FROM d), to_char(d, 'FMMonth'), extract(QUARTER FROM d), extract(YEAR FROM d), extract(ISODOW FROM d) IN (6, 7)
    FROM generate_series((SELECT max(full_date) + 1 FROM analytics.dim_date)::TIMESTAMP,
                         date_trunc('year', CURRENT_DATE::TIMESTAMP) + INTERVAL '2 years - 1 day', INTERVAL '1 day') AS d
    ON CONFLICT DO NOTHING;

    -- Dimensions: the organisations, jobs and candidates that the facts below refer to.
    INSERT INTO analytics.dim_organisation AS t
        (source_organisation_id, legal_name, organisation_type_code, industry_name, company_size_code, verification_status_code, country_name, city_name)
    SELECT o.id, o.legal_name, ot.code, i.name, cs.code, vs.code, co.name, ci.name
    FROM organisation.organisation o
    JOIN master_data.lookup_value ot ON ot.id = o.organisation_type_lookup_value_id
    JOIN master_data.lookup_value vs ON vs.id = o.verification_status_lookup_value_id
    LEFT JOIN master_data.lookup_value cs ON cs.id = o.company_size_lookup_value_id
    LEFT JOIN master_data.industry i ON i.id = o.industry_id
    LEFT JOIN LATERAL (SELECT l.city_id FROM organisation.organisation_location l
                       WHERE l.organisation_id = o.id AND l.is_primary AND l.deleted_at IS NULL ORDER BY l.id LIMIT 1) ol ON TRUE
    LEFT JOIN master_data.city ci ON ci.id = ol.city_id
    LEFT JOIN master_data.state st ON st.id = ci.state_id
    LEFT JOIN master_data.country co ON co.id = st.country_id
    WHERE o.id IN (SELECT jp.organisation_id
                   FROM jobs_applications.application_status_history h
                   JOIN jobs_applications.application a ON a.id = h.application_id
                   JOIN jobs_applications.job_posting jp ON jp.id = a.job_posting_id
                   UNION
                   SELECT po.organisation_id FROM subscriptions.payment_order po)
    ON CONFLICT (source_organisation_id) DO UPDATE SET
        legal_name = EXCLUDED.legal_name, organisation_type_code = EXCLUDED.organisation_type_code,
        industry_name = EXCLUDED.industry_name, company_size_code = EXCLUDED.company_size_code,
        verification_status_code = EXCLUDED.verification_status_code,
        country_name = EXCLUDED.country_name, city_name = EXCLUDED.city_name;

    INSERT INTO analytics.dim_job_posting AS t
        (source_job_posting_id, source_organisation_id, job_title, job_role_name, industry_name, employment_type_name, publishing_status_code,
         is_open_to_consultants, vacancy_count, min_salary_amount, max_salary_amount, salary_currency)
    SELECT jp.id, jp.organisation_id, jp.title, r.name, i.name, et.name, ps.code, jp.is_open_to_consultants, jp.vacancy_count,
           jp.min_salary_amount, jp.max_salary_amount, jp.salary_currency
    FROM jobs_applications.job_posting jp
    JOIN master_data.job_role r ON r.id = jp.job_role_id
    JOIN master_data.industry i ON i.id = jp.industry_id
    JOIN master_data.employment_type et ON et.id = jp.employment_type_id
    JOIN master_data.lookup_value ps ON ps.id = jp.publishing_status_lookup_value_id
    WHERE jp.id IN (SELECT a.job_posting_id FROM jobs_applications.application_status_history h
                    JOIN jobs_applications.application a ON a.id = h.application_id)
    ON CONFLICT (source_job_posting_id) DO UPDATE SET
        source_organisation_id = EXCLUDED.source_organisation_id, job_title = EXCLUDED.job_title,
        job_role_name = EXCLUDED.job_role_name, industry_name = EXCLUDED.industry_name,
        employment_type_name = EXCLUDED.employment_type_name, publishing_status_code = EXCLUDED.publishing_status_code,
        is_open_to_consultants = EXCLUDED.is_open_to_consultants, vacancy_count = EXCLUDED.vacancy_count,
        min_salary_amount = EXCLUDED.min_salary_amount, max_salary_amount = EXCLUDED.max_salary_amount,
        salary_currency = EXCLUDED.salary_currency;

    INSERT INTO analytics.dim_candidate AS t
        (source_candidate_id, country_name, city_name, total_experience_months, availability_status_code, profile_completion_score)
    SELECT c.id, co.name, ci.name, c.total_experience_months, av.code, c.profile_completion_score
    FROM profile.candidate c
    JOIN master_data.lookup_value av ON av.id = c.availability_status_lookup_value_id
    LEFT JOIN master_data.city ci ON ci.id = c.current_city_id
    LEFT JOIN master_data.state st ON st.id = ci.state_id
    LEFT JOIN master_data.country co ON co.id = st.country_id
    WHERE c.id IN (SELECT a.candidate_id FROM jobs_applications.application_status_history h
                   JOIN jobs_applications.application a ON a.id = h.application_id)
    ON CONFLICT (source_candidate_id) DO UPDATE SET
        country_name = EXCLUDED.country_name, city_name = EXCLUDED.city_name,
        total_experience_months = EXCLUDED.total_experience_months,
        availability_status_code = EXCLUDED.availability_status_code,
        profile_completion_score = EXCLUDED.profile_completion_score;

    -- One row per application, stage and day. Time in the current stage runs until now,
    -- unless the stage is final.
    MERGE INTO analytics.fact_application_pipeline t
    USING (
        SELECT x.application_id, ad.id AS applied_date_id, sd.id AS stage_date_id, o.id AS organisation_id, j.id AS job_id,
               c.id AS candidate_id, x.stage_id, sum(x.days)::NUMERIC(8,2) AS days_in_stage,
               x.stage_code = 'JOINED' AS is_hired, x.stage_code = 'REJECTED' AS is_rejected
        FROM (
            SELECT a.id AS application_id, a.job_posting_id, a.candidate_id, a.applied_at, h.changed_at, s.id AS stage_id, s.stage_code,
                   extract(EPOCH FROM coalesce(lead(h.changed_at) OVER (PARTITION BY a.id ORDER BY h.changed_at, h.id),
                                               CASE WHEN s.is_terminal THEN h.changed_at ELSE now() END) - h.changed_at) / 86400 AS days
            FROM jobs_applications.application_status_history h
            JOIN jobs_applications.application a ON a.id = h.application_id
            JOIN master_data.lookup_value lv ON lv.id = h.to_status_lookup_value_id
            JOIN analytics.dim_application_stage s ON s.stage_code = lv.code
        ) x
        JOIN analytics.dim_job_posting j ON j.source_job_posting_id = x.job_posting_id
        JOIN analytics.dim_organisation o ON o.source_organisation_id = j.source_organisation_id
        JOIN analytics.dim_candidate c ON c.source_candidate_id = x.candidate_id
        JOIN analytics.dim_date ad ON ad.full_date = x.applied_at::DATE
        JOIN analytics.dim_date sd ON sd.full_date = x.changed_at::DATE
        GROUP BY x.application_id, ad.id, sd.id, o.id, j.id, c.id, x.stage_id, x.stage_code
    ) s
    ON t.source_application_id = s.application_id AND t.dim_application_stage_id = s.stage_id AND t.stage_date_id = s.stage_date_id
    WHEN MATCHED AND (t.days_in_stage, t.applied_date_id, t.dim_organisation_id, t.dim_job_posting_id, t.dim_candidate_id)
         IS DISTINCT FROM (s.days_in_stage, s.applied_date_id, s.organisation_id, s.job_id, s.candidate_id) THEN
        UPDATE SET days_in_stage = s.days_in_stage, applied_date_id = s.applied_date_id, dim_organisation_id = s.organisation_id,
                   dim_job_posting_id = s.job_id, dim_candidate_id = s.candidate_id
    WHEN NOT MATCHED THEN
        INSERT (source_application_id, applied_date_id, stage_date_id, dim_organisation_id, dim_job_posting_id, dim_candidate_id,
                dim_application_stage_id, days_in_stage, is_hired, is_rejected)
        VALUES (s.application_id, s.applied_date_id, s.stage_date_id, s.organisation_id, s.job_id, s.candidate_id,
                s.stage_id, s.days_in_stage, s.is_hired, s.is_rejected)
    WHEN NOT MATCHED BY SOURCE THEN DELETE;

    -- One snapshot per job per day. Counts are totals to date, not that day's activity.
    INSERT INTO analytics.fact_job_demand AS t
        (date_id, dim_organisation_id, dim_job_posting_id, open_vacancies_count, applications_received_count, shortlisted_count,
         interviews_conducted_count, offers_issued_count, hires_count, avg_time_to_hire_days)
    SELECT today.id, f.dim_organisation_id, j.id,
           greatest(j.vacancy_count - count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'JOINED'), 0),
           count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'SUBMITTED'),
           count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'SHORTLISTED'),
           count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'INTERVIEW_COMPLETED'),
           count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'OFFER_EXTENDED'),
           count(DISTINCT f.source_application_id) FILTER (WHERE s.stage_code = 'JOINED'),
           avg(sd.full_date - ad.full_date) FILTER (WHERE s.stage_code = 'JOINED')
    FROM analytics.fact_application_pipeline f
    JOIN analytics.dim_job_posting j ON j.id = f.dim_job_posting_id
    JOIN analytics.dim_application_stage s ON s.id = f.dim_application_stage_id
    JOIN analytics.dim_date ad ON ad.id = f.applied_date_id
    JOIN analytics.dim_date sd ON sd.id = f.stage_date_id
    JOIN analytics.dim_date today ON today.full_date = CURRENT_DATE
    GROUP BY today.id, f.dim_organisation_id, j.id, j.vacancy_count
    ON CONFLICT (date_id, dim_job_posting_id) DO UPDATE SET
        dim_organisation_id = EXCLUDED.dim_organisation_id, open_vacancies_count = EXCLUDED.open_vacancies_count,
        applications_received_count = EXCLUDED.applications_received_count, shortlisted_count = EXCLUDED.shortlisted_count,
        interviews_conducted_count = EXCLUDED.interviews_conducted_count, offers_issued_count = EXCLUDED.offers_issued_count,
        hires_count = EXCLUDED.hires_count, avg_time_to_hire_days = EXCLUDED.avg_time_to_hire_days;

    -- Succeeded payments only, so an order that is later refunded leaves the revenue report.
    MERGE INTO analytics.fact_revenue_transaction t
    USING (
        SELECT po.id AS order_id, dd.id AS date_id, o.id AS organisation_id, ot.code AS type_code,
               po.gross_amount, po.tax_amount, po.net_amount, po.currency_code
        FROM subscriptions.payment_order po
        JOIN master_data.lookup_value ot ON ot.id = po.order_type_lookup_value_id
        JOIN master_data.lookup_value ps ON ps.id = po.payment_status_lookup_value_id AND ps.code = 'SUCCEEDED'
        JOIN analytics.dim_date dd ON dd.full_date = po.paid_at::DATE
        LEFT JOIN analytics.dim_organisation o ON o.source_organisation_id = po.organisation_id
    ) s
    ON t.source_payment_order_id = s.order_id
    WHEN MATCHED AND (t.transaction_date_id, t.dim_organisation_id, t.transaction_type_code, t.gross_amount, t.tax_amount, t.net_amount, t.currency_code)
         IS DISTINCT FROM (s.date_id, s.organisation_id, s.type_code, s.gross_amount, s.tax_amount, s.net_amount, s.currency_code) THEN
        UPDATE SET transaction_date_id = s.date_id, dim_organisation_id = s.organisation_id, transaction_type_code = s.type_code,
                   gross_amount = s.gross_amount, tax_amount = s.tax_amount, net_amount = s.net_amount, currency_code = s.currency_code
    WHEN NOT MATCHED THEN
        INSERT (transaction_date_id, dim_organisation_id, source_payment_order_id, transaction_type_code, gross_amount, tax_amount, net_amount, currency_code)
        VALUES (s.date_id, s.organisation_id, s.order_id, s.type_code, s.gross_amount, s.tax_amount, s.net_amount, s.currency_code)
    WHEN NOT MATCHED BY SOURCE THEN DELETE;

    -- CONCURRENTLY keeps the reports readable during the refresh.
    REFRESH MATERIALIZED VIEW CONCURRENTLY analytics.mv_monthly_hiring_funnel;
    REFRESH MATERIALIZED VIEW CONCURRENTLY analytics.mv_organisation_recruitment_kpi;
    REFRESH MATERIALIZED VIEW CONCURRENTLY analytics.mv_revenue_by_month;

    RETURN QUERY
        SELECT 'mv_monthly_hiring_funnel', count(*) FROM analytics.mv_monthly_hiring_funnel
        UNION ALL SELECT 'mv_organisation_recruitment_kpi', count(*) FROM analytics.mv_organisation_recruitment_kpi
        UNION ALL SELECT 'mv_revenue_by_month', count(*) FROM analytics.mv_revenue_by_month;
END;
$$;

REVOKE ALL ON FUNCTION analytics.fn_refresh_reports() FROM PUBLIC;
