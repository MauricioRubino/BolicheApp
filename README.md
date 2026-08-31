# Boliche App — scaffold

Fase 1: estructura del proyecto, auth por rol, y las 4 pantallas conectadas
a las funciones RPC del schema (`schema_boliche.sql`).

## Setup

1. Corré el `schema_boliche.sql` en el SQL editor de tu proyecto de Supabase.
2. `cp .env.example .env` y completá `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY`
   (Project Settings → API en Supabase).
3. `npm install`
4. `npm run dev`

## Qué falta (próximas fases)

- Alta rápida de cliente desde entrada (crear cuenta con solo email, sin
  que el cliente tenga que registrarse en el momento).
- Carrito de varias bebidas en una sola cobranza en /barra (hoy es una
  bebida = una cobranza).
- Función y UI de anulación de venta (el campo `transaccion_anulada_id`
  ya está en el schema, falta la función RPC y el botón).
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
    Login.jsx
    cliente/Home.jsx      → saldo + QR rotativo + historial
    entrada/CargarSaldo.jsx
    barra/Venta.jsx        → escaneo + venta
    admin/Dashboard.jsx    → métricas + cierre de turno
```
