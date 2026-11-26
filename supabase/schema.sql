-- Virtuous Adorne: products, owner whitelist, photo storage.
-- Run this once in Supabase: SQL Editor -> New query -> paste -> Run.
-- BEFORE running: replace OWNER_EMAIL_HERE (last section) with the owner's real login email.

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

-- 4. The owner (CHANGE THIS EMAIL, keep it lower case)
insert into public.admins (email) values ('OWNER_EMAIL_HERE')
on conflict do nothing;
