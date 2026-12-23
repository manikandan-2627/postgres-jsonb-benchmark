\set ON_ERROR_STOP on
\timing on

DROP TABLE IF EXISTS events_raw, events_expr, events_gen, events_cols, bench_results CASCADE;
DROP MATERIALIZED VIEW IF EXISTS daily_rollup;

SELECT setseed(0.42);

CREATE TABLE events_raw (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id int NOT NULL,
  created_at timestamptz NOT NULL,
  props jsonb NOT NULL
);

CREATE OR REPLACE FUNCTION make_props() RETURNS jsonb LANGUAGE sql VOLATILE AS $$
  SELECT jsonb_build_object(
    'event_name', (ARRAY['page_view','signup','login','invite_sent','report_run','export','upgrade_click','search','comment','share','api_call','settings_change','checkout','file_upload','logout','onboarding_step','integration_added','alert_created','dashboard_view','feedback'])[1 + floor(random()*20)::int],
    'plan', (ARRAY['free','free','free','pro','pro','business','enterprise'])[1 + floor(random()*7)::int],
    'amount', round((random()*500)::numeric, 2),
    'country', (ARRAY['US','IN','DE','GB','FR','BR','CA','AU','JP','NL','ES','IT','SE','SG','MX'])[1 + floor(random()*15)::int],
    'device', (ARRAY['desktop','desktop','mobile','tablet'])[1 + floor(random()*4)::int],
    'browser', (ARRAY['chrome','safari','firefox','edge'])[1 + floor(random()*4)::int],
    'app_version', '4.' || floor(random()*20)::int || '.' || floor(random()*10)::int,
    'session_id', md5(random()::text),
    'duration_ms', floor(random()*30000)::int,
    'is_trial', random() < 0.2,
    'utm', jsonb_build_object('source', (ARRAY['google','linkedin','newsletter','direct','partner'])[1 + floor(random()*5)::int], 'campaign', 'q' || (1 + floor(random()*4)::int)),
    'feature_flags', jsonb_build_array('new_nav', 'beta_ai', 'dark_mode')
  )
$$;

INSERT INTO events_raw (tenant_id, created_at, props)
SELECT CASE WHEN random() < 0.05 THEN 1 ELSE 2 + floor(random()*499)::int END,
       timestamptz '2026-01-01 00:00:00+00' + random() * interval '365 days',
       make_props()
FROM generate_series(1, :chunk);
CHECKPOINT;
INSERT INTO events_raw (tenant_id, created_at, props)
SELECT CASE WHEN random() < 0.05 THEN 1 ELSE 2 + floor(random()*499)::int END,
       timestamptz '2026-01-01 00:00:00+00' + random() * interval '365 days',
       make_props()
FROM generate_series(1, :chunk);
CHECKPOINT;
INSERT INTO events_raw (tenant_id, created_at, props)
SELECT CASE WHEN random() < 0.05 THEN 1 ELSE 2 + floor(random()*499)::int END,
       timestamptz '2026-01-01 00:00:00+00' + random() * interval '365 days',
       make_props()
FROM generate_series(1, :chunk);
CHECKPOINT;
INSERT INTO events_raw (tenant_id, created_at, props)
SELECT CASE WHEN random() < 0.05 THEN 1 ELSE 2 + floor(random()*499)::int END,
       timestamptz '2026-01-01 00:00:00+00' + random() * interval '365 days',
       make_props()
FROM generate_series(1, :chunk);

CREATE INDEX ON events_raw (tenant_id, created_at);

CREATE TABLE events_expr (LIKE events_raw INCLUDING ALL);
INSERT INTO events_expr (tenant_id, created_at, props) SELECT tenant_id, created_at, props FROM events_raw ORDER BY id;
CREATE INDEX events_expr_cover ON events_expr (tenant_id, created_at, (props->>'plan'), ((props->>'amount')::numeric));

CREATE TABLE events_gen (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id int NOT NULL,
  created_at timestamptz NOT NULL,
  props jsonb NOT NULL,
  plan text GENERATED ALWAYS AS (props->>'plan') STORED,
  amount numeric GENERATED ALWAYS AS ((props->>'amount')::numeric) STORED
);
INSERT INTO events_gen (tenant_id, created_at, props) SELECT tenant_id, created_at, props FROM events_raw ORDER BY id;
CREATE INDEX events_gen_cover ON events_gen (tenant_id, created_at) INCLUDE (plan, amount);

CREATE TABLE events_cols (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id int NOT NULL,
  created_at timestamptz NOT NULL,
  plan text NOT NULL,
  amount numeric NOT NULL,
  props jsonb NOT NULL
);
INSERT INTO events_cols (tenant_id, created_at, plan, amount, props)
SELECT tenant_id, created_at, props->>'plan', (props->>'amount')::numeric, props - 'plan' - 'amount' FROM events_raw ORDER BY id;
CREATE INDEX events_cols_cover ON events_cols (tenant_id, created_at) INCLUDE (plan, amount);

CREATE MATERIALIZED VIEW daily_rollup AS
SELECT tenant_id, (created_at AT TIME ZONE 'UTC')::date AS day, plan, count(*) AS events, sum(amount) AS amount
FROM events_cols GROUP BY 1, 2, 3;
CREATE UNIQUE INDEX ON daily_rollup (tenant_id, day, plan);

VACUUM ANALYZE events_raw;
VACUUM ANALYZE events_expr;
VACUUM ANALYZE events_gen;
VACUUM ANALYZE events_cols;
VACUUM ANALYZE daily_rollup;

CREATE TABLE bench_results (setup text, query text, run int, ms numeric);
