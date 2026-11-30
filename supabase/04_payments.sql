-- ioió: registro manual de recebimentos de vendas confirmadas.
-- Execute depois de 03_orders.sql. Não registra pagamentos retroativos automaticamente.
begin;
create table if not exists public.ioio_payments (
  id uuid primary key,
  order_id uuid not null references public.ioio_orders(id) on delete restrict,
  amount_cents bigint not null check (amount_cents > 0),
  method text not null check (method in ('pix','cash','card')),
  received_on date not null,
  notes text not null default '' check (char_length(notes) <= 1000),
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  voided_at timestamptz,
  voided_by uuid references auth.users(id) on delete set null,
  void_reason text,
  constraint ioio_payment_void_reason check (
    (voided_at is null and void_reason is null) or
    (voided_at is not null and char_length(btrim(void_reason)) between 5 and 500)
  )
);
create index if not exists ioio_payments_order_idx on public.ioio_payments(order_id,created_at,id);
create index if not exists ioio_payments_received_idx on public.ioio_payments(received_on,id) where voided_at is null;
alter table public.ioio_payments enable row level security;
revoke all on public.ioio_payments from anon,authenticated;
grant select on public.ioio_payments to authenticated;
drop policy if exists ioio_payments_admin_read on public.ioio_payments;
create policy ioio_payments_admin_read on public.ioio_payments for select to authenticated
  using (exists (select 1 from public.ioio_admins where user_id=(select auth.uid())));

create or replace function public.ioio_record_payment(
  p_payment_id uuid,p_order_id uuid,p_amount_cents bigint,
  p_method text,p_received_on date,p_notes text default ''
) returns uuid language plpgsql security definer set search_path='' as $$
declare
  target public.ioio_orders%rowtype;
  existing public.ioio_payments%rowtype;
  already_received bigint;
begin
  if not exists (select 1 from public.ioio_admins where user_id=auth.uid()) then
    raise exception 'Somente administradores podem registrar recebimentos.' using errcode='42501';
  end if;
  if p_payment_id is null or p_amount_cents is null or p_amount_cents<=0 then
    raise exception 'Informe um valor recebido maior que zero.';
  end if;
  if p_method is null or p_method not in ('pix','cash','card') then raise exception 'Forma de pagamento inválida.'; end if;
  if p_received_on is null or p_received_on < date '2000-01-01' or p_received_on > (now() at time zone 'America/Sao_Paulo')::date then
    raise exception 'Informe a data do recebimento, sem data futura.';
  end if;
  if char_length(coalesce(p_notes,''))>1000 then raise exception 'Use até 1000 caracteres nas observações.'; end if;
  -- Todas as operações de recebimento bloqueiam primeiro o pedido.
  select * into target from public.ioio_orders where id=p_order_id for update;
  if not found then raise exception 'Pedido não encontrado.'; end if;
  select * into existing from public.ioio_payments where id=p_payment_id;
  if found then
    if existing.order_id<>p_order_id or existing.amount_cents<>p_amount_cents or
       existing.method<>p_method or existing.received_on<>p_received_on or existing.voided_at is not null then
      raise exception 'Este lançamento já existe. Confira o histórico de recebimentos.';
    end if;
    return p_payment_id;
  end if;
  if target.status<>'completed' then
    raise exception 'Confirme a venda do pedido antes de registrar recebimentos.';
  end if;
  select coalesce(sum(amount_cents),0) into already_received
    from public.ioio_payments where order_id=p_order_id and voided_at is null;
  if already_received+p_amount_cents>target.total_cents then
    raise exception 'O valor ultrapassa o saldo pendente do pedido. Atualize os recebimentos.';
  end if;
  insert into public.ioio_payments(id,order_id,amount_cents,method,received_on,notes,created_by)
    values(p_payment_id,p_order_id,p_amount_cents,p_method,p_received_on,btrim(coalesce(p_notes,'')),auth.uid());
  return p_payment_id;
end;
$$;

-- Anulação corrige um lançamento incorreto. Não representa estorno bancário,
-- devolução ao cliente ou cancelamento da venda, e nunca altera estoque.
create or replace function public.ioio_void_payment(p_payment_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path='' as $$
declare
  target_order uuid;
  payment public.ioio_payments%rowtype;
begin
  if not exists (select 1 from public.ioio_admins where user_id=auth.uid()) then
    raise exception 'Somente administradores podem anular lançamentos.' using errcode='42501';
  end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 5 and 500 then
    raise exception 'Informe o motivo da correção, de 5 a 500 caracteres.';
  end if;
  select order_id into target_order from public.ioio_payments where id=p_payment_id;
  if not found then raise exception 'Recebimento não encontrado.'; end if;
  perform 1 from public.ioio_orders where id=target_order for update;
  select * into payment from public.ioio_payments where id=p_payment_id for update;
  if payment.voided_at is not null then return p_payment_id; end if;
  update public.ioio_payments set voided_at=now(),voided_by=auth.uid(),void_reason=btrim(p_reason)
    where id=p_payment_id;
  return p_payment_id;
end;
$$;
revoke all on function public.ioio_record_payment(uuid,uuid,bigint,text,date,text) from public,anon,authenticated;
revoke all on function public.ioio_void_payment(uuid,text) from public,anon,authenticated;
grant execute on function public.ioio_record_payment(uuid,uuid,bigint,text,date,text) to authenticated;
grant execute on function public.ioio_void_payment(uuid,text) to authenticated;
notify pgrst,'reload schema';
commit;
