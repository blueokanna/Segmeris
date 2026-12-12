import assert from 'node:assert/strict'
import { createHmac } from 'node:crypto'
import { once } from 'node:events'
import test from 'node:test'
import { releaseEvents } from '../release_events.mjs'

async function subscribe(url, t) {
  const stream = await fetch(`${url}/events`)
  assert.equal(stream.status, 200)
  assert.equal(stream.headers.get('content-type'), 'text/event-stream')
  const reader = stream.body.pipeThrough(new TextDecoderStream()).getReader()
  t.after(() => reader.cancel())
  let buffer = ''
  return async () => {
    while (!buffer.includes('\n\n')) {
      const chunk = await reader.read()
      assert.equal(chunk.done, false)
      buffer += chunk.value
    }
    const end = buffer.indexOf('\n\n')
    const frame = buffer.slice(0, end)
    buffer = buffer.slice(end + 2)
    return frame
  }
}

test('only a signed stable release of this repository wakes subscribers', { timeout: 5000 }, async t => {
  const secret = 'a'.repeat(32)
  const server = releaseEvents(secret).listen(0, '127.0.0.1')
  t.after(() => {
    server.close()
    server.closeAllConnections()
  })
  await once(server, 'listening')
  const url = `http://127.0.0.1:${server.address().port}`
  const next = await subscribe(url, t)
  assert.equal(await next(), ': connected')
  const publish = async (release, repo = 'blueokanna/Segmeris', key = secret) => {
    const body = JSON.stringify({ action: 'published', repository: {full_name: repo},
      release: { id: 42, draft: false, prerelease: false, ...release } })
    const signature = createHmac('sha256', key).update(body).digest('hex')
    return (await fetch(`${url}/github`, {method: 'POST', body, headers: {
      'X-GitHub-Event': 'release', 'X-Hub-Signature-256': `sha256=${signature}`,
    }})).status
  }
  assert.equal(await publish({}, undefined, 'wrong'), 401)
  assert.equal(await publish({}, 'another/repo'), 204)
  assert.equal(await publish({draft: true}), 204)
  assert.equal(await publish({prerelease: true}), 204)
  assert.equal(await publish({}), 202)
  assert.equal(await publish({}), 204)
  assert.equal(await next(), 'data: 42')
  const replay = await subscribe(url, t)
  assert.equal(await replay(), ': connected')
  assert.equal(await replay(), 'data: 42')
  assert.equal(await publish({id: 43}), 202)
  assert.equal(await next(), 'data: 43')
  assert.equal(await replay(), 'data: 43')
})
