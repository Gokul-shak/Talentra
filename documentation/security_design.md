# Talentra — Security Design Document

**Version:** 1.1  
**Date:** 2026-12-22  
**Classification:** INTERNAL — SECURITY DESIGN

---

## 1. Overview

This document describes the security controls in the Talentra database and states which are
missing. **In place** means it exists in the SQL. **Not in place** means nothing in this
repository provides it. No compliance certification or legal review has been done.

---

## 2. PII Handling Per Module

### 2.1 Data Classification

Every column is classified Public, Internal, Personal or Sensitive in
[data_dictionary.md](data_dictionary.md). The tiers, main personal fields and provisional
retention periods are in [data_classification.md](data_classification.md).

### 2.2 Column-Level Protection

The database does not encrypt any column. What is in place:

- `administration.user_credential.password_hash`, `licences.user_session.session_token_hash`,
  `licences.user_device.device_fingerprint_hash` and all `ip_address_hash` columns hold hashes.
- `organisation.organisation_registration` holds a token and a masked value, never the raw identifier.
- Payment tables hold gateway references only, never card or bank data.

Email, phone, names and salaries are stored in clear text, protected by grants and
row-level security. Encrypting them is an open decision.

Approach per module (B75 to B77):

| Module | Personal or sensitive data | Approach |
|---|---|---|
| Administration | Email, phone, credentials, IP addresses, audit snapshots | Credentials and IPs hashed; snapshots redacted; email and phone in clear text |
| Organisation | Tax and registration identifiers | Token plus masked value; the raw number is never stored |
| Gig marketplace | Payout references, earnings | External reference only; no bank data |
| Licences | Session tokens, device fingerprints, IP addresses, attempted email | Hashed; attempted email in clear text |
| Sourcing | Links to candidates, outreach responses | No contact details copied; refers to the candidate by ID |
| Subscriptions | Payment references, billing name and address | Gateway reference only; no card or bank data; billing details in clear text |
| Notifications | Message text, support tickets | Clear text; message text removed after 90 days once retention is scheduled |
| Profile, Jobs and Applications | Names, birth date, contacts, salaries, cover notes | Clear text; removed by `fn_erase_candidate` |
| Analytics | None directly identifying | Names, email, phone and birth date are left out |
| Master data | None | n/a |

---

## 3. Access Control Model

### 3.1 Database Roles and Session Context

| Role | Access |
|------|--------|
| `talentra_app` | Read and write candidates, candidate skills and applications; open wallets with a zero balance; read accounts, wallets, wallet ledger and audit log. Opens sessions, registers devices and posts wallet entries through functions. |
| `talentra_readonly` | Read the same tables |

Neither role has any access to other tables, including credentials, invoices, subscriptions
and sourcing. Grants must be added, with policies, before the application can use them.

Personas are not database roles. Trusted middleware sets `talentra.app_user_id`,
`talentra.app_persona` and `talentra.app_organisation_id` for each transaction. Anyone who can
connect as `talentra_app` can set any value, so its credentials must stay private to middleware.

### 3.2 Row-Level Security (RLS)

Policies are in `database/rls_policies.sql` and are forced, so they also bind the table owner
(but not superusers).

| Table | Who sees a row |
|-------|----------------|
| `administration.user_account` | The user |
| `profile.candidate`, `profile.candidate_skill` | The candidate |
| `jobs_applications.application` | The candidate; active members of the job's organisation with persona `RECRUITER`, `EMPLOYER_ADMIN` or `HIRING_MANAGER` |
| `subscriptions.wallet`, `subscriptions.wallet_ledger` | The owning user or organisation |
| `administration.audit_log` | The actor |

`database/rls_policies_modules.sql` gives read-only access to 29 more tables:

