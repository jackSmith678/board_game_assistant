import assert from 'node:assert/strict'
import test from 'node:test'
import { replyMatches } from '../src/probe.ts'

test('only a reply for the outstanding sequence succeeds', () => {
  assert.equal(replyMatches('{"type":"probe","seq":3}', 3), true)
  for (const value of ['{"type":"probe","seq":2}', '{}', 'null', 'bad json', '{"type":"probe","seq":"3"}']) {
    assert.equal(replyMatches(value, 3), false)
  }
})
