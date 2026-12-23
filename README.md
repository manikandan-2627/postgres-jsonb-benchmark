# Postgres JSONB GROUP BY benchmark

Scripts for the post "Postgres JSONB Is Fast to Write and Slow to Count. We Benchmarked 4 Fixes".

The test asks one dashboard question five ways: revenue by plan for the last 90 days, for one tenant and for all tenants.

| Setup | Table |
| --- | --- |
| 1 raw JSONB | `events_raw`, `props->>'plan'` read at query time |
| 1b raw JSONB + `CREATE STATISTICS` | `events_raw` with expression statistics on `props->>'plan'` |
| 2 expression index | `events_expr`, covering index on the JSONB expressions |
| 3 generated columns | `events_gen`, `STORED` generated `plan` and `amount` |
| 4 real columns | `events_cols`, `plan` and `amount` as normal columns |
| 5 daily rollup | `daily_rollup`, a materialized view per tenant, day and plan |

## Run it on GitHub (free)

1. Fork this repo.
2. Open **Actions**, select **benchmark**, then **Run workflow**.
3. Enter the row count (default 10,000,000).
4. Download the `results-<rows>` artifact when the run ends.

The workflow uses the standard `ubuntu-24.04` runner. It frees disk space first, because 10M rows in all setups need about 20 GB.

## Run it on your machine

You need Docker and bash.

```bash
ROWS=1000000 SHARED_BUFFERS=256MB EFFECTIVE_CACHE_SIZE=1GB ./run.sh
```

Results go to `results/run/`. Local defaults: `shared_buffers` 4GB, `effective_cache_size` 12GB. On GitHub they are set to 25% and 75% of the runner RAM. `work_mem` stays at the Postgres default (4MB).

## What each file does

| File | Does |
| --- | --- |
| `sql/01_setup.sql` | Loads the rows in 4 chunks and builds all setups |
| `sql/02_bench.sql` | 2 warm-up runs, then the median of 7 (tenant) or 5 (all tenants) runs, plus table sizes |
| `sql/03_explain.sql` | `EXPLAIN (ANALYZE, BUFFERS)` of the all-tenants query per setup |
| `sql/04_create_statistics.sql` | Adds `CREATE STATISTICS` on raw JSONB and times it again |
| `sql/05_write.sql` | Inserts 100k rows 5 times per setup, then times rollup refreshes |

`results/github-4cpu-10m/` holds the run used in the post: 10M rows on the standard `ubuntu-24.04` runner (4 CPUs, 16 GB RAM), Actions run 51259659917.

`results/laptop-1m/` holds the first trial run: 1M rows, Docker limited to 4 CPUs and 1.5 GB RAM.
