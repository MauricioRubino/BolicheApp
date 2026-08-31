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
  const [modo, setModo] = useState('entrar') // 'entrar' | 'registro'
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [nombre, setNombre] = useState('')
  const [error, setError] = useState('')
  const [aviso, setAviso] = useState('')
  const [enviando, setEnviando] = useState(false)
  const login = useAuthStore((s) => s.login)
  const registrar = useAuthStore((s) => s.registrar)
  const navigate = useNavigate()

  function irAlPanel() {
    const rol = useAuthStore.getState().perfil?.rol
    navigate(rutasPorRol[rol] ?? '/login')
  }

  async function handleSubmit(e) {
    e.preventDefault()
    setError('')
    setAviso('')
    setEnviando(true)
    try {
      if (modo === 'entrar') {
        await login(email, password)
        irAlPanel()
      } else {
        const haySesion = await registrar(email, password, nombre)
        if (haySesion) irAlPanel()
        else setAviso('Te mandamos un mail para confirmar la cuenta. Confirmala y entrá.')
      }
    } catch (err) {
      setError(
        modo === 'entrar'
          ? 'Email o contraseña incorrectos.'
          : err.message ?? 'No se pudo crear la cuenta.'
      )
    } finally {
      setEnviando(false)
    }
  }

  function cambiarModo() {
    setModo((m) => (m === 'entrar' ? 'registro' : 'entrar'))
    setError('')
    setAviso('')
  }

  return (
    <div className="min-h-screen flex items-center justify-center px-6">
      <form onSubmit={handleSubmit} className="w-full max-w-sm bg-surface border border-line rounded-2xl p-6">
        <h1 className="font-display text-xl mb-6">
          {modo === 'entrar' ? 'Iniciar sesión' : 'Crear cuenta'}
        </h1>

        {modo === 'registro' && (
          <input
            className="w-full bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm mb-3"
            placeholder="Nombre"
            value={nombre}
            onChange={(e) => setNombre(e.target.value)}
          />
        )}
        <input
          className="w-full bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm mb-3"
          placeholder="Email"
          type="email"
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
        {aviso && <p className="text-cyan text-sm mb-3">{aviso}</p>}

        <button
          className="w-full bg-magenta text-white font-medium rounded-xl py-3 disabled:opacity-60"
          type="submit"
          disabled={enviando}
        >
          {enviando ? '...' : modo === 'entrar' ? 'Entrar' : 'Crear cuenta'}
        </button>

        <button
          type="button"
          onClick={cambiarModo}
          className="w-full text-text-dim text-sm mt-4"
        >
          {modo === 'entrar' ? '¿No tenés cuenta? Registrate' : 'Ya tengo cuenta'}
        </button>
      </form>
    </div>
  )
}
