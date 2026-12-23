# Talentra user story test plan

## Scope and source

This plan expands all 58 stories in the supplied *Talentra User Stories* and *Talentra User Stories and Test Cases* PDFs. The source documents define 47 Must and 11 Should stories. Their existing 116 cases are requirement-derived and have not been executed. This plan also has not been executed. It adds scenario coverage, detailed steps, realistic operating conditions, and explicit blockers from the supplied gap list.

Run application cases through authenticated UI/API flows backed by PostgreSQL. Run database cases in a disposable test database. Use synthetic identities, isolated organisations, a controllable clock, and payment/email/SMS/provider sandboxes. Never use production data or real payment credentials.

For each case, capture request or UI action, actor and organisation context, response, persisted rows, audit/history effects, and external side effects. Check both the immediate result and that a rejected request leaves no partial writes, duplicate events, messages, or charges. “Should” stories remain in scope.

## Test cases

Each case lists setup, action, and expected result. P is a valid or resilient flow. N checks invalid input, unauthorized access, conflicting state, or failure handling. Cases tagged **Gap** cannot pass until the stated implementation gap is closed.

### Accounts, access and consent

#### ACC-01 Create an account

- **TC-ACC-01-P1** — Given a visitor and unused mixed-case email, register with a valid E.164 phone. Confirm using the emailed token. Expect one account, normalized lowercase email, verified status only after confirmation, and the chosen candidate role.
- **TC-ACC-01-P2** — Register without an optional phone, then confirm by email. Expect account creation without a phone and no invented verification state before confirmation.
- **TC-ACC-01-N1** — Register using an existing live email with different capitalization. Expect duplicate rejection and no second live account.
- **TC-ACC-01-N2** — Register with malformed or already-used phone, or submit an expired/replayed verification token. Expect rejection, no false verification, and no duplicate account.

#### ACC-02 Sign in and control sessions

- **TC-ACC-02-P1** — Sign in below the configured licence session limit from a new device. Expect a session and device record, login-history entry, and successful response.
- **TC-ACC-02-P2** — With five sessions and no licence, revoke one and sign in again. Expect success because revoked sessions do not count.
- **TC-ACC-02-N1** — With five active sessions and no licence, attempt a sixth sign-in. Expect denial and both login-history and audit evidence.
- **TC-ACC-02-N2** — As another user, request a user's device/session/history; separately race two sign-ins for the final seat. Expect no cross-user rows and no limit overrun.

#### ACC-03 Give and withdraw consent

- **TC-ACC-03-P1** — Grant two consent types under a specific policy version, then withdraw only one. Expect separate timestamps and audit entries, the other consent intact, and processing tied to the withdrawn consent stopped.
- **TC-ACC-03-P2** — Withdraw and re-grant after a new policy version. Expect an auditable history retaining both versions and times.
- **TC-ACC-03-N1** — Submit a withdrawal timestamp earlier than grant. Expect rejection and unchanged record.
- **TC-ACC-03-N2** — Attempt to change another user's consent or continue a consent-dependent outreach after withdrawal. Expect denial/no processing.

#### ACC-04 Block a person or company

- **TC-ACC-04-P1** — Candidate blocks a recruiter and searches are run by that recruiter and their company. Expect candidate excluded, profile access denied, and no outreach or sourcing addition.
- **TC-ACC-04-P2** — Create a block with a future expiry, advance clock past expiry, then repeat search. Expect the block to expire and normal visibility to resume under privacy settings.
- **TC-ACC-04-N1** — Candidate attempts to block their own account. Expect validation failure.
- **TC-ACC-04-N2** — A blocked recruiter adds the candidate through a bulk import or races a block against an outreach send. Expect block honored at send/commit time and no contact sent.

#### ACC-05 Assign roles and permissions

- **TC-ACC-05-P1** — Authorized administrator assigns an active role and user performs an allowed action. Expect one assignment and audit event.
- **TC-ACC-05-P2** — Let a role expire, assign it again, and attempt the formerly allowed action. Expect new assignment allowed and action denied while expired.
- **TC-ACC-05-N1** — Assign the same active role twice or grant an undefined permission. Expect duplicate/invalid assignment rejected.
- **TC-ACC-05-N2 (Gap)** — Exercise Super Admin, Account Admin, and Guest through real authentication. Expected roles and checks cannot be fully validated until missing seeded role definitions are added.

