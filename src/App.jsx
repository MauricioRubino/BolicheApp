import { useEffect } from 'react'
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import { useAuthStore } from './store/authStore'
import RutaProtegida from './components/RutaProtegida'
import Login from './pages/Login'
import ClienteHome from './pages/cliente/Home'
import CargarSaldo from './pages/entrada/CargarSaldo'
import Venta from './pages/barra/Venta'
import Dashboard from './pages/admin/Dashboard'

export default function App() {
  const init = useAuthStore((s) => s.init)
  useEffect(() => {
    init()
  }, [init])

  return (
    <BrowserRouter>
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route
          path="/cliente"
          element={
            <RutaProtegida rolesPermitidos={['cliente']}>
              <ClienteHome />
            </RutaProtegida>
          }
        />
        <Route
          path="/entrada"
          element={
            <RutaProtegida rolesPermitidos={['entrada', 'admin']}>
              <CargarSaldo />
            </RutaProtegida>
          }
        />
        <Route
          path="/barra"
          element={
            <RutaProtegida rolesPermitidos={['barman', 'admin']}>
              <Venta />
            </RutaProtegida>
          }
        />
        <Route
          path="/admin"
          element={
            <RutaProtegida rolesPermitidos={['admin']}>
              <Dashboard />
            </RutaProtegida>
          }
        />
        <Route path="*" element={<Navigate to="/login" replace />} />
      </Routes>
    </BrowserRouter>
  )
}
