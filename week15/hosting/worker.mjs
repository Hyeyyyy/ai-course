// Sites supplies static files from dist/client; only this fixed API is proxied.
const upstream = 'https://krchoi.com/gemma4/v1/chat/completions';
const maxBytes = 8 * 1024 * 1024;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== '/api/gemma') {
      return env.ASSETS ? env.ASSETS.fetch(request) : new Response('Not found', { status: 404 });
    }
    const error = (message, status) => Response.json({ error: message }, { status });
    if (request.method !== 'POST') return error('POST required', 405);
    if (request.headers.get('Origin') !== url.origin) return error('Same origin required', 403);
    if (!request.headers.get('Content-Type')?.startsWith('application/json')) {
      return error('JSON required', 415);
    }
    // Bound streaming reads as well as Content-Length before parsing any JSON.
    if (Number(request.headers.get('Content-Length')) > maxBytes) return error('Image too large', 413);
    const reader = request.body?.getReader();
    if (!reader) return error('Body required', 400);
    const chunks = [];
    let size = 0;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > maxBytes) {
        await reader.cancel();
        return error('Image too large', 413);
      }
      chunks.push(value);
    }
    let data;
    try {
      data = JSON.parse(await new Blob(chunks).text());
    } catch {
      return error('Invalid JSON', 400);
    }
    if (data.model !== 'gemma4' || !Array.isArray(data.messages) || data.messages.length !== 1) {
      return error('Invalid label request', 400);
    }
    try {
      const response = await fetch(upstream, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ model: 'gemma4', messages: data.messages }),
        signal: AbortSignal.timeout(120000),
      });
      return new Response(response.body, {
        status: response.status,
        headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
      });
    } catch {
      return error('Photo service unavailable', 502);
    }
  },
};