### Candidate profile

#### PRO-01 Build my profile

- **TC-PRO-01-P1** — Candidate adds education/experience with valid dates, unique skills/languages, and salary plus currency. Expect all values saved and returned to that candidate.
- **TC-PRO-01-P2** — Candidate edits profile details and adds a different skill and language. Expect changes persisted without affecting other profile sections.
- **TC-PRO-01-N1** — Submit end date before start date, duplicate skill/language, or salary without currency. Expect validation failure and no partial section update.
- **TC-PRO-01-N2** — Recruiter reads/edits another candidate's main record or skills. Expect access denied and no row changes.

#### PRO-02 Register for myself

- **TC-PRO-02-P1** — Authenticated user creates their own candidate profile. Expect one live profile linked to their account.
- **TC-PRO-02-P2** — After a profile is soft-deleted where allowed, follow the documented reactivation path. Expect no second live profile.
- **TC-PRO-02-N1** — Recruiter, consultant, or employer administrator creates a profile on behalf of another user. Expect denial.
- **TC-PRO-02-N2** — Same user submits two profile creations concurrently. Expect exactly one live profile.

#### PRO-03 Keep several resumes

- **TC-PRO-03-P1** — Upload two valid resumes to sandbox object storage and select one default. Expect unique versions, metadata/key only in database, and one default.
- **TC-PRO-03-P2** — Replace default with another version. Expect atomic default switch and prior version retained.
- **TC-PRO-03-N1** — Reuse a version number or attempt a second concurrent default. Expect uniqueness enforced and one default.
- **TC-PRO-03-N2** — Upload oversized, disallowed type, or failed storage object. Expect no dangling database record or exposed object key.

#### PRO-04 Show projects and assessments

- **TC-PRO-04-P1** — Add project, assessment with passing score not above maximum, and course progress within 0–100. Expect saved values and profile display.
- **TC-PRO-04-P2** — Advance clock beyond assessment expiry and view it. Expect expired status while preserving score history.
- **TC-PRO-04-N1** — Submit percentile/progress below 0 or above 100. Expect rejection.
- **TC-PRO-04-N2** — Set passing score above maximum. Expect rejection without saving partial assessment.

#### PRO-05 See how complete my profile is

- **TC-PRO-05-P1** — Add a previously missing section. Expect score recalculated within range and breakdown snapshot saved.
- **TC-PRO-05-P2** — Remove or clear an optional section. Expect breakdown and score recomputed consistently.
- **TC-PRO-05-N1** — Attempt to store score below 0 or above 100. Expect rejection.
- **TC-PRO-05-N2** — Two profile edits occur close together. Expect snapshot to represent the final profile state and not expose another candidate's score.

#### PRO-06 See who viewed my profile

- **TC-PRO-06-P1** — Recruiter views candidate profile. Candidate sees viewer, organisation, source, and time in own view list.
- **TC-PRO-06-P2** — Several profile views occur through different allowed sources. Expect each event retained in chronological order.
- **TC-PRO-06-N1** — Attempt to edit or delete a view-history record. Expect database rejection.
- **TC-PRO-06-N2** — Candidate queries another candidate's view list. Expect no rows/access denied.

#### PRO-07 Export or delete my data

- **TC-PRO-07-P1** — Candidate exports own data. Inspect archive for profile data and confirm password/token hashes are absent.
- **TC-PRO-07-P2** — Candidate requests deletion with no active organisation membership. Expect 30-day grace date, sessions ended, notice queued, and retained invoice/ledger/audit records after erasure.
- **TC-PRO-07-N1** — Candidate exports another candidate's data. Expect denial and no archive.
- **TC-PRO-07-N2** — Candidate still belongs to an organisation or requests erasure before grace period. Expect request/erasure blocked according to rule, with no partial deletion.
- **TC-PRO-07-Gap** — Scheduled automatic erasure is blocked until approved retention periods and scheduler registration are available.

### Employers and organisations

#### ORG-01 Register my company

- **TC-ORG-01-P1** — Register unique legal name, type, and one primary location. Expect company and location saved.
- **TC-ORG-01-P2** — Add secondary locations and update which one is primary. Expect exactly one primary location.
- **TC-ORG-01-N1** — Register another live company of same type and identical legal name, including case variation. Expect rejection.
- **TC-ORG-01-N2** — Set company as its own parent or create two primary locations. Expect rejection/no invalid hierarchy.

