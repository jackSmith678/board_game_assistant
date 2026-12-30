import { readSeat, timing, type Identity } from './lobby.ts'

const storeKey = 'tongzhuo.lobby.v1'
type Area = 'localStorage' | 'sessionStorage'

// A host serves one room at a time. Its address and port scope the browser record.
export function seatStore(browser: Pick<Window, Area>) {
  function read(area: Area) {
    try {
      return readSeat(browser[area].getItem(storeKey))
    } catch {
      return null
    }
  }

  function load(roomId?: string) {
    for (const area of ['localStorage', 'sessionStorage'] as const) {
      const saved = read(area)
      if (saved && (roomId === undefined || saved.roomId === roomId)) return saved
    }
    return null
  }

  function clear(area: Area) {
    try {
      browser[area].removeItem(storeKey)
    } catch {
      // Storage may be disabled even when the page is already connected.
    }
  }

  function save({ roomId, playerId, roomCode, sessionToken, timing: policy }: Identity) {
    const value = JSON.stringify({
      roomId,
      playerId,
      roomCode,
      sessionToken,
      timing: policy && timing(policy),
    })
    try {
      browser.localStorage.setItem(storeKey, value)
      clear('sessionStorage') // Retire the old tab-only record after migration.
      return 'browser'
    } catch {
      try {
        browser.sessionStorage.setItem(storeKey, value)
        return 'tab'
      } catch {
        return 'memory'
      }
    }
  }

  function remove(seat: Identity, code?: string) {
    // A replaced tab may finish after its successor already saved a seat.
    if (code !== 'SESSION_REPLACED' && read('localStorage')?.sessionToken === seat.sessionToken)
      clear('localStorage')
    if (read('sessionStorage')?.sessionToken === seat.sessionToken) clear('sessionStorage')
  }

  return { load, save, remove }
}
