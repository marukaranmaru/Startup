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

-- Only the sign-up trigger should run this, not app users.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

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

-- Ingredient catalogue: every distinct ingredient seen in any scanned product,
-- with its own attributes. Diet flags come from Open Food Facts when it knows them;
-- the other flags are worked out from the ingredient name.
create table if not exists public.ingredients (
  id                bigint generated always as identity primary key,
  key               text not null unique,  -- Open Food Facts id (e.g. "en:sugar"), else "text:<name>"
  name              text not null,         -- readable name, e.g. "sugar"
  off_id            text,
  diet              text not null default 'unknown', -- vegan / vegetarian / non-vegetarian / unknown
  vegan             text,                  -- Open Food Facts: yes / no / maybe
  vegetarian        text,                  -- Open Food Facts: yes / no / maybe
  from_palm_oil     text,                  -- Open Food Facts: yes / no / maybe
  is_additive       boolean not null default false,
  e_number          text,                  -- e.g. "E330" for additives
  is_added_sugar    boolean not null default false,
  allergens         text[] not null default '{}', -- milk, eggs, gluten, soy, peanuts, nuts, fish, shellfish, sesame
  ciqual_food_code  text,                  -- link to the French food-composition table, when known
  in_off_taxonomy   boolean,               -- Open Food Facts recognises this ingredient
  product_count     int not null default 0,
  first_seen_at     timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index if not exists ingredients_name on public.ingredients (name);
create index if not exists ingredients_diet on public.ingredients (diet);

-- Which ingredients each product contains, in label order.
create table if not exists public.product_ingredients (
  barcode           text not null references public.products(barcode) on delete cascade,
  ingredient_id     bigint not null references public.ingredients(id) on delete cascade,
  position          int not null,          -- order found on the label (1 = first)
  percent_estimate  numeric,
  primary key (barcode, ingredient_id)
);
create index if not exists product_ingredients_ingredient on public.product_ingredients (ingredient_id);

alter table public.ingredients         enable row level security;
alter table public.product_ingredients enable row level security;
drop policy if exists "anyone can read ingredients" on public.ingredients;
create policy "anyone can read ingredients" on public.ingredients for select using (true);
drop policy if exists "anyone can read product ingredients" on public.product_ingredients;
create policy "anyone can read product ingredients" on public.product_ingredients for select using (true);

-- Cleans an ingredient's text into a readable name: "Sugar*", "SUGAR (12%)" -> "sugar".
create or replace function public.ingredient_name(t text)
returns text language sql immutable set search_path = public as $$
  select trim(regexp_replace(regexp_replace(regexp_replace(lower(coalesce(t, '')),
         '[0-9]+([.,][0-9]+)?\s*%', ' ', 'g'),   -- drop amounts like "12%" / "2.5 %"
         '[*_%.,:;()\[\]]', ' ', 'g'), '\s+', ' ', 'g'))
$$;

-- Allergens suggested by an ingredient's name (best effort, English names).
create or replace function public.ingredient_allergens(n text)
returns text[] language sql immutable set search_path = public as $$
  select array_remove(array[
    case when n ~ '\m(milk|cream|butter|cheese|whey|casein|lactose|yogurt|yoghurt|ghee)'
          and n !~ '(cocoa|shea|peanut|nut|almond|apple|coconut) (butter|milk|cream)'
          and n !~ '\m(soy|oat|almond|rice|coconut) milk' then 'milk' end,
    case when n ~ '\m(egg|eggs|albumin)\M' then 'eggs' end,
    case when n ~ '\m(wheat|barley|rye|spelt|gluten|malt|semolina|durum)' then 'gluten' end,
    case when n ~ '\m(soy|soya|soybean|soybeans)' then 'soy' end,
    case when n ~ '\mpeanut' then 'peanuts' end,
    case when n ~ '\m(almond|hazelnut|walnut|cashew|pecan|pistachio|macadamia|brazil nut)' then 'nuts' end,
    case when n ~ '\m(fish|anchov|tuna|salmon|cod)' then 'fish' end,
    case when n ~ '\m(shrimp|prawn|crab|lobster|shellfish)' then 'shellfish' end,
    case when n ~ '\msesame' then 'sesame' end
  ], null)
$$;

-- Adds the product (or refreshes it and counts one more scan) and files its
-- ingredients. One small call per scan; the ingredient lists are only rebuilt
-- when the product is new or its ingredient text changed. p_ingredients is the
-- app's own split of the ingredient text, used when Open Food Facts has no
-- structured ingredient list.
drop function if exists public.record_product_scan(text, jsonb, int);
create or replace function public.record_product_scan(
  p_barcode text, p_data jsonb, p_score int, p_ingredients text[] default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare
  old_text text;
  is_new   boolean;
begin
  if p_barcode is null or p_barcode !~ '^[0-9]{6,14}$' then return; end if;
  if pg_column_size(p_data) > 300000 then return; end if; -- ignore oversized payloads
  p_ingredients := coalesce(p_ingredients[1:300], '{}');

  select data ->> 'ingredients_text' into old_text from public.products where barcode = p_barcode;
  is_new := not found;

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

  -- Ingredients unchanged since the last scan: nothing more to do.
  if not is_new and old_text is not distinct from (p_data ->> 'ingredients_text') then return; end if;

  create temp table if not exists _scan_ing (
    key text, name text, off_id text, vegan text, vegetarian text, from_palm_oil text,
    ciqual text, in_tax boolean, position int, percent_estimate numeric) on commit drop;
  truncate _scan_ing;

  if jsonb_typeof(p_data -> 'ingredients') = 'array'
     and jsonb_array_length(p_data -> 'ingredients') > 0 then
    -- Structured list from Open Food Facts, sub-ingredients included.
    insert into _scan_ing
    select distinct on (k)
      k, n, nullif(e.item ->> 'id', ''), e.item ->> 'vegan', e.item ->> 'vegetarian',
      e.item ->> 'from_palm_oil', e.item ->> 'ciqual_food_code',
      case when e.item ? 'is_in_taxonomy' then (e.item ->> 'is_in_taxonomy') in ('1', 'true') end,
      e.pos::int,
      case when (e.item ->> 'percent_estimate') ~ '^[0-9.]+$'
           then round((e.item ->> 'percent_estimate')::numeric, 2) end
    from jsonb_path_query(p_data -> 'ingredients', 'lax $.** ? (exists(@.text))')
           with ordinality as e(item, pos)
    cross join lateral (select public.ingredient_name(e.item ->> 'text') as n) a
    cross join lateral (select coalesce(nullif(e.item ->> 'id', ''), 'text:' || a.n) as k) b
    where a.n <> '' and length(a.n) <= 120
    order by k, e.pos;
  else
    insert into _scan_ing (key, name, position)
    select distinct on (n) 'text:' || n, n, u.pos::int
    from unnest(p_ingredients) with ordinality as u(txt, pos)
    cross join lateral (select public.ingredient_name(u.txt) as n) a
    where n <> '' and length(n) <= 120
    order by n, u.pos;
  end if;

  insert into public.ingredients as i (
    key, name, off_id, vegan, vegetarian, from_palm_oil, ciqual_food_code, in_off_taxonomy,
    is_additive, e_number, is_added_sugar, allergens, diet)
  select
    s.key, s.name, s.off_id, s.vegan, s.vegetarian,
    coalesce(s.from_palm_oil, case when s.name ~ 'palm' then 'yes' end), s.ciqual, s.in_tax,
    x.e_num is not null, x.e_num,
    s.name ~ '(\msugar|syrup|dextrose|glucose|fructose|sucrose|maltose|molasses|\mhoney\M|cane juice|maltodextrin)',
    public.ingredient_allergens(s.name),
    case when s.vegan = 'yes' then 'vegan'
         when s.vegetarian = 'yes' then 'vegetarian'
         when s.vegetarian = 'no' then 'non-vegetarian'
         -- No Open Food Facts flags: obvious meat/fish names are non-vegetarian.
         when s.name ~ '\m(beef|pork|chicken|turkey|lamb|mutton|bacon|ham|gelatin|gelatine|lard|anchov|tuna|salmon|fish|shrimp|prawn|crab|meat)' then 'non-vegetarian'
         else 'unknown' end
  from _scan_ing s
  cross join lateral (select upper(substring(coalesce(s.off_id, s.name) from '\m(?:en:)?(e[0-9]{3,4}[a-z]?)\M')) as e_num) x
  on conflict (key) do update set
    vegan            = coalesce(excluded.vegan, i.vegan),
    vegetarian       = coalesce(excluded.vegetarian, i.vegetarian),
    from_palm_oil    = coalesce(excluded.from_palm_oil, i.from_palm_oil),
    ciqual_food_code = coalesce(excluded.ciqual_food_code, i.ciqual_food_code),
    in_off_taxonomy  = coalesce(excluded.in_off_taxonomy, i.in_off_taxonomy),
    diet = case when excluded.diet <> 'unknown' then excluded.diet else i.diet end,
    updated_at = now();

  -- Rebuild this product's ingredient links.
  delete from public.product_ingredients where barcode = p_barcode;
  insert into public.product_ingredients (barcode, ingredient_id, position, percent_estimate)
  select p_barcode, i.id, row_number() over (order by s.position), s.percent_estimate
  from _scan_ing s join public.ingredients i on i.key = s.key
  on conflict do nothing;

  -- Refresh how many products use each ingredient in this product.
  update public.ingredients i
     set product_count = (select count(*) from public.product_ingredients pi where pi.ingredient_id = i.id)
   where i.key in (select key from _scan_ing);
end;
$$;
revoke all on function public.record_product_scan(text, jsonb, int, text[]) from public;
grant execute on function public.record_product_scan(text, jsonb, int, text[]) to anon, authenticated;
