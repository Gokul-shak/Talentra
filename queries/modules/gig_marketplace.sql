-- Talentra — Gig marketplace queries (docket B69). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Gig requests and the bids they received
-- expect: rows
SELECT g.title, st.code AS status, count(ga.id) AS bids, min(ga.proposed_rate_amount) AS lowest_bid, g.currency_code
FROM gig_marketplace.gig_request g
JOIN master_data.lookup_value st ON st.id = g.status_lookup_value_id
LEFT JOIN gig_marketplace.gig_application ga ON ga.gig_request_id = g.id AND ga.deleted_at IS NULL
WHERE g.deleted_at IS NULL
GROUP BY g.id, st.code ORDER BY g.id;

-- name: Settled earnings per worker
-- expect: rows
SELECT w.display_title, count(*) AS payouts, sum(e.gross_amount) AS gross, sum(e.platform_fee_amount) AS fees, sum(e.net_amount) AS net, e.currency_code
FROM gig_marketplace.gig_earning_reference e
JOIN gig_marketplace.gig_worker_profile w ON w.id = e.gig_worker_profile_id
GROUP BY w.id, e.currency_code ORDER BY net DESC, w.id;

-- name: Overlapping assignments for one worker, or earnings that do not add up
-- expect: none
SELECT 'overlap' AS problem, a.id FROM gig_marketplace.gig_assignment a
JOIN gig_marketplace.gig_assignment b ON b.gig_worker_profile_id = a.gig_worker_profile_id AND b.id > a.id AND b.deleted_at IS NULL
 AND tstzrange(a.agreed_start_at, a.agreed_end_at) && tstzrange(b.agreed_start_at, b.agreed_end_at)
WHERE a.deleted_at IS NULL
UNION ALL
SELECT 'net amount', id FROM gig_marketplace.gig_earning_reference WHERE net_amount <> gross_amount - platform_fee_amount;
