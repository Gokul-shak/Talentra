# Talentra — Sensitive Data Classification & Protection Policy

## 1. Classification Tiers

| Tier | Definition | Handling Standard |
|---|---|---|
| **Public** | Reference taxonomies, published job details, public company profiles, FAQs | Standard storage; cached in search/CDN where appropriate |
| **Internal** | Surrogate IDs, internal status codes, system metrics, non-PII analytics, commercial entitlements | Access restricted to authenticated services / authorized roles |
| **Personal** | Directly or indirectly identifiable user/candidate data (name, email, phone, DOB, resume, employment history, IP hashes, messages) | Access-controlled via RBAC + block checks; subject to GDPR consent, retention, and purge rules |
| **Sensitive** | Authentication secrets/hashes, session tokens, device fingerprints, tokenised tax/registration IDs, financial payment/refund references, error stack traces | Encrypted/hashed/tokenised **before** DB persistence; masked in logs & UI; excluded from `analytics` schema |

---

## 2. Explicit Prohibitions Enforced by Schema Design

1. **No Raw Card or Bank Account Data:** `subscriptions.payment_order`, `subscriptions.invoice`, `subscriptions.refund`, and `gig_marketplace.gig_earning_reference` contain **only** external gateway/payout references (`external_gateway_payment_ref`, `external_payout_ref`).
2. **No Clear-Text National Identity or Tax Numbers:** `organisation.organisation_registration` stores `identifier_token` (vault/KMS token) and `identifier_masked` (e.g. `29ABCDE****1Z5`), never clear-text PAN/TIN/SSN/Aadhaar.
3. **No Clear-Text Passwords or Session Tokens:** `administration.user_credential.password_hash` stores salted adaptive hashes (Argon2id/bcrypt); `licences.user_session.session_token_hash` and `licences.user_device.device_fingerprint_hash` store SHA-256/HMAC digests.
4. **No Raw IP Addresses in Long-Term Logs:** `audit_log`, `consent_record`, `user_session`, and `login_history` store `ip_address_hash` (salted hash).
5. **De-Identified Analytics:** `analytics.dim_candidate` excludes `first_name`, `last_name`, `email`, `phone_e164`, `date_of_birth`, and `file_storage_key`.

---

## 3. Sensitive & Personal Field Inventory

| Schema.Table | Column(s) | Classification | Protection Mechanism |
|---|---|---|---|
| `administration.user_account` | `email`, `phone_e164` | **Personal** | Lowercase/E.164 validated; excluded from public views; encrypted in backups |
| `administration.user_credential` | `password_hash`, `external_idp_subject_ref` | **Sensitive** | Adaptive password hash (Argon2id/bcrypt); never returned in API/views |
| `administration.audit_log` | `before_snapshot`, `after_snapshot`, `ip_address_hash` | **Sensitive** | Append-only trigger; `fn_redact_snapshot` replaces credentials, contact, name, free-text profile and pay values with `[REDACTED]`; payment, invoice and refund amounts are kept as financial evidence; hashed IP |
| `administration.consent_record` | `ip_address_hash` | **Personal** | Salted IP hash; immutable compliance proof |
| `administration.system_error_log` | `stack_trace`, `request_context` | **Sensitive** | Internal ops only; sanitized before logging |
| `organisation.organisation_registration` | `identifier_token`, `identifier_masked` | **Sensitive** | Tokenised vault reference + masked display only |
| `profile.candidate` | `first_name`, `middle_name`, `last_name`, `date_of_birth`, `current_salary_amount`, `expected_salary_amount` | **Personal** | Subject to `profile_visibility_lookup_value_id`, `user_block`, and `scheduled_purge_at` |
| `profile.candidate_contact` | `contact_value` | **Personal** | Visibility controlled by privacy settings & block rules |
| `profile.candidate_resume` | `file_storage_key`, `parsed_summary` | **Personal** | Pre-signed object storage key; download logged in `profile_download_history` |
| `profile.candidate_referral` | `referred_email` | **Personal** | Lowercase validated; purged/anonymised on retention expiry |
| `jobs_applications.application` | `cover_note`, `expected_salary_amount` | **Personal** | Restricted to owning candidate and assigned company recruiters |
| `jobs_applications.job_offer` | `offered_salary_amount`, `variable_pay_amount` | **Sensitive** | Restricted to candidate, hiring manager, and authorised HR admins |
| `licences.user_device` | `device_fingerprint_hash` | **Sensitive** | Cryptographic hash; never raw hardware serials |
| `licences.user_session` | `session_token_hash`, `ip_address_hash` | **Sensitive** | SHA-256 token hash; auto-expired & revocable |
| `licences.login_history` | `attempted_email`, `ip_address_hash` | **Personal / Sensitive** | Append-only security telemetry; retained per security audit window |
| `subscriptions.payment_order` | `external_gateway_order_ref`, `external_gateway_payment_ref` | **Sensitive** | Gateway reference tokens only; zero card/bank PAN |
| `subscriptions.invoice` | `billing_name`, `billing_address_summary` | **Personal** | Retained for statutory tax compliance |
| `subscriptions.wallet_ledger` | `amount`, `balance_after` | **Sensitive** | Append-only financial ledger; corrections via reversal entries |
| `gig_marketplace.gig_earning_reference` | `external_payout_ref`, `gross_amount`, `net_amount` | **Sensitive** | External payout reference only; zero raw bank/UPI data |
| `notifications.notification_delivery` | `title`, `body`, `payload_json` | **Personal** | Recipient-scoped delivery log |
| `notifications.support_ticket` | `description`, `resolution_summary` | **Personal** | Reporter and assigned admin scoped |

> **Complete Column-Level Classification:** Every single column across all 118 tables is individually classified (`Public`, `Internal`, `Personal`, `Sensitive`) in [data_dictionary.md](data_dictionary.md).

## 4. Provisional Retention Defaults

The following defaults are selected for local planning only. They are not legal
advice, have not been approved for a jurisdiction, and are not scheduled:
`administration.fn_run_retention` implements the 90-day and candidate rows but nothing
calls it. Do not apply them to production data until legal and
product owners approve the schedule. A legal hold or statutory requirement
takes precedence; retain only the minimum fields needed for that purpose.

| Data set | Provisional retention |
|---|---|
| Invoices, payment orders, wallet ledger, and payout evidence | 7 years after transaction close, subject to statutory requirements |
| Audit log, login history, and consent evidence | 3 years after the last relevant event or processing activity |
| Expired sessions, notification delivery records, and system error logs | 90 days after expiry or creation |
| Candidate profiles, resumes, and applications | While the account or application remains active; after a verified erasure request, delete or anonymise within 90 days, except records that must be retained under an approved legal hold or statutory requirement |

No personal data has a default indefinite retention period. These defaults need
table-by-table mapping, legal review, and tested purge/archival procedures
before they can be considered an operational policy.
