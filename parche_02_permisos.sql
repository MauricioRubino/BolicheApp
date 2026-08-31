-- ============================================================
-- PARCHE 02 — revocar tambien la concesion explicita a anon
--
-- Correr entero en el SQL editor, despues del parche 01.
-- Solo toca permisos: no reemplaza funciones ni toca datos. Idempotente.
--
-- El parche 01 revoco EXECUTE a PUBLIC, pero Supabase tiene un
-- alter default privileges que ademas se lo otorga a anon de forma
-- explicita. Son dos concesiones separadas y hay que sacar las dos.
-- Seis funciones quedaron bien de casualidad (el revoke ... from anon
-- del schema original ya les habia sacado esa mitad), pero
-- generar_qr_token nunca estuvo en esa lista y quedo ejecutable.
-- ============================================================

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

-- Diagnostico: quien puede ejecutar cada funcion, ahora.
-- Esperado: ninguna de las 7 debe listar a anon.
-- mi_rol es la excepcion a proposito: ahi anon si tiene que aparecer.
select
  p.proname                                as funcion,
  coalesce(
    (select string_agg(distinct a.grantee::regrole::text, ', ' order by a.grantee::regrole::text)
     from aclexplode(p.proacl) a
     where a.privilege_type = 'EXECUTE'),
    'PUBLIC (sin ACL: todos)'
  )                                        as puede_ejecutar
from pg_proc p
where p.pronamespace = 'public'::regnamespace
order by p.proname;
