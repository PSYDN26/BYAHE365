-- M1 step 1: extensions and app schemas.
-- Supabase rules: put extensions in the "extensions" schema; pg_cron lives in
-- its own "cron" schema. h3-pg is NOT available on Supabase: H3 cells come
-- from h3-js in Edge Functions and h3_flutter in the apps.
-- pgmq is added later, in the migration that first uses a queue.

create extension if not exists postgis with schema extensions;
create extension if not exists pg_trgm with schema extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_cron;

-- One schema per module (D33). "tickets" comes after the MVP.
create schema if not exists core;
create schema if not exists food;

comment on schema core is 'Byahe365 core: accounts, roles, idempotency, audit.';
comment on schema food is 'Byahe365 food, parcel (Express) and pasalubong orders.';

-- Deny by default. Grants are added per table, never with a blanket grant.
revoke all on schema core, food from public;
grant usage on schema core, food to authenticated, service_role;
