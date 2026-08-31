import { Navigate } from 'react-router-dom'
import { useAuthStore } from '../store/authStore'

export default function RutaProtegida({ rolesPermitidos, children }) {
  const { session, perfil, cargando } = useAuthStore()

  if (cargando) return <div className="p-6 text-text-dim">Cargando…</div>
  if (!session) return <Navigate to="/login" replace />
  if (!perfil) return <div className="p-6 text-text-dim">Cargando perfil…</div>
  if (!rolesPermitidos.includes(perfil.rol)) return <Navigate to="/login" replace />

  return children
}
