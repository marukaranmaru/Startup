-- Food Scanner: run this once in Supabase (Dashboard > SQL Editor > New query > Run).
-- Creates the profile and scan-history tables, with row-level security so each
-- signed-in user can only see and change their own rows.

create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text,
  diet_prefs  text[] not null default '{}',
  updated_at  timestamptz not null default now()
);

-- The user's own ingredient lists (Non-veg, Egg, Dairy, Veg and any they add),
-- as JSON: [{"id","name","color","terms":[...],"catch_all"}]. Null = the app's defaults.
alter table public.profiles add column if not exists ingredient_filters jsonb;
-- The user's own concern level for additives they changed: {"e332": "high", ...}.
alter table public.profiles add column if not exists additive_levels jsonb;
-- Contact details asked at sign-up (phone is optional in the app; not verified by SMS).
alter table public.profiles add column if not exists first_name text;
alter table public.profiles add column if not exists last_name text;
alter table public.profiles add column if not exists email text;
alter table public.profiles add column if not exists phone text;
-- When the welcome email went out (set by the welcome-email Edge Function, so it is sent once).
alter table public.profiles add column if not exists welcome_email_sent_at timestamptz;
-- When the app showed "Finish your profile" and the user saved or skipped it (so it shows once).
alter table public.profiles add column if not exists profile_prompted_at timestamptz;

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
  insert into public.profiles (id, full_name, first_name, last_name, email, phone)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'),
    coalesce(new.raw_user_meta_data ->> 'first_name', new.raw_user_meta_data ->> 'given_name'),
    coalesce(new.raw_user_meta_data ->> 'last_name', new.raw_user_meta_data ->> 'family_name'),
    new.email,
    nullif(new.raw_user_meta_data ->> 'phone', '')
  )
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

-- Food Explorer columns: a broad food group, a lower-case search string, and when a
-- product came from the bulk Open Food Facts import (null = only ever scanned).
alter table public.products add column if not exists food_group  text not null default 'Other';
alter table public.products add column if not exists search_text text not null default '';
alter table public.products add column if not exists imported_at timestamptz;
-- Imported products have never been scanned, so these can be empty.
alter table public.products alter column first_scanned_at drop not null;
alter table public.products alter column last_scanned_at  drop not null;

-- Fast "contains" search on name / brand / category.
create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;
create index if not exists products_search on public.products
  using gin (search_text extensions.gin_trgm_ops);
create index if not exists products_group_score on public.products (food_group, score desc);
create index if not exists products_score on public.products (score desc);

-- When this product was last pulled from Open Food Facts. Scans read the product from
-- this table first; the app refetches it in the background once this is over 30 days old.
alter table public.products add column if not exists last_fetched_at timestamptz;
update public.products set last_fetched_at = coalesce(imported_at, first_scanned_at, now())
 where last_fetched_at is null;
alter table public.products alter column last_fetched_at set default now();

-- Broad food group from Open Food Facts categories (kept in step with foodGroup() in
-- lib/services/catalog.dart).
create or replace function public.food_group(cats text[], pname text)
returns text language sql immutable set search_path = public as $$
  select case
    when t ~ 'waters\M|sodas|soft-drinks|juices|beverages|coffees|teas\M|drinks' then 'Drinks'
    when t ~ 'dairies|milks|yogurts|cheeses|butters\M|creams\M' then 'Dairy'
    when t ~ 'breakfast-cereals|cereals|oats|granola|mueslis' then 'Cereals & breakfast'
    when t ~ 'breads|bakery|biscuits|crackers|cakes|pastries' then 'Bread & bakery'
    when t ~ 'chocolates|candies|confectioner|sweet-spreads|desserts|ice-creams|sweets' then 'Sweets'
    when t ~ 'chips|crisps|snacks|bars\M|nuts\M|popcorn' then 'Snacks'
    when t ~ 'meats|hams|sausages|poultry|fishes|seafood' then 'Meat & fish'
    when t ~ 'fruits|vegetables|legumes|salads' then 'Fruit & veg'
    when t ~ 'sauces|condiments|dressings|spreads|oils\M|spices' then 'Sauces & spreads'
    when t ~ 'meals|pizzas|soups|pastas|rices|noodles|frozen' then 'Meals'
    else 'Other' end
  from (select lower(array_to_string(coalesce(cats, '{}'), ' ') || ' ' || coalesce(pname, '')) as t) x
$$;

create or replace function public.product_search_text(pname text, pbrand text, cats text[])
returns text language sql immutable set search_path = public as $$
  select lower(concat_ws(' ', pname, pbrand,
    replace(array_to_string(array(select substr(c, 4) from unnest(coalesce(cats, '{}')) c
                                   where c like 'en:%'), ' '), '-', ' ')))
$$;

-- Fill the new columns for rows saved before they existed.
update public.products
   set food_group = public.food_group(categories, name),
       search_text = public.product_search_text(name, brand, categories)
 where search_text = '';

-- Food groups with how many products each has (for the categories view).
create or replace function public.food_group_counts()
returns table (food_group text, products bigint)
language sql stable set search_path = public as $$
  select food_group, count(*) from public.products group by food_group order by count(*) desc
$$;
grant execute on function public.food_group_counts() to anon, authenticated;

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

-- Review of new ingredients (Dec 2026). Every ingredient already in the table when
-- this was added counts as approved (the column is added with that default); after
-- that, new ingredients from scans start as 'pending' and show on products under
-- the read-only "New Ingredients" group until an admin approves ('approved') or
-- cancels ('rejected': not a real ingredient, e.g. misread text) it. Imports from
-- Open Food Facts are approved straight away (upsert_product). Safe to re-run.
alter table public.ingredients add column if not exists review_status text not null default 'approved';
alter table public.ingredients alter column review_status set default 'pending';
alter table public.ingredients add column if not exists reviewed_at timestamptz;
alter table public.ingredients add column if not exists reviewed_by text;
create index if not exists ingredients_pending on public.ingredients (first_seen_at)
  where review_status = 'pending';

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

