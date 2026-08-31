-- ============================================================
-- ESQUEMA: App de saldo prepago para boliche
-- Correr entero en el SQL editor de Supabase (una sola vez).
-- Al final está el bloque de arranque: primer admin + bebidas.
-- ============================================================

-- ---------- PERFILES (extiende auth.users) ----------
create table perfiles (
  id uuid primary key references auth.users(id) on delete cascade,
  rol text not null check (rol in ('cliente', 'entrada', 'barman', 'admin')),
  nombre text,
  creado_en timestamptz not null default now()
);

-- ---------- CLIENTES (datos adicionales solo para rol='cliente') ----------
create table clientes (
  perfil_id uuid primary key references perfiles(id) on delete cascade,
  saldo_actual numeric(10,2) not null default 0 check (saldo_actual >= 0),
  actualizado_en timestamptz not null default now()
);

-- ---------- TURNOS (noches de operación) ----------
create table turnos (
  id uuid primary key default gen_random_uuid(),
  fecha date not null default current_date,
  estado text not null default 'abierto' check (estado in ('abierto', 'cerrado')),
  abierto_en timestamptz not null default now(),
  abierto_por uuid references perfiles(id),
  cerrado_en timestamptz,
  cerrado_por uuid references perfiles(id)
);

-- Solo puede haber un turno abierto a la vez
create unique index idx_turno_unico_abierto on turnos (estado) where estado = 'abierto';

-- ---------- BEBIDAS (menú) ----------
create table bebidas (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  precio numeric(10,2) not null check (precio > 0),
  categoria text,
  disponible boolean not null default true
);

-- ---------- QR TOKENS (rotativos, un solo uso) ----------
create table qr_tokens (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid not null references clientes(perfil_id) on delete cascade,
  creado_en timestamptz not null default now(),
  expira_en timestamptz not null,
  usado boolean not null default false
);

create index idx_qr_tokens_vigentes on qr_tokens (cliente_id, expira_en) where usado = false;

-- ---------- TRANSACCIONES ----------
create table transacciones (
  id uuid primary key default gen_random_uuid(),
  cliente_id uuid not null references clientes(perfil_id),
  turno_id uuid not null references turnos(id),
  tipo text not null check (tipo in ('carga', 'consumo', 'cierre_sin_uso', 'anulacion')),
  monto numeric(10,2) not null,
  metodo_pago text check (metodo_pago in ('efectivo', 'tarjeta')),
  bebida_id uuid references bebidas(id),
  staff_id uuid references perfiles(id),
  transaccion_anulada_id uuid references transacciones(id),
  creado_en timestamptz not null default now()
);

create index idx_transacciones_turno on transacciones (turno_id, tipo);

-- ============================================================
-- ALTA DE USUARIOS
-- Cada usuario que se registra en auth.users necesita su fila en
-- perfiles (si no, la app lo deja colgado en el guard de rutas) y,
-- si es cliente, su fila en clientes (si no, el QR falla por FK).
-- ============================================================

create or replace function manejar_usuario_nuevo()
returns trigger as $funcion$
begin
  -- El rol se fuerza a 'cliente': si saliera de la metadata del signup,
  -- cualquiera podría registrarse pidiendo rol='admin'.
  -- El staff se promueve después con asignar_rol().
  insert into public.perfiles (id, rol, nombre)
    values (
      new.id,
      'cliente',
      coalesce(nullif(new.raw_user_meta_data->>'nombre', ''), split_part(new.email, '@', 1))
    );
  insert into public.clientes (perfil_id) values (new.id);
  return new;
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

create trigger al_crear_usuario
  after insert on auth.users
  for each row execute function manejar_usuario_nuevo();

-- ============================================================
-- ROL DEL USUARIO ACTUAL
-- Las policies NO pueden consultar perfiles directamente: la subconsulta
-- vuelve a disparar la policy de perfiles y Postgres corta con
-- "infinite recursion detected in policy for relation perfiles".
-- Esta función es security definer, así que lee la tabla salteando RLS.
-- ============================================================

create or replace function mi_rol()
returns text as $funcion$
  select coalesce((select rol from public.perfiles where id = auth.uid()), '');
$funcion$ language sql stable security definer set search_path = public, pg_temp;

-- ============================================================
-- ROW LEVEL SECURITY
-- Toda la escritura pasa por las funciones RPC de abajo: acá solo hay
-- policies de lectura, a propósito.
-- ============================================================
alter table perfiles enable row level security;
alter table clientes enable row level security;
alter table turnos enable row level security;
alter table bebidas enable row level security;
alter table qr_tokens enable row level security;
alter table transacciones enable row level security;

