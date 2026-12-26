# Talentra product strategy and workflow

## Product direction

Talentra should connect job discovery, hiring, consultant sourcing, and the candidate's view of progress in one accountable workflow. A signup choice describes what a person wants to do; it is not proof of identity, qualifications, or authority to hire.

## What the current portal implements

- Candidate and consultant account selection, password creation, email verification, profile editing, saved jobs, and applications.
- User-specific profile names, profile completion, application counts, saved counts, privacy settings, and account sign-out.
- Employer workspace for organization registration, draft jobs, publishing, applicant review, and stage updates.
- Employer publication is blocked while organization verification is pending. Public jobs are limited to verified employers.
- Candidate application history includes time-stamped stage changes and the explanation entered by the hiring team. Rejections require a category and a specific explanation.
- Consultant requests stay pending until a platform administrator reviews them. Consultant mandate availability is blocked until approval.
- Platform administration pages review employer organizations and consultant capability requests. Decisions and explanations are recorded in the database.
- Synthetic listings are labeled as sample data in development and excluded from production job search. The production UI does not fall back to fabricated listings if the API is missing.

## Competitive review

| Platform | Publicly documented workflow | Talentra product response |
| --- | --- | --- |
| LinkedIn | Identity, workplace, and education verifications appear as separate profile signals. Job posts can collect applications on LinkedIn or route candidates to an external ATS; LinkedIn applicant tracking is limited for external applications. | Separate email verification, consultant capability review, and employer organization verification. Keep the application and stage history in Talentra when the candidate applies here. |
| Indeed | Employer tools bring applicant statuses, candidate messaging, interview scheduling, and interview activity into one employer dashboard. | Keep the employer workspace focused on a short, explicit workflow and expose candidate-visible status history and reasons. |
| Greenhouse | Structured scorecards assess candidates against planned criteria. Its guidance recommends specific rejection reasons instead of vague labels. | Make rejection categories and written explanations required. Preserve the explanation with the stage event so the candidate can read it later. |

Sources: [LinkedIn profile verifications](https://www.linkedin.com/help/linkedin/answer/a1359065), [LinkedIn application flow](https://www.linkedin.com/help/linkedin/answer/a414058/application-flow-for-members-applying-for-your-job-posting), [Indeed employer dashboard and interview tools](https://www.indeed.com/hire/resources/howtohub/faq), [Greenhouse scorecards](https://support.greenhouse.io/hc/en-us/articles/4414777492891-Scorecard-overview), and [Greenhouse rejection reason guidance](https://support.greenhouse.io/hc/en-us/articles/360000769051-Best-practices-Strategic-use-of-rejection-reasons).

## Talentra signature: Progress Receipt

Every application should have a durable, candidate-readable record containing the current stage, when it changed, who changed it, and a respectful explanation. Rejections add a reason category and concrete detail. The employer view presents the same history and requires the explanation before a rejection can be saved. This makes feedback part of normal hiring work rather than a separate follow-up request.

The current implementation stores and displays stage explanations in application history. Candidate notifications are not yet delivered by email or push; candidates see updates when they open or refresh their application history. Add delivery preferences and retryable notification jobs before promising instant alerts.

## Trust model

- **Email verified** means the account holder controls the email inbox. It does not mean the person's identity or profession is verified.
- **Consultant approved** means a Talentra platform reviewer approved a consultant capability request. The present request form collects a written qualifications summary, not credential documents. Reviewers must validate supporting evidence using an approved operations process; document upload and verification-provider integrations are not implemented.
- **Employer verified** means a platform reviewer approved the organization. Verified organizations can publish jobs. The current organization form stores business details and website information; evidence-document collection and registry checks are not implemented.
- **Recruiter access** comes from an active organization membership with assigned job permissions. It is not a public signup persona. The current organization owner can add an already registered user.
- **Candidate profile facts** are user-provided unless separately marked. Talentra should not present a skill, education, or work history as verified without a source and review record.

## Platform administration

The current administration workspace shows pending organization and consultant reviews and requires a decision note. The database keeps the reviewer and decision history. Before production, add reviewer permissions by task, evidence upload with private object storage, retention/deletion rules, appeal/re-review handling, risk flags for suspicious jobs, and metrics for queue age and review consistency. Never expose uploaded evidence in public profile responses.

## Real-time scenarios to retain

1. Duplicate or unverified account cannot submit an application; email-token expiry and replay are rejected.
2. Candidate can see every recorded stage and candidate-visible reason; hiring team cannot reject with an empty or generic reason.
3. Job publishing fails until its organization is verified; an unverified organization cannot appear in public search.
4. A recruiter must be an active member of the organization and have the required job permission.
5. Consultant mandate actions fail until consultant capability approval is recorded.
6. Closed or expired jobs cannot accept new applications; duplicate applications cannot be created.
7. Privacy choices and blocks are applied to recruiter discovery; only the account owner can update their settings.
8. Synthetic test jobs are visible only as labeled development fixtures; production requires the configured live API.
9. Admin actions require the platform-admin role and include a written reason.
10. API or database outages show an honest error state; they must not silently show sample jobs in production.

## Next product increment

1. Add private credential/document upload and external business registry checks, then require those checks before granting verified badges.
2. Add message and notification delivery with in-app unread state, email retries, candidate preferences, and delivery receipts.
3. Add recruiter team invitation, recruiter identity/work-email verification, job-based permissions, and interview scorecards using job-specific criteria.
4. Add interview scheduling, candidate self-scheduling, rescheduling, and calendar integration.
5. Add candidate appeal/request-for-clarification and employer response deadlines with visible overdue indicators.
6. Add moderation, abuse reports, job fraud review, and candidate account recovery.
7. Add accessible responsive testing, audit review, backup/restore, monitoring, security review, and production secrets before hosting.

## Data provenance

The repository's synthetic generators create deterministic records from local formulas and reserved `example.test` addresses. They do not scrape LinkedIn, Indeed, or another job board. Do not import competitor profile/job data without a licensed source and explicit data-protection review.
