-- Food Scanner: run this once in Supabase (Dashboard > SQL Editor > New query > Run).
-- Creates the profile and scan-history tables, with row-level security so each
-- signed-in user can only see and change their own rows.

create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text,
  diet_prefs  text[] not null default '{}',
  updated_at  timestamptz not null default now()
);

create table if not exists public.scans (
  id            bigint generated always as identity primary key,
  user_id       uuid not null references auth.users(id) on delete cascade,
  barcode       text not null,
  product_name  text,
  brand         text,
  image_url     text,
  score         int,
  scanned_at    timestamptz not null default now()
);
create index if not exists scans_user_time on public.scans (user_id, scanned_at desc);

alter table public.profiles enable row level security;
alter table public.scans    enable row level security;

drop policy if exists "own profile" on public.profiles;
create policy "own profile" on public.profiles
  for all using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "own scans" on public.scans;
create policy "own scans" on public.scans
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Create a profile row automatically when someone signs up.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, new.raw_user_meta_data ->> 'full_name')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
