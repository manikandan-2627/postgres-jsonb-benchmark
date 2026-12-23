\set ON_ERROR_STOP on

DROP TABLE IF EXISTS new_batch, write_results;
SELECT setseed(0.7);
CREATE TABLE new_batch AS
SELECT CASE WHEN random() < 0.05 THEN 1 ELSE 2 + floor(random()*499)::int END AS tenant_id,
       timestamptz '2027-01-01 00:00:00+00' + random() * interval '1 day' AS created_at,
       make_props() AS props
FROM generate_series(1, 100000);

CREATE TABLE write_results (setup text, run int, ms numeric);

CREATE OR REPLACE FUNCTION time_write(p_setup text, p_sql text, p_undo text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE t0 timestamptz; i int;
BEGIN
  FOR i IN 1..5 LOOP
    t0 := clock_timestamp();
    EXECUTE p_sql;
    INSERT INTO write_results VALUES (p_setup, i, round(extract(epoch FROM clock_timestamp() - t0)::numeric * 1000, 2));
    EXECUTE p_undo;
  END LOOP;
END $$;

SELECT time_write('1 raw jsonb', $q$INSERT INTO events_raw (tenant_id, created_at, props) SELECT tenant_id, created_at, props FROM new_batch$q$, $q$DELETE FROM events_raw WHERE created_at >= '2027-01-01'$q$);
SELECT time_write('2 expression index', $q$INSERT INTO events_expr (tenant_id, created_at, props) SELECT tenant_id, created_at, props FROM new_batch$q$, $q$DELETE FROM events_expr WHERE created_at >= '2027-01-01'$q$);
SELECT time_write('3 generated columns', $q$INSERT INTO events_gen (tenant_id, created_at, props) SELECT tenant_id, created_at, props FROM new_batch$q$, $q$DELETE FROM events_gen WHERE created_at >= '2027-01-01'$q$);
SELECT time_write('4 real columns', $q$INSERT INTO events_cols (tenant_id, created_at, plan, amount, props) SELECT tenant_id, created_at, props->>'plan', (props->>'amount')::numeric, props - 'plan' - 'amount' FROM new_batch$q$, $q$DELETE FROM events_cols WHERE created_at >= '2027-01-01'$q$);

SELECT setup, percentile_cont(0.5) WITHIN GROUP (ORDER BY ms) AS median_insert_100k_ms FROM write_results GROUP BY 1 ORDER BY 1;

\timing on
REFRESH MATERIALIZED VIEW CONCURRENTLY daily_rollup;
REFRESH MATERIALIZED VIEW CONCURRENTLY daily_rollup;
REFRESH MATERIALIZED VIEW daily_rollup;
\timing off

SELECT 'tenant 1 rows in 90d' AS what, count(*) FROM events_cols WHERE tenant_id = 1 AND created_at >= '2026-10-03'
UNION ALL SELECT 'all rows in 90d', count(*) FROM events_cols WHERE created_at >= '2026-10-03'
UNION ALL SELECT 'total rows', count(*) FROM events_cols
UNION ALL SELECT 'avg props bytes', avg(pg_column_size(props))::int FROM events_raw;
