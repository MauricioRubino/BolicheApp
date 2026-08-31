/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        void: '#120F1B',
        surface: '#1C1730',
        'surface-2': '#241E3C',
        line: 'rgba(255,255,255,0.08)',
        'text-dim': '#A79FC4',
        'text-faint': '#6E6690',
        magenta: '#FF3D7A',
        cyan: '#2FE6D6',
        amber: '#FFB454',
        danger: '#FF5C5C',
      },
      fontFamily: {
        display: ['"Bricolage Grotesque"', 'sans-serif'],
        sans: ['Inter', 'sans-serif'],
      },
    },
  },
  plugins: [],
}