| Module | Who sees a row |
|--------|----------------|
| Administration | Own consents and blocks. No application access to `user_credential` |
| Organisation | Organisations: everyone. Members: colleagues. Registrations: billing managers, without the token |
| Gig | Open requests and active workers: everyone. Applications and assignments: worker and requester. Earnings: worker |
| Licences | Licence: members. Seats, devices, sessions, logins: own, without hashes |
| Sourcing | Requesting organisation and the consultant; outreach also its recipient |
| Subscriptions | The buyer, and members who can manage billing. Downloads: the organisation |
| Notifications | Own deliveries, preferences, alerts and tickets |

Membership in these policies is looked up in `organisation_member`, not taken from the session.

`SUPER_ADMIN` sees every row. The partitioned companion tables are also covered; the
application companion does not admit recruiters.

The hiring team can change only the status of an application, and cannot delete it. The
candidate can edit their own details, withdraw while the application is open, and accept an
extended offer; declining an offer is a withdrawal. New applications start as `SUBMITTED`.
Balances change only through `subscriptions.fn_post_wallet_entry`, which writes the ledger
entry and the balance together. Owners can spend; only `SUPER_ADMIN` can add credit.

Known gaps:

- The hiring team can skip steps, for example from screening to an offer. It cannot accept or
  withdraw for the candidate, or reopen a closed application.
- `SUPER_ADMIN`, `EMPLOYER_ADMIN` and `HIRING_MANAGER` are not in the `USER_PERSONA` lookup,
  so middleware must map account roles to them.

### 3.3 Organisation Boundary

`jobs_applications.job_recruiter_assignment` has composite foreign keys on
`(job_posting_id, organisation_id)` and `(organisation_member_id, organisation_id)`, so a
member cannot be assigned to another organisation's job.

---

## 4. Threat Model (STRIDE)

| ID | Threat | Impact | In place | Not in place |
|----|--------|--------|----------|--------------|
| **T001** | Spoofing: stolen credentials | HIGH | Hashed credentials and session tokens, session and device limits, revocation, login history | MFA (only an `mfa_enabled` flag exists), password history, breached-password checks |
| **T002** | Tampering with applications, offers or payments | CRITICAL | Append-only audit log and wallet ledger, audit of changes, RLS, limits on status changes by both sides | Fixed order of hiring steps |
| **T003** | Repudiation of an action | HIGH | Audit log with actor, action, changed columns, time and hashed IP | Signatures, confirmation messages |
| **T004** | Disclosure of personal data | CRITICAL | Forced RLS on the tables in 3.2, no application access to other tables, redacted audit snapshots | Column encryption, encrypted backups, masked non-production data, anonymised views |
| **T005** | Denial of service | HIGH | Indexes for the main queries | Statement timeout, connection limits, rate limiting |
| **T006** | Elevation of privilege or cross-organisation access | CRITICAL | Membership check in the application policy, composite foreign keys in 3.3 | Database verification of the session persona |

---

## 5. Audit & Compliance

### 5.1 Audit Log

`database/audit_triggers.sql` writes to `administration.audit_log` from 23 tables
covering access control, credentials, consent, licences, money, offers, and changes to
accounts, organisations, candidates and applications.

- Each row records the actor (`talentra.app_user_id`), action, table, record, time, and the
  changed columns. Changes with no actor record the database login.
- Credentials, contact details, names and pay are replaced with `[REDACTED]`, so the trail
  shows that a value changed but not what it was. Payment, invoice and refund amounts are
  kept, because they are the evidence a financial audit needs.
- Session and device revocations are recorded as `REVOKE`. Refused logins are recorded as
  `LIMIT_EXCEEDED` by `licences.fn_open_session` and `licences.fn_register_device`.
- `UPDATE`, `DELETE` and `TRUNCATE` are rejected, and the application role cannot insert.

Verified by `queries/03_audit_verification.sql`.

### 5.2 Append-only Tables

`subscriptions.wallet_ledger`, `administration.audit_log`, `licences.login_history` and
`jobs_applications.application_status_history` reject every `UPDATE` and `DELETE`. Wallet
corrections are new entries that reference the original in `reversal_of_ledger_id`.

