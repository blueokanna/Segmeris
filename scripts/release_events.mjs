import { createHmac, timingSafeEqual } from 'node:crypto'
import { createServer } from 'node:http'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

// One process behind a TLS reverse proxy. No GitHub token or media API access.
export function releaseEvents(secret) {
  if (!secret || Buffer.byteLength(secret) < 32) {
    throw new Error('SEGMERIS_WEBHOOK_SECRET must contain at least 32 bytes')
  }
  const listeners = new Set()
  const recent = new Set()
  let latest = null
  function send(response, frame) {
    if (!response.write(frame)) response.destroy()
  }
  const heartbeat = setInterval(() => {
    for (const response of listeners) send(response, ': heartbeat\n\n')
  }, 20_000).unref()

  const server = createServer({ requestTimeout: 15_000, headersTimeout: 10_000 }, async (req, res) => {
    const end = status => res.writeHead(status).end()
    if (req.method === 'GET' && req.url === '/events') {
      if (listeners.size >= 10_000) return end(503)
      res.writeHead(200, {
        'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store, no-transform',
        'X-Accel-Buffering': 'no', 'Access-Control-Allow-Origin': '*',
      })
      listeners.add(res)
      res.on('close', () => listeners.delete(res))
      send(res, ': connected\n\n')
      if (latest && Date.now() - latest.time < 120_000) send(res, latest.frame)
      return
    }
    if (req.method !== 'POST' || req.url !== '/github') return end(404)
    const signature = req.headers['x-hub-signature-256'] ?? ''
    if (!/^sha256=[a-f0-9]{64}$/.test(signature)) return end(401)
    const hmac = createHmac('sha256', secret)
    const chunks = []
    let length = 0
    try {
      for await (const chunk of req) {
        length += chunk.length
        if (length > 1024 * 1024) return end(413)
        hmac.update(chunk)
        chunks.push(chunk)
      }
      if (!timingSafeEqual(hmac.digest(), Buffer.from(signature.slice(7), 'hex'))) return end(401)
      const event = req.headers['x-github-event']
      if (event === 'ping') return end(200)
      const payload = JSON.parse(Buffer.concat(chunks).toString('utf8'))
      const release = payload?.release
      if (event !== 'release' || payload?.repository?.full_name !== 'blueokanna/Segmeris' ||
          !['published', 'released'].includes(payload.action) ||
          release?.draft !== false || release.prerelease !== false ||
          !Number.isSafeInteger(release.id) || release.id <= 0 || recent.has(release.id)) return end(204)
      recent.add(release.id)
      if (recent.size > 256) recent.delete(recent.values().next().value)
      latest = { time: Date.now(), frame: `data: ${release.id}\n\n` }
      for (const response of listeners) send(response, latest.frame)
      end(202)
    } catch {
      if (!res.headersSent && !res.destroyed) end(400)
    }
  })
  server.on('close', () => clearInterval(heartbeat))
  return server
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  releaseEvents(process.env.SEGMERIS_WEBHOOK_SECRET).listen(Number(process.env.PORT || 8787), '127.0.0.1')
}
