-- Sonar initial schema
-- Run this once in the Supabase SQL Editor (Project → SQL Editor → New query).
--
-- Design principles this schema follows (from the build plan):
--   1. Companies House number is the primary key for entity resolution.
--   2. Signals are stored separately from scores, so re-scoring is a
--      database operation, not a re-ingestion.
--   3. Deterministic sub-scores and the LLM thesis-fit judgement are
--      separate columns, never blended into one number, so a bad score
--      is debuggable.

create extension if not exists "pgcrypto";

-- One row per candidate company. This is the spine everything else hangs off.
create table companies (
  id                     uuid primary key default gen_random_uuid(),
  companies_house_number text unique not null,
  name                   text not null,
  incorporation_date     date,
  sic_codes              text[] default '{}',
  registered_office      text,
  domain                 text,                  -- used for Affinity matching
  status                 text default 'active',  -- active / dissolved / dormant
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now()
);

create index companies_domain_idx on companies (domain);
create index companies_sic_idx on companies using gin (sic_codes);

-- Directors / PSCs, resolved to a person across companies where possible.
-- One person can appear on many companies — that's the person graph.
create table officers (
  id            uuid primary key default gen_random_uuid(),
  full_name     text not null,
  date_of_birth_partial text,  -- Companies House only exposes month + year
  nationality   text,
  created_at    timestamptz not null default now()
);

create table officer_appointments (
  id            uuid primary key default gen_random_uuid(),
  officer_id    uuid not null references officers (id) on delete cascade,
  company_id    uuid not null references companies (id) on delete cascade,
  role          text not null,          -- director / psc / secretary
  appointed_on  date,
  resigned_on   date,
  created_at    timestamptz not null default now(),
  unique (officer_id, company_id, role)
);

create index officer_appointments_company_idx on officer_appointments (company_id);
create index officer_appointments_officer_idx on officer_appointments (officer_id);

-- Every raw signal, from any source, before scoring touches it.
-- Re-running the scorer never re-touches this table.
create table signals (
  id            uuid primary key default gen_random_uuid(),
  company_id    uuid not null references companies (id) on delete cascade,
  source        text not null,          -- companies_house / ukri / press / location / ...
  signal_type   text not null,          -- e.g. sh01_filing, grant_award, press_mention
  weight_category text not null,        -- pedigree / grant / press / location
  payload       jsonb not null default '{}',
  raw_url       text,
  detected_at   timestamptz not null default now()
);

create index signals_company_idx on signals (company_id);
create index signals_category_idx on signals (weight_category);

-- One row per scoring run. Re-scoring inserts a new row rather than
-- overwriting — keeps history of how a company's score moved over time.
create table scores (
  id                 uuid primary key default gen_random_uuid(),
  company_id         uuid not null references companies (id) on delete cascade,
  pedigree_score     numeric,
  grant_score        numeric,
  press_score        numeric,
  location_score     numeric,
  composite_score    numeric,
  band               text,              -- A / B / C
  thesis_fit_score   numeric,           -- from the Claude classification step
  thesis_fit_reasoning text,            -- kept separate from the deterministic half
  score_version      int not null default 1,
  computed_at        timestamptz not null default now()
);

create index scores_company_idx on scores (company_id);
create index scores_computed_at_idx on scores (computed_at desc);

-- Affinity engagement tiering — computed on match, refreshed periodically.
create table affinity_matches (
  id              uuid primary key default gen_random_uuid(),
  company_id      uuid not null references companies (id) on delete cascade,
  affinity_org_id text,
  tier            text not null,        -- never_seen / stale / seen_passed / in_dialogue
  match_method    text,                 -- domain / companies_house_number / fuzzy_name
  confidence      numeric,
  last_interaction_at timestamptz,
  matched_at      timestamptz not null default now()
);

create index affinity_matches_company_idx on affinity_matches (company_id);

-- Triage decisions. Reason codes are mandatory — this is the scoring
-- flywheel described in the build plan.
create table decisions (
  id           uuid primary key default gen_random_uuid(),
  company_id   uuid not null references companies (id) on delete cascade,
  decision     text not null,           -- approve / pass / snooze
  reason_code  text,
  triager      text not null,
  snooze_until date,
  decided_at   timestamptz not null default now()
);

create index decisions_company_idx on decisions (company_id);

-- Row Level Security: on by default in Supabase. Sonar is an internal tool
-- accessed only via the service role key from workers/the app server, so we
-- leave RLS enabled with no public policies — nothing is reachable except
-- through server-side code that holds the service role key.
alter table companies enable row level security;
alter table officers enable row level security;
alter table officer_appointments enable row level security;
alter table signals enable row level security;
alter table scores enable row level security;
alter table affinity_matches enable row level security;
alter table decisions enable row level security;
