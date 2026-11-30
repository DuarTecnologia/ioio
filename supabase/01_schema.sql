-- ioió Vintage: execute este arquivo inteiro no SQL Editor do Supabase.
-- Não contém senha nem chave secreta. Pode ser executado novamente.
begin;

create table if not exists public.ioio_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.ioio_admins enable row level security;
revoke all on public.ioio_admins from anon, authenticated;
grant select on public.ioio_admins to authenticated;
drop policy if exists ioio_admin_self_read on public.ioio_admins;
create policy ioio_admin_self_read on public.ioio_admins
  for select to authenticated using (user_id = (select auth.uid()));
-- Ninguém pode se promover a administrador pela API.

create table if not exists public.ioio_products (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  description text not null default '',
  category text not null default 'Peças',
  size text not null default '',
  measurements text not null default '',
  condition text not null default '',
  price_cents integer not null check (price_cents >= 0),
  stock integer not null default 1 check (stock >= 0 and stock <= 10000),
  status text not null default 'draft'
    check (status in ('draft', 'available', 'reserved', 'sold')),
  is_published boolean not null default false,
  featured boolean not null default false,
  image_urls text[] not null default '{}' check (cardinality(image_urls) <= 10),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint ioio_product_stock_status check (
    (status = 'available' and stock > 0) or
    (status in ('reserved', 'sold') and stock = 0) or
    status = 'draft'
  ),
  constraint ioio_product_publish_status check (not is_published or status <> 'draft')
);
alter table public.ioio_products enable row level security;
revoke all on public.ioio_products from anon, authenticated;
grant select on public.ioio_products to anon, authenticated;
grant insert, update, delete on public.ioio_products to authenticated;

drop policy if exists ioio_products_public_read on public.ioio_products;
create policy ioio_products_public_read on public.ioio_products
  for select to anon, authenticated using (is_published and status <> 'draft');

drop policy if exists ioio_products_admin_all on public.ioio_products;
create policy ioio_products_admin_all on public.ioio_products
  for all to authenticated
  using (exists (
    select 1 from public.ioio_admins where user_id = (select auth.uid())
  ))
  with check (exists (
    select 1 from public.ioio_admins where user_id = (select auth.uid())
  ));

create or replace function public.ioio_set_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;
revoke all on function public.ioio_set_updated_at() from public, anon, authenticated;
drop trigger if exists ioio_products_updated_at on public.ioio_products;
create trigger ioio_products_updated_at
before update on public.ioio_products
for each row execute function public.ioio_set_updated_at();

create index if not exists ioio_products_catalog_idx
  on public.ioio_products (is_published, status, created_at desc);

-- Este bucket é exclusivamente para fotos públicas do catálogo.
-- Não envie documentos pessoais ou arquivos internos para ele.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ioio-products', 'ioio-products', true, 5242880,
  array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists ioio_storage_admin_read on storage.objects;
create policy ioio_storage_admin_read on storage.objects
  for select to authenticated using (
    bucket_id = 'ioio-products' and exists (
      select 1 from public.ioio_admins where user_id = (select auth.uid())
    )
  );
drop policy if exists ioio_storage_admin_insert on storage.objects;
create policy ioio_storage_admin_insert on storage.objects
  for insert to authenticated with check (
    bucket_id = 'ioio-products' and exists (
      select 1 from public.ioio_admins where user_id = (select auth.uid())
    )
  );
drop policy if exists ioio_storage_admin_update on storage.objects;
create policy ioio_storage_admin_update on storage.objects
  for update to authenticated using (
    bucket_id = 'ioio-products' and exists (
      select 1 from public.ioio_admins where user_id = (select auth.uid())
    )
  ) with check (
    bucket_id = 'ioio-products' and exists (
      select 1 from public.ioio_admins where user_id = (select auth.uid())
    )
  );
drop policy if exists ioio_storage_admin_delete on storage.objects;
create policy ioio_storage_admin_delete on storage.objects
  for delete to authenticated using (
    bucket_id = 'ioio-products' and exists (
      select 1 from public.ioio_admins where user_id = (select auth.uid())
    )
  );
commit;
