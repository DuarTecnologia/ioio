-- ioió: pedidos manuais e movimentação de estoque.
-- Execute DEPOIS de 01_schema.sql. Não altera produtos existentes ao instalar.
begin;

create table if not exists public.ioio_orders (
  id uuid primary key,
  customer_name text not null check (char_length(btrim(customer_name)) between 1 and 160),
  customer_phone text not null default '' check (customer_phone = '' or customer_phone ~ '^[0-9]{10,15}$'),
  notes text not null default '' check (char_length(notes) <= 3000),
  status text not null default 'pending' check (status in ('pending','reserved','completed','cancelled')),
  total_cents bigint not null default 0 check (total_cents >= 0),
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reserved_at timestamptz,
  completed_at timestamptz,
  cancelled_at timestamptz
);
create table if not exists public.ioio_order_items (
  order_id uuid not null references public.ioio_orders(id) on delete restrict,
  product_id uuid not null references public.ioio_products(id) on delete restrict,
  product_name text not null,
  product_size text not null default '',
  quantity integer not null check (quantity between 1 and 10000),
  unit_price_cents integer not null check (unit_price_cents >= 0),
  primary key (order_id, product_id)
);
create index if not exists ioio_orders_status_created_idx on public.ioio_orders(status, created_at desc);
create index if not exists ioio_order_items_product_idx on public.ioio_order_items(product_id);
alter table public.ioio_orders enable row level security;
alter table public.ioio_order_items enable row level security;
revoke all on public.ioio_orders, public.ioio_order_items from anon, authenticated;
grant select on public.ioio_orders, public.ioio_order_items to authenticated;
drop policy if exists ioio_orders_admin_read on public.ioio_orders;
create policy ioio_orders_admin_read on public.ioio_orders for select to authenticated
  using (exists (select 1 from public.ioio_admins where user_id = (select auth.uid())));
drop policy if exists ioio_order_items_admin_read on public.ioio_order_items;
create policy ioio_order_items_admin_read on public.ioio_order_items for select to authenticated
  using (exists (select 1 from public.ioio_admins where user_id = (select auth.uid())));

