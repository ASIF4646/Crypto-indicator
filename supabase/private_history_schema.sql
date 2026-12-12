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


-- Shared daily budgets protect the provider keys from accidental overuse.
-- The app's market-data gateway allows up to 700 Twelve Data calls/day;
-- the news gateway allows up to 40 MarketNewsAPI calls/day (below the free
-- provider quota, leaving headroom for dashboard/manual requests).
create table if not exists public.provider_api_usage (
  provider text not null,
  usage_date date not null default current_date,
  request_count integer not null default 0 check (request_count >= 0),
  primary key (provider, usage_date)
);

alter table public.provider_api_usage enable row level security;
revoke all on public.provider_api_usage from anon, authenticated;

create or replace function public.consume_provider_api_request(
  p_provider text,
  p_daily_limit integer
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  updated_count integer;
begin
  if auth.uid() is null or p_provider not in ('twelvedata', 'marketnews') then
    return false;
  end if;
  if p_daily_limit < 1 or p_daily_limit > 10000 then
    return false;
  end if;

  insert into public.provider_api_usage (provider, usage_date, request_count)
  values (p_provider, current_date, 1)
  on conflict (provider, usage_date)
  do update
    set request_count = public.provider_api_usage.request_count + 1
    where public.provider_api_usage.request_count < p_daily_limit
  returning request_count into updated_count;

  return updated_count is not null;
end;
$$;

revoke all on function public.consume_provider_api_request(text, integer) from public, anon;
grant execute on function public.consume_provider_api_request(text, integer) to authenticated;
