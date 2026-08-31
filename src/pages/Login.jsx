import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useAuthStore } from '../store/authStore'

const rutasPorRol = {
  cliente: '/cliente',
  entrada: '/entrada',
  barman: '/barra',
  admin: '/admin',
}

export default function Login() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const login = useAuthStore((s) => s.login)
  const navigate = useNavigate()

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    try {
      await login(email, password)
      const rol = useAuthStore.getState().perfil?.rol
      navigate(rutasPorRol[rol] ?? '/login')
    } catch (err) {
      setError('Email o contraseña incorrectos.')
    }
  }

  return (
    <div className="min-h-screen flex items-center justify-center px-6">
      <form onSubmit={handleSubmit} className="w-full max-w-sm bg-surface border border-line rounded-2xl p-6">
        <h1 className="font-display text-xl mb-6">Iniciar sesión</h1>
        <input
          className="w-full bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm mb-3"
          placeholder="Email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
        />
        <input
          className="w-full bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm mb-4"
          placeholder="Contraseña"
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
        />
        {error && <p className="text-danger text-sm mb-3">{error}</p>}
        <button className="w-full bg-magenta text-white font-medium rounded-xl py-3" type="submit">
          Entrar
        </button>
      </form>
    </div>
  )
}
