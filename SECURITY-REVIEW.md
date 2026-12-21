# Security Review

Date: 2026-12-21

## Scope and limitations

This was a source-only defensive review of the repository's database/RLS design.
No live system, network endpoint, or penetration test was conducted. No
exploitable vulnerability was confirmed. The findings below are design risks
whose impact depends on deployment configuration that is not present in the
repository.

## Findings

| # | Severity | File | Lines | Finding | Confidence |
|---|----------|------|-------|---------|------------|
| 1 | MEDIUM | `database/rls_policies.sql` | 40-61 | RLS coverage does not include some potentially sensitive tables, including credentials, subscriptions, invoices, sourcing records, and organization data. Whether these are exposed depends on grants and application-role mapping, which were not available for review. | 6/10 |
| 2 | MEDIUM | `database/rls_policies.sql` | 7-8, 32, 125 | Policies trust session-set user/persona values. A client able to set these values could potentially select another authorization context. The application login flow and database role restrictions were not available to confirm exploitability. | 7/10 |

## Recommended follow-up

1. Review effective grants and RLS coverage for every sensitive table, including
   credentials, subscriptions, invoices, sourcing, and organization records.
2. Verify that database credentials are service-only and cannot be used by
   untrusted clients to set authorization context directly.
3. Ensure user, persona, and organization context is derived and validated by
   trusted server-side authentication and authorization logic.
4. Arrange an authorized penetration test against a defined staging
   environment with written scope and rules of engagement.
