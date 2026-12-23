\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION bench(p_setup text, p_query text, p_sql text, p_runs int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE t0 timestamptz; i int;
BEGIN
  EXECUTE p_sql;
  EXECUTE p_sql;
  FOR i IN 1..p_runs LOOP
    t0 := clock_timestamp();
    EXECUTE p_sql;
    INSERT INTO bench_results VALUES (p_setup, p_query, i, round(extract(epoch FROM clock_timestamp() - t0)::numeric * 1000, 2));
  END LOOP;
END $$;

TRUNCATE bench_results;

SELECT bench('1 raw jsonb', 'tenant 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE tenant_id = 1 AND created_at >= '2026-10-03' GROUP BY 1$q$, 7);
SELECT bench('2 expression index', 'tenant 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_expr WHERE tenant_id = 1 AND created_at >= '2026-10-03' GROUP BY 1$q$, 7);
SELECT bench('3 generated columns', 'tenant 90d', $q$SELECT plan, count(*), sum(amount) FROM events_gen WHERE tenant_id = 1 AND created_at >= '2026-10-03' GROUP BY 1$q$, 7);
SELECT bench('4 real columns', 'tenant 90d', $q$SELECT plan, count(*), sum(amount) FROM events_cols WHERE tenant_id = 1 AND created_at >= '2026-10-03' GROUP BY 1$q$, 7);
SELECT bench('5 daily rollup', 'tenant 90d', $q$SELECT plan, sum(events), sum(amount) FROM daily_rollup WHERE tenant_id = 1 AND day >= '2026-10-03' GROUP BY 1$q$, 7);

SELECT bench('1 raw jsonb', 'all tenants 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE created_at >= '2026-10-03' GROUP BY 1$q$, 5);
SELECT bench('2 expression index', 'all tenants 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_expr WHERE created_at >= '2026-10-03' GROUP BY 1$q$, 5);
SELECT bench('3 generated columns', 'all tenants 90d', $q$SELECT plan, count(*), sum(amount) FROM events_gen WHERE created_at >= '2026-10-03' GROUP BY 1$q$, 5);
SELECT bench('4 real columns', 'all tenants 90d', $q$SELECT plan, count(*), sum(amount) FROM events_cols WHERE created_at >= '2026-10-03' GROUP BY 1$q$, 5);
SELECT bench('5 daily rollup', 'all tenants 90d', $q$SELECT plan, sum(events), sum(amount) FROM daily_rollup WHERE day >= '2026-10-03' GROUP BY 1$q$, 5);

SELECT setup, query, count(*) AS runs,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) AS median_ms,
       min(ms) AS min_ms, max(ms) AS max_ms
FROM bench_results GROUP BY 1, 2 ORDER BY 2 DESC, 1;

SELECT relname, pg_size_pretty(pg_total_relation_size(oid)) AS total, pg_total_relation_size(oid) AS bytes
FROM pg_class WHERE relname IN ('events_raw','events_expr','events_gen','events_cols','daily_rollup') ORDER BY relname;
