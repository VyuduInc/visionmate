-- Local/CI stubs for Supabase internals (auth + storage).
-- Run BEFORE schema.sql when testing on vanilla Postgres.
-- Real Supabase provides all of this; never run this file there.

do $$ begin create role authenticated; exception when duplicate_object then null; end $$;

create schema if not exists auth;
create table if not exists auth.users(
  instance_id uuid, id uuid primary key, aud text, role text, email text,
  encrypted_password text, email_confirmed_at timestamptz,
  raw_app_meta_data jsonb, raw_user_meta_data jsonb,
  created_at timestamptz, updated_at timestamptz);
create table if not exists auth.identities(
  id uuid primary key default gen_random_uuid(), provider_id text,
  user_id uuid, identity_data jsonb, provider text,
  last_sign_in_at timestamptz, created_at timestamptz, updated_at timestamptz,
  unique(provider_id, provider));
create or replace function auth.uid() returns uuid
  language sql stable as $$ select null::uuid $$;

create schema if not exists storage;
create table if not exists storage.buckets(
  id text primary key, name text not null, public boolean not null default false);
create table if not exists storage.objects(bucket_id text, name text);
create or replace function storage.foldername(name text) returns text[]
  language sql immutable as $$
  select (string_to_array(name, '/'))[1:array_length(string_to_array(name,'/'),1)-1] $$;

grant usage on schema public, auth, storage to authenticated;
grant all on all tables in schema public to authenticated;
grant select, insert, delete on storage.objects to authenticated;
-- match Supabase: authenticated gets access to tables created later too
alter default privileges in schema public grant all on tables to authenticated;
