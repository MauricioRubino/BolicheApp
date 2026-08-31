import { useEffect, useState } from 'react'
import { supabase } from '../../lib/supabaseClient'

export default function Dashboard() {
  const [turno, setTurno] = useState(null)
  const [ventasTotales, setVentasTotales] = useState(0)
  const [clientesActivos, setClientesActivos] = useState(0)
  const [confirmandoCierre, setConfirmandoCierre] = useState(false)
  const [cerrando, setCerrando] = useState(false)
  const [abriendo, setAbriendo] = useState(false)
  const [error, setError] = useState('')

  async function cargarDatos() {
    const { data: t } = await supabase.from('turnos').select('*').eq('estado', 'abierto').maybeSingle()
    setTurno(t)
    if (!t) {
      setVentasTotales(0)
      setClientesActivos(0)
      return
    }

    const { data: consumos } = await supabase
      .from('transacciones')
      .select('monto, cliente_id')
      .eq('turno_id', t.id)
      .eq('tipo', 'consumo')

    if (consumos) {
      setVentasTotales(consumos.reduce((acc, c) => acc + Number(c.monto), 0))
      setClientesActivos(new Set(consumos.map((c) => c.cliente_id)).size)
    }
  }

  useEffect(() => {
    cargarDatos()
    const intervalo = setInterval(cargarDatos, 10000)
    return () => clearInterval(intervalo)
  }, [])

  async function abrirTurno() {
    setAbriendo(true)
    setError('')
    const { error: err } = await supabase.rpc('abrir_turno')
    setAbriendo(false)
    if (err) setError('No se pudo abrir el turno. ' + err.message)
    else cargarDatos()
  }

  async function cerrarTurno() {
    if (!turno) return
    setCerrando(true)
    setError('')
    const { error: err } = await supabase.rpc('cerrar_turno', { p_turno_id: turno.id })
    setCerrando(false)
    setConfirmandoCierre(false)
    if (err) setError('No se pudo cerrar el turno. ' + err.message)
    else cargarDatos()
  }

  return (
    <div className="min-h-screen max-w-md mx-auto px-5 py-6">
      <h1 className="font-display text-xl mb-4">Turno de hoy</h1>

      {error && <p className="text-danger text-sm mb-4">{error}</p>}

      {!turno && (
        <div className="bg-surface border border-line rounded-2xl p-4">
          <p className="text-text-dim text-sm mb-4">
            No hay ningún turno abierto. Hasta que abras uno, entrada no puede cargar saldo
            ni la barra puede cobrar.
          </p>
          <button
            onClick={abrirTurno}
            disabled={abriendo}
            className="w-full bg-magenta text-white font-medium rounded-xl py-3 text-sm disabled:opacity-60"
          >
            {abriendo ? 'Abriendo…' : 'Abrir turno'}
          </button>
        </div>
      )}

      {turno && (
        <>
          <div className="grid grid-cols-2 gap-3 mb-4">
            <div className="bg-surface border border-line rounded-2xl p-4">
              <p className="text-text-dim text-xs">Ventas totales</p>
              <p className="font-display text-xl font-bold">${ventasTotales.toLocaleString('es-UY')}</p>
            </div>
            <div className="bg-surface border border-line rounded-2xl p-4">
              <p className="text-text-dim text-xs">Clientes activos</p>
              <p className="font-display text-xl font-bold">{clientesActivos}</p>
            </div>
          </div>

          {!confirmandoCierre ? (
            <button
              onClick={() => setConfirmandoCierre(true)}
              className="w-full border border-danger/40 text-danger rounded-xl py-3 text-sm mt-4"
            >
              Cerrar turno
            </button>
          ) : (
            <div className="bg-surface border border-danger/40 rounded-2xl p-4 mt-4">
              <p className="text-sm mb-3">
                Esto va a resetear el saldo de todos los clientes con saldo disponible a $0. No se puede deshacer.
              </p>
              <div className="flex gap-2">
                <button
                  onClick={() => setConfirmandoCierre(false)}
                  className="flex-1 bg-surface-2 text-text-dim rounded-lg py-2 text-sm"
                >
                  Cancelar
                </button>
                <button
                  onClick={cerrarTurno}
                  disabled={cerrando}
                  className="flex-1 bg-danger text-white rounded-lg py-2 text-sm"
                >
                  {cerrando ? 'Cerrando…' : 'Confirmar cierre'}
                </button>
              </div>
            </div>
          )}
        </>
      )}
    </div>
  )
}
