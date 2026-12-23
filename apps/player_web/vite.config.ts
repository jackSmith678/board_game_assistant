import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { checkModule } from './scripts/boundary.mjs'

export default defineConfig({
  plugins: [
    vue(),
    {
      name: 'player-boundary',
      apply: 'build',
      moduleParsed(info) {
        checkModule(import.meta.dirname, info.id)
      },
    },
  ],
  build: {
    assetsDir: '.',
    assetsInlineLimit: 0,
    target: 'es2020',
    modulePreload: { polyfill: false },
  },
})
