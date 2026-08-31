import { create } from 'zustand'
import { persist } from 'zustand/middleware'
import { supabase } from '../lib/supabaseClient'

export const useAuthStore = create(
  persist(
    (set, get) => ({
      session: null,
      perfil: null, // { id, rol, nombre }
      cargando: true,

      init: async () => {
        const { data } = await supabase.auth.getSession()
        set({ session: data.session })
        if (data.session) await get().cargarPerfil()
        set({ cargando: false })

        supabase.auth.onAuthStateChange((_event, session) => {
          set({ session })
          if (session) get().cargarPerfil()
          else set({ perfil: null })
        })
      },

      cargarPerfil: async () => {
        const { data: { user } } = await supabase.auth.getUser()
        if (!user) return
        const { data, error } = await supabase
          .from('perfiles')
          .select('id, rol, nombre')
          .eq('id', user.id)
          .single()
        if (!error) set({ perfil: data })
      },

      login: async (email, password) => {
        const { error } = await supabase.auth.signInWithPassword({ email, password })
        if (error) throw error
        await get().cargarPerfil()
      },

      // El trigger al_crear_usuario crea el perfil (rol 'cliente') y la
      // fila en clientes. Devuelve si quedó sesión abierta: con la
      // confirmación de email prendida en Supabase, no la hay hasta
      // que el cliente confirme.
      registrar: async (email, password, nombre) => {
        const { data, error } = await supabase.auth.signUp({
          email,
          password,
          options: { data: { nombre } },
        })
        if (error) throw error
        if (data.session) await get().cargarPerfil()
        return Boolean(data.session)
      },

      logout: async () => {
        await supabase.auth.signOut()
        set({ session: null, perfil: null })
      },
    }),
    { name: 'boliche-auth', partialize: (state) => ({ perfil: state.perfil }) }
  )
)
