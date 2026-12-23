import { isAbsolute, relative, sep } from 'node:path'

export function checkModule(root, id) {
  if (id.startsWith('\0')) return // Rollup virtual helper.
  const path = relative(root, id.split('?')[0])
  if (path === '..' || path.startsWith('..' + sep) || isAbsolute(path)) {
    throw new Error('Module outside player_web: ' + id)
  }
}
