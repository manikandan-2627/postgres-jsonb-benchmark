\set ON_ERROR_STOP on
EXPLAIN (ANALYZE, BUFFERS) SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE created_at >= '2026-10-03' GROUP BY 1;
EXPLAIN (ANALYZE, BUFFERS) SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_expr WHERE created_at >= '2026-10-03' GROUP BY 1;
EXPLAIN (ANALYZE, BUFFERS) SELECT plan, count(*), sum(amount) FROM events_gen WHERE created_at >= '2026-10-03' GROUP BY 1;
EXPLAIN (ANALYZE, BUFFERS) SELECT plan, sum(events), sum(amount) FROM daily_rollup WHERE day >= '2026-10-03' GROUP BY 1;
