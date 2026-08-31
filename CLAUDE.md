# Boliche App

App de saldo prepago para un boliche: el cliente carga plata en la entrada,
muestra un QR rotativo en la barra y le descuentan el consumo. React + Vite +
Tailwind, con Supabase (Postgres + Auth) como único backend.

Cuatro roles, una pantalla cada uno: `cliente`, `entrada`, `barman`, `admin`.

El setup, el arranque y la lista de pendientes están en [README.md](README.md).
Acá va solo lo que no se deduce leyendo el código.

## Estado

La base existe y el schema está corrido. Al 31/8/2026, verificado contra ella:
registro (el trigger crea perfil y fila de `clientes`), promoción a admin a
mano, abrir turno, generar QR, buscar cliente por email y cargar saldo.

Falta probar la mitad de atrás del circuito: **cobro en barra y cierre de
turno**. El cobro necesita dos dispositivos, porque la cámara del notebook no
puede escanear un QR de su propia pantalla: el celular va de cliente por la red
local y el notebook de barra por `localhost`, que es contexto seguro y tiene
permiso de cámara. Al revés no funciona.

Cuando se pruebe el cobro, mirar la consola: el arreglo del doble `stop()` del
escáner se validó compilando, no escaneando. Lo que más importa es el **segundo
ciclo**, cobrar dos veces seguidas sin recargar.

## Decisiones que no hay que deshacer sin pensarlo

- **Las policies de RLS nunca consultan `perfiles` directamente.** El rol sale
  de `mi_rol()`, una función `security definer`. Una subconsulta a `perfiles`
  dentro de una policy de `perfiles` dispara la policy de nuevo y Postgres
  corta con `infinite recursion detected in policy`. Eso dejaba a todos sin
  perfil y colgados en el guard de rutas.
- **Toda la escritura pasa por funciones RPC**, que chequean el rol adentro.
  En las tablas solo hay policies de lectura, a propósito.
- **Los guards de rol comparan en positivo o con `coalesce`, nunca en negado
  y pelado.** `mi_rol()` puede no encontrar fila, y en SQL `NULL <> 'admin'`
  da `NULL`, no `true`: un `if mi_rol() <> 'admin' then raise` **no entra** y
  la función autoriza a cualquiera. Por eso `mi_rol()` devuelve `''` en vez de
  `NULL` y además cada guard usa `coalesce`. Las policies de RLS se salvaban
  solas por comparar en positivo.
- **Revocar `execute` a `public` Y a `anon`, las dos.** Son concesiones
  distintas: Postgres le da `execute` a `PUBLIC` por defecto en toda función
  nueva, y encima Supabase tiene un `alter default privileges` que se lo da a
  `anon` explícito. Sacar una sola deja la función abierta a cualquiera con la
  clave publicable, que va en el bundle de JS.
- **El trigger de alta fuerza rol `cliente`.** Si el rol saliera de la metadata
  del signup, cualquiera podría registrarse pidiendo `admin`. El staff se
  promueve después con `asignar_rol()`.
- **El puerto es 5174**, fijo en `vite.config.js`, para no chocar con el
  proyecto `arrecifeapp` que corre en 5173. Son proyectos distintos y sin
  relación: no mezclar config ni archivos entre los dos.

## Convenciones

- Código y comentarios en español rioplatense, igual que la UI.
- Mobile first: el diseño sale del mockup original, pantallas de ~380px.
- Los colores y tipografías viven en `tailwind.config.js`; usar esos tokens
  (`surface`, `magenta`, `cyan`, `text-dim`…) y no valores sueltos.
