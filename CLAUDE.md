# Boliche App

App de saldo prepago para un boliche: el cliente carga plata en la entrada,
muestra un QR rotativo en la barra y le descuentan el consumo. React + Vite +
Tailwind, con Supabase (Postgres + Auth) como único backend.

Cuatro roles, una pantalla cada uno: `cliente`, `entrada`, `barman`, `admin`.

El setup, el arranque y la lista de pendientes están en [README.md](README.md).
Acá va solo lo que no se deduce leyendo el código.

## Estado

Fase 1 terminada y compilando, **pero el proyecto de Supabase todavía no
existe**, así que nada se probó nunca contra una base real. El schema está
razonado, no ejecutado. Lo primero que haya que hacer cuando exista la base es
recorrer el circuito entero: registro → carga de saldo → QR → cobro en barra →
cierre de turno.

Verificado hasta hoy: `npm run build` limpio y la pantalla de login renderiza.
Las otras cuatro pantallas están detrás del guard de rol y necesitan sesión.

## Decisiones que no hay que deshacer sin pensarlo

- **Las policies de RLS nunca consultan `perfiles` directamente.** El rol sale
  de `mi_rol()`, una función `security definer`. Una subconsulta a `perfiles`
  dentro de una policy de `perfiles` dispara la policy de nuevo y Postgres
  corta con `infinite recursion detected in policy`. Eso dejaba a todos sin
  perfil y colgados en el guard de rutas.
- **Toda la escritura pasa por funciones RPC**, que chequean el rol adentro.
  En las tablas solo hay policies de lectura, a propósito.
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
