-- =============================================================================
-- Module 11: analytics — 03_indexes.sql
-- Analytical Star Schema Indexes & Materialized Views
-- =============================================================================

CREATE INDEX IF NOT EXISTS idx_dim_date_ym ON analytics.dim_date (year_number, month_number);
CREATE INDEX IF NOT EXISTS idx_fact_job_dem_org_date ON analytics.fact_job_demand (dim_organisation_id, date_id);
CREATE INDEX IF NOT EXISTS idx_fact_app_pipe_stage_dt ON analytics.fact_application_pipeline (stage_date_id, dim_application_stage_id);
CREATE INDEX IF NOT EXISTS idx_fact_app_pipe_org ON analytics.fact_application_pipeline (dim_organisation_id, dim_job_posting_id);
CREATE INDEX IF NOT EXISTS idx_fact_rev_date_curr ON analytics.fact_revenue_transaction (transaction_date_id, currency_code);

-- Materialized View 1: Monthly Hiring Funnel by Industry and Employment Type
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_monthly_hiring_funnel AS
SELECT
    d.year_number,
    d.month_number,
    j.industry_name,
    j.employment_type_name,
    s.stage_code,
    s.stage_name,
    s.stage_order,
    COUNT(*) AS application_events_count,
    ROUND(AVG(f.days_in_stage), 2) AS avg_days_in_stage,
    SUM(CASE WHEN f.is_hired THEN 1 ELSE 0 END) AS hires_count,
    SUM(CASE WHEN f.is_rejected THEN 1 ELSE 0 END) AS rejections_count
FROM analytics.fact_application_pipeline f
JOIN analytics.dim_date d ON d.id = f.stage_date_id
JOIN analytics.dim_job_posting j ON j.id = f.dim_job_posting_id
JOIN analytics.dim_application_stage s ON s.id = f.dim_application_stage_id
GROUP BY
    d.year_number,
    d.month_number,
    j.industry_name,
    j.employment_type_name,
    s.stage_code,
    s.stage_name,
    s.stage_order;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_monthly_funnel_grain
    ON analytics.mv_monthly_hiring_funnel (year_number, month_number, industry_name, employment_type_name, stage_code);

-- Materialized View 2: Organisation Recruitment KPI Summary
-- Snapshots hold totals to date, so only each job's latest one counts. Dropped first so
-- that older databases, whose version added up every snapshot, get this definition.
DROP MATERIALIZED VIEW IF EXISTS analytics.mv_organisation_recruitment_kpi;
CREATE MATERIALIZED VIEW analytics.mv_organisation_recruitment_kpi AS
SELECT
    o.source_organisation_id,
    o.legal_name,
    o.industry_name,
    COUNT(DISTINCT f.dim_job_posting_id) AS active_jobs_tracked,
    COALESCE(SUM(f.open_vacancies_count), 0) AS total_vacancies,
    COALESCE(SUM(f.applications_received_count), 0) AS total_applications,
    COALESCE(SUM(f.shortlisted_count), 0) AS total_shortlisted,
    COALESCE(SUM(f.interviews_conducted_count), 0) AS total_interviews,
    COALESCE(SUM(f.offers_issued_count), 0) AS total_offers,
    COALESCE(SUM(f.hires_count), 0) AS total_hires,
    ROUND(AVG(f.avg_time_to_hire_days), 2) AS avg_time_to_hire_days
FROM analytics.dim_organisation o
LEFT JOIN (
    SELECT DISTINCT ON (jd.dim_job_posting_id) jd.*
    FROM analytics.fact_job_demand jd
    JOIN analytics.dim_date d ON d.id = jd.date_id
    ORDER BY jd.dim_job_posting_id, d.full_date DESC
) f ON f.dim_organisation_id = o.id
GROUP BY o.source_organisation_id, o.legal_name, o.industry_name;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_org_kpi_org
    ON analytics.mv_organisation_recruitment_kpi (source_organisation_id);

-- Materialized View 3: Monthly Revenue by Currency and Transaction Type
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_revenue_by_month AS
SELECT
    d.year_number,
    d.month_number,
    r.currency_code,
    r.transaction_type_code,
    COUNT(*) AS transaction_count,
    SUM(r.gross_amount) AS total_gross_amount,
    SUM(r.tax_amount) AS total_tax_amount,
    SUM(r.net_amount) AS total_net_amount
FROM analytics.fact_revenue_transaction r
JOIN analytics.dim_date d ON d.id = r.transaction_date_id
GROUP BY d.year_number, d.month_number, r.currency_code, r.transaction_type_code;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_revenue_month_grain
    ON analytics.mv_revenue_by_month (year_number, month_number, currency_code, transaction_type_code);
