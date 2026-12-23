-- Talentra — Subscriptions, wallet and payments queries (docket B69). Run and recorded by scripts/run_query_set.py.
-- "expect: rows" must return data; "expect: none" lists records that break a rule.

-- name: Active subscriptions and revenue per plan
-- expect: rows
SELECT p.code AS plan, count(DISTINCT s.id) AS active_subscriptions, sum(po.gross_amount) AS paid, po.currency_code
FROM subscriptions.subscription_plan p
JOIN subscriptions.subscription s ON s.subscription_plan_id = p.id AND s.deleted_at IS NULL
JOIN master_data.lookup_value ss ON ss.id = s.subscription_status_lookup_value_id AND ss.code = 'ACTIVE'
JOIN subscriptions.payment_order po ON po.subscription_id = s.id
JOIN master_data.lookup_value ps ON ps.id = po.payment_status_lookup_value_id AND ps.code = 'SUCCEEDED'
GROUP BY p.code, po.currency_code ORDER BY paid DESC;

-- name: Wallet statement with running balance
-- expect: rows
SELECT o.display_name, t.code AS entry_type, l.direction, l.amount, l.balance_after, l.currency_code
FROM subscriptions.wallet_ledger l
JOIN subscriptions.wallet w ON w.id = l.wallet_id
JOIN organisation.organisation o ON o.id = w.organisation_id
JOIN master_data.lookup_value t ON t.id = l.entry_type_lookup_value_id
ORDER BY l.wallet_id, l.id LIMIT 10;

-- name: Wallets that differ from their ledger, or invoices that do not add up
-- expect: none
SELECT 'wallet' AS problem, wallet_id AS id FROM monitoring.v_wallet_integrity
UNION ALL
SELECT 'invoice', id FROM subscriptions.invoice WHERE total_amount <> subtotal_amount + tax_amount;
