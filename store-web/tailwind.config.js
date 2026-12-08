/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        // لوحة تصميم «منصة العرض». «gold» هو لون الإبراز (حبر داكن).
        gold: {
          DEFAULT: '#16191f',
          light: '#363c48',
        },
        mauve: {
          DEFAULT: '#737b86',
          dark: '#5b626c',
          light: '#a4adb8',
        },
        ivory: '#F3F6FA',
        ink: '#16191f',
        muted: '#737b86',
      },
      fontFamily: {
        display: ['Michroma', 'Cairo', 'sans-serif'],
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
