-- ============================================================
-- ESQUEMA: App de saldo prepago para boliche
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

-- ============================================================
-- ROW LEVEL SECURITY
-- ============================================================
alter table perfiles enable row level security;
alter table clientes enable row level security;
alter table turnos enable row level security;
alter table bebidas enable row level security;
alter table qr_tokens enable row level security;
alter table transacciones enable row level security;

-- Perfiles: cada uno ve el suyo; admin ve todos
create policy "ver propio perfil" on perfiles for select using (auth.uid() = id);
create policy "admin ve todos los perfiles" on perfiles for select using (
  exists (select 1 from perfiles p where p.id = auth.uid() and p.rol = 'admin')
);

-- Clientes: cada cliente ve su propio saldo. Staff NO accede directo (usa funciones RPC).
create policy "cliente ve su saldo" on clientes for select using (auth.uid() = perfil_id);

-- Bebidas: cualquier usuario autenticado puede ver el menú
create policy "menu visible" on bebidas for select using (auth.role() = 'authenticated');

-- Transacciones: cliente ve las propias
create policy "cliente ve sus transacciones" on transacciones for select using (auth.uid() = cliente_id);
create policy "staff ve transacciones" on transacciones for select using (
  exists (select 1 from perfiles p where p.id = auth.uid() and p.rol in ('entrada','barman','admin'))
);

-- Turnos: visibles para staff
create policy "staff ve turnos" on turnos for select using (
  exists (select 1 from perfiles p where p.id = auth.uid() and p.rol in ('entrada','barman','admin'))
);

-- ============================================================
-- FUNCIONES RPC (SECURITY DEFINER: hacen el chequeo de rol adentro)
-- ============================================================

-- ---------- Cargar saldo (staff de entrada o admin) ----------
create or replace function cargar_saldo(p_cliente_id uuid, p_monto numeric, p_metodo text)
returns void as $$
declare
  v_turno_id uuid;
  v_rol text;
begin
  select rol into v_rol from perfiles where id = auth.uid();
  if v_rol not in ('entrada', 'admin') then
    raise exception 'No autorizado';
  end if;

  select id into v_turno_id from turnos where estado = 'abierto';
  if v_turno_id is null then
    raise exception 'No hay turno abierto';
  end if;

  update clientes set saldo_actual = saldo_actual + p_monto, actualizado_en = now()
    where perfil_id = p_cliente_id;

  insert into transacciones (cliente_id, turno_id, tipo, monto, metodo_pago, staff_id)
    values (p_cliente_id, v_turno_id, 'carga', p_monto, p_metodo, auth.uid());
end;
$$ language plpgsql security definer;

-- ---------- Generar token QR (el propio cliente) ----------
create or replace function generar_qr_token()
returns uuid as $$
declare
  v_token_id uuid;
begin
  insert into qr_tokens (cliente_id, expira_en)
    values (auth.uid(), now() + interval '60 seconds')
    returning id into v_token_id;
  return v_token_id;
end;
$$ language plpgsql security definer;

-- ---------- Consumir bebida vía QR (barman) ----------
create or replace function consumir_qr(p_token_id uuid, p_bebida_id uuid)
returns void as $$
declare
  v_rol text;
  v_cliente_id uuid;
  v_precio numeric;
  v_saldo numeric;
  v_turno_id uuid;
begin
  select rol into v_rol from perfiles where id = auth.uid();
  if v_rol not in ('barman', 'admin') then
    raise exception 'No autorizado';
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

  select id into v_turno_id from turnos where estado = 'abierto';

  update clientes set saldo_actual = saldo_actual - v_precio, actualizado_en = now()
    where perfil_id = v_cliente_id;

  insert into transacciones (cliente_id, turno_id, tipo, monto, bebida_id, staff_id)
    values (v_cliente_id, v_turno_id, 'consumo', v_precio, p_bebida_id, auth.uid());
end;
$$ language plpgsql security definer;

-- ---------- Buscar cliente por email (staff de entrada) ----------
create or replace function buscar_cliente_por_email(p_email text)
returns table (perfil_id uuid, nombre text, saldo_actual numeric) as $$
declare
  v_rol text;
begin
  select rol into v_rol from perfiles where id = auth.uid();
  if v_rol not in ('entrada', 'admin') then
    raise exception 'No autorizado';
  end if;

  return query
    select p.id, p.nombre, c.saldo_actual
    from perfiles p
    join clientes c on c.perfil_id = p.id
    join auth.users u on u.id = p.id
    where u.email = p_email;
end;
$$ language plpgsql security definer;

-- ---------- Cerrar turno (admin) ----------
create or replace function cerrar_turno(p_turno_id uuid)
returns void as $$
declare
  v_rol text;
  v_cliente record;
begin
  select rol into v_rol from perfiles where id = auth.uid();
  if v_rol <> 'admin' then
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
$$ language plpgsql security definer;
