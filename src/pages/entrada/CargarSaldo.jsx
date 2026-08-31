import { useState } from 'react'
import { supabase } from '../../lib/supabaseClient'

const MONTOS_RAPIDOS = [500, 1000, 2000]

export default function CargarSaldo() {
  const [email, setEmail] = useState('')
  const [cliente, setCliente] = useState(null)
  const [monto, setMonto] = useState(1000)
  const [metodo, setMetodo] = useState('efectivo')
  const [mensaje, setMensaje] = useState(null)
  const [buscando, setBuscando] = useState(false)

  async function buscarCliente() {
    setBuscando(true)
    setMensaje(null)
    // Requiere una vista o función que exponga perfiles+clientes por email
    // (el email vive en auth.users, no directamente en perfiles).
    const { data, error } = await supabase
      .rpc('buscar_cliente_por_email', { p_email: email })
      .maybeSingle()
    setBuscando(false)
    if (error || !data) {
      setCliente(null)
      setMensaje({ tipo: 'error', texto: 'No se encontró ningún cliente con ese email.' })
      return
    }
    setCliente(data)
  }

  async function confirmarCarga() {
    if (!cliente) return
    const { error } = await supabase.rpc('cargar_saldo', {
      p_cliente_id: cliente.perfil_id,
      p_monto: monto,
      p_metodo: metodo,
    })
    if (error) {
      setMensaje({ tipo: 'error', texto: 'No se pudo cargar el saldo. ' + error.message })
      return
    }
    setMensaje({ tipo: 'ok', texto: `Se cargaron $${monto.toLocaleString('es-UY')} a ${cliente.nombre}.` })
    setCliente({ ...cliente, saldo_actual: cliente.saldo_actual + monto })
  }

  return (
    <div className="min-h-screen max-w-md mx-auto px-5 py-6">
      <h1 className="font-display text-xl mb-4">Cargar saldo</h1>

      <div className="flex gap-2 mb-4">
        <input
          className="flex-1 bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm"
          placeholder="Buscar por email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
        />
        <button onClick={buscarCliente} className="bg-surface-2 border border-line rounded-lg px-4 text-sm">
          {buscando ? '...' : 'Buscar'}
        </button>
      </div>

      {mensaje && (
        <p className={`text-sm mb-4 ${mensaje.tipo === 'error' ? 'text-danger' : 'text-cyan'}`}>{mensaje.texto}</p>
      )}

      {cliente && (
        <>
          <div className="bg-surface border border-line rounded-2xl p-4 mb-4">
            <p className="text-text-dim text-xs">Cliente</p>
            <p className="text-base font-medium">{cliente.nombre}</p>
            <p className="text-text-dim text-xs mt-2">Saldo actual: ${cliente.saldo_actual.toLocaleString('es-UY')}</p>
          </div>

          <p className="text-text-dim text-xs mb-2">Monto a cargar</p>
          <div className="flex gap-2 mb-3">
            {MONTOS_RAPIDOS.map((m) => (
              <button
                key={m}
                onClick={() => setMonto(m)}
                className={`flex-1 py-2 rounded-lg text-sm border ${
                  monto === m ? 'bg-magenta/10 text-magenta border-magenta' : 'bg-surface-2 border-line text-text-dim'
                }`}
              >
                ${m}
              </button>
            ))}
          </div>
          <input
            type="number"
            className="w-full bg-surface-2 border border-line rounded-lg px-4 py-3 text-sm mb-4"
            value={monto}
            onChange={(e) => setMonto(Number(e.target.value))}
          />

          <p className="text-text-dim text-xs mb-2">Método</p>
          <div className="flex gap-2 mb-5">
            {['efectivo', 'tarjeta'].map((m) => (
              <button
                key={m}
                onClick={() => setMetodo(m)}
                className={`flex-1 py-3 rounded-lg text-sm border capitalize ${
                  metodo === m ? 'bg-cyan/10 text-cyan border-cyan' : 'bg-surface-2 border-line text-text-dim'
                }`}
              >
                {m}
              </button>
            ))}
          </div>

          <button onClick={confirmarCarga} className="w-full bg-magenta text-white font-medium rounded-xl py-3">
            Cargar saldo
          </button>
        </>
      )}
    </div>
  )
}