-- Saves one product and files its ingredients. p_mode is 'scan' (record_product_scan:
-- counts one more scan), 'refresh' (refresh_product: newer Open Food Facts data for a
-- saved product, no scan counted) or 'import' (import_products: no scan counted).
-- Every mode stamps last_fetched_at, since the data has just come from Open Food Facts. The
-- ingredient lists are only rebuilt when the product is new or its ingredient text
-- changed. p_ingredients is the app's own split of the ingredient text, used when
-- Open Food Facts has no structured ingredient list. Not callable by app users.
drop function if exists public.record_product_scan(text, jsonb, int);
drop function if exists public.upsert_product(text, jsonb, int, text[], boolean);
create or replace function public.upsert_product(
  p_barcode text, p_data jsonb, p_score int, p_ingredients text[], p_mode text)
returns void language plpgsql security definer set search_path = public as $$
declare
  old_text  text;
  is_new    boolean;
  p_is_scan boolean := p_mode = 'scan';
  is_import boolean := p_mode = 'import';
begin
  if p_barcode is null or p_barcode !~ '^([0-9]{6,14}|sub-[0-9]+)$' then return; end if;
  if pg_column_size(p_data) > 300000 then return; end if; -- ignore oversized payloads
  p_ingredients := coalesce(p_ingredients[1:300], '{}');
  -- An import never overwrites a product someone has scanned (that copy is fuller).
  if is_import and exists (
    select 1 from public.products where barcode = p_barcode and scan_count > 0) then
    return;
  end if;

  select data ->> 'ingredients_text' into old_text from public.products where barcode = p_barcode;
  is_new := not found;

  insert into public.products as t (
    barcode, name, brand, image_url, quantity, serving_size, categories,
    nutriscore_grade, nova_group, score, data, scan_count, imported_at,
    first_scanned_at, last_scanned_at, last_fetched_at)
  values (
    p_barcode,
    coalesce(nullif(p_data ->> 'product_name_en', ''), p_data ->> 'product_name'),
    trim(split_part(coalesce(p_data ->> 'brands', ''), ',', 1)),
    coalesce(p_data ->> 'image_front_url', p_data ->> 'image_front_small_url'),
    p_data ->> 'quantity',
    p_data ->> 'serving_size',
    coalesce(array(select jsonb_array_elements_text(
      case when jsonb_typeof(p_data -> 'categories_tags') = 'array'
           then p_data -> 'categories_tags' else '[]'::jsonb end)), '{}'),
    p_data ->> 'nutriscore_grade',
    case when (p_data ->> 'nova_group') ~ '^[0-9]+$' then (p_data ->> 'nova_group')::int end,
    p_score,
    -- Imports skip the structured ingredient list (it is filed in the ingredient
    -- tables below) to keep the database small.
    case when is_import then p_data - 'ingredients' else p_data end,
    case when p_is_scan then 1 else 0 end,
    case when is_import then now() end,
    case when p_is_scan then now() end,
    case when p_is_scan then now() end,
    now())
  on conflict (barcode) do update set
    name = excluded.name, brand = excluded.brand, image_url = excluded.image_url,
    quantity = excluded.quantity, serving_size = excluded.serving_size,
    categories = excluded.categories, nutriscore_grade = excluded.nutriscore_grade,
    nova_group = excluded.nova_group, score = excluded.score,
    data = excluded.data,
    scan_count = t.scan_count + case when p_is_scan then 1 else 0 end,
    imported_at = coalesce(t.imported_at, excluded.imported_at),
    first_scanned_at = case when p_is_scan then coalesce(t.first_scanned_at, now()) else t.first_scanned_at end,
    last_scanned_at = case when p_is_scan then now() else t.last_scanned_at end,
    last_fetched_at = now(),
    source = 'open_food_facts';

  update public.products
     set food_group = public.food_group(categories, name),
         search_text = public.product_search_text(name, brand, categories)
   where barcode = p_barcode;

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
    is_additive, e_number, is_added_sugar, allergens, diet, review_status)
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
         else 'unknown' end,
    -- New from a scan: waits for an admin's review. Imports are approved.
    case when is_import then 'approved' else 'pending' end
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
revoke all on function public.upsert_product(text, jsonb, int, text[], text) from public, anon, authenticated;

-- Called by the app after every scan (guests too).
create or replace function public.record_product_scan(
  p_barcode text, p_data jsonb, p_score int, p_ingredients text[] default '{}')
returns void language sql security definer set search_path = public as $$
  select public.upsert_product(p_barcode, p_data, p_score, coalesce(p_ingredients, '{}'), 'scan')
$$;
revoke all on function public.record_product_scan(text, jsonb, int, text[]) from public;
grant execute on function public.record_product_scan(text, jsonb, int, text[]) to anon, authenticated;

-- A scan served from this table (no Open Food Facts call): just count the scan.
create or replace function public.record_product_hit(p_barcode text)
returns void language sql security definer set search_path = public as $$
  update public.products
     set scan_count = scan_count + 1,
         first_scanned_at = coalesce(first_scanned_at, now()),
         last_scanned_at = now()
   where barcode = p_barcode
$$;
revoke all on function public.record_product_hit(text) from public;
grant execute on function public.record_product_hit(text) to anon, authenticated;

-- Background refresh of a saved product that is over 30 days old: updates the same
-- row with the latest Open Food Facts data and last_fetched_at, without counting a scan.
create or replace function public.refresh_product(
  p_barcode text, p_data jsonb, p_score int, p_ingredients text[] default '{}')
returns void language sql security definer set search_path = public as $$
  select public.upsert_product(p_barcode, p_data, p_score, coalesce(p_ingredients, '{}'), 'refresh')
$$;
revoke all on function public.refresh_product(text, jsonb, int, text[]) from public;
grant execute on function public.refresh_product(text, jsonb, int, text[]) to anon, authenticated;

-- A user-submitted product (real barcode) that Open Food Facts still doesn't have:
-- stamp last_fetched_at so the app checks again only after another 30 days.
create or replace function public.mark_product_checked(p_barcode text)
returns void language sql security definer set search_path = public as $$
  update public.products set last_fetched_at = now()
   where barcode = p_barcode and source = 'user_submission'