#### ORG-02 Verify a company

- **TC-ORG-02-P1** — Administrator reviews registration and records approval with notes. Expect reviewer, old/new status, notes, and audit event.
- **TC-ORG-02-P2** — Billing member reads masked identifier. Expect masked value only.
- **TC-ORG-02-N1** — Application login attempts to read tax-token field. Expect access denied and no token in response/logs.
- **TC-ORG-02-N2** — Add duplicate identifier type/country or edit verification without rights. Expect rejection and audit of allowed changes only.

#### ORG-03 Manage my team

- **TC-ORG-03-P1** — Admin adds recruiter with posting right. Expect active membership, audit record, and permitted job creation.
- **TC-ORG-03-P2** — Billing member views own company's invoice. Expect access and no access to unrelated company.
- **TC-ORG-03-N1** — Non-poster creates a job or non-billing member reads invoice. Expect denial.
- **TC-ORG-03-N2** — Add same person twice concurrently or add inactive/unauthorized actor. Expect only one active membership and audit correctness.

#### ORG-04 Group related companies

- **TC-ORG-04-P1** — Link subsidiary to parent and inspect hierarchy report. Expect one direct parent and correct roll-up.
- **TC-ORG-04-P2** — Move subsidiary from one parent to another. Expect old link replaced without duplicate active parent.
- **TC-ORG-04-N1** — Create A→B→C then assign A beneath C. Expect cycle rejection.
- **TC-ORG-04-N2** — Assign two direct parents or make a company its own parent. Expect rejection.

### Jobs

#### JOB-01 Post a job

- **TC-JOB-01-P1 (Gap)** — Recruiter with posting rights creates and publishes a job with vacancy, valid ranges, skills, location, and work type. Expect published job and company-unique reference. Application login grants currently block this flow.
- **TC-JOB-01-P2** — Create a job with undisclosed salary and open/close dates. Expect salary displayed as “not disclosed” and job visible only in its publication window.
- **TC-JOB-01-N1** — Submit zero vacancies, max salary/experience below minimum, or repeated location/work type. Expect rejection.
- **TC-JOB-01-N2** — Reuse a company reference code or post without posting permission. Expect rejection.

#### JOB-02 Assign recruiters to a job

- **TC-JOB-02-P1** — Assign a current member of job-owning company as lead. Expect active assignment and lead displayed.
- **TC-JOB-02-P2** — Replace lead with another company recruiter. Expect only one active lead.
- **TC-JOB-02-N1** — Assign recruiter from another company. Expect rejection.
- **TC-JOB-02-N2** — Duplicate active assignment or concurrent lead assignments. Expect uniqueness and one lead preserved.

#### JOB-03 Add screening questions

- **TC-JOB-03-P1** — Attach ordered required and optional questions and submit complete answers. Expect order retained and one answer per question.
- **TC-JOB-03-P2** — Submit application with optional question unanswered. Expect allowed if all required questions answered.
- **TC-JOB-03-N1** — Duplicate question position, duplicate answer, empty required answer, or missing required answer. Expect rejection/application not accepted.
- **TC-JOB-03-N2** — Candidate answers a question for a different job. Expect denial and no cross-job answer.

#### JOB-04 Search for jobs

- **TC-JOB-04-P1 (Gap)** — Candidate searches keyword, role, city, type, and salary. Expect only published, open matches, saved filters, and result count. App read access currently blocks candidate access.
- **TC-JOB-04-P2** — Search around publish/deadline boundary with multiple filters and no matches. Expect correct open-state filtering, stable empty result, and saved search record.
- **TC-JOB-04-N1** — Closed, draft, or future-published job matches query. Expect it excluded.
- **TC-JOB-04-N2** — Attempt to edit/delete immutable search history or read another user's private history. Expect denial.

#### JOB-05 Save jobs for later

- **TC-JOB-05-P1** — Bookmark open job, gig request, and organisation. Expect each supported target saved once.
- **TC-JOB-05-P2** — Target job closes after bookmark. Expect bookmark retained and marked closed.
- **TC-JOB-05-N1** — Bookmark unsupported target or create duplicate active bookmark. Expect rejection/one record.
- **TC-JOB-05-N2** — Read or remove another user's private bookmark. Expect denial.

