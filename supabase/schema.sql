-- Virtuous Adorne: products, owner whitelist, photo storage.
-- Run this once in Supabase: SQL Editor -> New query -> paste -> Run.
-- BEFORE running: replace virtousadorne@gmail.com (last section) with the owner's real login email.

-- 1. Who may edit (the owner's login email, lower case)
create table if not exists public.admins (
  email text primary key check (email = lower(email))
);
alter table public.admins enable row level security;
-- No policies on purpose: nobody can read or change this list through the website.

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.admins a
    where a.email = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- 2. Products: one row per photo, with its own exact price
create table if not exists public.products (
  id            uuid primary key default gen_random_uuid(),
  category      text not null check (category in
                  ('berets','beanies','earrings','scrunchies','headbands','ties','bags','tops','jackets')),
  look          text not null check (char_length(btrim(look)) between 2 and 120),
  style         text not null default '' check (style in ('', 'Embellished', 'Non-embellished')),
  price         integer check (price is null or (price > 0 and price <= 10000000)),
  image_url     text not null check (char_length(image_url) between 5 and 600),
  show_on_front boolean not null default false,
  active        boolean not null default true,
  created_at    timestamptz not null default now()
);
create index if not exists products_category_idx on public.products (category, created_at);

alter table public.products enable row level security;

drop policy if exists "shop reads visible products" on public.products;
create policy "shop reads visible products" on public.products
  for select using (active or public.is_admin());

drop policy if exists "owner adds products" on public.products;
create policy "owner adds products" on public.products
  for insert to authenticated with check (public.is_admin());

drop policy if exists "owner edits products" on public.products;
create policy "owner edits products" on public.products
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "owner deletes products" on public.products;
create policy "owner deletes products" on public.products
  for delete to authenticated using (public.is_admin());

-- 3. Photo storage (public to view, only the owner can add, change or remove)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-photos', 'product-photos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

-- Photos are viewed through their public web address, so nobody else needs to list the bucket.
drop policy if exists "owner lists photos" on storage.objects;
create policy "owner lists photos" on storage.objects
  for select to authenticated using (bucket_id = 'product-photos' and public.is_admin());

drop policy if exists "owner uploads photos" on storage.objects;
create policy "owner uploads photos" on storage.objects
  for insert to authenticated with check (bucket_id = 'product-photos' and public.is_admin());

drop policy if exists "owner updates photos" on storage.objects;
create policy "owner updates photos" on storage.objects
  for update to authenticated using (bucket_id = 'product-photos' and public.is_admin())
  with check (bucket_id = 'product-photos' and public.is_admin());

drop policy if exists "owner deletes photos" on storage.objects;
create policy "owner deletes photos" on storage.objects
  for delete to authenticated using (bucket_id = 'product-photos' and public.is_admin());

-- 4. Orders and custom enquiries (customers can only SEND them, only the owner can read them)
create table if not exists public.requests (
  id         uuid primary key,   -- made by the shop, so sending the same order twice never makes two rows (the 2nd send refreshes it)
  kind       text not null check (kind in ('order', 'custom')),
  ref        text not null check (char_length(ref) between 3 and 40),
  name       text not null check (char_length(btrim(name)) between 2 and 120),
  phone      text not null default '' check (char_length(phone) <= 40),
  address    text not null default '' check (char_length(address) <= 300),
  area       text not null default '' check (char_length(area) <= 60),
  city       text not null default '' check (char_length(city) <= 80),
  notes      text not null default '' check (char_length(notes) <= 1000),
  items      jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 30),
  subtotal   integer check (subtotal is null or (subtotal >= 0 and subtotal <= 100000000)),
  details    jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  photos     text[] not null default '{}' check (cardinality(photos) <= 5),
  status     text not null default 'new' check (status in ('new', 'in_progress', 'paid', 'delivered', 'cancelled')),
  owner_note text not null default '' check (char_length(owner_note) <= 1000),
  amount_paid integer check (amount_paid is null or (amount_paid >= 0 and amount_paid <= 100000000)),  -- what the owner actually received
  history    jsonb not null default '[]'::jsonb check (jsonb_typeof(history) = 'array' and jsonb_array_length(history) <= 60),  -- timeline, written by the trigger below
  created_at timestamptz not null default now()
);
alter table public.requests add column if not exists amount_paid integer check (amount_paid is null or (amount_paid >= 0 and amount_paid <= 100000000));
alter table public.requests add column if not exists history jsonb not null default '[]'::jsonb check (jsonb_typeof(history) = 'array' and jsonb_array_length(history) <= 60);
create index if not exists requests_created_idx on public.requests (created_at desc);

