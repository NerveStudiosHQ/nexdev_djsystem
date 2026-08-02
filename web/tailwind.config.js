export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        white: 'rgb(var(--ox-accent-rgb, 255 255 255) / <alpha-value>)',
        'accent-fg': 'rgb(var(--ox-accent-fg, 9 9 11) / <alpha-value>)',
        zinc: {
          100: '#e4e5e8',
          200: '#dde0e5',
          300: '#dde0e5',
          400: '#bfc4cc',
          500: '#6b6e75',
          600: '#5c5f66',
          700: '#373a40',
          800: '#2c2e33',
          900: '#1a1b1e'
        },
        ox: {
          bg: '#141517',
          surface: '#1a1b1e',
          card: '#25262b',
          elevated: '#2c2e33',
          hover: '#2c2e33',
          active: '#373a40',
          border: '#2c2e33',
          'border-light': '#373a40',
          'border-bright': '#5c5f66',
          dim: '#bfc4cc',
          muted: '#bfc4cc',
          subtle: '#dde0e5',
          text: '#dde0e5',
          bright: 'rgb(var(--ox-accent-rgb, 255 255 255) / <alpha-value>)',
          accent: 'rgb(var(--ox-accent-rgb, 255 255 255) / <alpha-value>)',
          'accent-dim': '#25262b',
          'accent-glow': '#373a40',
          danger: '#f87171',
          'danger-dim': '#2b1d1f',
          'danger-glow': '#6e3a3e',
          success: '#4ade80',
          warn: '#fbbf24'
        },

        bg: {
          900: '#141517',
          800: '#1a1b1e',
          700: '#25262b',
          600: '#2c2e33'
        },
        line: '#2c2e33',
        text: {
          hi: '#f5f7fa',
          mid: '#dde0e5',
          lo: '#bfc4cc'
        },
        accent: 'rgb(var(--ox-accent-rgb, 255 255 255) / <alpha-value>)',
        ok: '#4ade80',
        warn: '#fbbf24',
        danger: '#f87171'
      },
      fontFamily: {
        sans: ['Nexa Book', 'system-ui', '-apple-system', 'Segoe UI', 'Roboto', 'sans-serif'],
        mono: ['Nexa Book', 'system-ui', 'sans-serif']
      },
      borderRadius: {
        ox: '5px',
        'ox-lg': '10px',
        'ox-sm': '4px',
        xl2: '10px',
        md: '4px',
        lg: '5px',
        xl: '10px',
        '2xl': '10px'
      },
      fontSize: {
        '2xs': ['12.5px', { lineHeight: '17px' }],
        xs: ['13.5px', { lineHeight: '19px' }],
        sm: ['14.5px', { lineHeight: '21px' }],
        base: ['15.5px', { lineHeight: '22px' }],
        md: ['15px', { lineHeight: '21px' }],
        lg: ['17.5px', { lineHeight: '25px' }],
        xl: ['20px', { lineHeight: '28px' }],
        '2xl': ['24px', { lineHeight: '32px' }]
      },
      zIndex: {
        base: '0',
        raised: '10',
        overlay: '100',
        modal: '200',
        toast: '300'
      },
      boxShadow: {
        panel: '0 20px 60px rgba(0,0,0,0.65)',
        modal: '0 20px 60px rgba(0,0,0,0.65)',
        card: '0 1px 3px rgba(0,0,0,0.35)',
        'card-hover': '0 14px 30px -16px rgba(0,0,0,0.70)',
        glass: '0 20px 60px rgba(0,0,0,0.65)'
      },
      keyframes: {
        'fade-in': { from: { opacity: '0' }, to: { opacity: '1' } },
        'slide-up': {
          from: { opacity: '0', transform: 'translateY(12px)' },
          to: { opacity: '1', transform: 'translateY(0)' }
        },
        'scale-in': {
          from: { opacity: '0', transform: 'scale(0.94)' },
          to: { opacity: '1', transform: 'scale(1)' }
        },
        float: {
          '0%, 100%': { transform: 'translateY(0)' },
          '50%': { transform: 'translateY(-4px)' }
        },
        'eq-bar': {
          '0%, 100%': { transform: 'scaleY(0.22)' },
          '35%': { transform: 'scaleY(0.78)' },
          '50%': { transform: 'scaleY(1)' },
          '70%': { transform: 'scaleY(0.5)' }
        }
      },
      animation: {
        'fade-in': 'fade-in 0.18s ease-out',
        'slide-up': 'slide-up 0.30s cubic-bezier(0.16, 1, 0.3, 1)',
        'scale-in': 'scale-in 0.26s cubic-bezier(0.16, 1, 0.3, 1)',
        float: 'float 3s ease-in-out infinite'
      },
      transitionTimingFunction: {
        'out-expo': 'cubic-bezier(0.16, 1, 0.3, 1)',
        swift: 'cubic-bezier(0.16, 1, 0.3, 1)'
      }
    }
  },
  plugins: []
};