$$;
revoke all on function public.mark_product_checked(text) from public;
grant execute on function public.mark_product_checked(text) to anon, authenticated;

-- Bulk import (tool/import_off_test.dart): up to 100 products per call, each
-- {"barcode", "data", "score", "ingredients"}. Returns how many were saved.
-- Open to the app's key while in development; lock it down before launch.
create or replace function public.import_products(p_items jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  it jsonb;
  n  int := 0;
begin
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 100 then
    raise exception 'p_items must be an array of at most 100 products';
  end if;
  for it in select value from jsonb_array_elements(p_items) loop
    perform public.upsert_product(
      it ->> 'barcode', it -> 'data', nullif(it ->> 'score', '')::int,
      coalesce(array(select jsonb_array_elements_text(
        case when jsonb_typeof(it -> 'ingredients') = 'array' then it -> 'ingredients' else '[]'::jsonb end)), '{}'),
      'import');
    n := n + 1;
  end loop;
  return n;
end;
$$;
revoke all on function public.import_products(jsonb) from public;
grant execute on function public.import_products(jsonb) to anon, authenticated;

-- Fill in email (and first/last name from full_name) for profiles made before these columns.
update public.profiles p set email = u.email from auth.users u where u.id = p.id and p.email is null;
update public.profiles set
  first_name = split_part(trim(full_name), ' ', 1),
  last_name = nullif(trim(substr(trim(full_name), length(split_part(trim(full_name), ' ', 1)) + 1)), '')
where first_name is null and coalesce(trim(full_name), '') <> '';

-- ---------------------------------------------------------------------------
-- Shared ingredient lists: a user shares a list, gets a 6-character code (also shown
-- as a QR code), and anyone who imports the code gets their own copy.
create table if not exists public.shared_lists (
  code         text primary key,
  name         text not null check (char_length(name) between 1 and 60),
  color        bigint,
  terms        text[] not null default '{}' check (cardinality(terms) <= 1000),
  created_by   uuid references auth.users(id) on delete set null,
  created_at   timestamptz not null default now(),
  import_count integer not null default 0
);
alter table public.shared_lists enable row level security;
-- No direct table access: only through the two functions below.

create or replace function public.create_shared_list(p_name text, p_color bigint, p_terms text[])
returns text language plpgsql security definer set search_path = public as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- no 0/O, 1/I
  c text;
begin
  if p_name is null or char_length(trim(p_name)) = 0 then raise exception 'List name is empty'; end if;
  loop
    c := '';
    for i in 1..6 loop
      c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.shared_lists where code = c);
  end loop;
  insert into public.shared_lists (code, name, color, terms, created_by)
  values (c, left(trim(p_name), 60), p_color, coalesce(p_terms[1:1000], '{}'), auth.uid());
  return c;
end;
$$;

create or replace function public.import_shared_list(p_code text)
returns table (name text, color bigint, terms text[]) language plpgsql security definer set search_path = public as $$
begin
  return query
    update public.shared_lists s set import_count = s.import_count + 1
    where s.code = upper(trim(p_code))
    returning s.name, s.color, s.terms;
end;
$$;

revoke all on function public.create_shared_list(text, bigint, text[]) from public;
revoke all on function public.import_shared_list(text) from public;
grant execute on function public.create_shared_list(text, bigint, text[]) to anon, authenticated;
grant execute on function public.import_shared_list(text) to anon, authenticated;

-- Several lists under one code: `lists` holds [{name, color, terms}, ...];
-- single-list codes leave it null and use name/color/terms as before.
alter table public.shared_lists add column if not exists lists jsonb;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'shared_lists_lists_check') then
    alter table public.shared_lists add constraint shared_lists_lists_check
      check (lists is null or (jsonb_typeof(lists) = 'array' and jsonb_array_length(lists) between 1 and 50));
  end if;
end $$;

-- p_lists: [{"name": "...", "color": 123, "terms": ["..."]}, ...] (1 to 50 lists).
create or replace function public.create_shared_lists(p_lists jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- no 0/O, 1/I
  c text;
  clean jsonb;
  n int;
begin
  if p_lists is null or jsonb_typeof(p_lists) <> 'array' then raise exception 'No lists'; end if;
  select jsonb_agg(jsonb_build_object(
           'name', left(trim(e->>'name'), 60),
           'color', case when jsonb_typeof(e->'color') = 'number' then (e->>'color')::bigint end,
           'terms', coalesce((select jsonb_agg(t) from (
                       select t from jsonb_array_elements_text(
                         case when jsonb_typeof(e->'terms') = 'array' then e->'terms' else '[]'::jsonb end) t
                       limit 1000) x), '[]'::jsonb))
         order by i)
    into clean
    from jsonb_array_elements(p_lists) with ordinality as a(e, i)
   where char_length(trim(coalesce(e->>'name', ''))) > 0;
  n := coalesce(jsonb_array_length(clean), 0);
  if n = 0 then raise exception 'No lists'; end if;
  if n > 50 then raise exception 'Too many lists (50 at most)'; end if;
  loop
    c := '';
    for i in 1..6 loop
      c := c || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.shared_lists where code = c);
  end loop;
  insert into public.shared_lists (code, name, color, terms, lists, created_by)
  values (c, n || ' lists', null, '{}', clean, auth.uid());
  return c;
end;
$$;

-- Every list under a code (one row for a single-list code), in order.
create or replace function public.import_shared_lists(p_code text)
returns table (name text, color bigint, terms text[]) language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  r public.shared_lists;
begin
  update public.shared_lists s set import_count = s.import_count + 1
   where s.code = upper(trim(p_code))
  returning s.* into r;
  if not found then return; end if;
  if r.lists is null then
    return query select r.name, r.color, r.terms;
  else
    return query
      select e->>'name', (e->>'color')::bigint,
             array(select jsonb_array_elements_text(e->'terms'))
        from jsonb_array_elements(r.lists) with ordinality as a(e, i)
       order by i;
  end if;
end;
$$;

revoke all on function public.create_shared_lists(jsonb) from public;
revoke all on function public.import_shared_lists(text) from public;
grant execute on function public.create_shared_lists(jsonb) to anon, authenticated;
grant execute on function public.import_shared_lists(text) to anon, authenticated;