alter table public.requests enable row level security;

-- Nobody can insert, read or change rows directly except the owner. Customers go through submit_request() below.
drop policy if exists "owner reads requests" on public.requests;
create policy "owner reads requests" on public.requests
  for select to authenticated using (public.is_admin());

drop policy if exists "owner updates requests" on public.requests;
create policy "owner updates requests" on public.requests
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "owner deletes requests" on public.requests;
create policy "owner deletes requests" on public.requests
  for delete to authenticated using (public.is_admin());

-- Timeline: every time the owner changes the status, the date and time is added automatically.
create or replace function public.log_request_status()
returns trigger
language plpgsql
as $$
begin
  if new.status is distinct from old.status then
    new.history := coalesce(old.history, '[]'::jsonb) || jsonb_build_array(jsonb_build_object('status', new.status, 'at', now()));
  else
    new.history := old.history;   -- nobody can rewrite the timeline by hand
  end if;
  return new;
end;
$$;
drop trigger if exists requests_log_status on public.requests;
create trigger requests_log_status before update on public.requests
  for each row execute function public.log_request_status();

-- The one door customers use. It checks everything, stores the request and returns nothing private.
create or replace function public.submit_request(p jsonb)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id      uuid;
  v_kind    text;
  v_ref     text;
  v_name    text;
  v_photos  text[];
  v_items   jsonb;
  v_details jsonb;
  v_sub     integer;
  v_path    text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'bad request';
  end if;

  -- crude flood guard: a small shop never gets this many in an hour
  if (select count(*) from public.requests where created_at > now() - interval '1 hour') >= 120 then
    raise exception 'busy, please send on WhatsApp';
  end if;

  v_id   := (p ->> 'id')::uuid;
  v_kind := p ->> 'kind';
  v_ref  := left(btrim(coalesce(p ->> 'ref', '')), 40);
  v_name := left(btrim(coalesce(p ->> 'name', '')), 120);
  v_items   := coalesce(p -> 'items', '[]'::jsonb);
  v_details := coalesce(p -> 'details', '{}'::jsonb);
  v_sub     := nullif(p ->> 'subtotal', '')::integer;

  if jsonb_typeof(v_items) <> 'array' or jsonb_typeof(v_details) <> 'object' then
    raise exception 'bad request';
  end if;
  if octet_length(v_items::text) > 20000 or octet_length(v_details::text) > 6000 then
    raise exception 'too big';
  end if;

  -- photos must be files this same request uploaded: <request id>/<name>.jpg
  v_photos := '{}';
  if jsonb_typeof(coalesce(p -> 'photos', '[]'::jsonb)) = 'array' then
    for v_path in select jsonb_array_elements_text(coalesce(p -> 'photos', '[]'::jsonb)) loop
      if v_path !~ ('^' || v_id::text || '/[A-Za-z0-9_-]{4,40}\.jpg$') then
        raise exception 'bad photo';
      end if;
      v_photos := v_photos || v_path;
    end loop;
  end if;

  insert into public.requests (id, kind, ref, name, phone, address, area, city, notes, items, subtotal, details, photos)
  values (
    v_id, v_kind, v_ref, v_name,
    left(coalesce(p ->> 'phone', ''), 40),
    left(coalesce(p ->> 'address', ''), 300),
    left(coalesce(p ->> 'area', ''), 60),
    left(coalesce(p ->> 'city', ''), 80),
    left(coalesce(p ->> 'notes', ''), 1000),
    v_items, v_sub, v_details, v_photos
  )
  on conflict (id) do update set
    kind = excluded.kind, ref = excluded.ref, name = excluded.name, phone = excluded.phone,
    address = excluded.address, area = excluded.area, city = excluded.city, notes = excluded.notes,
    items = excluded.items, subtotal = excluded.subtotal, details = excluded.details, photos = excluded.photos
    where public.requests.status = 'new';   -- sending again before the owner has touched it just refreshes it

  return v_ref;
end;
$$;
revoke all on function public.submit_request(jsonb) from public;
grant execute on function public.submit_request(jsonb) to anon, authenticated;

