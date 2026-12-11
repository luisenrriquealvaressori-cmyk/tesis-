/** @type {import('tailwindcss').Config} */
module.exports = {
  content: [
    "./Pages/**/*.cshtml",
    "./wwwroot/js/**/*.js"
  ],
  theme: {
    extend: {
      fontFamily: {
        sans: ['"Plus Jakarta Sans"', 'sans-serif'],
        mono: ['"JetBrains Mono"', 'monospace'],
      },
      colors: {
        // Complemento Verde Salvia / Bosque Mate (descansado a la vista)
        emerald: {
          50: '#f2f7f4',
          100: '#e1efe7',
          200: '#c3dfd0',
          300: '#9ac5ae',
          400: '#6fa68b',
          500: '#4e8a6e',
          600: '#3c7359',
          700: '#2f5c47',
          800: '#264a39',
          900: '#1f3b2e',
          950: '#12241c',
        },
        // Primario Azul Pizarra Mate (base institucional y navegación)
        blue: {
          50: '#f0f5fa',
          100: '#e0ebf5',
          200: '#c2d7ea',
          300: '#9abada',
          400: '#6e99c3',
          500: '#4c7ca8',
          600: '#35628b',
          700: '#294e70',
          800: '#213e5a',
          900: '#1b3249',
          950: '#112132',
        },
        // Puente Azul-Verde Mate
        teal: {
          50: '#f1f7f8',
          100: '#dfedf0',
          200: '#bfd9df',
          300: '#95bec8',
          400: '#6a9ea9',
          500: '#4e818d',
          600: '#3d6974',
          700: '#325660',
          800: '#2a464f',
          900: '#233b42',
          950: '#142429',
        },
        // Secundario Índigo Pizarra Mate (en lugar de morado estridente)
        purple: {
          50: '#f3f5fa',
          100: '#e5e9f4',
          200: '#cbd3e8',
          300: '#a8b4d6',
          400: '#8190bf',
          500: '#5e6fa3',
          600: '#4a5a8a',
          700: '#3c4a73',
          800: '#323e60',
          900: '#29334f',
          950: '#1a2134',
        },
        // Alertas Terracota / Rosa Mate (legible sin deslumbrar)
        rose: {
          50: '#fcf4f5',
          100: '#f7e4e6',
          200: '#efc9cd',
          300: '#e1a3aa',
          400: '#ce7882',
          500: '#b85460',
          600: '#9e414d',
          700: '#84343f',
          800: '#6e2c36',
          900: '#5c262f',
          950: '#361217',
        },
        // Advertencias Ocre Mate
        amber: {
          50: '#fbf8f1',
          100: '#f5eddc',
          200: '#ead8b5',
          300: '#dcbc84',
          400: '#cb9e57',
          500: '#b5843a',
          600: '#996b2b',
          700: '#7c5524',
          800: '#664621',
          900: '#543a1d',
          950: '#301f0d',
        },
      }
    }
  },
  plugins: []
};
