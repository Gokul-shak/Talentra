-- Talentra — Analytics queries (docket B68). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Hiring funnel with time in stage
-- expect: rows
SELECT stage_order, stage_name, sum(application_events_count) AS events,
       round(sum(avg_days_in_stage * application_events_count) / sum(application_events_count), 1) AS avg_days_in_stage
FROM analytics.mv_monthly_hiring_funnel
GROUP BY stage_order, stage_name ORDER BY stage_order;

-- name: Revenue per month
-- expect: rows
SELECT year_number, month_number, transaction_type_code, transaction_count, total_gross_amount, total_tax_amount, total_net_amount, currency_code
FROM analytics.mv_revenue_by_month ORDER BY year_number, month_number, transaction_type_code;

-- name: Demo payments missing from the revenue facts, or with a different amount
-- expect: none
SELECT po.id, po.order_reference, po.gross_amount, f.gross_amount AS fact_amount
FROM subscriptions.payment_order po
JOIN master_data.lookup_value ps ON ps.id = po.payment_status_lookup_value_id AND ps.code = 'SUCCEEDED'
LEFT JOIN analytics.fact_revenue_transaction f ON f.source_payment_order_id = po.id
WHERE po.order_reference LIKE 'DEMO-%' AND f.gross_amount IS DISTINCT FROM po.gross_amount;
