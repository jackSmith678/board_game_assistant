import assert from 'node:assert/strict'
import { test } from 'node:test'
import { checkModule } from '../scripts/boundary.mjs'
test('player cannot import the host, game engine or neighboring projects', () => {
  const base = '/workspace/apps/player_web'
  checkModule(base, base + '/src/App.vue?vue&type=style')
  checkModule(base, base + '/node_modules/vue/dist/vue.js')
  checkModule(base, '\0vite/modulepreload-polyfill.js')
  for (const file of [
    '../host_app/lib/main.dart',
    '../../packages/game_core/lib/game_core.dart',
    '../player_web_bad/secret.ts',
  ]) {
    assert.throws(() => checkModule(base, base + '/' + file), /outside player_web/)
  }
})
