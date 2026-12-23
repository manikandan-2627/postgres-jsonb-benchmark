CREATE STATISTICS IF NOT EXISTS events_raw_plan_stats ON (props->>'plan') FROM events_raw;
ANALYZE events_raw;
DELETE FROM bench_results WHERE setup LIKE '0%' OR setup LIKE '1b%';
SELECT bench('1b raw jsonb + CREATE STATISTICS', 'all tenants 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE created_at >= '2026-10-03' GROUP BY 1$q$, 5);
SELECT bench('1b raw jsonb + CREATE STATISTICS', 'tenant 90d', $q$SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE tenant_id = 1 AND created_at >= '2026-10-03' GROUP BY 1$q$, 7);
SELECT setup, query, percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) AS median_ms, min(ms), max(ms) FROM bench_results WHERE setup LIKE '1b%' GROUP BY 1,2;
EXPLAIN SELECT props->>'plan', count(*), sum((props->>'amount')::numeric) FROM events_raw WHERE created_at >= '2026-10-03' GROUP BY 1;
