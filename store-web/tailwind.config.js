/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        // نفس هوية التطبيق حرفياً (lib/core/theme/app_theme.dart)
        gold: {
          DEFAULT: '#C6A449',
          light: '#D9BE73',
          dark: '#A8873295',
        },
        mauve: {
          DEFAULT: '#A2829F',
          dark: '#8E6B7C',
          light: '#B59AB2',
        },
        ivory: '#F9F7FA',
        ink: '#4A3546',
        muted: '#7A6B76',
      },
      fontFamily: {
        display: ['"Cormorant Garamond"', 'serif'],
        body: ['Cairo', 'system-ui', 'sans-serif'],
      },
      transitionDuration: {
        400: '400ms',
        600: '600ms',
        900: '900ms',
      },
      keyframes: {
        fadeUp: {
          '0%': { opacity: '0', transform: 'translateY(14px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        shimmer: {
          '0%': { backgroundPosition: '-500px 0' },
          '100%': { backgroundPosition: '500px 0' },
        },
      },
      animation: {
        fadeUp: 'fadeUp 500ms ease-out both',
        shimmer: 'shimmer 1.6s linear infinite',
      },
    },
  },
  plugins: [],
};
