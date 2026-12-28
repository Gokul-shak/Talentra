# Talentra backend

The backend is a TypeScript/Express API using the existing PostgreSQL schemas as its persistence model. The current implementation covers account/profile, candidate job application, employer hiring, sourcing, gig marketplace, and notification/privacy/support flows. It is a broad foundation; external payment, outbound delivery, scheduled jobs, and admin operations still need dedicated integrations.

## Local setup

1. Install PostgreSQL and create the `talentra` database. Install the existing schema and reference data from the repository root:

   ```powershell
   psql -U postgres -d postgres -f database/01_create_database.sql
   psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f database/install_talentra.sql
   psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f server/migrations/001_api_support.sql
   psql -U postgres -d talentra -v ON_ERROR_STOP=1 -f server/migrations/002_api_access.sql
   ```

   The installer creates the non-login `talentra_app` role. In pgAdmin, connected as a database administrator, create a login role named `talentra_api` using **Login/Group Roles → Create → Login/Group Role**. Set its password in the **Definition** tab and enable **Can login?** in the **Privileges** tab. Then grant membership in `talentra_app` from the Query Tool:

   ```sql
   GRANT talentra_app TO talentra_api;
   ```

   If `talentra_api` already exists, set its password with the role properties UI, then run the same `GRANT` statement. Set `.env`'s `DATABASE_URL` to use this login. `002_api_access.sql` grants `talentra_app` only the statements and columns the routes use, with a row-level rule on each; do not grant `BYPASSRLS`. A new route that needs a new table or column needs a line there too.

   Apply `seed_data/02_seed_demo.sql` only to a development database when demo employers and jobs are wanted. The demo credentials are intentionally unusable.

2. Copy `.env.example` to `.env`. Set `DATABASE_URL` to a private, non-superuser application database account and generate a random `JWT_SECRET` of at least 32 characters. For local development without SMTP, registration returns a one-time `developmentVerificationToken`; production requires SMTP settings and sends a 30-minute verification link.

3. Install and start the API and frontend in separate terminals:

   ```powershell
   npm install
   npm run dev:api
   npm run dev
   ```

   API health is `GET http://localhost:4000/api/health`. Set `WEB_ORIGIN` to the exact frontend origin. Do not expose `DATABASE_URL`, SMTP secrets, or `JWT_SECRET` to browser code.

## API surface

