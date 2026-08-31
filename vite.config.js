import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  // 5174 y no el 5173 por defecto, para no chocar con otros proyectos.
  // host: true lo expone en la red local, para abrir la app desde el celular
  // y probar el circuito con dos dispositivos.
  server: { port: 5174, strictPort: true, host: true },
})