-- ---- Product submissions: photos + text read (safe to re-run) ----
-- Every photo check a user makes (guests too): the No barcode flow, and a barcode
-- scan that found nothing (then `barcode` is set). Photos are in the private
-- `label-photos` Storage bucket; the *_photo columns hold their paths there.
-- Admins review them: approving copies the product into `products`
-- (source = 'user_submission'), rejecting keeps it out. Was called label_scans.
do $$ begin
  if to_regclass('public.label_scans') is not null and to_regclass('public.product_submissions') is null then
    alter table public.label_scans rename to product_submissions;
  end if;
end $$;
create table if not exists public.product_submissions (
  id                    bigint generated always as identity primary key,
  user_id               uuid references auth.users(id) on delete set null,
  created_at            timestamptz not null default now(),
  product_name          text,
  ingredients_photo     text,
  nutrition_photo       text,
  product_photo         text,
  ingredients_raw_text  text,   -- everything the phone read from the ingredients photo
  ingredients_text      text,   -- the ingredients as checked (after any fixes by the user)
  contains_text         text,   -- the label's "Contains: ..." statement
  nutrition_raw_text    text,   -- everything read from the nutrition facts photo
  nutrition             jsonb,  -- values read, e.g. {"sugars": 11, "sodium": 0.18}
  nutrition_per_100g    boolean,
  serving_grams         numeric
);
alter table public.product_submissions add column if not exists barcode text;  -- set when a scan found nothing
alter table public.product_submissions add column if not exists brand text;
alter table public.product_submissions add column if not exists status text not null default 'pending';
alter table public.product_submissions add column if not exists reviewed_at timestamptz;
alter table public.product_submissions add column if not exists reviewed_by text;      -- admin email
alter table public.product_submissions add column if not exists review_note text;      -- e.g. why it was rejected
alter table public.product_submissions add column if not exists product_code text;     -- products.barcode once approved
alter table public.product_submissions drop constraint if exists product_submissions_status_check;
alter table public.product_submissions add constraint product_submissions_status_check
  check (status in ('pending', 'approved', 'rejected'));
drop index if exists public.label_scans_time;
create index if not exists product_submissions_time on public.product_submissions (created_at desc);
create index if not exists product_submissions_status on public.product_submissions (status, created_at desc);
alter table public.product_submissions enable row level security;
drop policy if exists "anyone can add label scans" on public.product_submissions;
drop policy if exists "anyone can add submissions" on public.product_submissions;
create policy "anyone can add submissions" on public.product_submissions
  for insert to anon, authenticated
  with check ((user_id is null or user_id = auth.uid()) and status = 'pending');
drop policy if exists "own label scans" on public.product_submissions;
drop policy if exists "own submissions" on public.product_submissions;
create policy "own submissions" on public.product_submissions
  for select to authenticated using (user_id = auth.uid());

-- Where each product came from: 'open_food_facts' or 'user_submission' (approved by an admin).
alter table public.products add column if not exists source text not null default 'open_food_facts';

insert into storage.buckets (id, name, public)
values ('label-photos', 'label-photos', false)
on conflict (id) do nothing;
drop policy if exists "anyone can upload label photos" on storage.objects;
create policy "anyone can upload label photos" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'label-photos');

-- ---- Admin (safe to re-run) ----
-- Admins are listed by email; the app can't read or change this table (no
-- policies), only the functions below check it. Add an admin with:
--   insert into public.admins (email) values ('you@gmail.com') on conflict do nothing;
create table if not exists public.admins (
  email      text primary key,
  added_at   timestamptz not null default now()
);
alter table public.admins enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins a
    where lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- Admins can read every product submission and its photos.
drop policy if exists "admins read label scans" on public.product_submissions;
drop policy if exists "admins read submissions" on public.product_submissions;
create policy "admins read submissions" on public.product_submissions
  for select to authenticated using (public.is_admin());
drop policy if exists "admins read label photos" on storage.objects;
create policy "admins read label photos" on storage.objects
  for select to authenticated using (bucket_id = 'label-photos' and public.is_admin());

-- Overview numbers for the admin screen.
create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  select jsonb_build_object(
    'users',              (select count(*) from auth.users),
    'users_today',        (select count(*) from auth.users where created_at >= date_trunc('day', now())),
    'users_7d',           (select count(*) from auth.users where created_at >= now() - interval '7 days'),
    'with_phone',         (select count(*) from public.profiles where coalesce(phone, '') <> ''),
    'google_users',       (select count(*) from auth.users where raw_app_meta_data ->> 'provider' = 'google'),
    'products',           (select count(*) from public.products),
    'product_scans',      (select coalesce(sum(scan_count), 0) from public.products),
    'history_scans',      (select count(*) from public.scans),
    'label_scans',        (select count(*) from public.product_submissions),
    'label_scans_today',  (select count(*) from public.product_submissions where created_at >= date_trunc('day', now())),
    'submissions_pending', (select count(*) from public.product_submissions where status = 'pending'),
    'ingredients',        (select count(*) from public.ingredients),
    'per_day', (
      select coalesce(jsonb_agg(jsonb_build_object('day', d::date, 'signups', s, 'scans', c, 'label_scans', l) order by d), '[]'::jsonb)
      from (
        select d,
          (select count(*) from auth.users u where u.created_at >= d and u.created_at < d + interval '1 day') s,
          (select count(*) from public.scans x where x.scanned_at >= d and x.scanned_at < d + interval '1 day') c,
          (select count(*) from public.product_submissions x where x.created_at >= d and x.created_at < d + interval '1 day') l
        from generate_series(date_trunc('day', now()) - interval '13 days', date_trunc('day', now()), interval '1 day') d
      ) t
    )
  ) into r;
  return r;
end $$;
revoke all on function public.admin_stats() from public;
grant execute on function public.admin_stats() to authenticated;

