-- ============================================================
-- PARCHE 01 — guards a prueba de NULL + permisos de EXECUTE
--
-- Correr entero en el SQL editor sobre una base que ya tiene el
-- schema. Solo reemplaza funciones y permisos: no toca tablas, ni
-- datos, ni vuelve a insertar el menú. Es idempotente.
--
-- Arregla dos agujeros que se combinaban:
--  1. mi_rol() devolvia NULL sin sesion, y 'NULL <> admin' da NULL,
--     no true: el if no entraba y la RPC seguia sin autorizar a nadie.
--  2. El revoke le sacaba EXECUTE a anon, pero anon lo heredaba de
--     PUBLIC, que lo tiene por defecto. Habia que revocarle a PUBLIC.
-- ============================================================

create or replace function mi_rol()
returns text as $funcion$
  select coalesce((select rol from public.perfiles where id = auth.uid()), '');
$funcion$ language sql stable security definer set search_path = public, pg_temp;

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
-- Ojo: Postgres le da EXECUTE a PUBLIC por defecto en toda función nueva, y
-- anon lo hereda de ahí. Revocarle a anon solo no le saca nada: hay que
-- sacárselo a PUBLIC y devolvérselo explícito a authenticated.
revoke execute on function
  abrir_turno(), cerrar_turno(uuid), cargar_saldo(uuid, numeric, text),
  generar_qr_token(), consumir_qr(uuid, uuid),
  buscar_cliente_por_email(text), asignar_rol(text, text)
  from public;

grant execute on function
  abrir_turno(), cerrar_turno(uuid), cargar_saldo(uuid, numeric, text),
  generar_qr_token(), consumir_qr(uuid, uuid),
  buscar_cliente_por_email(text), asignar_rol(text, text)
  to authenticated;

-- mi_rol() queda ejecutable por todos a propósito: las policies de RLS la
-- llaman como el usuario que consulta, y para anon devuelve '' (inofensivo).
