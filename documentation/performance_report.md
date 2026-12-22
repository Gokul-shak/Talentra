# Talentra Performance and Scale Validation

- Interactive matrix: [Performance Dashboard](performance_dashboard.html)
- **Last verified:** 2026-12-21
- **Database:** PostgreSQL 19.0, Windows x86_64
- **Host memory:** 15.8 GiB
- **PostgreSQL settings:** `shared_buffers = 128MB`, `work_mem = 4MB`

## 10M synthetic candidate load

The database contains 10,000,000 synthetic user accounts and 10,000,000 candidate
profiles. Candidate skills contain 29,913,042 rows across 23 synthetic skills.
Before adding the hiring workload, the database occupied approximately 10 GB.
Data is generated locally by
`scripts/generate_synthetic_data.py`; it is not sourced from real people.

The final resumed load from approximately 2.9M to 10M users took 1,171.8 seconds.
The generator is resumable and commits each batch. This is a database load test,
not a 10-million-concurrent-session or application-throughput test.

## 100K jobs / 5M applications

The hiring loader created 100,000 job postings, 100,000 recruiter assignments,
and 5,000,000 applications across 1,000 synthetic organizations in 703.1
seconds. The combined database occupies approximately 11 GB. Exact row counts,
foreign-key integrity, and the schema, reporting, and RLS verification scripts
passed. This workload is synthetic and was run on the local PostgreSQL 19 test
database.

## Candidate-only baseline benchmark

The candidate-only baseline was run for 100 iterations per query after
`ANALYZE` and creation of `idx_cand_skill_skill_candidate`. It predates the
100K/5M hiring load and is retained for comparison.

| Query | p50 (ms) | p95 (ms) | p99 (ms) | Mean (ms) |
|---|---:|---:|---:|---:|
| Candidate primary-key lookup | 0.102 | 0.163 | 0.182 | 0.119 |
| Count active candidates | 242.088 | 278.712 | 290.461 | 246.952 |
| Aggregate candidates by skill | 2170.048 | 2238.816 | 2265.280 | 2174.111 |
| Candidate profile with skills | 0.321 | 0.545 | 0.661 | 0.360 |

## Full 10M / 100K / 5M benchmark

After loading the hiring data and running `ANALYZE`, the validator ran 100
sequential iterations per query from one client:

| Query | p50 (ms) | p95 (ms) | p99 (ms) | Mean (ms) |
|---|---:|---:|---:|---:|
| Candidate primary-key lookup | 0.521 | 0.910 | 1.073 | 0.564 |
| Count active candidates | 884.335 | 922.769 | 944.971 | 886.956 |
| Aggregate candidates by skill | 7215.469 | 7664.389 | 8638.121 | 7233.410 |
| Candidate profile with skills | 1.713 | 2.317 | 2.572 | 2.233 |
| Count job postings | 23.302 | 32.238 | 36.687 | 25.014 |
| Count applications | 694.886 | 767.854 | 847.332 | 712.777 |
| Count organizations | 0.918 | 1.501 | 2.004 | 1.238 |
| Recent audit volume | 0.446 | 0.760 | 0.879 | 0.681 |
| Count wallets | 0.407 | 0.647 | 0.779 | 0.484 |
| Monthly hiring funnel | 0.378 | 0.625 | 0.828 | 0.432 |
| Partition health | 0.506 | 0.731 | 0.938 | 0.553 |
| Database size | 497.176 | 577.966 | 587.364 | 496.072 |

Candidate-skill aggregation is the main measured bottleneck (p95 7.66 s);
active-candidate and application counts are also relatively expensive. The
candidate-only baseline was faster, so these query paths need review against a
production latency target before production sizing. These single-client
timings are not a concurrent load test.

An exploratory, session-only parallelism check of the exact candidate-skill
aggregate measured 8.39 s with 2 workers, 4.86 s with 4, and 3.55 s with 6.
Requesting 8 workers still launched only 6. These are single warm-cache
`EXPLAIN ANALYZE` runs, not comparable to the 100-iteration benchmark and not a
production latency guarantee. No persistent PostgreSQL setting was changed.
Higher per-query parallelism may reduce concurrent throughput, so validate
under representative concurrency before changing production settings.

