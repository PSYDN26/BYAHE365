// Local board with editing. Listens on this computer only.
import { createServer } from 'node:http';
import { PmError } from './lib.mjs';

const MAX_BODY = 256 * 1024;

async function readJson(req) {
  if (!/^application\/json\b/.test(req.headers['content-type'] ?? '')) throw new PmError('Send JSON.');
  let body = '';
  for await (const chunk of req) {
    body += chunk;
    if (body.length > MAX_BODY) throw new PmError('That request is too large.');
  }
  try { return JSON.parse(body || '{}'); } catch { throw new PmError('That is not valid JSON.'); }
}

export function createBoardServer(pm) {
  return createServer(async (req, res) => {
    const send = (status, body, type = 'application/json') => {
      res.writeHead(status, { 'content-type': `${type}; charset=utf-8`, 'cache-control': 'no-store', 'x-frame-options': 'DENY' });
      res.end(type === 'application/json' ? JSON.stringify(body) : body);
    };
    try {
      // Refuse other sites that reach this port through the user's browser.
      const host = req.headers.host ?? '';
      const origin = req.headers.origin;
      if (!/^(localhost|127\.0\.0\.1)(:\d+)?$/.test(host) || (origin && origin !== `http://${host}`)) return send(403, { error: 'Refused.' });

      const { pathname } = new URL(req.url, 'http://localhost');
      const [, id, action] = pathname.match(/^\/api\/tickets(?:\/([^/]+))?(?:\/(move))?$/) ?? [];
      const isTickets = pathname.startsWith('/api/tickets');
      if (req.method === 'GET' && pathname === '/') return send(200, pm.renderBoard({ live: true }), 'text/html');
      if (req.method === 'GET' && pathname === '/api/data') return send(200, pm.snapshot({ live: true }));
      if (isTickets && req.method === 'POST' && !id) return send(201, pm.addTicket(await readJson(req)));
      if (isTickets && req.method === 'POST' && action) {
        const { phase, harness, note } = await readJson(req);
        return send(200, pm.moveTicket(id, phase, harness, note));
      }
      if (isTickets && req.method === 'PATCH' && id && !action) return send(200, pm.updateTicket(id, await readJson(req)));
      if (isTickets && req.method === 'DELETE' && id && !action) { await readJson(req); return send(200, pm.deleteTicket(id)); }
      return send(404, { error: 'Not found.' });
    } catch (e) {
      if (!(e instanceof PmError)) console.error(e);
      return send(e instanceof PmError ? 400 : 500, { error: e instanceof PmError ? e.message : 'Something went wrong. See the terminal.' });
    }
  });
}