### Applications and hiring

#### APP-01 Apply for a job

- **TC-APP-01-P1** — Candidate applies before deadline with selected resume and cover note. Expect one Submitted application.
- **TC-APP-01-P2** — Apply to two different open jobs using different resumes. Expect one application per job and correct resume snapshot.
- **TC-APP-01-N1** — Apply after deadline or to closed job. Expect refusal.
- **TC-APP-01-N2** — Apply twice to same job or another actor applies on candidate's behalf without Super Admin authority. Expect refusal.

#### APP-02 Track or withdraw my application

- **TC-APP-02-P1** — Candidate views own application and withdraws before rejection/join. Expect status and history updated.
- **TC-APP-02-P2** — Candidate accepts an extended, unexpired offer. Expect acceptance recorded and status synchronized.
- **TC-APP-02-N1** — Candidate withdraws after joining/rejection or accepts before offer extension/after expiry. Expect denial.
- **TC-APP-02-N2** — Candidate attempts arbitrary status transition or another candidate's application. Expect denial.

#### APP-03 Move applicants through the pipeline

- **TC-APP-03-P1** — Assigned recruiter moves own-company application through valid stages with reason. Expect one status-history row per transition and actor/time/reason.
- **TC-APP-03-P2** — Two authorized recruiters update different applications concurrently. Expect each history chain ordered and intact.
- **TC-APP-03-N1** — Recruiter updates another company's application or reopens closed application. Expect rejection.
- **TC-APP-03-N2** — Recruiter changes candidate-owned resume, cover note, salary, accepts offer, or withdraws on candidate's behalf. Expect denied and immutable history preserved.

#### APP-04 Shortlist applicants

- **TC-APP-04-P1** — Recruiter ranks applications for matching job/stage. Expect rank and shortlist saved once per stage.
- **TC-APP-04-P2** — Move a candidate to a later stage. Expect legitimate new stage entry without duplicate in same stage.
- **TC-APP-04-N1** — Add application belonging to a different job or duplicate same stage. Expect rejection.
- **TC-APP-04-N2** — Unassigned recruiter or other company attempts to view/update shortlist. Expect denial.

#### APP-05 Run interviews

- **TC-APP-05-P1** — Schedule interview round with panel and valid start/end. Expect records and candidate/panel notifications.
- **TC-APP-05-P2** — Move interview time. Expect updated event and notification to all affected people, with prior audit/history retained as designed.
- **TC-APP-05-N1** — End before start, duplicate round number, score outside 0–10, or duplicate panel feedback. Expect rejection.
- **TC-APP-05-N2** — Notification provider fails. Expect interview saved once, retryable notification state, and no duplicate interview on retry.

#### APP-06 Make and revise an offer

- **TC-APP-06-P1** — Issue offer with currency and create revision. Expect unique sequential version and audit entry.
- **TC-APP-06-P2** — Candidate accepts offer before expiry. Expect acceptance and application outcome/status coherence.
- **TC-APP-06-N1** — Negative amount, missing currency, or duplicate version. Expect rejection.
- **TC-APP-06-N2** — Accept expired offer or unauthorized recruiter changes offer. Expect denial and no audit-free mutation.

#### APP-07 Record the outcome

- **TC-APP-07-P1** — Record joined outcome for accepted offer. Expect one outcome and compatible application status.
- **TC-APP-07-P2** — Record rejection with reason. Expect outcome and status consistent in reports.
- **TC-APP-07-N1** — Record second outcome for application. Expect uniqueness rejection.
- **TC-APP-07-N2** — Set outcome inconsistent with status or by unauthorized company. Expect rejection/no inconsistent report row.

### Sourcing and consultants

#### SRC-01 Search and save candidates

- **TC-SRC-01-P1 (Gap)** — Recruiter searches candidate skill, city, experience, and availability and saves to company list. Expect matching, visible candidates and company-scoped list. Current RLS blocks recruiter candidate search.
- **TC-SRC-01-P2** — Candidate hides profile or blocks searcher. Expect candidate omitted even when all skill filters match.
- **TC-SRC-01-N1** — Recruiter attempts to read candidate outside allowed visibility. Expect no data returned.
- **TC-SRC-01-N2** — Member of another company reads saved list. Expect denial.

#### SRC-02 Ask a consultant to source

