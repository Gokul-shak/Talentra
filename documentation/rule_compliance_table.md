# Talentra — Rule Compliance Table

**Source:** Hackathon Docket, Section 5 (rule groups 1–10 and the reserved keyword check)
**Last checked:** 2026-12-22, against the installed PostgreSQL 19 schema

Status: **Yes** = checked and complies. **Partial** = complies except for the listed gaps.
Gaps are work still to do unless a reason for the deviation is given.

| Rule group | Design complies | Deviation with reason, or gap |
|---|---|---|
| 1: Naming conventions | Yes | `ex_sub_period_no_overlap` and `ex_gig_assignment_no_overlap` use an `ex_` prefix because they are exclusion constraints, which the docket does not name. Long index and constraint names abbreviate the table (e.g. `idx_cand_skill_skill_id`) to stay under 63 bytes. |
| 2: Keys and constraints | Yes | Limits are enforced by triggers that lock the user or licence row (`SELECT … FOR UPDATE`). Every foreign key starts an index except lookup values, `created_by`, `updated_by` and `content_language_id`: few distinct values or never queried, and their parents are not hard-deleted. |
| 3: Standard domains | Yes | Free text is limited to 4,000 characters, or up to 20,000 for content and 100,000 for stack traces (`database/data_rules.sql`). `entity_type`, `target_entity_type` and `reference_type` store a code that a trigger checks against the `ENTITY_TYPE` lookup, instead of a lookup ID. `plan_entitlement.credit_grant_amount` has no currency column: it holds credits, not money. `user_account.phone_e164` has no separate country field, because E.164 numbers start with the country code; the risk is codes shared by several countries, such as +1. |
| 4: Audit and lifecycle | Partial | All 118 tables have the four audit columns. Each table's delete rule is in [table_lifecycle.md](table_lifecycle.md). Deletion on request and on inactivity, erasure and log retention are implemented; the periods still need legal approval, so nothing schedules them. |
| 5: Nullability and unknown values | Yes | Each nullable column is justified in [nullable_columns.md](nullable_columns.md). |
| 6: Sensitive data classification | Yes | Every column is classified. Credentials, tokens and IPs are stored as hashes, tax identifiers as token plus masked value, and payment data as gateway references. The database does not encrypt columns: the docket accepts tokenisation or masking instead, and the application must tokenise before it writes. |
| 7: Multilingual data | Yes | Translation tables and default-language fallback exist. `content_language_id` records the language of profiles, resumes, jobs, gigs, posts and tickets. Short notes, cover notes and reviews do not record it. |
| 8: Naming of physical objects | Yes | Deviation: the nine views in the `monitoring` schema have no `v_` prefix, because the schema name already sets them apart. Low risk. Elsewhere: views `v_`, materialised views `mv_`, dimensions `dim_`, facts `fact_`, range partitions `<table>_YYYYMM`, hash partitions `<table>_p<nn>`. |
| Reserved keyword check | Yes | No column name is a reserved word in PostgreSQL 19 (`pg_get_keywords()`). MySQL is not a target. |
| 9: Licensing, devices, and sessions | Yes | A licence cannot allow more sessions than devices (`ck_sub_lic_sessions_within_devices`). Refused sessions and devices are recorded when opened through `licences.fn_open_session` / `fn_register_device`. A direct `INSERT` is still refused, but its audit row is rolled back with the error. |
| 10: Money, subscriptions, and history | Yes | Wallet ledger, view history and download history reject changes. `payment_order` is updated as its status moves; each change is kept in the audit trail. |

## Evidence

| Claim | How to check |
|---|---|
| Audit trail, redaction, limits, append-only history | `queries/03_audit_verification.sql` (fails on any breach; runs in CI) |
| Row-level security isolation | `queries/02_security_controls_verification.sql` (runs in CI) |
| Recruiter and wallet permissions | `queries/04_access_control_verification.sql` (runs in CI) |
| Data rules, module access, secrets, erasure, export, retention | `queries/05_rules_and_lifecycle_verification.sql` (runs in CI) |
| Seeded data against each rule group | [seed_validation_report.md](seed_validation_report.md), from `python scripts/run_query_set.py` |
| Fixed and module queries with output and plans | [query_results.md](query_results.md), same command |
| Security checks above, saved as JSON | `python scripts/security_design_note.py` |
| Gig windows cannot overlap for one worker | `ex_gig_assignment_no_overlap`; attempted and refused in `seed_data/02_seed_demo.sql` |
| Audited tables and events | List in `database/audit_triggers.sql` |

Creation of accounts, organisations, candidates, applications and sessions is not
audited, to keep bulk writes cheap; `created_at` / `created_by` and `login_history`
hold that evidence. Changes and deletions of those rows are audited.

## Not implemented, by choice

Earlier versions of this table listed these as done. The docket does not require them:

- Column-level encryption (see rule group 6)
- Password history and MFA tables; only an `mfa_enabled` flag exists
- `database/migrations/`: the installer upgrades an existing database in place
- BRIN, covering (`INCLUDE`) and generated-column features

`scripts/security_design_note.py` now runs the checks it reports. Output saved by
versions before 2026-12-22 was typed in, not measured; do not use it as evidence for B79.

## Partition cut-over

The partitioned tables are companions, not the live tables. Measurements are in
[performance_report.md](performance_report.md#partitioning).

| Table | Decision |
|---|---|
| `application` | Do not cut over. Six tables reference `application(id)`; a partitioned key must include `job_posting_id`, so all six would have to carry it. A candidate's own list also gets slower. |
| `notification_delivery` | Cut over before launch, while the table is empty. Nothing references it, and removing an old month becomes almost free. |
| `audit_log`, `wallet_ledger` | Cut over when size makes maintenance slow. `wallet_ledger` is referenced by its own reversals and by `credit_consumption`. |

## Open items

| Item | Docket | Needs |
|---|---|---|
| Approve retention periods, then schedule `administration.fn_run_retention` | Rule group 4 | Legal and product owners |
| Verification of individuals' identity; social share events; legacy source keys | Section 6 | Decision: recorded as not modelled in [schema_justification.md](schema_justification.md) |
| Sign-off below | B82 | Each team member |

## Sign-off

Gate 2 review (B82). Each member signs after checking that the seeded database, query set,
performance evidence, backup and restore, and security note are complete.

| Team member | Modules reviewed | Date |
|------|------|------|
| | | |
| | | |
| | | |
