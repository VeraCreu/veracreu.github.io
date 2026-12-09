-- =====================================================================
--  VERA CREU · esquema de base de datos para Supabase
--  Pégalo ENTERO en: Supabase → SQL Editor → New query → Run
--  Es seguro ejecutarlo más de una vez (borra y recrea las políticas).
-- =====================================================================

-- ---------- TABLAS ----------
create table if not exists public.voces (
  id      text primary key,
  nombre  text not null,
  familia text not null,
  dig     text not null default 'none' check (dig in ('none','pistones')),
  orden   int  not null default 0
);

create table if not exists public.miembros (
  id         uuid primary key references auth.users(id) on delete cascade,
  usuario    text not null unique check (usuario ~ '^[a-z0-9._-]{3,20}$'),
  nombre     text not null,
  voz        text not null references public.voces(id),
  rol        text not null default 'musico'    check (rol in ('musico','admin')),
  estado     text not null default 'pendiente' check (estado in ('pendiente','activo','baja')),
  created_at timestamptz not null default now()
);

create table if not exists public.marchas (
  id         uuid primary key default gen_random_uuid(),
  titulo     text not null,
  bpm        int  not null default 80  check (bpm between 30 and 220),
  compas     text not null default '4/4',
  compases   int  not null default 32  check (compases between 1 and 999),
  created_at timestamptz not null default now()
);

create table if not exists public.partes (
  marcha_id uuid not null references public.marchas(id) on delete cascade,
  voz       text not null references public.voces(id)  on delete cascade,
  tipo      text not null check (tipo in ('xml','pdf','img')),
  path      text not null,
  nombre    text,
  primary key (marcha_id, voz)
);

create table if not exists public.ensayos (
  id           uuid primary key default gen_random_uuid(),
  fecha        date not null,
  hora         text not null default '21:00',
  lugar        text not null default 'Local de la banda',
  lista_pasada boolean not null default false
);

create table if not exists public.eventos (
  id     uuid primary key default gen_random_uuid(),
  titulo text not null,
  tipo   text not null default 'Procesión',
  fecha  date not null,
  hora   text not null default '20:00',
  cita   text not null default '19:15',
  lugar  text not null default ''
);

-- contraseña de invitados de cada salida (solo la leen los administradores)
create table if not exists public.evento_secretos (
  evento_id uuid primary key references public.eventos(id) on delete cascade,
  pass      text not null
);

create table if not exists public.evento_marchas (
  evento_id uuid not null references public.eventos(id) on delete cascade,
  marcha_id uuid not null references public.marchas(id) on delete cascade,
  orden     int  not null,
  primary key (evento_id, orden)
);

create table if not exists public.ensayo_resp (
  ensayo_id  uuid not null references public.ensayos(id)  on delete cascade,
  miembro_id uuid not null references public.miembros(id) on delete cascade,
  resp       text not null check (resp in ('si','no')),
  primary key (ensayo_id, miembro_id)
);

create table if not exists public.evento_resp (
  evento_id  uuid not null references public.eventos(id)  on delete cascade,
  miembro_id uuid not null references public.miembros(id) on delete cascade,
  resp       text not null check (resp in ('si','no')),
  primary key (evento_id, miembro_id)
);

create table if not exists public.asistencia (
  ensayo_id  uuid not null references public.ensayos(id)  on delete cascade,
  miembro_id uuid not null references public.miembros(id) on delete cascade,
  primary key (ensayo_id, miembro_id)
);

create table if not exists public.ajustes (
  miembro_id uuid primary key references public.miembros(id) on delete cascade,
  valves     boolean not null default false,
  count      boolean not null default true
);

-- tabla del keep-alive (evita que Supabase pause el proyecto por inactividad)
create table if not exists public.keepalive (
  id        int primary key default 1 check (id = 1),
  last_ping timestamptz not null default now()
);

-- ---------- VOCES ----------
insert into public.voces (id, nombre, familia, dig, orden) values
  ('corneta-1',  'Corneta 1',  'Cornetas',  'none',     1),
  ('corneta-2',  'Corneta 2',  'Cornetas',  'none',     2),
  ('corneta-3',  'Corneta 3',  'Cornetas',  'none',     3),
  ('percusion',  'Percusión',  'Percusión', 'none',     4),
  ('trompeta-1', 'Trompeta 1', 'Metales',   'pistones', 5),
  ('trompeta-2', 'Trompeta 2', 'Metales',   'pistones', 6),
  ('trombon-1',  'Trombón 1',  'Metales',   'pistones', 7),
  ('trombon-2',  'Trombón 2',  'Metales',   'pistones', 8),
  ('tuba',       'Tuba',       'Metales',   'pistones', 9)