- **TC-SRC-02-P1** — Company sends open consultant-eligible job with terms and target. Expect request visible only to company members and assigned consultant.
- **TC-SRC-02-P2** — Consultant reads request before expiry and acknowledges it. Expect terms preserved.
- **TC-SRC-02-N1** — Send request for job not open to consultants. Expect refusal.
- **TC-SRC-02-N2** — Other consultant/company reads request or consultant answers after expiry. Expect denial.

#### SRC-03 Answer a sourcing request

- **TC-SRC-03-P1** — Available consultant accepts current request. Expect response and timestamp saved.
- **TC-SRC-03-P2** — Consultant declines with reason. Expect decline reason and response time retained.
- **TC-SRC-03-N1** — Answer expired request. Expect refusal.
- **TC-SRC-03-N2** — Closed consultant or consultant at mandate limit receives/accepts new assignment. Expect no dispatch or acceptance.

#### SRC-04 Submit candidates to an employer

- **TC-SRC-04-P1** — Consultant submits eligible candidate with notes to open request. Expect one submission visible to employer.
- **TC-SRC-04-P2** — Submit another candidate to same request. Expect separate valid submission.
- **TC-SRC-04-N1** — Submit same candidate twice or candidate blocked consultant. Expect refusal.
- **TC-SRC-04-N2** — Submit to job closed to consultants or submitter lacks request access. Expect refusal.

#### SRC-05 Contact candidates in bulk

- **TC-SRC-05-P1** — Recruiter with sufficient credits sends eligible batch. Expect credit reservation/charge before dispatch and per-recipient sent states.
- **TC-SRC-05-P2** — Provider partially fails after dispatch. Expect recipient-specific sent/failed states and charge policy applied once.
- **TC-SRC-05-N1** — Add candidate who blocked recruiter/company. Expect exclusion and no message.
- **TC-SRC-05-N2** — Insufficient credits or repeated send request. Expect no outbound messages without charge and idempotent retry behavior.

### Gig marketplace

#### GIG-01 Offer my services

- **TC-GIG-01-P1** — Worker creates separate gig profile, service, nonnegative rate/currency, valid availability. Expect profile independent of candidate profile.
- **TC-GIG-01-P2** — Update availability interval without overlap. Expect saved schedule.
- **TC-GIG-01-N1** — Negative rate, missing currency, or end before start. Expect rejection.
- **TC-GIG-01-N2** — Create second live gig profile concurrently. Expect one live profile.

#### GIG-02 Request a gig

- **TC-GIG-02-P1** — Requester posts valid time window, budget range, pricing model, and skills. Expect request available for matching.
- **TC-GIG-02-P2** — Use equal min/max budget and start/end boundary allowed by requirements. Expect accepted if equality is valid.
- **TC-GIG-02-N1** — End before start or max budget below min. Expect rejection.
- **TC-GIG-02-N2** — Use pricing model outside fixed lookup list. Expect rejection.

#### GIG-03 Apply for a gig

- **TC-GIG-03-P1** — Worker applies once with proposed rate. Expect application readable to worker and requester only (plus Super Admin).
- **TC-GIG-03-P2** — Requester accepts or rejects application. Expect one-way decision and no counter-bid state.
- **TC-GIG-03-N1** — Worker applies again while first is live. Expect rejection.
- **TC-GIG-03-N2** — Unrelated user reads application or requester attempts counter-bid. Expect denial/no unsupported state.

#### GIG-04 Accept a worker and hand off

- **TC-GIG-04-P1** — Requester accepts worker with no overlapping assignment. Expect one assignment with external provider/reference/handoff time.
- **TC-GIG-04-P2** — External fulfilment provider is unavailable. Expect last known status retained, retryable handoff, and no duplicate assignment.
- **TC-GIG-04-N1** — Worker has overlapping assignment or application already has live assignment. Expect refusal.
- **TC-GIG-04-N2** — Invalid external response or replayed callback. Expect idempotent handling and no status regression.

#### GIG-05 See my gig earnings

- **TC-GIG-05-P1** — Worker views paid earnings. Expect gross, fee, net and currency; net does not exceed gross.
- **TC-GIG-05-P2** — Process payout callback once and view ledger reference. Expect one payout.
- **TC-GIG-05-N1** — Record net above gross. Expect rejection.
- **TC-GIG-05-N2** — Replay external payout reference or another worker reads earnings. Expect duplicate rejected and cross-worker access denied.

