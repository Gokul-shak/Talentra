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

## How to reproduce

```powershell
# Configure libpq credentials locally; do not put passwords in the repository.
python scripts\generate_synthetic_data.py --users 10000000 --batch-size 100000
python scripts\generate_synthetic_hiring_data.py --jobs 100000 --applications 5000000 --organisations 1000 --batch-size 100000
python scripts\performance_validation.py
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