on conflict (id) do update
  set nombre = excluded.nombre, familia = excluded.familia, dig = excluded.dig, orden = excluded.orden;

-- ---------- FUNCIONES AUXILIARES ----------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.miembros
                 where id = auth.uid() and rol = 'admin' and estado = 'activo')
$$;

create or replace function public.is_activo() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.miembros
                 where id = auth.uid() and estado = 'activo')
$$;

-- al registrarse alguien, se crea su ficha como "pendiente"
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  v := coalesce(new.raw_user_meta_data->>'voz', '');
  if not exists (select 1 from public.voces where id = v) then v := 'corneta-1'; end if;
  insert into public.miembros (id, usuario, nombre, voz)
  values (new.id,
          lower(split_part(new.email, '@', 1)),
          coalesce(nullif(trim(new.raw_user_meta_data->>'nombre'), ''), split_part(new.email, '@', 1)),
          v);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- un músico no puede cambiarse el rol ni el estado (solo los administradores)
create or replace function public.miembros_guard() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.rol <> old.rol or new.estado <> old.estado
       or new.usuario <> old.usuario or new.id <> old.id then
      raise exception 'No permitido';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists miembros_guard_trg on public.miembros;
create trigger miembros_guard_trg before update on public.miembros
  for each row execute function public.miembros_guard();

-- ---------- SEGURIDAD (RLS) ----------
alter table public.voces           enable row level security;
alter table public.miembros        enable row level security;
alter table public.evento_secretos enable row level security;
alter table public.ajustes         enable row level security;
alter table public.keepalive       enable row level security;

drop policy if exists voces_sel on public.voces;
create policy voces_sel on public.voces for select to anon, authenticated using (true);
drop policy if exists voces_adm on public.voces;
create policy voces_adm on public.voces for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists miembros_sel on public.miembros;
create policy miembros_sel on public.miembros for select to authenticated
  using (id = auth.uid() or public.is_admin() or (public.is_activo() and estado = 'activo'));
drop policy if exists miembros_upd on public.miembros;
create policy miembros_upd on public.miembros for update to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

drop policy if exists secretos_adm on public.evento_secretos;
create policy secretos_adm on public.evento_secretos for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists ajustes_own on public.ajustes;
create policy ajustes_own on public.ajustes for all to authenticated
  using (miembro_id = auth.uid()) with check (miembro_id = auth.uid());

-- tablas que leen los socios activos y solo modifican los administradores
do $$
declare t text;
begin
  foreach t in array array['marchas','partes','ensayos','eventos','evento_marchas',
                           'ensayo_resp','evento_resp','asistencia'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists %I on public.%I', t || '_sel', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_activo())', t || '_sel', t);
    execute format('drop policy if exists %I on public.%I', t || '_adm', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t || '_adm', t);
  end loop;
end $$;