#### GIG-06 Rate a gig and keep lists

- **TC-GIG-06-P1** — Requester rates completed assignment 1–5 and favorites worker. Expect rating and preference.
- **TC-GIG-06-P2** — Remove favorite then blacklist worker. Expect mutually exclusive state transitioned cleanly.
- **TC-GIG-06-N1** — Rate incomplete gig, self-rate, or rate outside 1–5. Expect rejection.
- **TC-GIG-06-N2** — Rate same assignment twice or favorite and blacklist simultaneously. Expect constraint enforced.

### Licences, billing and credits

#### BIL-01 Subscribe to a plan

- **TC-BIL-01-P1** — Subscribe to plan, renew at period end, then cancel. Expect audit entries and access through paid-through date.
- **TC-BIL-01-P2** — Cancel then reinstate before paid-through date under supported policy. Expect no overlapping period and correct entitlement.
- **TC-BIL-01-N1** — Create overlapping periods for same subscription. Expect rejection.
- **TC-BIL-01-N2** — Unauthorized company member modifies subscription or expired plan grants access. Expect denial/access ended at paid-through date.

#### BIL-02 Allocate licence seats

- **TC-BIL-02-P1** — Allocate seat within valid licence dates and capacity. Expect active seat and audit event.
- **TC-BIL-02-P2** — Revoke seat and allocate it to another member. Expect seat freed and both changes audited.
- **TC-BIL-02-N1** — Allocate beyond capacity or outside validity dates. Expect rejection.
- **TC-BIL-02-N2** — Two administrators race for last seat. Expect one success and no capacity overrun.

#### BIL-03 Pay and get an invoice

- **TC-BIL-03-P1** — Complete sandbox payment. Expect one paid order, one invoice with unique number, and credits only after confirmed payment.
- **TC-BIL-03-P2** — Gateway retries success webhook. Expect idempotent response, same order/invoice, no duplicate credit.
- **TC-BIL-03-N1** — Duplicate payment reference or pending payment queried for credit. Expect no duplicate and no early credit.
- **TC-BIL-03-N2** — Inspect database, logs, and telemetry during card/bank payment. Expect no sensitive payment credentials stored or logged.

#### BIL-04 Get a refund

- **TC-BIL-04-P1** — Refund part of a settled payment. Expect positive refund and ledger adjustment in matching currency.
- **TC-BIL-04-P2** — Process multiple partial refunds whose total equals amount paid. Expect accepted total not exceeding paid amount.
- **TC-BIL-04-N1** — Refund zero/negative amount or replay gateway refund ID. Expect rejection/no duplicate.
- **TC-BIL-04-N2** — Concurrent refunds would exceed paid total. Expect serialized result with total capped at paid amount.

#### BIL-05 Spend wallet credits

- **TC-BIL-05-P1** — Recruiter with enough balance pays for posting/download/outreach. Expect balance decrease and immutable ledger/consumption record.
- **TC-BIL-05-P2** — Correct a mistaken charge using a compensating entry. Expect original ledger row unchanged and correction traceable.
- **TC-BIL-05-N1** — Spend more than balance or spend concurrently beyond balance. Expect no negative balance.
- **TC-BIL-05-N2** — Ordinary user adds credit, edits/deletes ledger, or replays payment order credit. Expect denial/one credit only.

#### BIL-06 Download a candidate's resume

- **TC-BIL-06-P1** — Authorized recruiter with credits downloads visible resume. Expect file delivery and immutable person/company/time/charge record.
- **TC-BIL-06-P2** — Retry after network timeout. Expect idempotent charge and one download event per defined policy.
- **TC-BIL-06-N1** — Insufficient balance, blocked candidate, or hidden profile. Expect no file and no unauthorized charge.
- **TC-BIL-06-N2** — Read or delete another company's download record. Expect access denied and record immutable.

### Notifications, community and support

#### COM-01 Choose my notifications

- **TC-COM-01-P1** — Enable email, disable SMS for a type. Trigger event. Expect email only.
- **TC-COM-01-P2** — Change frequency and inspect own delivery history. Expect preference applied to subsequent events.
- **TC-COM-01-N1** — Duplicate type/channel setting or attempt another user's setting. Expect uniqueness/access rule enforced.
- **TC-COM-01-N2** — Provider retries disabled-channel delivery. Expect no message sent through disabled channel.

