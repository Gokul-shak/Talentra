# Talentra — Coverage Gap Register

What the schema or the seeded data does not cover, and what was decided. Measured results are in
[seed_validation_report.md](seed_validation_report.md).

## Domains the schema does not cover

| Gap | Source | Decision |
|---|---|---|
| Identity verification of individuals | Docket Section 6 | Not modelled; only organisations are verified. Needs team confirmation |
| Social share events | Docket Section 6 | Not modelled. Needs team confirmation |
| Legacy source keys | Docket Section 6 | To be added with the migration, which is a separate requirement. Needs team confirmation |
| Company reviews and salary benchmarks | Docket Tier 3 | Optional; not modelled |
| Learned job recommendations, social graph, resume parsing by AI | [Competitive benchmark](competitive_benchmark.md) | Roadmap; the docket does not require them |

## Access and speed limits

| Limit | Effect | Next step |
|---|---|---|
| `talentra_app` cannot read `job_posting`, and candidate rows are visible only to the candidate and `SUPER_ADMIN` | Recruiters cannot search candidates or open jobs through the application login | Add grants and policies |
| Benchmarks run as the administrator, who bypasses row-level security | Single checks with the rules on took 0.06 ms (a candidate's applications) and 1.7 ms (applicants for a job); the full set was not measured | Benchmark as `talentra_app` |
| A query on `application` with no filter checks the rules on all 5 million rows | It takes tens of seconds | Always filter by candidate or job |

## Limits of the seeded data

| Limit | Why | Effect |
|---|---|---|
| The 5,000,000 generated applications have a current status but no status history | History would add many millions of rows without testing another rule | Funnel timing is only meaningful for the 120 demo applications, which have full history |
| Interviews, offers, outcomes, education and experience exist only for demo records | The scale data targets search and pipeline queries | Queries on those tables are proven correct, not fast; [index measurements](performance_report.md#index-justification) use generated rows |
| Translations cover application statuses and four interface labels | Enough to prove translation and fallback | Every other label falls back to English |

## Defects found by the validation

| Defect | Action |
|---|---|
| Most generated applications were dated before their job was published, and some changed status before they were made | Fixed in `scripts/generate_synthetic_hiring_data.py` on 2026-12-22; data reloaded |
| 32 tables, including qualifications and translations, had no rows | Fixed with `seed_data/03_seed_details.sql` |
| The nine views in the `monitoring` schema have no `v_` prefix | Accepted deviation, recorded in [rule_compliance_table.md](rule_compliance_table.md): the schema name already sets them apart |