-- cada socio contesta "voy / no voy" solo por sí mismo
do $$
declare t text;
begin
  foreach t in array array['ensayo_resp','evento_resp'] loop
    execute format('drop policy if exists %I on public.%I', t || '_ins', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (miembro_id = auth.uid() and public.is_activo())', t || '_ins', t);
    execute format('drop policy if exists %I on public.%I', t || '_upd', t);
    execute format('create policy %I on public.%I for update to authenticated using (miembro_id = auth.uid() and public.is_activo()) with check (miembro_id = auth.uid() and public.is_activo())', t || '_upd', t);
    execute format('drop policy if exists %I on public.%I', t || '_del', t);
    execute format('create policy %I on public.%I for delete to authenticated using (miembro_id = auth.uid() and public.is_activo())', t || '_del', t);
  end loop;
end $$;

-- ---------- INVITADOS (sin cuenta, con contraseña de la salida) ----------
create or replace function public.inv_eventos()
returns table (id uuid, titulo text, tipo text, fecha date, hora text, cita text, lugar text)
language sql stable security definer set search_path = public as $$
  select e.id, e.titulo, e.tipo, e.fecha, e.hora, e.cita, e.lugar
  from public.eventos e
  join public.evento_secretos s on s.evento_id = e.id
  where e.fecha >= (now() at time zone 'Europe/Madrid')::date
  order by e.fecha
$$;

create or replace function public.inv_acceso(p_evento uuid, p_pass text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare ok boolean; r jsonb;
begin
  select exists (select 1 from public.evento_secretos
                 where evento_id = p_evento and pass = trim(p_pass)) into ok;
  if not ok then
    perform pg_sleep(1);   -- frena los intentos de adivinar la contraseña
    return null;
  end if;
  select jsonb_build_object(
    'evento', to_jsonb(e),
    'marchas', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'titulo', m.titulo, 'bpm', m.bpm,
               'compas', m.compas, 'compases', m.compases,
               'partes', coalesce((
                  select jsonb_object_agg(p.voz, jsonb_build_object('tipo', p.tipo, 'path', p.path, 'nombre', p.nombre))
                  from public.partes p where p.marcha_id = m.id), '{}'::jsonb)
             ) order by em.orden)
      from public.evento_marchas em
      join public.marchas m on m.id = em.marcha_id
      where em.evento_id = e.id), '[]'::jsonb))
  into r
  from public.eventos e where e.id = p_evento;
  return r;
end $$;

grant execute on function public.inv_eventos()            to anon, authenticated;
grant execute on function public.inv_acceso(uuid, text)   to anon, authenticated;

-- ---------- ADMINISTRACIÓN ----------
create or replace function public.admin_eliminar_miembro(p_id uuid) returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if not public.is_admin() then raise exception 'No permitido'; end if;
  if p_id = auth.uid() then raise exception 'No puedes eliminarte a ti mismo'; end if;
  delete from auth.users where id = p_id;
end $$;

create or replace function public.admin_cambiar_pass(p_id uuid, p_pass text) returns void
language plpgsql security definer set search_path = public, auth, extensions as $$
begin
  if not public.is_admin() then raise exception 'No permitido'; end if;
  if length(p_pass) < 6 then raise exception 'La contraseña necesita al menos 6 caracteres'; end if;
  update auth.users set encrypted_password = extensions.crypt(p_pass, extensions.gen_salt('bf')),
                        updated_at = now()
  where id = p_id;
end $$;

revoke execute on function public.admin_eliminar_miembro(uuid)      from public, anon;
revoke execute on function public.admin_cambiar_pass(uuid, text)    from public, anon;
grant  execute on function public.admin_eliminar_miembro(uuid)      to authenticated;
grant  execute on function public.admin_cambiar_pass(uuid, text)    to authenticated;

-- ---------- KEEP-ALIVE ----------
create or replace function public.keepalive_ping() returns timestamptz
language plpgsql security definer set search_path = public as $$
declare t timestamptz;
begin
  insert into public.keepalive (id, last_ping) values (1, now())
  on conflict (id) do update set last_ping = excluded.last_ping
  returning last_ping into t;
  return t;
end $$;
grant execute on function public.keepalive_ping() to anon, authenticated;

-- ---------- ARCHIVOS (partituras) ----------
-- Carpeta pública con nombres imposibles de adivinar; solo los administradores suben o borran.
insert into storage.buckets (id, name, public, file_size_limit)
values ('partituras', 'partituras', true, 26214400)
on conflict (id) do update set public = true, file_size_limit = 26214400;

drop policy if exists partituras_adm_sel on storage.objects;
create policy partituras_adm_sel on storage.objects for select to authenticated
  using (bucket_id = 'partituras' and public.is_admin());
drop policy if exists partituras_adm_ins on storage.objects;
create policy partituras_adm_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'partituras' and public.is_admin());
drop policy if exists partituras_adm_upd on storage.objects;
create policy partituras_adm_upd on storage.objects for update to authenticated
  using (bucket_id = 'partituras' and public.is_admin());
drop policy if exists partituras_adm_del on storage.objects;
create policy partituras_adm_del on storage.objects for delete to authenticated
  using (bucket_id = 'partituras' and public.is_admin());

-- primer ping para comprobar que todo funciona
select public.keepalive_ping();