#### COM-02 Get job alerts

- **TC-COM-02-P1** — Configure daily alert with salary and currency. Add matching jobs and run scheduler twice. Expect each matching job delivered once per cadence.
- **TC-COM-02-P2** — Change criteria and timezone near daily boundary. Expect schedule follows preference and no duplicate job.
- **TC-COM-02-N1** — Minimum salary without currency. Expect preference rejected.
- **TC-COM-02-N2** — Closed/nonmatching job or repeated scheduler retry. Expect no alert duplicate.

#### COM-03 Set my privacy

- **TC-COM-03-P1** — New user inspects default privacy then limits contact. Expect salary hidden by default and search/outreach respect settings.
- **TC-COM-03-P2** — User changes visibility and verifies effect in new recruiter search. Expect updated setting honored.
- **TC-COM-03-N1** — Recruiter contacts user who disallowed contact. Expect suppression.
- **TC-COM-03-N2** — Create second active privacy settings row or access another user's settings. Expect uniqueness/access controls.

#### COM-04 Use Talentra in my language

- **TC-COM-04-P1** — Choose language with translation. Expect translated label.
- **TC-COM-04-P2** — Choose language missing a label translation. Expect default language fallback, not internal key.
- **TC-COM-04-N1** — Insert duplicate label/language or second default language. Expect rejection.
- **TC-COM-04-N2 (Gap)** — Verify broad interface coverage. Current seeded translations cover only statuses and four labels, so full language experience is blocked.

#### COM-05 Post in the community

- **TC-COM-05-P1** — Publish moderated post, reply, and add one reaction. Expect visible post/reply/reaction.
- **TC-COM-05-P2** — Edit post within allowed policy and add a different reaction type. Expect content and unique reactions retained.
- **TC-COM-05-N1** — Moderation rejects harmful post. Expect hidden content and no public notification.
- **TC-COM-05-N2** — Same user submits same reaction twice or unauthorized user edits another post. Expect duplicate/authorization failure.

#### COM-06 Get help

- **TC-COM-06-P1** — User searches localized FAQ and opens own ticket. Expect matching FAQ and ticket tracking.
- **TC-COM-06-P2** — Support resolves ticket with summary. Expect resolved timestamp and summary.
- **TC-COM-06-N1** — User reads another user's ticket. Expect denied/no ticket data.
- **TC-COM-06-N2** — Resolve ticket without summary/time or unsupported FAQ language. Expect validation/fallback according to configured behavior.

#### COM-07 Refer a friend

- **TC-COM-07-P1** — Candidate shares unique code; referred person progresses through signup and conversion. Expect each step as an event and conversion timestamp after referral.
- **TC-COM-07-P2** — Refer multiple different people with same referrer. Expect distinct referral records/events under valid policy.
- **TC-COM-07-N1** — Reuse referral code for another owner or duplicate code. Expect rejection.
- **TC-COM-07-N2** — Set conversion before referral date or replay conversion event. Expect rejection/idempotent single event.

### Administration, audit and reporting

#### ADM-01 Review the audit trail

- **TC-ADM-01-P1** — Super Admin reviews audit after wallet change. Expect actor, timestamp, target, action, and redacted before/after details.
- **TC-ADM-01-P2** — Ordinary user reviews own actions. Expect own records only.
- **TC-ADM-01-N1** — Attempt to edit/delete audit row. Expect immutable denial.
- **TC-ADM-01-N2** — User queries another user's audit rows or sensitive secrets in audit payload. Expect access denied and sensitive values redacted.

#### ADM-02 Maintain reference data

- **TC-ADM-02-P1** — Add skill and deactivate unused lookup. Expect skill usable and old value retained inactive.
- **TC-ADM-02-P2** — Existing records reference a value that is deactivated. Expect history remains readable while new selection is blocked.
- **TC-ADM-02-N1** — Add duplicate skill differing only by case or duplicate code in same list. Expect rejection.
- **TC-ADM-02-N2** — Delete a referenced lookup or modify without admin permission. Expect denial/referential integrity preserved.

#### ADM-03 Track the hiring funnel

