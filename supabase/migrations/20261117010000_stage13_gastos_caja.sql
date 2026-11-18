begin;

create table if not exists public.gastos_caja (
  id uuid primary key default extensions.gen_random_uuid(),
  fecha_gasto timestamptz not null default now(),
  categoria text not null check (btrim(categoria) <> ''),
  concepto text not null check (btrim(concepto) <> ''),
  importe numeric(12,2) not null check (importe > 0),
  metodo_pago_id uuid references public.metodos_pago(id) on delete restrict,
  referencia text,
  estado text not null default 'registrado' check (estado in ('registrado','anulado')),
  created_by uuid not null references public.profiles(id) on delete restrict,
  anulado_por uuid references public.profiles(id) on delete restrict,
  anulado_at timestamptz,
  motivo_anulacion text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint gastos_caja_anulacion_ck check (
    (estado = 'anulado' and anulado_por is not null and anulado_at is not null and nullif(btrim(motivo_anulacion),'') is not null)
    or (estado = 'registrado' and anulado_por is null and anulado_at is null and motivo_anulacion is null)
  )
);
create index if not exists gastos_caja_fecha_idx on public.gastos_caja(fecha_gasto desc);
create index if not exists gastos_caja_estado_idx on public.gastos_caja(estado, fecha_gasto desc);

alter table public.cierres_caja add column if not exists total_gastos numeric(12,2) not null default 0 check (total_gastos >= 0);
alter table public.cierres_caja add column if not exists cantidad_gastos integer not null default 0 check (cantidad_gastos >= 0);
alter table public.cierres_caja drop column if exists saldo_neto;
alter table public.cierres_caja add column saldo_neto numeric(12,2) generated always as (total_ingresos - total_devoluciones - total_gastos) stored;

alter table public.gastos_caja enable row level security;
revoke all on table public.gastos_caja from public, anon, authenticated;
grant select on table public.gastos_caja to authenticated;

drop policy if exists gastos_caja_admin_select on public.gastos_caja;
drop policy if exists gastos_caja_admin_insert on public.gastos_caja;
drop policy if exists gastos_caja_admin_update on public.gastos_caja;
drop policy if exists gastos_caja_recepcion_select on public.gastos_caja;
drop policy if exists gastos_caja_recepcion_insert on public.gastos_caja;
create policy gastos_caja_admin_select on public.gastos_caja for select to authenticated using (public.current_user_has_role(array['administrador']));
create policy gastos_caja_recepcion_select on public.gastos_caja for select to authenticated using (public.current_user_has_role(array['recepcion']));

drop trigger if exists club_del_kine_set_updated_at_gastos_caja on public.gastos_caja;
create trigger club_del_kine_set_updated_at_gastos_caja before update on public.gastos_caja for each row execute function public.set_updated_at();
drop trigger if exists club_del_kine_audit_gastos_caja on public.gastos_caja;
create trigger club_del_kine_audit_gastos_caja after insert or update or delete on public.gastos_caja for each row execute function public.audit_row_change();

create or replace function public.registrar_gasto_caja(
  p_fecha_gasto timestamptz, p_categoria text, p_concepto text,
  p_importe numeric, p_metodo_pago_id uuid default null, p_referencia text default null
) returns uuid language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare v_id uuid; v_fecha date;
begin
  if not public.current_user_has_role(array['administrador','recepcion']) then raise exception 'Usuario no autorizado'; end if;
  if p_importe <= 0 then raise exception 'El importe debe ser mayor que cero'; end if;
  if nullif(btrim(p_categoria),'') is null or nullif(btrim(p_concepto),'') is null then raise exception 'Categoría y concepto son obligatorios'; end if;
  v_fecha := (p_fecha_gasto at time zone 'America/Argentina/Buenos_Aires')::date;
  if exists(select 1 from public.cierres_caja where fecha_operativa=v_fecha and estado='cerrado') then raise exception 'La caja de esa fecha ya está cerrada'; end if;
  insert into public.gastos_caja(fecha_gasto,categoria,concepto,importe,metodo_pago_id,referencia,created_by)
  values(p_fecha_gasto,btrim(p_categoria),btrim(p_concepto),p_importe,p_metodo_pago_id,nullif(btrim(p_referencia),''),auth.uid()) returning id into v_id;
  return v_id;
end; $$;

create or replace function public.anular_gasto_caja(p_gasto_id uuid,p_motivo text)
returns void language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare v_fecha date;
begin
  if not public.current_user_has_role(array['administrador']) then raise exception 'Solo administración puede anular gastos'; end if;
  select (fecha_gasto at time zone 'America/Argentina/Buenos_Aires')::date into v_fecha from public.gastos_caja where id=p_gasto_id and estado='registrado' for update;
  if not found then raise exception 'El gasto no existe o ya fue anulado'; end if;
  if exists(select 1 from public.cierres_caja where fecha_operativa=v_fecha and estado='cerrado') then raise exception 'No se puede modificar una caja cerrada'; end if;
  if nullif(btrim(p_motivo),'') is null then raise exception 'El motivo es obligatorio'; end if;
  update public.gastos_caja set estado='anulado',anulado_por=auth.uid(),anulado_at=now(),motivo_anulacion=btrim(p_motivo) where id=p_gasto_id;
end; $$;

create or replace function public.cerrar_caja_diaria(p_fecha date,p_observaciones text default null)
returns uuid language plpgsql security definer set search_path=pg_catalog,pg_temp as $$
declare v_id uuid; v_user uuid:=auth.uid(); v_income numeric(12,2); v_refunds numeric(12,2); v_expenses numeric(12,2); v_payments integer; v_refund_count integer; v_expense_count integer;
begin
  if not public.current_user_has_role(array['administrador']) then raise exception 'Solo administración puede cerrar la caja'; end if;
  select coalesce(sum(importe),0),count(*) into v_income,v_payments from public.pagos where estado='confirmado' and (fecha_pago at time zone 'America/Argentina/Buenos_Aires')::date=p_fecha;
  select coalesce(sum(importe),0),count(*) into v_refunds,v_refund_count from public.devoluciones where estado='confirmada' and (fecha_devolucion at time zone 'America/Argentina/Buenos_Aires')::date=p_fecha;
  select coalesce(sum(importe),0),count(*) into v_expenses,v_expense_count from public.gastos_caja where estado='registrado' and (fecha_gasto at time zone 'America/Argentina/Buenos_Aires')::date=p_fecha;
  insert into public.cierres_caja(fecha_operativa,cerrado_por,total_ingresos,total_devoluciones,total_gastos,cantidad_pagos,cantidad_devoluciones,cantidad_gastos,observaciones)
  values(p_fecha,v_user,v_income,v_refunds,v_expenses,v_payments,v_refund_count,v_expense_count,nullif(btrim(p_observaciones),'')) returning id into v_id;
  return v_id;
end; $$;

revoke all on function public.registrar_gasto_caja(timestamptz,text,text,numeric,uuid,text) from public, anon, authenticated;
revoke all on function public.anular_gasto_caja(uuid,text) from public, anon, authenticated;
revoke all on function public.cerrar_caja_diaria(date,text) from public, anon, authenticated;
grant execute on function public.registrar_gasto_caja(timestamptz,text,text,numeric,uuid,text) to authenticated;
grant execute on function public.anular_gasto_caja(uuid,text) to authenticated;
grant execute on function public.cerrar_caja_diaria(date,text) to authenticated;

commit;
