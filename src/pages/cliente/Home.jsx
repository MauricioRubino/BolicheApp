import { useEffect, useState, useCallback } from 'react'
import { QRCodeSVG } from 'qrcode.react'
import { supabase } from '../../lib/supabaseClient'
import { useAuthStore } from '../../store/authStore'

const RENOVAR_CADA_MS = 45000 // el token vence a los 60s en el backend; renovamos antes

export default function ClienteHome() {
  const perfil = useAuthStore((s) => s.perfil)
  const [saldo, setSaldo] = useState(null)
  const [tokenId, setTokenId] = useState(null)
  const [consumos, setConsumos] = useState([])
  const [segundosRestantes, setSegundosRestantes] = useState(RENOVAR_CADA_MS / 1000)

  const generarToken = useCallback(async () => {
    const { data, error } = await supabase.rpc('generar_qr_token')
    if (!error) {
      setTokenId(data)
      setSegundosRestantes(RENOVAR_CADA_MS / 1000)
    }
  }, [])

  const cargarSaldo = useCallback(async () => {
    if (!perfil) return
    const { data } = await supabase
      .from('clientes')
      .select('saldo_actual')
      .eq('perfil_id', perfil.id)
      .single()
    if (data) setSaldo(data.saldo_actual)
  }, [perfil])

  const cargarConsumos = useCallback(async () => {
    if (!perfil) return
    const { data } = await supabase
      .from('transacciones')
      .select('monto, bebidas(nombre)')
      .eq('cliente_id', perfil.id)
      .eq('tipo', 'consumo')
      .order('creado_en', { ascending: false })
      .limit(10)
    if (data) setConsumos(data)
  }, [perfil])

  useEffect(() => {
    generarToken()
    cargarSaldo()
    cargarConsumos()

    const intervaloToken = setInterval(generarToken, RENOVAR_CADA_MS)
    const intervaloSaldo = setInterval(() => {
      cargarSaldo()
      cargarConsumos()
    }, 8000)
    const cuentaRegresiva = setInterval(() => {
      setSegundosRestantes((s) => (s > 0 ? s - 1 : 0))
    }, 1000)

    return () => {
      clearInterval(intervaloToken)
      clearInterval(intervaloSaldo)
      clearInterval(cuentaRegresiva)
    }
  }, [generarToken, cargarSaldo, cargarConsumos])

  return (
    <div className="min-h-screen max-w-md mx-auto px-5 py-6">
      <p className="text-text-dim text-xs mb-1">Hola, {perfil?.nombre ?? '...'}</p>
      <p className="text-4xl font-display font-bold text-cyan mb-1">
        {saldo === null ? '...' : `$${saldo.toLocaleString('es-UY')}`}
      </p>
      <p className="text-text-dim text-xs">Disponible esta noche</p>

      <div className="bg-surface border border-line rounded-2xl p-6 my-5 text-center">
        {tokenId ? (
          <QRCodeSVG value={tokenId} size={170} bgColor="#F4F1FA" fgColor="#120F1B" className="mx-auto mb-3 rounded-xl" />
        ) : (
          <div className="w-[170px] h-[170px] mx-auto mb-3 rounded-xl bg-surface-2 animate-pulse" />
        )}
        <p className="text-cyan text-sm">se renueva en {segundosRestantes}s</p>
      </div>

      <div className="bg-surface border border-line rounded-2xl p-4">
        <p className="text-text-dim text-xs mb-2">Tus consumos esta noche</p>
        {consumos.length === 0 && <p className="text-text-faint text-sm">Todavía no consumiste nada.</p>}
        {consumos.map((c, i) => (
          <div key={i} className="flex justify-between text-sm py-2 border-b border-line last:border-none">
            <span>{c.bebidas?.nombre}</span>
            <span className="text-text-dim">${c.monto.toLocaleString('es-UY')}</span>
          </div>
        ))}
      </div>
    </div>
  )
}