A bounded four-client test then ran this read-only aggregate three times per
client at each setting. With 12 observations per setting, the default 2-worker
setting had a 7.18 s median and 11.88 s p95; settings of 4 and 6 workers had
medians of 9.79 s and 9.38 s, respectively, and p95 values of 12.49 s and
12.76 s. The full batches took 35.3 s, 37.4 s, and 37.4 s. With only 12
observations, p95 is effectively the maximum. This small database-only test
does not represent application traffic or establish an SLA, but provides no
basis for increasing the current parallel-worker setting.

For local regression checks, use a provisional budget of p95 <=13 s for this
read-only candidate-skill aggregate at four concurrent clients. All three
tested worker settings met that budget (p95 11.88 s, 12.49 s, and 12.76 s).
This smoke-test threshold is specific to the synthetic workload and local
machine; it is not a user-facing or production SLA.

The audit and wallet tables had no representative synthetic volume, and the
monthly funnel materialized view was not refreshed after the hiring load; those
three query timings should not be treated as workload benchmarks.

## Laptop-scale baseline and full-scale projection

Measured on 2026-12-22 on a separate local PostgreSQL 19 server with default settings, one
client and a warm cache, on data from the current generators: 1,000,000 candidates (2%
duplicates, multilingual names), 100,000 jobs and 5,000,000 applications. The projection to
10M candidates, 1M jobs and 100M applications fits `latency = a * rows^k` over three sizes
(5%, 20% and 100% of the laptop dataset) with `scripts/extrapolation_report.py`.

| Query | p50 (ms) | p95 (ms) | p99 (ms) | Growth k | R² | Projected p95 (ms) |
|---|---:|---:|---:|---:|---:|---:|
| Q01_candidate_profile_with_skills | 0.34 | 0.83 | 0.94 | 0.02 | 0.03 | 0.87 |
| Q02_candidate_search_by_skill | 170.48 | 235.15 | 419.87 | 1.27 | 0.91 | 4,386.02 |
| Q03_job_search_by_role_and_salary | 4.05 | 6.29 | 7.21 | 0.84 | 0.97 | 43.21 |
| Q04_job_title_keyword_search | 2.70 | 16.64 | 29.09 | 0.55 | 0.97 | 58.79 |
| Q05_candidate_application_feed | 0.45 | 0.97 | 1.15 | -0.03 | 0.41 | 0.97 |
| Q06_applicants_for_job | 0.83 | 1.45 | 1.91 | 0.06 | 0.03 | 1.75 |
| Q07_recruiter_pipeline_by_organisation | 1.13 | 1.67 | 1.93 | -0.07 | 0.96 | 1.67 |
| Q08_skill_supply_aggregate | 187.43 | 260.08 | 474.62 | 0.93 | 0.89 | 2,213.59 |
| Q09_platform_application_funnel | 302.42 | 422.72 | 422.97 | 0.50 | 1.00 | 1,884.71 |
| Q10_change_application_status | 1.18 | 1.73 | 2.37 | 0.30 | 0.95 | 4.28 |

**First to degrade:** Q09, the platform-wide application funnel. It reads every application, so
it passes a 500 ms p95 at about 1.4 times the laptop data. Use the
`mv_monthly_hiring_funnel` materialised view for it. Q02, candidate search by skill, passes
500 ms at about 1.8 times and has the highest projected latency (4.4 s), because it must read
and sort every candidate with a common skill.

Treat projections as lower bounds: they assume the same plans and cache hit rate, but the
full dataset will not fit in memory. A low R² with k near 0 means latency did not depend on size.

### Reload of the main local database

On 2026-12-22 the main local database was rebuilt with the current schema and generators:
1,000,000 candidates, 3,000,000 candidate skills, 100,000 jobs and 5,000,000 applications, plus
the demo data (2,545 MB). It holds 20,000 intended duplicate profiles and names in five
scripts or languages. The hiring generator was corrected first: applications now always follow their
job's publication, so they span 90 days instead of 365. The baseline table above was measured
before that correction.

The ten queries, rerun on the corrected data, stay close to the baseline:

| Query | p50 (ms) | p95 (ms) | p99 (ms) |
|---|---:|---:|---:|
| Q01_candidate_profile_with_skills | 0.53 | 0.97 | 1.15 |
| Q02_candidate_search_by_skill | 177.00 | 283.87 | 347.30 |
| Q03_job_search_by_role_and_salary | 3.67 | 5.62 | 6.70 |
| Q04_job_title_keyword_search | 2.65 | 22.08 | 53.65 |
| Q05_candidate_application_feed | 0.47 | 0.84 | 1.01 |
| Q06_applicants_for_job | 0.31 | 0.51 | 1.01 |
| Q07_recruiter_pipeline_by_organisation | 1.11 | 1.98 | 2.18 |
| Q08_skill_supply_aggregate | 182.26 | 277.61 | 292.56 |
| Q09_platform_application_funnel | 305.20 | 445.04 | 475.80 |
| Q10_change_application_status | 0.51 | 1.25 | 1.52 |