- **TC-ADM-03-P1** — Employer opens funnel report after refresh. Expect own figures and last-refresh time.
- **TC-ADM-03-P2** — Refresh analytics after known application/interview/offer/join sequence. Expect counts and time-to-hire reflect fixture data.
- **TC-ADM-03-N1** — Employer requests another company's report. Expect no figures.
- **TC-ADM-03-N2** — Refresh is stale or fails. Expect last successful timestamp retained and failure observable; no partial report treated as current.

#### ADM-04 Track revenue

- **TC-ADM-04-P1** — Report paid orders in two currencies and transaction types. Expect separate currency/type totals and one count per order.
- **TC-ADM-04-P2** — Refresh after refund and payment event. Expect transaction classification consistent with reporting rules.
- **TC-ADM-04-N1** — Duplicate payment event is ingested. Expect one order counted.
- **TC-ADM-04-N2** — Attempt to add currencies together or include pending order as paid revenue. Expect separate/filtered totals.

#### ADM-05 Run data retention

- **TC-ADM-05-P1** — Run retention with candidate inactive exactly 24 months. Expect notice and 30-day grace schedule according to boundary policy.
- **TC-ADM-05-P2** — Run retention with old notifications/error logs and several candidates. Expect eligible records removed and noneligible data retained.
- **TC-ADM-05-N1** — One candidate erasure fails. Expect error logged and remaining candidates processed.
- **TC-ADM-05-N2 (Gap)** — Verify scheduled unattended execution and notification delivery. The function exists but scheduler is not registered.

#### ADM-06 Place campus students

- **TC-ADM-06-P1 (Gap)** — Placement officer views consenting students from their institute, grouped by batch. Expect only permitted application/interview/join data.
- **TC-ADM-06-P2 (Gap)** — Student withdraws campus consent. Expect visibility removed from subsequent officer views.
- **TC-ADM-06-N1 (Gap)** — Officer views nonconsenting or other-institute student. Expect no personal or application data.
- **TC-ADM-06-N2 (Gap)** — Officer attempts access without mapping/role or student consent changes concurrently. Expect denial at request time. Mapping, consent, and access policy are not implemented per source gap.

## Realistic cross-story and operational scenarios

- **Peak job launch** — Many candidates search and apply at the closing deadline while recruiters update pipeline. Verify deadline boundary, no duplicate live application, fair session limits, and consistent history.
- **Webhook replay and outage** — Payment gateway sends duplicate/out-of-order callbacks while service restarts. Verify idempotent payment, invoice, refund, credit, and no payment data leakage.
- **Tenant boundary** — Recruiter belonging to two companies switches organisation context and reads jobs, applicants, billing, shortlist, and reports. Verify each request scopes to the active organisation and permissions.
- **Privacy race** — Candidate blocks recruiter or withdraws consent while search/outreach is being assembled. Verify the final send decision checks current privacy/block state and does not leak profile data.
- **Concurrent capacity** — Two admins allocate last licence seat, two recruiters claim lead role, two workers take overlapping gigs, or two purchases spend last wallet credits. Verify constraints hold under concurrent transactions.
- **Notification resilience** — Email/SMS provider times out after accepting a request. Retry and inspect delivery IDs, preferences, and user-visible messages for duplicate prevention.
- **Timezone and daylight saving** — Schedule interview, job closing, alert cadence, and subscription renewal in supported zones around date transitions. Verify stored UTC instants and local display/boundary behavior.
- **Retention resilience** — Run retention twice, including a failed record and a retry. Verify idempotence, audit retention, invoices/ledger retention, and no repeated user notification.
- **Partial object-storage failure** — Resume upload succeeds at metadata validation but object upload fails, and the reverse. Verify cleanup/no orphan exposure and safe retry.
- **Load and slow dependency** — Exercise realistic concurrent search, profile reads, and report refresh while external providers slow down. Verify bounded latency, retry safety, and no stale access-control decisions.

## Execution and acceptance tracking

The listed results are expected outcomes derived from the requirements. They are not test evidence. Record each run as **Pass**, **Fail**, **Blocked**, or **Not run**, with environment/build, fixture IDs, timestamp, and evidence. Mark a case **Blocked** when a source gap prevents the behavior, rather than treating it as passed.

Before production release, execute all Must cases and applicable Should cases in staging, then rerun security, tenant-isolation, concurrency, payment sandbox, backup/restore, and retention checks after relevant changes. Resolve the documented gaps or obtain explicit product acceptance for deferred behavior.