-- Perfiles: cada uno ve el suyo; admin ve todos
create policy "ver perfiles" on perfiles for select
  using (id = auth.uid() or mi_rol() = 'admin');

-- Clientes: cada cliente ve su saldo. Staff no accede directo (usa RPC).
create policy "ver saldo" on clientes for select
  using (perfil_id = auth.uid() or mi_rol() = 'admin');

-- Bebidas: cualquier usuario autenticado ve el menú
create policy "menu visible" on bebidas for select
  using (auth.role() = 'authenticated');

-- Transacciones: el cliente ve las propias, el staff ve todas
create policy "ver transacciones" on transacciones for select
  using (cliente_id = auth.uid() or mi_rol() in ('entrada', 'barman', 'admin'));

-- Turnos: visibles para staff
create policy "ver turnos" on turnos for select
  using (mi_rol() in ('entrada', 'barman', 'admin'));

-- ============================================================
-- FUNCIONES RPC (SECURITY DEFINER: hacen el chequeo de rol adentro)
-- ============================================================

-- ---------- Abrir turno (admin) ----------
-- Idempotente: si ya hay uno abierto devuelve ese, en vez de chocar
-- contra el índice único.
create or replace function abrir_turno()
returns uuid as $funcion$
declare
  v_turno_id uuid;
begin
  if coalesce(mi_rol(), '') <> 'admin' then
    raise exception 'No autorizado';
  end if;

  select id into v_turno_id from turnos where estado = 'abierto';
  if v_turno_id is not null then
    return v_turno_id;
  end if;

  insert into turnos (abierto_por) values (auth.uid())
    returning id into v_turno_id;
  return v_turno_id;
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Cargar saldo (staff de entrada o admin) ----------
create or replace function cargar_saldo(p_cliente_id uuid, p_monto numeric, p_metodo text)
returns void as $funcion$
declare
  v_turno_id uuid;
begin
  if coalesce(mi_rol(), '') not in ('entrada', 'admin') then
    raise exception 'No autorizado';
  end if;

  if p_monto is null or p_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a cero';
  end if;

  select id into v_turno_id from turnos where estado = 'abierto';
  if v_turno_id is null then
    raise exception 'No hay turno abierto';
  end if;

  update clientes set saldo_actual = saldo_actual + p_monto, actualizado_en = now()
    where perfil_id = p_cliente_id;
  if not found then
    raise exception 'El cliente no existe';
  end if;

  insert into transacciones (cliente_id, turno_id, tipo, monto, metodo_pago, staff_id)
    values (p_cliente_id, v_turno_id, 'carga', p_monto, p_metodo, auth.uid());
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Generar token QR (el propio cliente) ----------
create or replace function generar_qr_token()
returns uuid as $funcion$
declare
  v_token_id uuid;
begin
  if coalesce(mi_rol(), '') <> 'cliente' then
    raise exception 'Solo los clientes generan QR';
  end if;

  insert into qr_tokens (cliente_id, expira_en)
    values (auth.uid(), now() + interval '60 seconds')
    returning id into v_token_id;
  return v_token_id;
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Consumir bebida vía QR (barman) ----------
create or replace function consumir_qr(p_token_id uuid, p_bebida_id uuid)
returns void as $funcion$
declare
  v_cliente_id uuid;
  v_precio numeric;
  v_saldo numeric;
  v_turno_id uuid;
begin
  if coalesce(mi_rol(), '') not in ('barman', 'admin') then
    raise exception 'No autorizado';
  end if;

  select id into v_turno_id from turnos where estado = 'abierto';
  if v_turno_id is null then
    raise exception 'No hay turno abierto';
  end if;

  select cliente_id into v_cliente_id from qr_tokens
    where id = p_token_id and usado = false and expira_en > now()
    for update;
  if v_cliente_id is null then
    raise exception 'QR inválido o vencido';
  end if;

  update qr_tokens set usado = true where id = p_token_id;

  select precio into v_precio from bebidas where id = p_bebida_id and disponible = true;
  if v_precio is null then
    raise exception 'Bebida no disponible';
  end if;

  select saldo_actual into v_saldo from clientes where perfil_id = v_cliente_id for update;
  if v_saldo < v_precio then
    raise exception 'Saldo insuficiente';
  end if;

  update clientes set saldo_actual = saldo_actual - v_precio, actualizado_en = now()
    where perfil_id = v_cliente_id;

  insert into transacciones (cliente_id, turno_id, tipo, monto, bebida_id, staff_id)
    values (v_cliente_id, v_turno_id, 'consumo', v_precio, p_bebida_id, auth.uid());
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Buscar cliente por email (staff de entrada) ----------
create or replace function buscar_cliente_por_email(p_email text)
returns table (perfil_id uuid, nombre text, saldo_actual numeric) as $funcion$
begin
  if coalesce(mi_rol(), '') not in ('entrada', 'admin') then
    raise exception 'No autorizado';
  end if;

  return query
    select p.id, p.nombre, c.saldo_actual
    from perfiles p
    join clientes c on c.perfil_id = p.id
    join auth.users u on u.id = p.id
    where lower(u.email) = lower(trim(p_email));
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Cerrar turno (admin) ----------
create or replace function cerrar_turno(p_turno_id uuid)
returns void as $funcion$
declare
  v_cliente record;
