import { readFileSync } from 'node:fs'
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
  esbuild: { legalComments: 'inline' },
  build: {
    // Ship the Vue runtime notice with the offline JavaScript bundle.
    rollupOptions: {
      output: {
        banner:
          '/*!\n' +
          readFileSync(new URL('./node_modules/vue/LICENSE', import.meta.url), 'utf8').trim() +
          '\n*/',
      },
    },
    assetsDir: '.',
    assetsInlineLimit: 0,
    target: 'es2020',
    modulePreload: { polyfill: false },
  },
})
