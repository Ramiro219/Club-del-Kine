-- Limpieza controlada solicitada por el cliente.
-- Conserva a la paciente DNI 43498998 y toda su información relacionada.
-- Conserva usuarios/perfiles, catálogos, configuración, licencia, boxes y horarios.
-- Antes de borrar, genera una copia interna aislada de los datos remotos.

create schema if not exists backup_20261214_pre_limpieza;
revoke all on schema backup_20261214_pre_limpieza from public, anon, authenticated;

do $backup$
declare
  table_name text;
  source_tables constant text[] := array[
    'profiles', 'pacientes', 'tratamientos', 'turnos', 'sesiones', 'pagos',
    'pago_aplicaciones', 'devoluciones', 'documentos', 'lista_espera',
    'cierres_caja', 'gastos_caja', 'alertas', 'auditoria'
  ];
begin
  foreach table_name in array source_tables loop
    execute format(
      'create table if not exists backup_20261214_pre_limpieza.%I as table public.%I',
      table_name, table_name
    );
  end loop;

  create table if not exists backup_20261214_pre_limpieza.auth_users
    as table auth.users;
  create table if not exists backup_20261214_pre_limpieza.storage_objects
    as table storage.objects;
end;
$backup$;

revoke all on all tables in schema backup_20261214_pre_limpieza
  from public, anon, authenticated;

do $cleanup$
declare
  keep_patient_id uuid;
  matching_patients integer;
  affected integer;
  deleted_summary jsonb := '{}'::jsonb;
begin
  select count(*), min(id::text)::uuid
    into matching_patients, keep_patient_id
  from public.pacientes
  where dni = '43498998';

  if matching_patients <> 1 or keep_patient_id is null then
    raise exception
      'Limpieza cancelada: se esperaba exactamente una paciente con DNI 43498998 y se encontraron %',
      matching_patients;
  end if;

  create temporary table cleanup_keep_records (
    tabla text not null,
    registro_id uuid not null,
    primary key (tabla, registro_id)
  ) on commit drop;

  insert into cleanup_keep_records values ('pacientes', keep_patient_id);
  insert into cleanup_keep_records
    select 'tratamientos', id from public.tratamientos where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'turnos', id from public.turnos where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'sesiones', id from public.sesiones where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'pagos', id from public.pagos where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'pago_aplicaciones', application.id
    from public.pago_aplicaciones application
    join public.pagos payment on payment.id = application.pago_id
    where payment.paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'devoluciones', refund.id
    from public.devoluciones refund
    join public.pagos payment on payment.id = refund.pago_id
    where payment.paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'documentos', id from public.documentos where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'lista_espera', id from public.lista_espera where paciente_id = keep_patient_id;
  insert into cleanup_keep_records
    select 'alertas', id from public.alertas where paciente_id = keep_patient_id;

  -- Evita crear auditorías nuevas con datos de los registros eliminados.
  alter table public.pacientes disable trigger club_del_kine_audit_pacientes;
  alter table public.tratamientos disable trigger club_del_kine_audit_tratamientos;
  alter table public.turnos disable trigger club_del_kine_audit_turnos;
  alter table public.sesiones disable trigger club_del_kine_audit_sesiones;
  alter table public.pagos disable trigger club_del_kine_audit_pagos;
  alter table public.pago_aplicaciones disable trigger club_del_kine_audit_pago_aplicaciones;
  alter table public.devoluciones disable trigger club_del_kine_audit_devoluciones;
  alter table public.documentos disable trigger club_del_kine_audit_documentos;
  alter table public.lista_espera disable trigger club_del_kine_audit_lista_espera;
  alter table public.cierres_caja disable trigger club_del_kine_audit_cierres_caja;
  alter table public.gastos_caja disable trigger club_del_kine_audit_gastos_caja;
  alter table public.alertas disable trigger club_del_kine_audit_alertas;

  -- Los archivos físicos se retiran después mediante Storage API. Su inventario
  -- completo queda resguardado en backup_20261214_pre_limpieza.storage_objects.

  delete from public.alertas where paciente_id is distinct from keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('alertas', affected);

  delete from public.lista_espera where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('lista_espera', affected);

  delete from public.devoluciones refund
  using public.pagos payment
  where refund.pago_id = payment.id and payment.paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('devoluciones', affected);

  delete from public.pago_aplicaciones application
  using public.pagos payment
  where application.pago_id = payment.id and payment.paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('pago_aplicaciones', affected);

  delete from public.sesiones where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('sesiones', affected);

  delete from public.turnos where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('turnos', affected);

  update public.documentos kept
  set reemplazado_por_id = null
  where kept.paciente_id = keep_patient_id
    and kept.reemplazado_por_id in (
      select id from public.documentos where paciente_id <> keep_patient_id
    );
  delete from public.documentos where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('documentos', affected);

  delete from public.pagos where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('pagos', affected);

  delete from public.tratamientos where paciente_id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('tratamientos', affected);

  delete from public.pacientes where id <> keep_patient_id;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('pacientes', affected);

  -- Caja y gastos globales no pueden atribuirse de forma segura a una paciente.
  delete from public.cierres_caja;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('cierres_caja', affected);
  delete from public.gastos_caja;
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('gastos_caja', affected);

  -- Conserva únicamente auditorías de la paciente y sus entidades relacionadas.
  delete from public.auditoria audit
  where not exists (
    select 1 from cleanup_keep_records kept
    where kept.tabla = audit.tabla and kept.registro_id = audit.registro_id
  );
  get diagnostics affected = row_count;
  deleted_summary := deleted_summary || jsonb_build_object('auditoria', affected);

  alter table public.pacientes enable trigger club_del_kine_audit_pacientes;
  alter table public.tratamientos enable trigger club_del_kine_audit_tratamientos;
  alter table public.turnos enable trigger club_del_kine_audit_turnos;
  alter table public.sesiones enable trigger club_del_kine_audit_sesiones;
  alter table public.pagos enable trigger club_del_kine_audit_pagos;
  alter table public.pago_aplicaciones enable trigger club_del_kine_audit_pago_aplicaciones;
  alter table public.devoluciones enable trigger club_del_kine_audit_devoluciones;
  alter table public.documentos enable trigger club_del_kine_audit_documentos;
  alter table public.lista_espera enable trigger club_del_kine_audit_lista_espera;
  alter table public.cierres_caja enable trigger club_del_kine_audit_cierres_caja;
  alter table public.gastos_caja enable trigger club_del_kine_audit_gastos_caja;
  alter table public.alertas enable trigger club_del_kine_audit_alertas;

  create table if not exists backup_20261214_pre_limpieza.resultado (
    ejecutado_at timestamptz not null,
    paciente_conservado_id uuid not null,
    paciente_conservado_dni text not null,
    eliminados jsonb not null
  );
  insert into backup_20261214_pre_limpieza.resultado
    values (now(), keep_patient_id, '43498998', deleted_summary);
  revoke all on backup_20261214_pre_limpieza.resultado
    from public, anon, authenticated;
end;
$cleanup$;
