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

-- ---------------------------------------------------------------------------
-- Product catalogue: every product anyone scans (guests too), one row per barcode.
-- The app writes it in the background through record_product_scan(), so scanning
-- never waits on it. Nobody can edit rows directly; anyone can read them.
-- Safe to run again: it only adds what is missing.

create table if not exists public.products (
  barcode           text primary key,
  name              text,
  brand             text,
  image_url         text,
  quantity          text,
  serving_size      text,
  categories        text[] not null default '{}',
  nutriscore_grade  text,
  nova_group        int,
  score             int,                 -- this app's health score at the last scan
  data              jsonb not null,      -- the full Open Food Facts record we fetched
  scan_count        int not null default 1,
  first_scanned_at  timestamptz not null default now(),
  last_scanned_at   timestamptz not null default now()
);
create index if not exists products_last_scanned on public.products (last_scanned_at desc);
create index if not exists products_scan_count   on public.products (scan_count desc);
create index if not exists products_categories   on public.products using gin (categories);

alter table public.products enable row level security;

drop policy if exists "anyone can read products" on public.products;
create policy "anyone can read products" on public.products for select using (true);

-- Adds the product, or refreshes it and counts one more scan. One small call per scan.
create or replace function public.record_product_scan(p_barcode text, p_data jsonb, p_score int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_barcode is null or p_barcode !~ '^[0-9]{6,14}$' then return; end if;
  if pg_column_size(p_data) > 200000 then return; end if; -- ignore oversized payloads
  insert into public.products as t (
    barcode, name, brand, image_url, quantity, serving_size, categories,
    nutriscore_grade, nova_group, score, data)
  values (
    p_barcode,
    coalesce(nullif(p_data ->> 'product_name_en', ''), p_data ->> 'product_name'),
    split_part(coalesce(p_data ->> 'brands', ''), ',', 1),
    coalesce(p_data ->> 'image_front_url', p_data ->> 'image_front_small_url'),
    p_data ->> 'quantity',
    p_data ->> 'serving_size',
    coalesce(array(select jsonb_array_elements_text(
      case when jsonb_typeof(p_data -> 'categories_tags') = 'array'
           then p_data -> 'categories_tags' else '[]'::jsonb end)), '{}'),
    p_data ->> 'nutriscore_grade',
    case when (p_data ->> 'nova_group') ~ '^[0-9]+$' then (p_data ->> 'nova_group')::int end,
    p_score,
    p_data)
  on conflict (barcode) do update set
    name = excluded.name, brand = excluded.brand, image_url = excluded.image_url,
    quantity = excluded.quantity, serving_size = excluded.serving_size,
    categories = excluded.categories, nutriscore_grade = excluded.nutriscore_grade,
    nova_group = excluded.nova_group, score = excluded.score, data = excluded.data,
    scan_count = t.scan_count + 1,
    last_scanned_at = now();
end;
$$;
revoke all on function public.record_product_scan(text, jsonb, int) from public;
grant execute on function public.record_product_scan(text, jsonb, int) to anon, authenticated;
