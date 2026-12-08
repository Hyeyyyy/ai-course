import test from 'node:test';
import assert from 'node:assert/strict';
import worker from './worker.mjs';

const origin = 'https://med-helper-week15.sweet-slug-3831.chatgpt.site';
const request = (overrides = {}) => new Request(`${origin}/api/gemma`, {
  method: 'POST',
  headers: { Origin: origin, 'Content-Type': 'application/json' },
  body: JSON.stringify({ model: 'gemma4', messages: [{ role: 'user', content: 'test' }] }),
  ...overrides,
});

test('rejects foreign origins, malformed bodies and oversized photos', async () => {
  assert.equal((await worker.fetch(request({ headers: { Origin: 'https://other.example' } }), {})).status, 403);
  assert.equal((await worker.fetch(request({ body: '{' }), {})).status, 400);
  assert.equal((await worker.fetch(request({ body: JSON.stringify({ model: 'other', messages: [] }) }), {})).status, 400);
  assert.equal((await worker.fetch(request({ body: 'x'.repeat(8 * 1024 * 1024 + 1) }), {})).status, 413);
});

test('forwards only the fixed model endpoint and returns an uncached response', async () => {
  const original = globalThis.fetch;
  try {
    globalThis.fetch = async (url, options) => {
      assert.equal(url, 'https://krchoi.com/gemma4/v1/chat/completions');
      assert.equal(JSON.parse(options.body).model, 'gemma4');
      return Response.json({ choices: [{ message: { content: 'ok' } }] });
    };
    const response = await worker.fetch(request(), {});
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
    assert.equal((await response.json()).choices[0].message.content, 'ok');
  } finally {
    globalThis.fetch = original;
  }
});

test('serves static assets and does not proxy arbitrary URLs', async () => {
  const response = await worker.fetch(new Request(`${origin}/index.html`), {
    ASSETS: { fetch: async () => new Response('Flutter app') },
  });
  assert.equal(await response.text(), 'Flutter app');
  assert.equal((await worker.fetch(new Request(`${origin}/api/other`), {})).status, 404);
});