-- Every user, newest first, for the admin screen.
create or replace function public.admin_users()
returns table (id uuid, email text, first_name text, last_name text, phone text, provider text,
               created_at timestamptz, last_sign_in_at timestamptz, scans bigint, label_scans bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  return query
    select u.id, u.email::text, p.first_name, p.last_name, p.phone,
           (u.raw_app_meta_data ->> 'provider')::text, u.created_at, u.last_sign_in_at,
           (select count(*) from public.scans s where s.user_id = u.id),
           (select count(*) from public.product_submissions l where l.user_id = u.id)
    from auth.users u left join public.profiles p on p.id = u.id
    order by u.created_at desc;
end $$;
revoke all on function public.admin_users() from public;
grant execute on function public.admin_users() to authenticated;

-- Product photos of approved submissions, public so every user sees them.
insert into storage.buckets (id, name, public)
values ('product-photos', 'product-photos', true)
on conflict (id) do nothing;
drop policy if exists "admins upload product photos" on storage.objects;
create policy "admins upload product photos" on storage.objects
  for insert to authenticated with check (bucket_id = 'product-photos' and public.is_admin());
drop policy if exists "admins update product photos" on storage.objects;
create policy "admins update product photos" on storage.objects
  for update to authenticated using (bucket_id = 'product-photos' and public.is_admin());

-- Approve a submission: the admin's app sends the product record (built from the
-- checked text, in Open Food Facts format) and its score. Only the ingredients are
-- required; name, brand, nutrition facts and product photo are optional. A submission
-- from a failed scan keeps its barcode; one without gets the code 'sub-<id>'.
create or replace function public.admin_approve_submission(
  p_id bigint, p_data jsonb, p_score int, p_ingredients text[], p_note text default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  s    public.product_submissions;
  code text;
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  select * into s from public.product_submissions where id = p_id for update;
  if not found then raise exception 'submission not found'; end if;
  if coalesce(trim(p_data ->> 'ingredients_text'), '') = '' then raise exception 'the ingredients are required'; end if;
  code := coalesce(nullif(trim(s.barcode), ''), 'sub-' || s.id);
  perform public.upsert_product(code, p_data || jsonb_build_object('code', code), p_score,
                                coalesce(p_ingredients, '{}'), 'submission');
  update public.products set source = 'user_submission' where barcode = code;
  update public.product_submissions
     set status = 'approved', reviewed_at = now(), reviewed_by = auth.jwt() ->> 'email',
         review_note = p_note, product_code = code,
         product_name = p_data ->> 'product_name', brand = nullif(p_data ->> 'brands', ''),
         ingredients_text = p_data ->> 'ingredients_text'
   where id = p_id;
  return code;
end $$;
revoke all on function public.admin_approve_submission(bigint, jsonb, int, text[], text) from public;
grant execute on function public.admin_approve_submission(bigint, jsonb, int, text[], text) to authenticated;

create or replace function public.admin_reject_submission(p_id bigint, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  update public.product_submissions
     set status = 'rejected', reviewed_at = now(), reviewed_by = auth.jwt() ->> 'email', review_note = p_note
   where id = p_id;
end $$;
revoke all on function public.admin_reject_submission(bigint, text) from public;
grant execute on function public.admin_reject_submission(bigint, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Store prices from Google Shopping (SerpApi, free plan: 250 searches a month).
-- The store-prices Edge Function writes here with the service role; the app only reads.
-- One row per barcode, reused by every user for 7 days so the free searches last.
create table if not exists public.shopping_prices (
  barcode     text primary key,
  query       text not null,
  results     jsonb not null default '[]',
  fetched_at  timestamptz not null default now()
);
alter table public.shopping_prices enable row level security;
drop policy if exists "anyone can read shopping prices" on public.shopping_prices;
create policy "anyone can read shopping prices" on public.shopping_prices for select using (true);

-- SerpApi searches used per month ('2026-12'), so the function stops before the free limit.
create table if not exists public.serpapi_usage (
  month     text primary key,
  searches  int not null default 0
);
alter table public.serpapi_usage enable row level security; -- no policies: service role only

-- Adds delta to this month's count unless that would pass cap. Returns the new count,
-- or -1 when the cap is reached (nothing added). Service role only.
create or replace function public.serpapi_usage_add(delta int, cap int)
returns int language plpgsql security definer set search_path = public as $$
declare m text := to_char(now() at time zone 'utc', 'YYYY-MM'); n int;
begin
  insert into public.serpapi_usage (month, searches) values (m, 0) on conflict (month) do nothing;
  update public.serpapi_usage set searches = greatest(0, searches + delta)
    where month = m and (delta <= 0 or searches + delta <= cap)
    returning searches into n;
  return coalesce(n, -1);
end $$;
revoke all on function public.serpapi_usage_add(int, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Ingredient lists linked to the ingredients table.
-- Every word in a user's ingredient lists is one ingredient. Words are matched by
-- match_key: lower case, single spaces, last word made singular ("Eggs" -> "egg").
-- Adding a word links it to the ingredient with that key; only when none exists is
-- a new ingredient created, named by its key and marked user_defined (with who
-- made it). A second user adding the same word links to that same ingredient.
-- The links live in list_ingredients and are rebuilt by a trigger whenever
-- profiles.ingredient_filters changes, so every way of changing lists (add, copy,
-- move, reset, import, guest lists saved at sign-in) is covered.
-- ---------------------------------------------------------------------------

-- Same rules as IngredientFilters.singularWord / canonical in the app.
create or replace function public.ingredient_singular(w text)
returns text language plpgsql immutable set search_path = public as $$
begin
  if w is null or length(w) <= 3 or w !~ '^[a-z]+$'
     or w = any (array['molasses','oats','greens','grits','brussels','swiss','citrus','hummus',
                       'couscous','asparagus','octopus','propolis','isinglass','series','species'])
     or w ~ '(ss|us|is)$' then
    return w;
  end if;
  if w = any (array['cookies','brownies','pies','smoothies','veggies','calories','ties','goodies','sweeties']) then
    return left(w, -1);
  end if;
  if w ~ 'ies$' and length(w) > 4 then return left(w, -3) || 'y'; end if;
  if w ~ '(oes|ches|shes|sses|xes|zes)$' then return left(w, -2); end if;
  if w ~ 's$' then return left(w, -1); end if;
  return w;
end $$;

create or replace function public.ingredient_match_key(t text)
returns text language sql immutable set search_path = public as $$
  select case when n = '' then '' when n !~ ' ' then public.ingredient_singular(n)
         else regexp_replace(n, '[^ ]+$', '') || public.ingredient_singular(substring(n from '[^ ]+$')) end
  from (select trim(regexp_replace(lower(coalesce(t, '')), '\s+', ' ', 'g')) as n) x
$$;

alter table public.ingredients add column if not exists match_key text;
alter table public.ingredients add column if not exists user_defined boolean not null default false;
alter table public.ingredients add column if not exists created_by uuid references auth.users(id) on delete set null;
create index if not exists ingredients_match_key on public.ingredients (match_key);
-- User-added words are private: each user has their own ingredient per word as
-- typed (lower case, so "Eggs" and "eggs" are one), seen only by that user. Other
-- users see the common ingredients plus their own. A private word whose cleaned-up
-- form is a common ingredient ("eggs" -> "egg") is linked to it (linked_ingredient_id).
-- (Replaces the old one-shared-user-ingredient-per-word index.)
drop index if exists public.ingredients_user_match_key;
alter table public.ingredients add column if not exists linked_ingredient_id bigint
  references public.ingredients(id) on delete set null;
create unique index if not exists ingredients_user_word on public.ingredients (created_by, name) where user_defined;
drop policy if exists "anyone can read ingredients" on public.ingredients;
drop policy if exists "read common and own ingredients" on public.ingredients;
create policy "read common and own ingredients" on public.ingredients for select
  using (not user_defined or created_by = auth.uid() or public.is_admin());

create or replace function public.ingredients_set_match_key()
returns trigger language plpgsql set search_path = public as $$
begin
  new.match_key := public.ingredient_match_key(new.name);
  return new;
end $$;
drop trigger if exists ingredients_match_key on public.ingredients;
create trigger ingredients_match_key before insert or update of name on public.ingredients
  for each row execute function public.ingredients_set_match_key();
update public.ingredients set match_key = public.ingredient_match_key(name)
 where match_key is distinct from public.ingredient_match_key(name);

-- Which ingredient each word of each user's list points to.
create table if not exists public.list_ingredients (
  user_id        uuid   not null references auth.users(id) on delete cascade,
  list_id        text   not null,              -- the list's id in ingredient_filters
  list_name      text,
  ingredient_id  bigint not null references public.ingredients(id) on delete cascade,
  term           text   not null,              -- the word as saved in the list
  primary key (user_id, list_id, ingredient_id)
);
create index if not exists list_ingredients_ingredient on public.list_ingredients (ingredient_id);
alter table public.list_ingredients enable row level security;
drop policy if exists "users read own list ingredients" on public.list_ingredients;
create policy "users read own list ingredients" on public.list_ingredients
  for select using (auth.uid() = user_id);

-- The ingredient for a word in a user's list:
--  * a common ingredient named exactly that word (case-insensitive) -> that one;
--  * otherwise the user's own private ingredient for the word as typed ("eggs"),
--    made if needed and linked to the best common ingredient with the same
--    cleaned-up form ("egg"; Open Food Facts ones first, then the most used), or,
--    with no common one, to the user's own base word ("abcs" -> "abc").
create or replace function public.ingredient_for_word(p_word text, p_user uuid)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  n  text := trim(regexp_replace(lower(public.ingredient_name(p_word)), '\s+', ' ', 'g'));
  k  text := public.ingredient_match_key(n);
  v_id bigint;
  v_link bigint;
begin
  if n = '' or length(n) > 120 then return null; end if;
  select i.id into v_id from public.ingredients i
   where not i.user_defined and lower(i.name) = n
   order by (i.in_off_taxonomy is true) desc, i.product_count desc, i.id limit 1;
  if v_id is not null then return v_id; end if;
  if p_user is null then return null; end if;
  select i.id into v_link from public.ingredients i
   where not i.user_defined and i.match_key = k
   order by (i.in_off_taxonomy is true) desc, i.product_count desc, i.id limit 1;
  if v_link is null and n <> k then
    select i.id into v_link from public.ingredients i
     where i.user_defined and i.created_by = p_user and i.match_key = k and i.name <> n
     order by i.id limit 1;
  end if;
  select i.id into v_id from public.ingredients i
   where i.user_defined and i.created_by = p_user and i.name = n;
  if v_id is null then
    insert into public.ingredients (key, name, user_defined, created_by, allergens, diet, linked_ingredient_id)
    values ('user:' || p_user || ':' || n, n, true, p_user, public.ingredient_allergens(n), 'unknown', v_link)
    on conflict (key) do nothing
    returning ingredients.id into v_id;
    if v_id is null then select i.id into v_id from public.ingredients i where i.key = 'user:' || p_user || ':' || n; end if;
  elsif v_link is not null then
    update public.ingredients set linked_ingredient_id = v_link
     where id = v_id and linked_ingredient_id is distinct from v_link;
  end if;
  return v_id;
end $$;
revoke all on function public.ingredient_for_word(text, uuid) from public, anon, authenticated;

-- Rebuilds one user's links from their lists.
create or replace function public.link_lists_for(p_user uuid, p_filters jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.list_ingredients where user_id = p_user;
  if p_filters is null or jsonb_typeof(p_filters) <> 'array' then return; end if;
  insert into public.list_ingredients (user_id, list_id, list_name, ingredient_id, term)
  select distinct on (l.id, i.id) p_user, l.id, l.name, i.id, w.term
  from (select f ->> 'id' as id, f ->> 'name' as name, f -> 'terms' as terms
          from jsonb_array_elements(p_filters) f
         where f ->> 'id' is not null and jsonb_typeof(f -> 'terms') = 'array'
         limit 100) l
  cross join lateral (select t as term from jsonb_array_elements_text(l.terms) t limit 2000) w
  cross join lateral (select public.ingredient_for_word(w.term, p_user) as id) i
  where i.id is not null
  on conflict do nothing;
  -- A word the user added (private ingredient) that is now in none of their lists
  -- is deleted for good; primary ingredients are never deleted.
  delete from public.ingredients i
   where i.user_defined and i.created_by = p_user
     and not exists (select 1 from public.list_ingredients li where li.ingredient_id = i.id)
     and not exists (select 1 from public.product_ingredients pi where pi.ingredient_id = i.id);
end $$;
revoke all on function public.link_lists_for(uuid, jsonb) from public, anon, authenticated;

create or replace function public.link_list_ingredients()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.ingredient_filters is not distinct from old.ingredient_filters then
    return new;
  end if;
  perform public.link_lists_for(new.id, new.ingredient_filters);
  return new;
end $$;
drop trigger if exists profiles_link_list_ingredients on public.profiles;
create trigger profiles_link_list_ingredients after insert or update of ingredient_filters on public.profiles
  for each row execute function public.link_list_ingredients();
-- One-off data change on the food-scanner project, 10 Dec 2026 (not repeated here,
-- since re-running it would also turn later private words into common ones):
-- every ingredient that existed then was made a common (primary) ingredient,
-- duplicate user words were merged into one row per name, and all lists relinked:
--   delete from list_ingredients;
--   (duplicate user_defined rows per lower(name) merged into one, references repointed)
--   update ingredients set user_defined = false, created_by = null where user_defined;
--   select link_lists_for(p.id, p.ingredient_filters) from profiles p where p.ingredient_filters is not null;
-- Words users add from now on become their own private ingredients (above).

-- Move everyone onto private ingredients once (old shared user-made words were
-- visible to all); after this, later changes go through the trigger.
do $$ begin
  if not exists (select 1 from public.ingredients where user_defined and key like 'user:%:%') then
    perform public.link_lists_for(p.id, p.ingredient_filters)
       from public.profiles p where p.ingredient_filters is not null;
  end if;
end $$;
-- Link the lists people already have (once; later changes go through the trigger).
select public.link_lists_for(p.id, p.ingredient_filters)
  from public.profiles p
 where p.ingredient_filters is not null
   and not exists (select 1 from public.list_ingredients li where li.user_id = p.id);

-- ---- Bug reports and support queries (safe to re-run) ----
-- Report a Bug (app bar bug icon on most pages, and Help & Support) and
-- Help & Support > Submit a Query. Anyone can add; only admins can read
-- (Admin > Feedback) and change a bug's status.
create table if not exists public.bug_reports (
  id           bigint generated always as identity primary key,
  created_at   timestamptz not null default now(),
  user_id      uuid references auth.users(id) on delete set null,
  user_email   text,
  screen       text not null,          -- page it was sent from, e.g. 'Product page'
  description  text not null,
  details      jsonb,                  -- context: barcode, product name, platform...
  app_version  text,
  status       text not null default 'open'
);
alter table public.bug_reports drop constraint if exists bug_reports_status_check;
alter table public.bug_reports add constraint bug_reports_status_check
  check (status in ('open', 'fixed', 'closed'));
create index if not exists bug_reports_status on public.bug_reports (status, created_at desc);
alter table public.bug_reports enable row level security;
drop policy if exists "anyone can report bugs" on public.bug_reports;
create policy "anyone can report bugs" on public.bug_reports
  for insert to anon, authenticated
  with check ((user_id is null or user_id = auth.uid()) and status = 'open');
drop policy if exists "admins read bugs" on public.bug_reports;
create policy "admins read bugs" on public.bug_reports
  for select to authenticated using (public.is_admin());
drop policy if exists "admins update bugs" on public.bug_reports;
create policy "admins update bugs" on public.bug_reports
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

create table if not exists public.support_queries (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  user_id     uuid references auth.users(id) on delete set null,
  user_email  text,
  subject     text,
  message     text not null
);
alter table public.support_queries enable row level security;
drop policy if exists "anyone can send queries" on public.support_queries;
create policy "anyone can send queries" on public.support_queries
  for insert to anon, authenticated
  with check (user_id is null or user_id = auth.uid());
drop policy if exists "admins read queries" on public.support_queries;
create policy "admins read queries" on public.support_queries
  for select to authenticated using (public.is_admin());

-- ---------------------------------------------------------------------------
-- New Ingredients review (Dec 2026). See review_status on public.ingredients.

-- Product page: the review status of each of a product's ingredients (the label
-- texts the app shows), as 'approved', 'pending' or 'rejected'. An ingredient no
-- common ingredient matches yet (by cleaned name or match key) is added first as
-- 'pending', so it reaches the admin's review list. At most 300 per call. Open
-- to guests too, like record_product_scan (in development).
create or replace function public.ingredient_review(p_items text[])
returns table (item text, status text)
language plpgsql security definer set search_path = public as $$
begin
  p_items := coalesce(p_items[1:300], '{}');
  insert into public.ingredients (key, name, review_status)
  select distinct 'text:' || a.n, a.n, 'pending'
  from unnest(p_items) as u(txt)
  cross join lateral (select public.ingredient_name(u.txt) as n) a
  where a.n <> '' and length(a.n) <= 120
    and not exists (
      select 1 from public.ingredients i
      where not i.user_defined
        and (i.name = a.n or i.match_key = public.ingredient_match_key(a.n)))
  on conflict (key) do nothing;

  return query
  select u.txt,
         coalesce((
           select case when bool_or(i.review_status = 'approved') then 'approved'
                       when bool_or(i.review_status = 'pending') then 'pending'
                       else 'rejected' end
           from public.ingredients i
           where not i.user_defined
             and (i.name = a.n or i.match_key = public.ingredient_match_key(a.n))),
           'approved')  -- empty or too long to file: shown as a normal ingredient
  from unnest(p_items) as u(txt)
  cross join lateral (select public.ingredient_name(u.txt) as n) a;
end $$;
revoke all on function public.ingredient_review(text[]) from public;
grant execute on function public.ingredient_review(text[]) to anon, authenticated;

-- Admin > New Ingredients: the ingredients waiting for review, newest first, with
-- how many products have them and one example product.
create or replace function public.admin_pending_ingredients()
returns table (id bigint, name text, product_count int, first_seen_at timestamptz, example text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  -- One row per cleaned-up name (a scan can file "en:x" and "text:x" for one word).
  return query
  select * from (
    select distinct on (coalesce(i.match_key, i.name))
           i.id, i.name, i.product_count, i.first_seen_at,
           (select coalesce(nullif(p.name, ''), 'Product') || ' (' || p.barcode || ')'
              from public.product_ingredients pi join public.products p on p.barcode = pi.barcode
             where pi.ingredient_id = i.id limit 1)
    from public.ingredients i
    where i.review_status = 'pending' and not i.user_defined
    order by coalesce(i.match_key, i.name), i.product_count desc
  ) x
  order by x.first_seen_at desc
  limit 500;
end $$;
revoke all on function public.admin_pending_ingredients() from public;
grant execute on function public.admin_pending_ingredients() to authenticated;

-- Admin approves (p_approve true) or cancels (false) a new ingredient, together with
-- any other waiting row of the same cleaned-up name.
create or replace function public.admin_review_ingredient(p_id bigint, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  update public.ingredients
     set review_status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_at = now(), reviewed_by = auth.jwt() ->> 'email', updated_at = now()
   where not user_defined
     and (id = p_id
          or (review_status = 'pending'
              and match_key = (select match_key from public.ingredients where id = p_id)));
end $$;
revoke all on function public.admin_review_ingredient(bigint, boolean) from public;
grant execute on function public.admin_review_ingredient(bigint, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Prices from ShopSavvy (Dec 2026), looked up by barcode by the shopsavvy-prices
-- Edge Function (service role); the app only reads. One row per barcode, reused by
-- every user for 7 days. Third section of the Prices card.
create table if not exists public.shopsavvy_prices (
  barcode     text primary key,
  results     jsonb not null default '[]',
  fetched_at  timestamptz not null default now()
);
alter table public.shopsavvy_prices enable row level security;
drop policy if exists "anyone can read shopsavvy prices" on public.shopsavvy_prices;
create policy "anyone can read shopsavvy prices" on public.shopsavvy_prices for select using (true);

-- Paid/limited API calls per service and month ('shopsavvy', '2026-12'), so the
-- Edge Functions stop at a monthly limit. (SerpApi still uses serpapi_usage.)
create table if not exists public.api_usage (
  service  text not null,
  month    text not null,
  calls    int  not null default 0,
  primary key (service, month)
);
alter table public.api_usage enable row level security; -- no policies: service role only

-- Adds delta to this month's count for p_service unless that would pass cap. Returns
-- the new count, or -1 when the cap is reached (nothing added). Service role only.
create or replace function public.api_usage_add(p_service text, delta int, cap int)
returns int language plpgsql security definer set search_path = public as $$
declare m text := to_char(now() at time zone 'utc', 'YYYY-MM'); n int;
begin
  insert into public.api_usage (service, month, calls) values (p_service, m, 0)
    on conflict (service, month) do nothing;
  update public.api_usage set calls = greatest(0, calls + delta)
    where service = p_service and month = m and (delta <= 0 or calls + delta <= cap)
    returning calls into n;
  return coalesce(n, -1);
end $$;
revoke all on function public.api_usage_add(text, int, int) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Favourites (Dec 2026): products a user saved with the heart on the product page.
-- One row per user and product; each user sees and changes only their own.
create table if not exists public.favorites (
  user_id       uuid not null references auth.users(id) on delete cascade,
  barcode       text not null,
  product_name  text,
  brand         text,
  image_url     text,
  score         int,
  added_at      timestamptz not null default now(),
  primary key (user_id, barcode)
);
create index if not exists favorites_user_time on public.favorites (user_id, added_at desc);
alter table public.favorites enable row level security;
drop policy if exists "own favorites" on public.favorites;
create policy "own favorites" on public.favorites
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- Product name typed on the result page after the photo flow (Dec 2026). The
-- submission is saved as soon as the photos are read (before the name is typed),
-- with a random client_ref made by the app; the name is then filled in through
-- set_submission_name(), which only touches a pending submission with that ref
-- from the last day. Guests can't read their own rows, so the ref (not the id) is used.
alter table public.product_submissions add column if not exists client_ref text;
create index if not exists product_submissions_ref on public.product_submissions (client_ref)
  where client_ref is not null;

create or replace function public.set_submission_name(p_ref text, p_name text)
returns void language sql security definer set search_path = public as $$
  update public.product_submissions
     set product_name = nullif(left(trim(coalesce(p_name, '')), 200), '')
   where client_ref = p_ref and length(p_ref) >= 24
     and status = 'pending'
     and created_at > now() - interval '1 day';
$$;
revoke all on function public.set_submission_name(text, text) from public;
grant execute on function public.set_submission_name(text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- New Ingredients system list (Dec 2026). Manage Ingredient Rules shows a locked
-- "New Ingredients" list that nobody can edit: the ingredients waiting for an
-- admin's review (added as 'pending' by ingredient_review when a barcode scan or
-- an ingredients photo has an ingredient nothing knows yet). Names only, open to
-- guests too. Approved ones become permanent ingredients; rejected ones drop out.
create or replace function public.pending_ingredient_names()
returns table (name text, first_seen_at timestamptz)
language sql stable security definer set search_path = public as $$
  select x.name, x.first_seen_at from (
    select distinct on (coalesce(i.match_key, i.name)) i.name, i.first_seen_at
    from public.ingredients i
    where i.review_status = 'pending' and not i.user_defined
    order by coalesce(i.match_key, i.name), i.first_seen_at desc
  ) x
  order by x.first_seen_at desc
  limit 500;
$$;
revoke all on function public.pending_ingredient_names() from public;
grant execute on function public.pending_ingredient_names() to anon, authenticated;

-- Admin actionable items: how many new ingredients and product submissions are
-- waiting (badge on the menu's Admin item, the Admin tabs and Overview).
create or replace function public.admin_action_counts()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'not an admin'; end if;
  return json_build_object(
    'ingredients', (select count(distinct coalesce(match_key, name)) from public.ingredients
                     where review_status = 'pending' and not user_defined),
    'submissions', (select count(*) from public.product_submissions where status = 'pending'));
end $$;
revoke all on function public.admin_action_counts() from public;
grant execute on function public.admin_action_counts() to authenticated;
