# Talentra — Security Design Document

**Version:** 1.0  
**Date:** 2026-12-18  
**Classification:** INTERNAL — SECURITY DESIGN

---

## 1. Overview

This document describes the security architecture of the Talentra database, covering PII handling, access control, audit logging, encryption, and threat mitigations aligned with GDPR, India DPDP Act, PCI-DSS SAQ-A, and ISO 27001.

---

## 2. PII Handling Per Module

### 2.1 Data Classification Matrix

| Classification | Modules | Examples | Planned encryption (not implemented, see 2.2) | Retention |
|----------------|---------|----------|------------|-----------|
| **PII-RESTRICTED** | administration, profile, jobs_applications, licences, sourcing | Email, phone, name, government ID, salary, resume | AES-256 (pgcrypto) | 7 years / 3 years anonymized |
| **PII-FINANCIAL** | subscriptions_payments | Wallet balance, ledger, card tokens, billing address | AES-256 + tokenization | 7 years (regulatory) |
| **PII-OPERATIONAL** | organisation, gig_marketplace, notifications | Org tax ID, contact info, message content | AES-256 (selective) | 3-7 years |
| **ANALYTICAL** | analytics | Surrogate keys, buckets, aggregates | None (no direct PII) | 5 years rolling |
| **PUBLIC** | master_data | Countries, skills, industries | None | Indefinite |

### 2.2 Column-Level Protection

The database does not encrypt any column. What is in place:

- `administration.user_credential.password_hash`, `licences.user_session.session_token_hash`,
  `licences.user_device.device_fingerprint_hash` and all `ip_address_hash` columns hold hashes.
- `organisation.organisation_registration` holds a token and a masked value, never the raw identifier.
- Payment tables hold gateway references only, never card or bank data.

Email, phone, names and salaries are stored in clear text, protected by grants and
row-level security. Encrypting them is an open decision.

---

## 3. Access Control Model

### 3.1 Persona-Based Roles

| Role | Description | Default Schema Access |
|------|-------------|----------------------|
| `CANDIDATE` | Job seeker | Own profile, own applications, own wallet |
| `RECRUITER` | Hiring team member | Org jobs, org applications, anonymized candidates |
| `HIRING_MANAGER` | Hiring decision maker | Org jobs, org applications, interview feedback |
| `ORG_ADMIN` | Organisation administrator | All org data, user management, billing |
| `SUPER_ADMIN` | Platform administrator | All data, all schemas |
| `ANALYST` | Business intelligence | Analytics warehouse (aggregated only) |
| `SOURCER` | Talent sourcer | Sourcing module, anonymized candidates |
| `FINANCE` | Finance team | Wallet ledgers, invoices, subscriptions |

### 3.2 Row-Level Security (RLS) Policies

```sql
-- Example: Candidate sees only own data
CREATE POLICY candidate_own_data ON profile.candidate
  USING (user_account_id = current_setting('app.current_user_id')::bigint)
  WITH CHECK (user_account_id = current_setting('app.current_user_id')::bigint);

-- Example: Recruiter sees org-scoped applications
CREATE POLICY recruiter_org_apps ON jobs_applications.application
  USING (
    job_posting_id IN (
      SELECT id FROM jobs_applications.job_posting
      WHERE organisation_id = current_setting('app.current_org_id')::bigint
    )
  );

-- Example: Analyst sees only analytics warehouse
CREATE POLICY analyst_warehouse ON analytics.fact_application
  USING (true)  -- No direct PII in warehouse
  WITH CHECK (false);  -- Read-only
```

### 3.3 Composite Foreign Keys (Org Boundary Enforcement)

```sql
-- Recruiter must belong to same org as job posting
ALTER TABLE organisation.recruiter
  ADD CONSTRAINT fk_recruiter_org_user
  FOREIGN KEY (organisation_id, user_account_id)
  REFERENCES administration.user_account (organisation_id, id);

-- Application automatically scoped to org via job_posting
ALTER TABLE jobs_applications.application
  ADD CONSTRAINT fk_application_job_org
  FOREIGN KEY (job_posting_id)
  REFERENCES jobs_applications.job_posting (id);
```

---

## 4. Threat Model (STRIDE)

