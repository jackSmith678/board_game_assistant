import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, writeFileSync, readFileSync, rmSync, symlinkSync, readdirSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { inspectBundle, pack } from '../scripts/offline.mjs'

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), 'player-'))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  writeFileSync(
    join(dir, 'index.html'),
    '<script type="module" src="/main.js"></script><link href="/base.css" rel="stylesheet">',
  )
  writeFileSync(join(dir, 'base.css'), 'body{background:url(./dice.svg)}')
  writeFileSync(join(dir, 'main.js'), 'console.log("hello")')
  writeFileSync(join(dir, 'dice.svg'), '<svg xmlns="http://www.w3.org/2000/svg"/>')
  return dir
}

test('replaces stale files with the exact validated bundle', (t) => {
  const dir = fixture(t)
  const dest = fixture(t)
  writeFileSync(join(dest, 'stale.js'), 'old')
  pack(dir, dest)
  assert.deepEqual(readdirSync(dest).sort(), readdirSync(dir).sort())
  for (const f of readdirSync(dir))
    assert.deepEqual(readFileSync(join(dest, f)), readFileSync(join(dir, f)))
})

for (const [file, body] of [
  ['index.html', '<script src="https://cdn.invalid/a.js"></script>'],
  ['index.html', "<img src='//cdn.invalid/a.png'>"],
  ['index.html', '<Link rel="stylesheet" href=//cdn.invalid/font>'],
  ['index.html', '<img src="https&#58;//example.org/x">'],
  ['base.css', "@import '//cdn.invalid/theme.css'"],
  ['base.css', '@font-face{src:url(https://cdn.invalid/font.woff2)}'],
  ['main.js', String.raw`fetch("https:\/\/outside.invalid")`],
  ['main.js', 'new WebSocket("wss://example.org")'],
  ['dice.svg', '<image href="https://cdn.invalid/image.png"/>'],
  ['main.js', 'fetch("http://www.w3.org/2000/svg/asset")'],
  ['main.js', 'fetch("http://www.w3.org/2000/svg")'],
  ['base.css', 'a { background: url("http://www.w3.org/2000/svg") }'],
]) {
  test('rejects ' + body, (t) => {
    const dir = fixture(t)
    writeFileSync(join(dir, file), body)
    assert.throws(() => inspectBundle(dir), /external/i)
  })
}

test('missing script or CSS asset aborts before changing the destination', (t) => {
  const dir = fixture(t)
  const dest = fixture(t)
  writeFileSync(join(dest, 'main.js'), 'still valid')
  rmSync(join(dir, 'dice.svg'))
  assert.throws(() => pack(dir, dest), /dice.svg/)
  assert.equal(readFileSync(join(dest, 'main.js'), 'utf8'), 'still valid')
  writeFileSync(join(dir, 'dice.svg'), '<svg/>')
  rmSync(join(dir, 'main.js'))
  assert.throws(() => inspectBundle(dir), /main.js/)
})

test('rejects symlinks, unserved files and an absent entry', (t) => {
  const dir = fixture(t)
  symlinkSync('main.js', join(dir, 'link.js'))
  assert.throws(() => inspectBundle(dir), /link.js/)
  rmSync(join(dir, 'link.js'))
  writeFileSync(join(dir, 'secret.txt'), 'no')
  assert.throws(() => inspectBundle(dir), /secret.txt/)
  rmSync(join(dir, 'secret.txt'))
  rmSync(join(dir, 'index.html'))
  assert.throws(() => inspectBundle(dir), /index.html/)
})
