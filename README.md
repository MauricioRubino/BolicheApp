# Boliche App — scaffold

Fase 1: estructura del proyecto, auth por rol, y las 4 pantallas conectadas
a las funciones RPC del schema (`schema_boliche.sql`).

## Setup

1. Creá un proyecto en [supabase.com](https://supabase.com).
2. Corré `schema_boliche.sql` entero en el SQL editor. Deja creadas las
   tablas, las policies, las RPC, el trigger de alta de usuarios y el
   menú inicial de bebidas.
3. Apagá **Confirm email** en Authentication → Sign In / Providers → Email.
   Si queda prendido, el registro no deja sesión abierta hasta que el mail
   se confirme y no se puede probar nada. Para produccion se vuelve a
   prender.
4. `cp .env.example .env` y completá `VITE_SUPABASE_URL` /
   `VITE_SUPABASE_ANON_KEY` (Project Settings → API Keys). Va la
   **publishable key** (`sb_publishable_…`), que es la que reemplaza a la
   vieja `anon`; nunca la `sb_secret_…`. La Project URL no está en esa
   pantalla: es `https://<ref-del-proyecto>.supabase.co`, y el ref sale de
   la URL del dashboard.
5. `npm install`
6. `npm run dev`

### Crear el primer admin

El trigger le da rol `cliente` a todo el que se registra —a propósito, si
el rol saliera del formulario cualquiera podría pedir `admin`—. Así que al
primero hay que promoverlo a mano:

1. Registrate desde la pantalla de login de la app.
2. En el SQL editor, con tu email:

   ```sql
   update perfiles set rol = 'admin'
     where id = (select id from auth.users where email = 'tu@email.com');
   delete from clientes where perfil_id = (
     select id from auth.users where email = 'tu@email.com'
   );
   ```

Del segundo staff en adelante ya sale desde la app, con la sesión de admin:

```sql
select asignar_rol('barman@boliche.com', 'barman');
```

Los roles válidos son `cliente`, `entrada`, `barman` y `admin`.

### Abrir el turno

Entrada no puede cargar saldo y la barra no puede cobrar si no hay un turno
abierto. El admin lo abre desde `/admin` con el botón **Abrir turno**, y lo
cierra ahí mismo al final de la noche.

## Qué falta (próximas fases)

- Alta rápida de cliente desde entrada (crear cuenta con solo email, sin
  que el cliente tenga que registrarse en el momento).
- Carrito de varias bebidas en una sola cobranza en /barra (hoy es una
  bebida = una cobranza).
- Función y UI de anulación de venta (el campo `transaccion_anulada_id`
  ya está en el schema, falta la función RPC y el botón).
- Ranking de bebidas más vendidas en /admin (está en el mockup, no en la app).
- Filtrar los consumos del cliente por el turno actual (hoy muestra los
  últimos 10 de siempre).
- Limpieza periódica de `qr_tokens` vencidos.
- Historial de turnos cerrados en /admin.
- Tests (Vitest/Playwright) y CI.

## Estructura

```
src/
  lib/supabaseClient.js   → cliente de Supabase
  store/authStore.js      → sesión, perfil y rol (zustand + persist)
  components/RutaProtegida.jsx → guard de rutas por rol
  pages/
    Login.jsx             → entrar + crear cuenta
    cliente/Home.jsx      → saldo + QR rotativo + historial
    entrada/CargarSaldo.jsx
    barra/Venta.jsx        → escaneo + venta
    admin/Dashboard.jsx    → métricas + abrir/cerrar turno
```