The full-scale projection was not remeasured on the corrected data.

## Index justification

One index per module (docket B71 to B73), measured by `scripts/index_justification.py`: 30 runs
with the index, then 30 without it. Tables smaller than the row count shown were filled with
generated rows that were rolled back afterwards.

| Module | Index | Why | Rows | Size (MB) | p95 with (ms) | p95 without (ms) | Buffers with / without |
|---|---|---|---:|---:|---:|---:|---:|
| `master_data` | `idx_city_name_trgm` | City autocomplete matches any part of a name | 200,000 | 22.0 | 1.599 | 68.211 | 240 / 2,667 |
| `profile` | `idx_prof_view_cand_time` | "Who viewed my profile", newest first | 500,000 | 38.5 | 0.286 | 64.293 | 23 / 5,762 |
| `jobs_applications` | `idx_application_cand_time` | A candidate's application list, on every visit | 5,000,000 | 200.0 | 0.439 | 496.871 | 12 / 86,213 |
| `administration` | `idx_audit_log_target` | Audit history of one record | 500,000 | 14.0 | 0.183 | 75.831 | 13 / 6,743 |
| `organisation` | `idx_org_member_user_id` | Which organisations a user acts for: checked by access policies | 300,000 | 13.3 | 0.138 | 72.76 | 4 / 4,014 |
| `gig_marketplace` | `idx_gig_req_status_win` | Open gigs by start time | 300,000 | 15.5 | 0.273 | 73.37 | 6 / 5,441 |
| `licences` | `idx_user_session_active_user` | Active-session count at every login | 500,000 | 9.7 | 0.202 | 5.279 | 8 / 1,364 |
| `sourcing` | `idx_outreach_rec_cand` | Has this candidate already been contacted? | 500,000 | 12.0 | 0.186 | 69.034 | 13 / 5,682 |
| `subscriptions` | `idx_wallet_ledger_wallet_time` | Wallet statement, newest first | 500,000 | 31.7 | 0.219 | 61.829 | 23 / 6,173 |
| `notifications` | `idx_notif_deliv_user_unread` | Unread notifications, on every page | 1,000,000 | 42.1 | 0.122 | 204.562 | 23 / 46,558 |
| `analytics` | `idx_fact_app_pipe_org` | Hiring funnel for one organisation | 500,000 | 10.3 | 0.783 | 68.168 | 503 / 7,771 |

## Partitioning

Same run, comparing each live table with its partitioned companion:

| Operation | Plain table | Partitioned |
|---|---:|---:|
| Applicants for one job, p95 (32 hash partitions by job) | 0.189 ms | 0.143 ms |
| One candidate's applications, p95 (must check all 32) | 0.162 ms | 1.712 ms |
| Remove one month of notifications (92,678 rows) | 1,628.1 ms | 20.5 ms |

Partitioning pays off for notifications and not for applications at this size. The cut-over
decisions are in [rule_compliance_table.md](rule_compliance_table.md#partition-cut-over).

## How to reproduce

```powershell
# Configure libpq credentials locally; do not put passwords in the repository.
python scripts\generate_synthetic_data.py --users 10000000 --batch-size 100000
python scripts\generate_synthetic_hiring_data.py --jobs 100000 --applications 5000000 --organisations 1000 --batch-size 100000
python scripts\performance_validation.py
python scripts\index_justification.py --confirm-dev-database
```

The generator resumes based on the highest existing synthetic account number.
Use `--reset` only when intentionally clearing this generator's synthetic
accounts and associated candidate profiles/skills.

## Limits and next validation

- The load validates 10M stored users/candidates; it does not prove a specific
  10M-user production SLA or support for 10M concurrent users.
- Only the bounded four-client, read-only aggregate check above was performed.
  Representative mixed-workload, connection-pool, sustained-write, failover,
  and multi-region tests remain outstanding.
- The 100K-job/5M-application workload is loaded and measured sequentially;
  concurrent capacity and sustained write performance remain untested.
- Audit/wallet volume and a refreshed analytics funnel need representative
  workload data before those query paths can be evaluated.
- Production sizing must use representative hardware, PostgreSQL settings,
  application traffic, and a defined latency/concurrency target.
