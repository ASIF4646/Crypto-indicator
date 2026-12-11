-- MarketPilot AI private history sync.
-- Run this in the Supabase SQL editor. Never use a service-role key in the client.

create table if not exists public.private_vault_metadata (
  user_id uuid primary key references auth.users(id) on delete cascade,
  salt_base64 text not null,
  key_check_ciphertext text not null,
  key_version integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.private_history_events (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  ciphertext text not null,
  created_at timestamptz not null default now()
);

create index if not exists private_history_events_user_created_idx
  on public.private_history_events (user_id, created_at);

alter table public.private_vault_metadata enable row level security;
alter table public.private_history_events enable row level security;

revoke all on public.private_vault_metadata from anon;
revoke all on public.private_history_events from anon;

grant select, insert on public.private_vault_metadata to authenticated;
grant select, insert on public.private_history_events to authenticated;

drop policy if exists "users manage only their vault metadata" on public.private_vault_metadata;
drop policy if exists "users read only their vault metadata" on public.private_vault_metadata;
drop policy if exists "users create only their vault metadata" on public.private_vault_metadata;
create policy "users read only their vault metadata"
  on public.private_vault_metadata
  for select
  to authenticated
  using (auth.uid() = user_id);
create policy "users create only their vault metadata"
  on public.private_vault_metadata
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "users read only their encrypted history" on public.private_history_events;
create policy "users read only their encrypted history"
  on public.private_history_events
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "users insert only their encrypted history" on public.private_history_events;
create policy "users insert only their encrypted history"
  on public.private_history_events
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Deliberately no UPDATE or DELETE policy for immutable history events.
-- Add a separately reviewed deletion flow before exposing cloud-history deletion.
