-- Talentra — KPI scorecard. Read-only. Measures the 25 business KPIs and rates each one.
--   psql -d talentra -f queries/07_kpi_scorecard.sql
--
-- Green 2 points, amber 1, red 0. The limits are the team's proposals, not benchmarks.
-- The six Platform and data KPIs come from the reports in documentation/ and the server
-- settings, so they are not here. Results on demo data are fictional.
SELECT set_config('talentra.app_persona', 'SUPER_ADMIN', FALSE);

CREATE TEMP VIEW kpi_scorecard AS
WITH lv AS (
    SELECT v.id, v.code FROM master_data.lookup_value v
), hist AS (
    SELECT h.application_id, bool_or(lv.code = 'SHORTLISTED') AS shortlisted, bool_or(lv.code = 'JOINED') AS joined, bool_or(lv.code = 'WITHDRAWN') AS withdrawn,
           max(h.changed_at) FILTER (WHERE lv.code = 'JOINED') AS joined_at
    FROM jobs_applications.application_status_history h JOIN lv ON lv.id = h.to_status_lookup_value_id GROUP BY 1
), hiring AS (
    SELECT count(*) AS n, count(*) FILTER (WHERE shortlisted) AS shortlisted, count(*) FILTER (WHERE joined) AS joined, count(*) FILTER (WHERE withdrawn) AS withdrawn,
           avg(extract(EPOCH FROM h.joined_at - a.applied_at) / 86400) AS days
    FROM hist h JOIN jobs_applications.application a ON a.id = h.application_id
), interviews AS (
    SELECT count(*) FILTER (WHERE lv.code = 'COMPLETED') AS done, count(*) AS due
    FROM jobs_applications.interview i JOIN lv ON lv.id = i.interview_status_lookup_value_id WHERE i.scheduled_start_at <= now()
), offers AS (
    SELECT count(*) FILTER (WHERE lv.code = 'ACCEPTED') AS accepted, count(*) AS n
    FROM jobs_applications.job_offer o JOIN lv ON lv.id = o.offer_status_lookup_value_id WHERE o.deleted_at IS NULL
), people AS (
    SELECT count(*) AS n, avg(profile_completion_score) AS score, count(*) FILTER (WHERE profile_completion_score >= 70) AS strong,
           count(*) FILTER (WHERE last_active_at > now() - interval '30 days') AS active
    FROM profile.candidate WHERE deleted_at IS NULL
), orgs AS (
    SELECT count(*) FILTER (WHERE lv.code = 'VERIFIED') AS verified, count(*) AS n
    FROM organisation.organisation o JOIN lv ON lv.id = o.verification_status_lookup_value_id WHERE o.deleted_at IS NULL
), requests AS (
    SELECT count(*) FILTER (WHERE lv.code = 'ACCEPTED') AS accepted, count(*) FILTER (WHERE lv.code IN ('ACCEPTED', 'DECLINED')) AS answered
    FROM sourcing.sourcing_request r JOIN lv ON lv.id = r.request_status_lookup_value_id
), outreach AS (
    SELECT count(*) AS n, count(*) FILTER (WHERE lv.code IN ('DELIVERED', 'READ')) AS delivered, count(r.responded_at) AS replies
    FROM sourcing.outreach_recipient r JOIN lv ON lv.id = r.delivery_status_lookup_value_id
), gigs AS (
    SELECT (SELECT count(*) FROM gig_marketplace.gig_request WHERE deleted_at IS NULL) AS n, count(DISTINCT a.gig_request_id) AS filled,
           count(*) AS assigned, count(*) FILTER (WHERE lv.code = 'COMPLETED') AS done
    FROM gig_marketplace.gig_assignment a JOIN lv ON lv.id = a.assignment_status_lookup_value_id WHERE a.deleted_at IS NULL
), ratings AS (SELECT avg(score) AS score, count(*) AS n FROM gig_marketplace.gig_rating
), payouts AS (SELECT count(reconciled_at) AS matched, count(*) AS n FROM gig_marketplace.gig_earning_reference
), orders AS (  -- a refunded order was paid first
    SELECT count(*) AS n, count(*) FILTER (WHERE lv.code IN ('SUCCEEDED', 'REFUNDED')) AS paid, count(*) FILTER (WHERE lv.code = 'REFUNDED') AS refunded
    FROM subscriptions.payment_order o JOIN lv ON lv.id = o.payment_status_lookup_value_id
), seats AS (
    SELECT (SELECT sum(max_users) FROM licences.subscription_licence WHERE deleted_at IS NULL) AS n, count(*) AS used
    FROM licences.licence_seat WHERE revoked_at IS NULL
), subs AS (
    SELECT count(*) FILTER (WHERE lv.code IN ('EXPIRED', 'CANCELLED')) AS ended, count(*) AS n
    FROM subscriptions.subscription s JOIN lv ON lv.id = s.subscription_status_lookup_value_id
), messages AS (
    SELECT count(*) AS n, count(*) FILTER (WHERE lv.code IN ('DELIVERED', 'READ')) AS delivered, count(d.read_at) AS read
    FROM notifications.notification_delivery d JOIN lv ON lv.id = d.delivery_status_lookup_value_id
), tickets AS (
    SELECT count(*) FILTER (WHERE lv.code = 'RESOLVED') AS resolved, count(*) AS n
    FROM notifications.support_ticket t JOIN lv ON lv.id = t.status_lookup_value_id
), measured (sort_order, category, kpi, part, whole, value, green, amber, higher_is_better) AS (
    SELECT 1, 'Hiring', 'Shortlist rate', shortlisted, n, 100.0 * shortlisted / nullif(n, 0), 40, 25, TRUE FROM hiring
    UNION ALL SELECT 2, 'Hiring', 'Interviews held on time', done, due, 100.0 * done / nullif(due, 0), 90, 75, TRUE FROM interviews
    UNION ALL SELECT 3, 'Hiring', 'Offer acceptance', accepted, n, 100.0 * accepted / nullif(n, 0), 80, 65, TRUE FROM offers
    UNION ALL SELECT 4, 'Hiring', 'Application to hire', joined, n, 100.0 * joined / nullif(n, 0), 5, 2, TRUE FROM hiring
    UNION ALL SELECT 5, 'Hiring', 'Time to hire (days)', NULL, joined, days, 30, 45, FALSE FROM hiring
    UNION ALL SELECT 6, 'Hiring', 'Withdrawal rate', withdrawn, n, 100.0 * withdrawn / nullif(n, 0), 10, 20, FALSE FROM hiring
    UNION ALL SELECT 7, 'Candidates', 'Average profile completion', NULL, n, score, 80, 60, TRUE FROM people
    UNION ALL SELECT 8, 'Candidates', 'Strong profiles', strong, n, 100.0 * strong / nullif(n, 0), 70, 50, TRUE FROM people
    UNION ALL SELECT 9, 'Candidates', 'Active in last 30 days', active, n, 100.0 * active / nullif(n, 0), 30, 15, TRUE FROM people
    UNION ALL SELECT 10, 'Employers and sourcing', 'Verified employers', verified, n, 100.0 * verified / nullif(n, 0), 95, 85, TRUE FROM orgs
    UNION ALL SELECT 11, 'Employers and sourcing', 'Sourcing requests accepted', accepted, answered, 100.0 * accepted / nullif(answered, 0), 70, 50, TRUE FROM requests
    UNION ALL SELECT 12, 'Employers and sourcing', 'Outreach delivered', delivered, n, 100.0 * delivered / nullif(n, 0), 95, 85, TRUE FROM outreach
    UNION ALL SELECT 13, 'Employers and sourcing', 'Outreach replies', replies, delivered, 100.0 * replies / nullif(delivered, 0), 15, 8, TRUE FROM outreach
    UNION ALL SELECT 14, 'Gig marketplace', 'Gig fill rate', filled, n, 100.0 * filled / nullif(n, 0), 75, 50, TRUE FROM gigs
    UNION ALL SELECT 15, 'Gig marketplace', 'Assignments completed', done, assigned, 100.0 * done / nullif(assigned, 0), 85, 60, TRUE FROM gigs
    UNION ALL SELECT 16, 'Gig marketplace', 'Average rating (out of 5)', NULL, n, score, 4, 3.5, TRUE FROM ratings
    UNION ALL SELECT 17, 'Gig marketplace', 'Earnings reconciled', matched, n, 100.0 * matched / nullif(n, 0), 95, 80, TRUE FROM payouts
    UNION ALL SELECT 18, 'Revenue and billing', 'Payment success', paid, n, 100.0 * paid / nullif(n, 0), 95, 90, TRUE FROM orders
    UNION ALL SELECT 19, 'Revenue and billing', 'Refund rate', refunded, paid, 100.0 * refunded / nullif(paid, 0), 2, 5, FALSE FROM orders
    UNION ALL SELECT 20, 'Revenue and billing', 'Licence seat use', used, n, 100.0 * used / nullif(n, 0), 75, 50, TRUE FROM seats
    UNION ALL SELECT 21, 'Revenue and billing', 'Subscriptions ended', ended, n, 100.0 * ended / nullif(n, 0), 5, 10, FALSE FROM subs
    UNION ALL SELECT 22, 'Revenue and billing', 'Wallet mismatches', count(*), (SELECT count(*) FROM subscriptions.wallet), count(*), 0, 0, FALSE FROM monitoring.v_wallet_integrity
    UNION ALL SELECT 23, 'Service', 'Notifications delivered', delivered, n, 100.0 * delivered / nullif(n, 0), 98, 95, TRUE FROM messages
    UNION ALL SELECT 24, 'Service', 'Notifications read', read, delivered, 100.0 * read / nullif(delivered, 0), 40, 25, TRUE FROM messages
    UNION ALL SELECT 25, 'Service', 'Tickets resolved', resolved, n, 100.0 * resolved / nullif(n, 0), 85, 70, TRUE FROM tickets
)
SELECT sort_order, category, kpi, part, whole, round(value, 1) AS value, green, amber,
       CASE WHEN value IS NULL THEN 'No data'
            WHEN CASE WHEN higher_is_better THEN value >= green ELSE value <= green END THEN 'Green'
            WHEN CASE WHEN higher_is_better THEN value >= amber ELSE value <= amber END THEN 'Amber'
            ELSE 'Red' END AS rating
FROM measured;

CREATE TEMP TABLE kpi_result AS SELECT * FROM kpi_scorecard;
SELECT category, kpi, part, whole, value, green, amber, rating FROM kpi_result ORDER BY sort_order;
SELECT category, count(*) FILTER (WHERE rating = 'Green') AS green, count(*) FILTER (WHERE rating = 'Amber') AS amber,
       count(*) FILTER (WHERE rating = 'Red') AS red,
       round(100.0 * sum(CASE rating WHEN 'Green' THEN 2 WHEN 'Amber' THEN 1 ELSE 0 END) / (2 * count(*))) AS score_pct
FROM kpi_result GROUP BY category ORDER BY min(sort_order);
