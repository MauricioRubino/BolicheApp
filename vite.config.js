import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  // 5174 y no el 5173 por defecto, para no chocar con otros proyectos
  server: { port: 5174, strictPort: true },
})
