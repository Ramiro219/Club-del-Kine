-- Verificación transaccional posterior a la limpieza.
do $verify$
declare
  keep_patient_id uuid;
begin
  select id into keep_patient_id
  from public.pacientes
  where dni = '43498998';

  if keep_patient_id is null or (select count(*) from public.pacientes) <> 1 then
    raise exception 'Verificación fallida: la base no contiene únicamente a la paciente indicada';
  end if;

  if exists (select 1 from public.tratamientos where paciente_id <> keep_patient_id)
     or exists (select 1 from public.turnos where paciente_id <> keep_patient_id)
     or exists (select 1 from public.sesiones where paciente_id <> keep_patient_id)
     or exists (select 1 from public.pagos where paciente_id <> keep_patient_id)
     or exists (select 1 from public.documentos where paciente_id <> keep_patient_id)
     or exists (select 1 from public.lista_espera where paciente_id <> keep_patient_id)
     or exists (select 1 from public.alertas where paciente_id is distinct from keep_patient_id)
  then
    raise exception 'Verificación fallida: quedan datos operativos de otros pacientes';
  end if;

  if exists (
    select 1 from public.profiles
    where rol not in ('administrador', 'recepcion', 'desarrollador')
  ) then
    raise exception 'Verificación fallida: existe un rol no autorizado';
  end if;

  if not exists (select 1 from public.profiles where rol = 'administrador')
     or not exists (select 1 from public.profiles where rol = 'recepcion')
     or not exists (select 1 from public.profiles where rol = 'desarrollador')
  then
    raise exception 'Verificación fallida: falta al menos uno de los roles requeridos';
  end if;
end;
$verify$;