| Threat ID | Category | Description | Impact | Likelihood | Mitigation |
|-----------|----------|-------------|--------|------------|------------|
| **T001** | Spoofing | Stolen credentials used to impersonate user | HIGH | MEDIUM | MFA, device fingerprinting, session limits (3), password history (12), breach detection |
| **T002** | Tampering | Unauthorized modification of applications/offers/payments | CRITICAL | LOW | Append-only audit_log, immutable wallet_ledger, RLS, CHECK constraints on status transitions |
| **T003** | Repudiation | User denies performing action | HIGH | MEDIUM | Comprehensive audit_log (user, action, old/new, timestamp, IP), wallet ledger signatures, email/SMS confirmations |
| **T004** | Info Disclosure | PII exposure via SQLi, excessive perms, backup theft | CRITICAL | MEDIUM | Parameterized queries only, RLS on all PII tables, column encryption, backup encryption, data masking in non-prod, anonymized views |
| **T005** | DoS | Resource exhaustion via expensive queries, bulk inserts | HIGH | MEDIUM | Statement timeout (30s), connection limits (3/user), rate limiting at API gateway, partitioned tables, materialized views |
| **T006** | Elevation of Privilege | Candidate accesses recruiter data; cross-org access | CRITICAL | LOW | Composite FKs enforce org boundary, RLS per persona, role hierarchy, SECURITY DEFINER functions for cross-boundary ops |

---

## 5. Audit & Compliance

### 5.1 Audit Log

`database/audit_triggers.sql` writes to `administration.audit_log` from 22 tables
covering access control, credentials, consent, licences, money, offers, and changes to
accounts, organisations, candidates and applications.

- Each row records the actor (`talentra.app_user_id`), action, table, record, time, and the
  changed columns. Changes with no actor record the database login.
- Sensitive and contact values are replaced with `[REDACTED]`, so the trail shows that a
  value changed but not what it was.
- Session and device revocations are recorded as `REVOKE`. Refused logins are recorded as
  `LIMIT_EXCEEDED` by `licences.fn_open_session` and `licences.fn_register_device`.
- `UPDATE`, `DELETE` and `TRUNCATE` are rejected, and the application role cannot insert.

Verified by `queries/03_audit_verification.sql`.

### 5.2 Immutable Wallet Ledger

```sql
CREATE TABLE subscriptions_payments.wallet_ledger (
    id BIGSERIAL PRIMARY KEY,
    wallet_id BIGINT NOT NULL REFERENCES subscriptions_payments.wallet(id),
    amount NUMERIC(19,4) NOT NULL,  -- Positive = credit, negative = debit
    balance_after NUMERIC(19,4) NOT NULL,
    transaction_type TEXT NOT NULL, -- CREDIT, DEBIT, REFUND, FEE, PAYOUT
    reference_id TEXT,              -- External transaction ID
    idempotency_key TEXT UNIQUE,    -- Prevents duplicate processing
    description TEXT,
    metadata JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by BIGINT REFERENCES administration.user_account(id)
) PARTITION BY RANGE (created_at);

-- No UPDATE/DELETE allowed
CREATE TRIGGER trg_wallet_ledger_immutable
BEFORE UPDATE OR DELETE ON subscriptions_payments.wallet_ledger
FOR EACH ROW EXECUTE FUNCTION administration.fn_prevent_modification();
```

### 5.3 Soft Delete Pattern

53 of the 118 tables implement soft delete:
```sql
deleted_at TIMESTAMPTZ  -- NULL = active, timestamp = deleted
```
- Partial unique indexes: `UNIQUE (email) WHERE deleted_at IS NULL`
- RLS policies filter: `WHERE deleted_at IS NULL`
- Anonymization after retention period (not hard delete)

---

## 6. Data Retention & Deletion

| Data Category | Retention | Deletion Method |
|---------------|-----------|-----------------|
| User accounts (active) | Indefinite | Soft delete → anonymize after 3 years |
| Applications | 3 years | Soft delete → anonymize |
| Wallet ledger | 7 years | Immutable (regulatory) |
| Audit log | 7 years | Partition drop (pg_partman) |
| Notifications | 90 days | Partition drop |
| Sourced candidates | 2 years | Soft delete → anonymize |
| Analytics warehouse | 5 years rolling | Partition drop |