| Method and path | Auth | Purpose |
| --- | --- | --- |
| `POST /api/auth/register` | Public, rate limited | Validate candidate details, store a bcrypt hash, record terms consent, create pending account/profile, and issue a one-time verification token |
| `POST /api/auth/verify-email` | Public, rate limited | Consume a single-use, expiring token and activate the account |
| `POST /api/auth/resend-verification` | Public, rate limited, needs the account password | Issue a new verification token for an account that is not verified yet |
| `POST /api/auth/login` | Public, rate limited | Verify credentials and active/email-verified account; record login history and create a database-backed 2-hour session (five concurrent sessions by default) |
| `GET /api/auth/me` | Signed-in account | Return the real account identity, primary persona, organization memberships, and whether the session has the platform-admin role |
| `POST /api/auth/logout`; `GET /api/auth/sessions`; `DELETE /api/auth/sessions/:sessionId` | Signed-in account | Revoke the current session or inspect/revoke the account's own active sessions |
| `GET /api/jobs?q=&location=&mode=&page=&pageSize=` | Public | Search only published, in-window, open jobs; bounded pagination |
| `GET /api/jobs/applications` | Candidate | List only the signed-in candidate's applications |
| `GET /api/jobs/applications/:applicationId/timeline` | Candidate owner | Read the application's stage history and candidate-visible explanations |
| `GET /api/jobs/saved` | Candidate | List the signed-in candidate's saved job IDs |
| `PUT /api/jobs/:jobId/bookmark` | Candidate | Save a job, safely idempotent under concurrent requests |
| `DELETE /api/jobs/:jobId/bookmark` | Candidate | Soft-delete the candidate's own bookmark |
| `POST /api/jobs/:jobId/applications` | Candidate | Apply once to a currently open job; optional owned resume and cover note |
| `GET /api/profile/me` | Candidate | Return the signed-in candidate's profile, skills, and resume metadata |
| `PATCH /api/profile/me` | Candidate | Validate and update only supported profile fields |
| `GET /api/profile/me/consents` / `PUT /api/profile/me/consents/:type` | Candidate | Inspect consent history, grant with policy version, or withdraw active optional consent |
| `GET /api/profile/me/views` | Candidate | List append-only profile views |
| `GET /api/profile/me/export` / `DELETE /api/profile/me` | Candidate | Export selected personal data without secrets, or request deletion with a 30-day grace date |
| `POST /api/profile/me/blocks` | Candidate | Block one user or organisation, with optional expiry |
| `GET|POST /api/organisations` | Signed-in user | List memberships or register an organisation and primary admin |
| `GET /api/organisations/meta` | Signed-in account | Return organization, job, location, employment, and skill choices for the hiring workspace |
| `GET /api/organisations/:orgId/members`; `POST|PATCH /api/organisations/:orgId/members` | Organisation member/admin | Read team; primary admin can add an existing user, adjust permissions, or deactivate them |
| `GET|POST /api/organisations/:orgId/jobs` | Member; posting permission for writes | List company jobs or create a draft with location, work mode, salary, and required skills |
| `PATCH /api/organisations/:orgId/jobs/:jobId/publish` | Job poster | Publish or close a company job |
| `POST /api/organisations/:orgId/jobs` | Job poster | Save a validated job draft |
| `POST /api/organisations/:orgId/jobs/:jobId/recruiters` | Job poster | Assign only an active member of the same organisation |
| `GET /api/organisations/:orgId/jobs/:jobId/applications` | Organisation member | Read applicants for a company owned job |
| `PATCH /api/organisations/:orgId/applications/:applicationId/status` | Organisation member | Move through allowed pipeline stages and append immutable history |
| `POST /api/organisations/:orgId/applications/:applicationId/shortlist` | Organisation member | Save a ranked stage shortlist |
| `POST /api/organisations/:orgId/applications/:applicationId/interviews` | Organisation member | Schedule an interview with active company panelists |
| `POST /api/organisations/:orgId/applications/:applicationId/offers` | Organisation member | Create a sequential, expiring offer revision |
| `POST /api/organisations/:orgId/applications/:applicationId/outcome` | Organisation member | Record a one-time hired/rejected outcome; hired requires accepted offer |
| `PATCH /api/organisations/:orgId/parent` | Organisation primary admin | Change company hierarchy with cycle checks |
| `/api/sourcing/organisations/:orgId/candidates` and `/:candidateId` | Organisation member | Privacy, visibility, block-filtered search and profile view recording |
| `PUT /api/sourcing/organisations/:orgId/candidates/:candidateId/shortlist` | Organisation member | Save a visible candidate to an organisation shortlist |
| `POST /api/sourcing/organisations/:orgId/requests` | Job poster | Create a consultant mandate only for consultant-open jobs |
| `PUT /api/sourcing/consultant/availability`; `GET /api/sourcing/consultant/requests`; `PUT /api/sourcing/consultant/requests/:id/response` | Consultant | Set mandate capacity and accept/decline open, unexpired requests |
| `POST /api/sourcing/requests/:id/candidates/:candidateId` | Assigned consultant | Submit a visible, unblocked candidate once |
| `/api/gigs/profile`, `/api/gigs/services`, `/api/gigs/workers/availability` | Signed-in user/worker | Manage an independent worker profile, service rate, and non-overlapping availability |
| `GET|POST /api/gigs/requests`; `POST /api/gigs/requests/:id/applications` | Signed-in user/worker | Discover/open gig requests, create bounded budgets, and submit one application |
| `PATCH /api/gigs/applications/:id/decision`; `POST /api/gigs/assignments/:id/ratings`; `GET /api/gigs/earnings` | Requester/worker | Decide once, create a non-overlapping assignment, rate completed work, and view payout records |
| `/api/notifications/preferences`, `/privacy`, `/job-alerts` | Signed-in user | Store notification choices, privacy controls, and bounded job alert criteria |
| `GET|POST /api/capabilities/me` | Candidate | Read or request consultant capability review; a self-declared persona does not enable sourcing mandates |
| `/api/capabilities/admin/requests` and `/admin/organisations` | Platform admin | Review consultant and employer verification queues with a written decision reason |
| `/api/notifications/faqs`, `/support-tickets`, `/referrals`, `/community` | Signed-in user | Read localized FAQ fallback; create/read own support tickets; create referrals; submit moderated posts and react to approved content |

