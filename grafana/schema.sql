-- Run once in a disposable, empty PostgreSQL database or expose equivalent read-only views.

BEGIN;

CREATE SCHEMA devops;

CREATE TABLE devops.cto (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Attainment · 30d (percent)
  , kpi_2 double precision  -- Budget left · 30d (percent)
  , kpi_3 double precision  -- Burn rate · 1h (suffix:×)
  , kpi_4 double precision  -- Bad outcomes · 30d (short)
  , trend_1 double precision  -- 5 min (suffix:×)
  , trend_2 double precision  -- 1 hour (suffix:×)
  , bar_1 double precision  -- Prediction (percent)
  , bar_2 double precision  -- Upload (percent)
  , bar_3 double precision  -- Export (percent)
  , details jsonb  -- Journey | Objective | Owner | Next action
);

CREATE TABLE devops.devops (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Eligible operations · 1h (locale)
  , kpi_2 double precision  -- Bad outcomes · 1h (short)
  , kpi_3 double precision  -- Candidate failure rate (percent)
  , kpi_4 double precision  -- Stable failure rate (percent)
  , trend_1 double precision  -- Stable (ms)
  , trend_2 double precision  -- Candidate (ms)
  , bar_1 double precision  -- us-east (short)
  , bar_2 double precision  -- eu-west (short)
  , bar_3 double precision  -- us-west (short)
  , details jsonb  -- Revision | Traffic | Operations | Failed
);

CREATE TABLE devops.cfo (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Serving cost · last close (currencyUSD)
  , kpi_2 double precision  -- Per 1K successes (currencyUSD)
  , kpi_3 double precision  -- Unit cost change · MoM (percent)
  , kpi_4 double precision  -- Attempts per success (suffix:×)
  , trend_1 double precision  -- Serving cost (currencyUSD)
  , trend_2 double precision  -- Budget (currencyUSD)
  , bar_1 double precision  -- GPU (currencyUSD)
  , bar_2 double precision  -- Platform (currencyUSD)
  , bar_3 double precision  -- Network (currencyUSD)
  , bar_4 double precision  -- Storage (currencyUSD)
  , details jsonb  -- Period | Successes | Spend | Cost per 1K
);

CREATE TABLE devops.product (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Eligible sessions (locale)
  , kpi_2 double precision  -- Useful results (locale)
  , kpi_3 double precision  -- Tasks completed (locale)
  , kpi_4 double precision  -- Session conversion (percent)
  , trend_1 double precision  -- Stable (percent)
  , trend_2 double precision  -- Candidate (percent)
  , bar_1 double precision  -- Eligible (locale)
  , bar_2 double precision  -- Requested (locale)
  , bar_3 double precision  -- Useful (locale)
  , bar_4 double precision  -- Completed (locale)
  , details jsonb  -- Cohort | Sessions | Completed | Conversion
);

CREATE TABLE devops.support (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Affected accounts (short)
  , kpi_2 double precision  -- Open cases (short)
  , kpi_3 double precision  -- Oldest open case (m)
  , kpi_4 double precision  -- Repeat contacts (percent)
  , trend_1 double precision  -- Opened (short)
  , trend_2 double precision  -- Resolved (short)
  , bar_1 double precision  -- Overdue (short)
  , bar_2 double precision  -- Slow result (short)
  , bar_3 double precision  -- Duplicate (short)
  , bar_4 double precision  -- Other (short)
  , details jsonb  -- Feature | Region | Guidance | Next update
);

CREATE TABLE devops.security (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Access denied · 1h (short)
  , kpi_2 double precision  -- Privileged grants (short)
  , kpi_3 double precision  -- Audit delay (s)
  , kpi_4 double precision  -- Shortest certificate TTL (suffix:days)
  , trend_1 double precision  -- Gateway (short)
  , trend_2 double precision  -- Console (short)
  , bar_1 double precision  -- Expired (short)
  , bar_2 double precision  -- Scope (short)
  , bar_3 double precision  -- Policy (short)
  , bar_4 double precision  -- Other (short)
  , details jsonb  -- Control | Scope | Status | Owner
);

CREATE TABLE devops.mlops (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Candidate p95 (ms)
  , kpi_2 double precision  -- Warm replicas (short)
  , kpi_3 double precision  -- GPU memory in use (percent)
  , kpi_4 double precision  -- Candidate labels (percent)
  , trend_1 double precision  -- Stable (ms)
  , trend_2 double precision  -- Candidate (ms)
  , bar_1 double precision  -- Stable (percent)
  , bar_2 double precision  -- Candidate (percent)
  , details jsonb  -- Revision | Labels | Recall | Decision
);

CREATE TABLE devops.engineering (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Deployments · 14d (short)
  , kpi_2 double precision  -- Median lead time (suffix:h)
  , kpi_3 double precision  -- Rollbacks (short)
  , kpi_4 double precision  -- Blocked reviews (short)
  , trend_1 double precision  -- Median (h)
  , trend_2 double precision  -- p90 (h)
  , bar_1 double precision  -- Platform (short)
  , bar_2 double precision  -- Serving (short)
  , bar_3 double precision  -- Data (short)
  , details jsonb  -- Team | Oldest item | Bottleneck | Next action
);

CREATE TABLE devops.sales (
    observed_at timestamptz PRIMARY KEY
  , kpi_1 double precision  -- Active accounts (locale)
  , kpi_2 double precision  -- Feature adoption (percent)
  , kpi_3 double precision  -- Renewals · next 30d (short)
  , kpi_4 double precision  -- Contracts to review (short)
  , trend_1 double precision  -- Enterprise (percent)
  , trend_2 double precision  -- Growth (percent)
  , bar_1 double precision  -- Starter (short)
  , bar_2 double precision  -- Growth (short)
  , bar_3 double precision  -- Enterprise (short)
  , details jsonb  -- Plan | Availability | Target | Review
);

COMMIT;