-- Reference photos from the custom order form: private, customers can add, only the owner can see or remove.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('request-photos', 'request-photos', false, 3145728, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 3145728, allowed_mime_types = array['image/jpeg'];

drop policy if exists "customers add request photos" on storage.objects;
create policy "customers add request photos" on storage.objects
  for insert to anon, authenticated
  with check (
    bucket_id = 'request-photos'
    and (storage.foldername(name))[1] ~ '^[0-9a-f-]{36}$'
    and name ~ '^[0-9a-f-]{36}/[A-Za-z0-9_-]{4,40}\.jpg$'
  );

drop policy if exists "owner sees request photos" on storage.objects;
create policy "owner sees request photos" on storage.objects
  for select to authenticated using (bucket_id = 'request-photos' and public.is_admin());

drop policy if exists "owner removes request photos" on storage.objects;
create policy "owner removes request photos" on storage.objects
  for delete to authenticated using (bucket_id = 'request-photos' and public.is_admin());

-- 5. Reviews: a customer leaves stars and a comment; nothing shows on the shop until the owner approves it.
--    The owner can also add a review herself (for example one a customer sent on WhatsApp, with their permission).
create table if not exists public.reviews (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(btrim(name)) between 2 and 60),
  rating     smallint not null check (rating between 1 and 5),
  comment    text not null default '' check (char_length(comment) <= 600),
  source     text not null default 'customer' check (source in ('customer', 'owner')),
  status     text not null default 'pending' check (status in ('pending', 'approved', 'hidden')),
  created_at timestamptz not null default now()
);
create index if not exists reviews_status_idx on public.reviews (status, created_at desc);

alter table public.reviews enable row level security;

-- The shop (anyone) can read approved reviews only. The owner can read everything.
drop policy if exists "shop reads approved reviews" on public.reviews;
create policy "shop reads approved reviews" on public.reviews
  for select to anon, authenticated using (status = 'approved');

drop policy if exists "owner reads all reviews" on public.reviews;
create policy "owner reads all reviews" on public.reviews
  for select to authenticated using (public.is_admin());

drop policy if exists "owner adds reviews" on public.reviews;
create policy "owner adds reviews" on public.reviews
  for insert to authenticated with check (public.is_admin());

drop policy if exists "owner edits reviews" on public.reviews;
create policy "owner edits reviews" on public.reviews
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "owner deletes reviews" on public.reviews;
create policy "owner deletes reviews" on public.reviews
  for delete to authenticated using (public.is_admin());

-- Customers never write to the table directly. They call this function, which always files the review as "pending".
create or replace function public.submit_review(p jsonb)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name    text;
  v_comment text;
  v_rating  integer;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'bad request';
  end if;

  -- hidden field that real people never fill in: pretend it worked, store nothing
  if btrim(coalesce(p ->> 'website', '')) <> '' then
    return 'ok';
  end if;

  if coalesce(p ->> 'rating', '') !~ '^[1-5]$' then
    raise exception 'choose a rating from 1 to 5';
  end if;
  v_rating  := (p ->> 'rating')::integer;
  v_name    := left(btrim(regexp_replace(coalesce(p ->> 'name', ''), '[\x00-\x1F\x7F]', ' ', 'g')), 60);
  v_comment := left(btrim(regexp_replace(coalesce(p ->> 'comment', ''), '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', '', 'g')), 600);

  if char_length(v_name) < 2 then
    raise exception 'please add your name';
  end if;

  -- crude flood guard: a small shop never gets this many reviews in an hour
  if (select count(*) from public.reviews where source = 'customer' and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'busy, please try again later';
  end if;

  -- the same person pressing send twice should not file it twice
  if exists (
    select 1 from public.reviews r
    where r.source = 'customer' and lower(r.name) = lower(v_name) and r.rating = v_rating
      and r.comment = v_comment and r.created_at > now() - interval '1 day'
  ) then
    return 'ok';
  end if;

  insert into public.reviews (name, rating, comment, source, status)
  values (v_name, v_rating, v_comment, 'customer', 'pending');
  return 'ok';
end;
$$;
revoke all on function public.submit_review(jsonb) from public;
grant execute on function public.submit_review(jsonb) to anon, authenticated;

-- 6. The owner (CHANGE THIS EMAIL, keep it lower case)
insert into public.admins (email) values ('virtousadorne@gmail.com')
on conflict do nothing;

-- 7. Permissions (a new Supabase project gives the public no table access at all, so these are needed)
alter function public.log_request_status() set search_path = '';
revoke all on public.admins, public.products, public.requests, public.reviews from anon, authenticated;
grant select on public.products to anon, authenticated;
grant select on public.reviews  to anon, authenticated;
grant insert, update, delete on public.products to authenticated;
grant insert, update, delete on public.reviews  to authenticated;
grant select, update, delete on public.requests to authenticated;
