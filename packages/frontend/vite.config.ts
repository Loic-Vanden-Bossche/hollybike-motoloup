import { rideAssets } from './rideAssets.ts'
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { defineConfig } from 'vite'
import prefresh from '@prefresh/vite'

export default defineConfig(async ({ command }) => ({
  plugins: [await prefresh(), rideAssets()],
  envDir: "environnement/",
  oxc: {
    jsx: { runtime: 'automatic' as const, importSource: 'preact' },
    jsxInject: command === 'serve' ? 'import "preact/debug"' : undefined,
  },
  resolve: {
    alias: {
      'react-dom/test-utils': 'preact/test-utils',
      'react-dom': 'preact/compat',
      'react/jsx-runtime': 'preact/jsx-runtime',
      'react/jsx-dev-runtime': 'preact/jsx-dev-runtime',
      'react': 'preact/compat',
    },
  },
}))
