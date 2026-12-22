# Talentra — Rule Compliance Table

**Source:** Hackathon Docket, Section 5 (rule groups 1–10 and the reserved keyword check)
**Last checked:** 2026-12-22, against the installed PostgreSQL 19 schema

Status: **Yes** = checked and complies. **Partial** = complies except for the listed gaps.
Gaps are work still to do unless a reason for the deviation is given.

| Rule group | Design complies | Deviation with reason, or gap |
|---|---|---|
| 1: Naming conventions | Yes | `subscription_period.ex_sub_period_no_overlap` uses an `ex_` prefix because it is an exclusion constraint, which the docket does not name. Long index and constraint names abbreviate the table (e.g. `idx_cand_skill_skill_id`) to stay under 63 bytes. |
| 2: Keys and constraints | Yes | Limits are enforced by triggers that lock the user or licence row (`SELECT … FOR UPDATE`). 214 of 332 foreign keys have no supporting index: 91 are lookup-value columns, the other 123 need review. |
| 3: Standard domains | Partial | Person names are 80 characters per part (docket: up to 150). 59 `TEXT` columns need a stated maximum or a justification. `plan_entitlement.credit_grant_amount` has no currency column: it holds credits, not money. `candidate_activity_history.entity_type`, `candidate_bookmark.target_entity_type` and `wallet_ledger.reference_type` are free-text enumerations. |
| 4: Audit and lifecycle | Partial | All 118 tables have the four audit columns. 53 have `deleted_at`; the other 65 need their hard-delete rule stated. Sensitive actions are audited on 22 tables (see below). Retention periods are provisional and no purge job exists. |
| 5: Nullability and unknown values | Partial | The data dictionary lists nullability but does not justify each nullable column. |
| 6: Sensitive data classification | Partial | Every column is classified. Credentials, tokens and IPs are stored as hashes and tax identifiers as token plus masked value. The database does not encrypt any column; tokenisation is expected of the application. |
| 7: Multilingual data | Partial | Translation tables and default-language fallback exist. User-entered text (job descriptions, resumes, posts) does not record its language. |
| 8: Naming of physical objects | Yes | Views `v_`, materialised views `mv_`, dimensions `dim_`, facts `fact_`, range partitions `<table>_YYYYMM`, hash partitions `<table>_p<nn>`. |
| Reserved keyword check | Yes | No column name is a reserved word in PostgreSQL 19 (`pg_get_keywords()`). MySQL is not a target. |
| 9: Licensing, devices, and sessions | Yes | Refused sessions and devices are recorded when opened through `licences.fn_open_session` / `fn_register_device`. A direct `INSERT` is still refused, but its audit row is rolled back with the error. |
| 10: Money, subscriptions, and history | Yes | Wallet ledger, view history and download history reject changes. `payment_order` is updated as its status moves; each change is kept in the audit trail. |

## Evidence

| Claim | How to check |
|---|---|
| Audit trail, redaction, limits, append-only history | `queries/03_audit_verification.sql` (fails on any breach; runs in CI) |
| Row-level security isolation | `queries/02_security_controls_verification.sql` (runs in CI) |
| Both of the above, saved as JSON | `python scripts/security_design_note.py` |
| Audited tables and events | List in `database/audit_triggers.sql` |

Creation of accounts, organisations, candidates, applications and sessions is not
audited, to keep bulk writes cheap; `created_at` / `created_by` and `login_history`
hold that evidence. Changes and deletions of those rows are audited.

## Not implemented

Earlier versions of this table listed these as done. They do not exist in the SQL:

- Column-level encryption functions, or any encrypted column
- Password history and MFA credential tables
- Candidate anonymisation and data export functions
- `database/migrations/` versioned migrations
- BRIN, covering (`INCLUDE`) and generated-column features
- Row-level security on credentials, subscriptions, invoices, sourcing and organisation tables

`scripts/security_design_note.py` now runs the checks it reports. Output saved by
versions before 2026-12-22 was typed in, not measured; do not use it as evidence for B79.

## Access policy gaps found on 2026-12-22

- A recruiter can hard-delete applications to their organisation's jobs, but cannot update
  their status: the policy's `USING` clause admits recruiters and its `WITH CHECK` does not.
- A wallet owner can update `cached_balance` on their own wallet, and wallet changes are
  not audited.

## Other open items

| Item | Docket |
|---|---|
| Seed data for gig, licences, sourcing, subscriptions, notifications and shared items | B62–B64 |
| Duplicate profiles and multilingual names in the candidate seed | B60 |
| One index per module with before-and-after timings | B71–B73 |
| Restore from a physical backup; point-in-time recovery | B80 |
| Cut over to the partitioned companion tables | B73 |

## Sign-off

| Role | Name | Date |
|------|------|------|
| Database Architect | | |
| Security Lead | | |
| Engineering Lead | | |