-- Grava um pedido pendente. Não reserva nem desconta estoque nesta etapa.
-- O mesmo UUID pode ser reenviado sem duplicar o pedido após falha de rede.
create or replace function public.ioio_create_order(
  p_order_id uuid, p_customer_name text, p_customer_phone text,
  p_notes text, p_items jsonb
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  entry jsonb;
  product public.ioio_products%rowtype;
  units integer;
  inserted_id uuid;
  seen_ids uuid[] := '{}';
  product_id uuid;
begin
  if not exists (select 1 from public.ioio_admins where user_id = auth.uid()) then
    raise exception 'Somente administradores podem registrar pedidos.' using errcode = '42501';
  end if;
  if p_order_id is null or p_customer_name is null or char_length(btrim(p_customer_name)) not between 1 and 160 then
    raise exception 'Informe o nome do cliente (até 160 caracteres).';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'Selecione as peças do pedido.';
  end if;
  if jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'Um pedido deve ter de 1 a 50 peças diferentes.';
  end if;
  insert into public.ioio_orders(id,customer_name,customer_phone,notes,created_by,updated_by)
    values(p_order_id,btrim(p_customer_name),coalesce(p_customer_phone,''),coalesce(p_notes,''),auth.uid(),auth.uid())
    on conflict(id) do nothing returning id into inserted_id;
  if inserted_id is null then return p_order_id; end if;

  -- Mesma ordem de bloqueio usada em todas as movimentações.
  for entry in select value from jsonb_array_elements(p_items) order by value->>'product_id'
  loop
    if coalesce(entry->>'product_id','') = '' or coalesce(entry->>'quantity','') !~ '^[0-9]+$' then
      raise exception 'Peça ou quantidade inválida.';
    end if;
    product_id := (entry->>'product_id')::uuid;
    units := (entry->>'quantity')::integer;
    if units not between 1 and 10000 or product_id = any(seen_ids) then
      raise exception 'Quantidade inválida ou peça repetida no pedido.';
    end if;
    seen_ids := array_append(seen_ids,product_id);
    select * into product from public.ioio_products where id = product_id for update;
    if not found then raise exception 'Uma peça não existe mais. Atualize o acervo.'; end if;
    if product.status <> 'available' or product.stock < units then
      raise exception 'Estoque insuficiente para: %.', product.name;
    end if;
    -- Preço é obtido no banco, nunca do valor enviado pelo navegador.
    insert into public.ioio_order_items(order_id,product_id,product_name,product_size,quantity,unit_price_cents)
      values(p_order_id,product.id,product.name,product.size,units,product.price_cents);
  end loop;
  update public.ioio_orders set total_cents = (
    select sum(quantity::bigint * unit_price_cents) from public.ioio_order_items where order_id = p_order_id
  ) where id = p_order_id;
  return p_order_id;
end;
$$;

-- Reserva -> retira do disponível. Venda de uma reserva -> não desconta de novo.
-- Cancelamento de reserva -> devolve exatamente as unidades reservadas.
create or replace function public.ioio_transition_order(p_order_id uuid, p_action text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  target public.ioio_orders%rowtype;
  product public.ioio_products%rowtype;
  line record;
  remaining integer;
  other_reservations boolean;
begin
  if not exists (select 1 from public.ioio_admins where user_id = auth.uid()) then
    raise exception 'Somente administradores podem alterar pedidos.' using errcode = '42501';
  end if;
  if p_action is null or p_action not in ('reserve','complete','cancel') then
    raise exception 'Ação inválida.';
  end if;
  select * into target from public.ioio_orders where id = p_order_id for update;
  if not found then raise exception 'Pedido não encontrado.'; end if;
  -- Repetir a mesma ação não movimenta o estoque novamente.
  if (p_action='reserve' and target.status='reserved') or
     (p_action='complete' and target.status='completed') or
     (p_action='cancel' and target.status='cancelled') then return p_order_id; end if;
  if target.status in ('completed','cancelled') then
    raise exception 'Pedido já encerrado. Vendas concluídas não são canceladas por este fluxo.';
  end if;
  if not exists (select 1 from public.ioio_order_items where order_id=p_order_id) then
    raise exception 'Este pedido não contém peças.';
  end if;

  for line in select * from public.ioio_order_items where order_id=p_order_id order by product_id
  loop
    select * into product from public.ioio_products where id=line.product_id for update;
    if not found then raise exception 'Uma peça do pedido não existe mais.'; end if;
    if target.status='pending' and p_action in ('reserve','complete') then
      if product.status<>'available' or product.stock<line.quantity then
        raise exception 'Estoque insuficiente para: %. Nenhuma peça foi movimentada.',line.product_name;
      end if;
      remaining := product.stock-line.quantity;
      if remaining = 0 and p_action='complete' then
        select exists (
          select 1 from public.ioio_order_items i join public.ioio_orders o on o.id=i.order_id
          where i.product_id=product.id and o.status='reserved' and o.id<>p_order_id
        ) into other_reservations;
      else other_reservations := false; end if;
      update public.ioio_products set stock=remaining,
        status=case when remaining>0 then 'available' when p_action='reserve' or other_reservations then 'reserved' else 'sold' end
        where id=product.id;
    elsif target.status='reserved' and p_action='cancel' then
      -- Se o admin ajustou o estoque manualmente, o limite continua sendo validado.
      update public.ioio_products set stock=stock+line.quantity,status='available' where id=product.id;
    elsif target.status='reserved' and p_action='complete' and product.stock=0 then
      select exists (
        select 1 from public.ioio_order_items i join public.ioio_orders o on o.id=i.order_id
        where i.product_id=product.id and o.status='reserved' and o.id<>p_order_id
      ) into other_reservations;
      update public.ioio_products set status=case when other_reservations then 'reserved' else 'sold' end where id=product.id;
    end if;
  end loop;
  update public.ioio_orders set
    status=case p_action when 'reserve' then 'reserved' when 'complete' then 'completed' else 'cancelled' end,
    updated_at=now(),updated_by=auth.uid(),
    reserved_at=case when p_action='reserve' then now() else reserved_at end,
    completed_at=case when p_action='complete' then now() else completed_at end,
    cancelled_at=case when p_action='cancel' then now() else cancelled_at end
    where id=p_order_id;
  return p_order_id;
end;
$$;
revoke all on function public.ioio_create_order(uuid,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.ioio_transition_order(uuid,text) from public,anon,authenticated;
grant execute on function public.ioio_create_order(uuid,text,text,text,jsonb) to authenticated;
grant execute on function public.ioio_transition_order(uuid,text) to authenticated;
notify pgrst, 'reload schema';
commit;
