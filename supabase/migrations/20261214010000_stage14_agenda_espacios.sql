-- Etapa 14: agenda fija por espacios y franjas de una hora.
-- Reutiliza los boxes demo conocidos para conservar sus relaciones históricas.

update public.boxes
set nombre = 'BOX 1',
    descripcion = coalesce(descripcion, 'Consultorio individual.'),
    activo = true,
    updated_at = now()
where lower(nombre) = 'box demo 1'
  and not exists (select 1 from public.boxes where lower(nombre) = 'box 1');

update public.boxes
set nombre = 'BOX 2',
    descripcion = coalesce(descripcion, 'Consultorio individual.'),
    activo = true,
    updated_at = now()
where lower(nombre) = 'box demo 2'
  and not exists (select 1 from public.boxes where lower(nombre) = 'box 2');

update public.boxes
set nombre = 'GYM',
    descripcion = coalesce(descripcion, 'Gimnasio de rehabilitación.'),
    activo = true,
    updated_at = now()
where lower(nombre) = 'gimnasio demo'
  and not exists (select 1 from public.boxes where lower(nombre) = 'gym');

insert into public.boxes (nombre, descripcion, capacidad, activo)
select source.nombre, source.descripcion, source.capacidad, true
from (values
  ('BOX 1', 'Consultorio individual.', 1::smallint),
  ('BOX 2', 'Consultorio individual.', 1::smallint),
  ('BOX 3', 'Consultorio individual.', 1::smallint),
  ('BOX 4', 'Consultorio individual.', 1::smallint),
  ('GYM', 'Gimnasio de rehabilitación.', 4::smallint),
  ('KTR', 'Espacio de kinesioterapia respiratoria.', 1::smallint)
) as source(nombre, descripcion, capacidad)
where not exists (
  select 1 from public.boxes box where lower(box.nombre) = lower(source.nombre)
);

update public.boxes
set activo = true,
    updated_at = now()
where upper(nombre) in ('BOX 1','BOX 2','BOX 3','BOX 4','GYM','KTR');

update public.configuracion_horarios schedule
set activo = false,
    updated_at = now()
from public.boxes box
where schedule.box_id = box.id
  and schedule.activo
  and upper(box.nombre) in ('BOX 1','BOX 2','BOX 3','BOX 4','GYM','KTR');

insert into public.configuracion_horarios
  (box_id, dia_semana, hora_desde, hora_hasta, capacidad, vigencia_desde, activo)
select box.id, day_number, '08:00'::time, '19:00'::time,
       box.capacidad, current_date, true
from public.boxes box
cross join generate_series(0, 6) as day_number
where upper(box.nombre) in ('BOX 1','BOX 2','BOX 3','BOX 4','GYM','KTR');