Profile view and download history reject direct changes but allow foreign-key actions.

### 5.3 Deleting Accounts

Accounts are soft-deleted by setting `deleted_at`. An account that appears in the audit log or
login history cannot be hard-deleted: those foreign keys are `ON DELETE RESTRICT`, because the
history cannot be changed. The remaining account ID links the history without naming anyone
once the account's personal columns are cleared.

53 of the 118 tables have `deleted_at`. RLS policies do not filter on it, so queries must.

### 5.4 Session and Device Limits

| | No licence | With a licence |
|---|---|---|
| Active sessions per user | 5 | `max_active_sessions_per_user` (default 1; never above the device limit) |
| Active devices per user | 5 | `max_devices_per_user` |

---

## 6. Data Retention & Deletion

Provisional periods are in [data_classification.md](data_classification.md#4-provisional-retention-defaults).
They are not approved, so `administration.fn_run_retention` exists but nothing schedules it.

### Erasure and Portability

`database/candidate_lifecycle.sql` implements both. Candidates can request deletion and export
their own data; only `SUPER_ADMIN` can erase. Each erasure and export is audited. What is kept
is listed in [table_lifecycle.md](table_lifecycle.md) and still needs legal approval. Resume
files are in object storage: the application must delete the keys that the function returns.

---

## 7. Network & Transport Security

Nothing in this repository configures the server or network. A deployment needs at least:

| Control | Setting |
|---------|---------|
| Encrypted connections | `ssl = on`, `ssl_min_protocol_version = 'TLSv1.3'` |
| Refuse unencrypted clients | Only `hostssl` entries in `pg_hba.conf` |
| Network isolation | Private subnet, no public address |
| Storage and backups | Encrypted volumes and encrypted backup files |

---

## 8. Compliance Mapping

What the database contributes. None of these has been assessed.

| Regulation | Supports | Missing |
|------------|----------|---------|
| **GDPR** | Consent records, classification, audit trail, erasure, export | Approved retention, a scheduled job |
| **India DPDP Act** | Consent records, audit trail, erasure | Breach alerting, approved retention, a scheduled job |
| **PCI-DSS** | No card or bank data stored, gateway references only | Scope assessment |
| **ISO 27001** | Access control and audit logging in the database | MFA, encryption, operational procedures |

---

## 9. Security Testing Checklist

### 9.1 Automated Tests

These run in CI, and `scripts/security_design_note.py` runs them against any installed database.

- [x] A candidate sees only their own profile (`queries/02_security_controls_verification.sql`)
- [x] Changes are audited and redacted (`queries/03_audit_verification.sql`)
- [x] Audit log, wallet ledger, and view and download history reject changes (same file)
- [x] Session and device limits without a licence (same file)
- [x] Recruiter access to applications, including another organisation's (`queries/04_access_control_verification.sql`)
- [x] Wallet balances change only through the ledger (same file)
- [x] Module access, secrets, erasure, export and retention (`queries/05_rules_and_lifecycle_verification.sql`)
- [ ] Session and device limits set by a licence

### 9.2 Manual Penetration Tests
- [ ] SQL injection attempts on all input parameters
- [ ] Privilege escalation via role manipulation
- [ ] Cross-org data access attempts
- [ ] Backup encryption verification
- [ ] Connection pooling exhaustion

---

## 10. Incident Response

| Phase | Actions | Owner |
|-------|---------|-------|
| **Detect** | Audit log alerts, pg_stat_statements anomalies, connection spikes | Security team |
| **Contain** | Revoke sessions, disable compromised accounts, enable read-only mode | DBA |
| **Investigate** | Audit log analysis, timeline reconstruction | Security team |
| **Remediate** | Patch vulnerabilities, rotate keys, restore from backup if needed | DBA + Security |
| **Report** | 72h breach notification (DPDP), 72h (GDPR) if PII affected | DPO |

---

*This document should be reviewed quarterly and updated with each major release.*