Errors use `{ "error": { "code", "message" } }`; validation errors also return field paths. IDs are strings because PostgreSQL `BIGINT` values can exceed JavaScript's safe integer range.

## Story and real-time scenario alignment

- Account stories: mixed-case duplicate registration, email verification expiry/replay, password hashing, five-session trigger enforcement, failed-login history/temporary lock, revocable database-backed sessions, active/verified/deletion-pending login gates, consent version history, privacy settings, data export/deletion request with immediate session revocation, and block enforcement in candidate discovery.
- Candidate/profile/job stories: own-profile read/update, public job date/status filtering, job search, saved jobs, one application per job, application history, candidate withdrawal, salary pair validation, and privacy-filtered profile views.
- Employer/hiring stories: org onboarding/team scoping, draft/publish/close job lifecycle, same-company recruiter assignment, stage transition validation, shortlist uniqueness, interview time/panel checks, offer expiry/revision checks, accepted-offer gating, and one-time outcomes.
- Sourcing/gig stories: mandate expiry and capacity, candidate visibility/block checks, unique submissions, bounded budget/rates, one decision per gig application, assignment overlap prevention, payout read access, and one rating per assignment/rater.
- Communication stories: owner-only preferences/privacy/tickets, salary/currency validation for alerts, moderation-pending community posts, approved-post reactions, and unique referral codes.
- CI-level build scenarios represented in code include duplicate registration races, invalid/expired token, closed job at submit time, invalid resume ownership, duplicate application/bookmark races, salary/date range validation, expired offers, unassigned recruiter access, blocked candidate suppression, and gig assignment overlap.

The implementation still does not cover all 58 stories. Remaining product work includes credential/document upload and registry-based verification; recruiter identity/work-email checks; interview scorecards and calendar scheduling; in-app/email notification delivery and retry; resume object storage and secure downloads; scheduled job alerts and retention erasure; community moderation delivery; bulk outreach with wallet reservation/refund and idempotency; payment provider checkout/webhooks/refunds; subscription periods and licence-seat APIs; analytics materialized-view refresh/report endpoints; campus placement; appeals; and full translation coverage. Each should be checked against its positive and negative scenarios in `documentation/user_story_test_plan.md`.

## Security and deployment notes

The API derives user and candidate IDs from a signed bearer token, never from request bodies. Authenticated database queries run in short transactions with transaction-local `talentra.app_user_id`, `talentra.app_persona`, and organisation context. The database settings are applied on the same pooled connection as each query and are cleared at transaction end. Candidate recruiter reads also require an active organisation membership and database-enforced privacy/block filters. Queries are parameterized and response errors do not expose database details. Use HTTPS, a private database network, secret management, SMTP credentials, and an explicit CORS origin in deployed environments.

**Production security gate:** public registration, email verification, and login use a server-only account bootstrap context because the caller has no authenticated database identity yet. Keep the API database credential private and keep those route queries narrow. Before production, replace broad module table grants with per-route least-privilege grants and move account bootstrap operations behind narrowly scoped database functions. Do not expose database credentials to the browser, grant `BYPASSRLS`, or deploy this API using PostgreSQL superuser credentials.
