import { useEffect, useRef, useState } from 'react'
import { Html5Qrcode } from 'html5-qrcode'
import { supabase } from '../../lib/supabaseClient'

export default function Venta() {
  const [escaneando, setEscaneando] = useState(true)
  const [tokenId, setTokenId] = useState(null)
  const [bebidas, setBebidas] = useState([])
  const [mensaje, setMensaje] = useState(null)
  const scannerRef = useRef(null)

  useEffect(() => {
    supabase.from('bebidas').select('*').eq('disponible', true).then(({ data }) => {
      if (data) setBebidas(data)
    })
  }, [])

  useEffect(() => {
    if (!escaneando) return
    const scanner = new Html5Qrcode('qr-reader')
    scannerRef.current = scanner
    scanner
      .start(
        { facingMode: 'environment' },
        { fps: 10, qrbox: 220 },
        (decodedText) => {
          setTokenId(decodedText)
          setEscaneando(false)
          scanner.stop()
        },
        () => {}
      )
      .catch(() => setMensaje({ tipo: 'error', texto: 'No se pudo acceder a la cámara.' }))

    return () => {
      scanner.stop().catch(() => {})
    }
  }, [escaneando])

  async function cobrar(bebida) {
    const { error } = await supabase.rpc('consumir_qr', {
      p_token_id: tokenId,
      p_bebida_id: bebida.id,
    })
    if (error) {
      setMensaje({ tipo: 'error', texto: error.message })
      return
    }
    setMensaje({ tipo: 'ok', texto: `Cobrado: ${bebida.nombre} — $${bebida.precio}` })
    setTokenId(null)
    setEscaneando(true)
  }

  return (
    <div className="min-h-screen max-w-md mx-auto px-5 py-6">
      <div className="flex items-center gap-2 mb-4">
        <span className="w-1.5 h-1.5 rounded-full bg-cyan" />
        <span className="text-cyan text-xs">Turno abierto</span>
      </div>

      {mensaje && (
        <p className={`text-sm mb-4 ${mensaje.tipo === 'error' ? 'text-danger' : 'text-cyan'}`}>{mensaje.texto}</p>
      )}

      {escaneando ? (
        <div className="bg-surface border border-line rounded-2xl p-4">
          <div id="qr-reader" className="rounded-xl overflow-hidden" />
          <p className="text-text-dim text-xs text-center mt-3">Apuntá al QR del cliente</p>
        </div>
      ) : (
        <>
          <p className="text-text-dim text-xs mb-2">Seleccioná una bebida</p>
          <div className="grid grid-cols-2 gap-2">
            {bebidas.map((b) => (
              <button
                key={b.id}
                onClick={() => cobrar(b)}
                className="bg-surface-2 border border-line rounded-lg p-3 text-left text-sm"
              >
                <span className="block">{b.nombre}</span>
                <span className="text-text-dim text-xs">${b.precio}</span>
              </button>
            ))}
          </div>
          <button
            onClick={() => {
              setTokenId(null)
              setEscaneando(true)
            }}
            className="w-full bg-surface-2 text-text-dim rounded-xl py-3 mt-4 text-sm"
          >
            Cancelar y volver a escanear
          </button>
        </>
      )}
    </div>
  )
}
