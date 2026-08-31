import { useEffect, useState } from 'react'
import { Html5Qrcode, Html5QrcodeScannerState } from 'html5-qrcode'
import { supabase } from '../../lib/supabaseClient'

export default function Venta() {
  const [escaneando, setEscaneando] = useState(true)
  const [tokenId, setTokenId] = useState(null)
  const [bebidas, setBebidas] = useState([])
  const [mensaje, setMensaje] = useState(null)

  useEffect(() => {
    supabase.from('bebidas').select('*').eq('disponible', true).then(({ data }) => {
      if (data) setBebidas(data)
    })
  }, [])

  useEffect(() => {
    if (!escaneando) return

    const scanner = new Html5Qrcode('qr-reader')
    let detenido = false

    // start() es asincrónico. Si el efecto se limpia antes de que resuelva
    // hay que esperarlo igual: llamar a stop() sobre un escáner que todavía
    // no arrancó tira error y deja la cámara tomada.
    const arranque = scanner
      .start(
        { facingMode: 'environment' },
        { fps: 10, qrbox: 220 },
        (decodedText) => {
          // Acá no se detiene nada a propósito. Al pasar escaneando a false
          // se vuelve a correr el efecto, y la limpieza es la única dueña
          // del stop(). Deteniéndolo en los dos lados, el segundo stop()
          // falla porque el escáner ya no está corriendo.
          setTokenId(decodedText)
          setEscaneando(false)
        },
        () => {}
      )
      .catch(() => setMensaje({ tipo: 'error', texto: 'No se pudo acceder a la cámara.' }))

    return () => {
      if (detenido) return
      detenido = true
      arranque
        .then(() => {
          if (scanner.getState() === Html5QrcodeScannerState.SCANNING) return scanner.stop()
        })
        // El div ya no se desmonta, así que hay que vaciarlo a mano: si no,
        // los restos del <video> se apilan en cada ciclo de escaneo.
        .then(() => scanner.clear())
        .catch(() => {})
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

      {/* Este bloque no se desmonta nunca: html5-qrcode le mete hijos al div
          por su cuenta, y si React se lo saca de abajo mientras stop() está
          en curso, la cámara queda tomada. Se oculta con CSS y listo. */}
      <div className={escaneando ? 'bg-surface border border-line rounded-2xl p-4' : 'hidden'}>
        <div id="qr-reader" className="rounded-xl overflow-hidden" />
        <p className="text-text-dim text-xs text-center mt-3">Apuntá al QR del cliente</p>
      </div>

      {!escaneando && (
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