begin
  if coalesce(mi_rol(), '') <> 'admin' then
    raise exception 'No autorizado';
  end if;

  for v_cliente in select perfil_id, saldo_actual from clientes where saldo_actual > 0 loop
    insert into transacciones (cliente_id, turno_id, tipo, monto, staff_id)
      values (v_cliente.perfil_id, p_turno_id, 'cierre_sin_uso', v_cliente.saldo_actual, auth.uid());
    update clientes set saldo_actual = 0, actualizado_en = now()
      where perfil_id = v_cliente.perfil_id;
  end loop;

  update turnos set estado = 'cerrado', cerrado_en = now(), cerrado_por = auth.uid()
    where id = p_turno_id;
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- ---------- Asignar rol (admin) ----------
-- Promover a alguien a staff, o bajarlo a cliente. Ajusta la fila de
-- clientes para no dejar saldo huérfano.
create or replace function asignar_rol(p_email text, p_rol text)
returns void as $funcion$
declare
  v_perfil_id uuid;
begin
  if coalesce(mi_rol(), '') <> 'admin' then
    raise exception 'No autorizado';
  end if;

  select u.id into v_perfil_id from auth.users u where lower(u.email) = lower(trim(p_email));
  if v_perfil_id is null then
    raise exception 'No hay ningún usuario con ese email';
  end if;

  update perfiles set rol = p_rol where id = v_perfil_id;

  if p_rol = 'cliente' then
    insert into clientes (perfil_id) values (v_perfil_id) on conflict do nothing;
  else
    delete from clientes where perfil_id = v_perfil_id and saldo_actual = 0;
  end if;
end;
$funcion$ language plpgsql security definer set search_path = public, pg_temp;

-- Nadie sin sesión llama a las RPC.
-- Hay que revocar a public Y a anon, porque son dos concesiones distintas:
-- Postgres le da EXECUTE a PUBLIC por defecto en toda función nueva, y
-- ademas Supabase tiene un alter default privileges que se lo da a anon de
-- forma explicita. Sacarle solo una de las dos deja la funcion abierta.
revoke execute on function
  abrir_turno(), cerrar_turno(uuid), cargar_saldo(uuid, numeric, text),
  generar_qr_token(), consumir_qr(uuid, uuid),
  buscar_cliente_por_email(text), asignar_rol(text, text)
  from public, anon;

grant execute on function
  abrir_turno(), cerrar_turno(uuid), cargar_saldo(uuid, numeric, text),
  generar_qr_token(), consumir_qr(uuid, uuid),
  buscar_cliente_por_email(text), asignar_rol(text, text)
  to authenticated;

-- mi_rol() queda ejecutable por todos a propósito: las policies de RLS la
-- llaman como el usuario que consulta, y para anon devuelve '' (inofensivo).

-- ============================================================
-- ARRANQUE
-- ============================================================

-- Menú inicial (después se edita desde la tabla bebidas)
insert into bebidas (nombre, precio, categoria) values
  ('Gin tonic', 450, 'tragos'),
  ('Cerveza',   280, 'cervezas'),
  ('Vodka',     420, 'tragos'),
  ('Agua',      150, 'sin alcohol');

-- Primer admin: registrate desde la app (o creá el usuario en
-- Authentication → Users) y después corré esto acá mismo, cambiando el
-- email. Este update corre como postgres, no necesita que ya haya un admin.
--
--   update perfiles set rol = 'admin'
--     where id = (select id from auth.users where email = 'tu@email.com');
--   delete from clientes where perfil_id = (
--     select id from auth.users where email = 'tu@email.com'
--   );
--
-- Del segundo staff en adelante, ya desde la app:
--   select asignar_rol('barman@boliche.com', 'barman');