### Right to Erasure (GDPR Article 17)

> **Proposed, not implemented.** The function below is a sketch: it does not exist in the
> database and refers to columns that are not in the schema.

```sql
-- Anonymization function
CREATE OR REPLACE FUNCTION administration.anonymize_candidate(p_candidate_id BIGINT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  UPDATE profile.candidate SET
    headline = 'Anonymized',
    summary = NULL,
    current_salary_min = NULL,
    expected_salary_min = NULL,
    preferred_locations = '[]'::jsonb,
    profile_completion_score = 0,
    is_actively_looking = false,
    deleted_at = NOW()
  WHERE id = p_candidate_id;

  UPDATE administration.user_account SET
    first_name = 'Anonymized',
    last_name = 'User',
    email = 'anonymized_' || p_candidate_id || '@deleted.local',
    phone_e164 = NULL,
    address_line = NULL,
    government_id_hash = NULL,
    deleted_at = NOW()
  WHERE id = (SELECT user_account_id FROM profile.candidate WHERE id = p_candidate_id);
END $$;
```

### Data Portability (GDPR Article 20)

> **Proposed, not implemented.** The function below is a sketch: it does not exist in the
> database and refers to columns that are not in the schema.

```sql
CREATE OR REPLACE FUNCTION profile.export_candidate_data(p_user_account_id BIGINT)
RETURNS JSONB LANGUAGE plpgsql AS $$
DECLARE
  result JSONB;
BEGIN
  SELECT jsonb_build_object(
    'profile', to_jsonb(c),
    'skills', (SELECT jsonb_agg(to_jsonb(cs)) FROM profile.candidate_skill cs WHERE cs.candidate_id = c.id),
    'experience', (SELECT jsonb_agg(to_jsonb(we)) FROM profile.work_experience we WHERE we.candidate_id = c.id),
    'education', (SELECT jsonb_agg(to_jsonb(e)) FROM profile.education e WHERE e.candidate_id = c.id),
    'applications', (SELECT jsonb_agg(to_jsonb(a)) FROM jobs_applications.application a WHERE a.candidate_id = c.id)
  ) INTO result
  FROM profile.candidate c
  WHERE c.user_account_id = p_user_account_id;
  RETURN result;
END $$;
```

---

## 7. Network & Transport Security

| Control | Implementation |
|---------|----------------|
| TLS Version | TLS 1.3 enforced (`ssl_min_protocol_version = 'TLSv1.3'`) |
| Certificate | Valid CA-signed cert, auto-renewal via cert-manager |
| Client Cert Auth | Optional for admin connections |
| Connection Encryption | `force_ssl = on` in postgresql.conf |
| Network Isolation | Private subnet, security groups, no public IP |

---

## 8. Compliance Mapping

| Regulation | Key Requirements | Talentra Implementation |
|------------|------------------|------------------------|
| **GDPR** | Lawful basis, consent, right to erasure, portability, DPO | Consent records, anonymization function, export function, DPO contact in docs |
| **India DPDP Act** | Consent manager, data localization, breach notification (72h) | `administration.consent_record`, Mumbai region primary, audit_log alerts |
| **PCI-DSS SAQ-A** | No PAN storage, tokenization, encryption | PSP tokenization only, `tokenized_details` encrypted, KMS-managed keys |
| **ISO 27001** | A.8.2 Access control, A.8.3 MFA, A.12.4 Audit logging, A.13.2 Encryption | RLS + composite FKs, MFA enforcement, comprehensive audit_log, TLS 1.3 + AES-256 |

---

## 9. Security Testing Checklist

### 9.1 Automated Tests (CI/CD)
- [ ] RLS policy enforcement (candidate cannot see other candidates)
- [ ] Composite FK org boundary (recruiter from Org A cannot access Org B jobs)
- [ ] Audit log completeness (all DML on PII tables creates audit entry)
- [ ] Wallet ledger immutability (UPDATE/DELETE blocked)
- [ ] Session limit enforcement (max 3 concurrent)
- [ ] Device limit enforcement (max 5 registered)
- [ ] Column encryption verification (ciphertext detected)
- [ ] Anonymized view validation (no PII in `candidate_anonymized_view`)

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