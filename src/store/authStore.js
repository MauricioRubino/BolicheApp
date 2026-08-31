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

      logout: async () => {
        await supabase.auth.signOut()
        set({ session: null, perfil: null })
      },
    }),
    { name: 'boliche-auth', partialize: (state) => ({ perfil: state.perfil }) }
  )
)
