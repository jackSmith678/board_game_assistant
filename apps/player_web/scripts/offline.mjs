import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  mkdtempSync,
} from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

// A deliberately flat asset set. Keep extensions aligned with AssetWebHost.
const allowed = /^[a-z0-9_][\w.-]*\.(js|css|svg|png|webp|woff2)$/
const textFile = /\.(html|css|js|svg)$/
const namespaces = /(["'])http:\/\/www\.w3\.org\/(?:2000\/svg|1999\/xlink|1998\/Math\/MathML)\1/g

function checkExternal(name, source) {
  // Vue embeds XML namespace identifiers and a diagnostic link in its runtime.
  // Match the exact constants, never whitelist an entire domain.
  if (name.endsWith('.js')) {
    source = source
      .replace(namespaces, (match, _quote, offset) =>
        /(?:\bconst |\bvar |\blet |,)[\w$]+=$/.test(source.slice(0, offset)) ? '""' : match,
      )
      .replace(/`https:\/\/vuejs\.org\/error-reference\/#runtime-\$\{[\w$]+\}`/g, '""')
  } else if (/\.(svg|html)$/.test(name)) {
    source = source.replace(namespaces, (match, _quote, offset) =>
      /\sxmlns(?::xlink)?=$/.test(source.slice(0, offset)) ? '""' : match,
    )
  }
  const text = source
    .replace(/\\\//g, '/')
    .replace(/\\(?:x([0-9a-f]{2})|u([0-9a-f]{4}))/gi, (_, x, u) =>
      String.fromCharCode(parseInt(x || u, 16)),
    )
    .replace(/&#(?:x([0-9a-f]+)|(\d+));/gi, (_, hex, dec) =>
      String.fromCharCode(hex ? parseInt(hex, 16) : Number(dec)),
    )
    .replace(/&colon;/gi, ':')
    .replace(/&sol;/gi, '/')
  if (/(?:https?|wss?|ftp):\s*\/|(?:^|[\s"'`(=,])\/\/[a-z\d_[]/im.test(text)) {
    throw new Error('External resource or URL literal in ' + name)
  }
}

// Reject unsupported files rather than silently dropping them from the app.
export function inspectBundle(dir) {
  const names = new Set()
  const refs = new Set(['index.html'])
  for (const item of readdirSync(dir, { withFileTypes: true })) {
    const name = item.name
    if (!item.isFile() || (name !== 'index.html' && !allowed.test(name))) {
      throw new Error('Unsupported player asset: ' + name)
    }
    const data = readFileSync(join(dir, name))
    if (!data.length) throw new Error('Empty asset: ' + name)
    names.add(name)
    if (!textFile.test(name)) continue
    const source = data.toString('utf8')
    checkExternal(name, source)
    const links = name.endsWith('.js')
      ? /(?:\bfrom\s*|\bimport\s*\(?\s*)["']((?:\.?\/)[^"']+)["']/g
      : /(?:\b(?:src|href)\s*=|url\(|@import\s+)\s*["']?([^"'\s)>]+)/gi
    for (const [, url] of source.matchAll(links)) {
      if (url.startsWith('#') || url.startsWith('data:')) continue
      refs.add(url.split(/[?#]/, 1)[0].replace(/^\.?\//, ''))
    }
  }
  for (const ref of refs) {
    if (!names.has(ref)) throw new Error('Missing local asset: ' + ref)
  }
  if (![...refs].some((x) => x.endsWith('.js')))
    throw new Error('Missing player script in index.html')
  return [...names].sort()
}

export function pack(dir, dest) {
  const files = inspectBundle(dir)
  const parent = dirname(dest)
  mkdirSync(parent, { recursive: true })
  const next = mkdtempSync(join(parent, '.player-'))
  try {
    for (const name of files) copyFileSync(join(dir, name), join(next, name))
    if (existsSync(dest)) rmSync(dest, { recursive: true })
    renameSync(next, dest)
    return files
  } finally {
    rmSync(next, { recursive: true, force: true })
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const dir = fileURLToPath(new URL('../dist', import.meta.url))
  const dest = fileURLToPath(new URL('../../host_app/assets/player_web', import.meta.url))
  console.log('Offline player assets:', pack(dir, dest).join(', '))
}
