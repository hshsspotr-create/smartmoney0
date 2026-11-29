import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import type { FastifyInstance } from 'fastify';
import { registeredRoutes } from '../src/app.js';
import { routeSchemaProblems } from '../src/route-policy.js';
import { emptyQuerystringSchema, standardErrorResponses } from '../src/schemas/common.js';
import { buildTestApp } from './helpers.js';

const okResponse = { type: 'object', additionalProperties: false, properties: { ok: { type: 'boolean' } } } as const;

describe('GET /v1/health', () => {
  it('returns {status: "ok"} with no-store and nosniff headers and no cookies', async () => {
    const { app } = buildTestApp();
    const res = await app.inject({ method: 'GET', url: '/v1/health' });
    assert.equal(res.statusCode, 200);
    assert.deepEqual(res.json(), { status: 'ok' });
    assert.match(String(res.headers['content-type']), /^application\/json/);
    assert.equal(res.headers['cache-control'], 'no-store');
    assert.equal(res.headers['x-content-type-options'], 'nosniff');
    assert.equal(res.headers['set-cookie'], undefined);
    assert.equal(res.headers['x-powered-by'], undefined);
    await app.close();
  });

  it('rejects undeclared query parameters', async () => {
    const { app } = buildTestApp();
    const res = await app.inject({ method: 'GET', url: '/v1/health?x=1' });
    assert.equal(res.statusCode, 400);
    assert.deepEqual(res.json(), { error: { code: 'validation_failed' } });
    await app.close();
  });

  it('does not accept other methods', async () => {
    const { app } = buildTestApp();
    const res = await app.inject({ method: 'POST', url: '/v1/health', payload: {} });
    assert.equal(res.statusCode, 404);
    assert.deepEqual(res.json(), { error: { code: 'not_found' } });
    await app.close();
  });
});

describe('request validation and limits', () => {
  const register = (app: FastifyInstance): void => {
    app.post(
      '/v1/test/strict',
      {
        schema: {
          querystring: emptyQuerystringSchema,
          body: {
            type: 'object',
            additionalProperties: false,
            required: ['count'],
            properties: { count: { type: 'integer', minimum: 0, maximum: 10 } },
          },
          response: { 200: okResponse, ...standardErrorResponses },
        },
      },
      () => ({ ok: true }),
    );
  };

  it('accepts a valid body', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register });
    const res = await app.inject({ method: 'POST', url: '/v1/test/strict', payload: { count: 3 } });
    assert.equal(res.statusCode, 200);
    await app.close();
  });

  it('rejects unknown fields instead of stripping them', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register });
    const res = await app.inject({ method: 'POST', url: '/v1/test/strict', payload: { count: 3, readAloud: true } });
    assert.equal(res.statusCode, 400);
    assert.deepEqual(res.json(), { error: { code: 'validation_failed' } });
    await app.close();
  });

  it('does not coerce types', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register });
    const res = await app.inject({ method: 'POST', url: '/v1/test/strict', payload: { count: '3' } });
    assert.equal(res.statusCode, 400);
    await app.close();
  });

  it('rejects malformed JSON and prototype pollution without echoing input', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register });
    for (const payload of ['{"count":', '{"count":1,"__proto__":{"x":1}}']) {
      const res = await app.inject({
        method: 'POST',
        url: '/v1/test/strict',
        headers: { 'content-type': 'application/json' },
        payload,
      });
      assert.equal(res.statusCode, 400);
      assert.deepEqual(res.json(), { error: { code: 'bad_request' } });
    }
    await app.close();
  });

  it('rejects bodies over the configured limit with 413', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register }, { BODY_LIMIT_BYTES: '1024' });
    const res = await app.inject({
      method: 'POST',
      url: '/v1/test/strict',
      headers: { 'content-type': 'application/json' },
      payload: JSON.stringify({ count: 1, pad: 'x'.repeat(2048) }),
    });
    assert.equal(res.statusCode, 413);
    assert.deepEqual(res.json(), { error: { code: 'payload_too_large' } });
    await app.close();
  });

  it('accepts JSON only (415 otherwise)', async () => {
    const { app } = buildTestApp({ registerExtraRoutes: register });
    const res = await app.inject({
      method: 'POST',
      url: '/v1/test/strict',
      headers: { 'content-type': 'text/plain' },
      payload: 'count=1',
    });
    assert.equal(res.statusCode, 415);
    assert.deepEqual(res.json(), { error: { code: 'unsupported_media_type' } });
    await app.close();
  });

  it('hides internal error details', async () => {
    const { app } = buildTestApp({
      registerExtraRoutes: (a) => {
        a.get(
          '/v1/test/fail',
          { schema: { querystring: emptyQuerystringSchema, response: { 200: okResponse, ...standardErrorResponses } } },
          () => {
            throw new Error('db error test-only-not-a-secret');
          },
        );
      },
    });
    const res = await app.inject({ method: 'GET', url: '/v1/test/fail' });
    assert.equal(res.statusCode, 500);
    assert.deepEqual(res.json(), { error: { code: 'internal_error' } });
    assert.ok(!res.body.includes('test-only-not-a-secret'));
    await app.close();
  });
});

describe('server timeouts and limits come from config', () => {
  it('applies timeouts to the underlying HTTP server', async () => {
    const { app } = buildTestApp({}, { REQUEST_TIMEOUT_MS: '7000', KEEP_ALIVE_TIMEOUT_MS: '4000', CONNECTION_TIMEOUT_MS: '6000' });
    await app.ready();
    assert.equal(app.server.requestTimeout, 7000);
    assert.equal(app.server.keepAliveTimeout, 4000);
    assert.equal(app.server.timeout, 6000);
    assert.equal(app.initialConfig.bodyLimit, 16384);
    await app.close();
  });
});

describe('schema policy: every route must be fully described', () => {
  it('the built-in routes comply', async () => {
    const { app } = buildTestApp();
    await app.ready();
    const routes = registeredRoutes(app);
    assert.ok(routes.some((r) => r.method === 'GET' && r.url === '/v1/health'));
    for (const route of routes) {
      assert.deepEqual(routeSchemaProblems(route), []);
    }
    await app.close();
  });

  const cases: { name: string; register: (app: FastifyInstance) => void }[] = [
    { name: 'no schema', register: (a) => a.get('/v1/x', () => ({ ok: true })) },
    {
      name: 'no response schema',
      register: (a) => a.get('/v1/x', { schema: { querystring: emptyQuerystringSchema } }, () => ({ ok: true })),
    },
    {
      name: 'no 4xx/5xx schema',
      register: (a) =>
        a.get('/v1/x', { schema: { querystring: emptyQuerystringSchema, response: { 200: okResponse } } }, () => ({ ok: true })),
    },
    {
      name: 'no querystring schema',
      register: (a) => a.get('/v1/x', { schema: { response: { 200: okResponse, ...standardErrorResponses } } }, () => ({ ok: true })),
    },
    {
      name: 'POST without body schema',
      register: (a) =>
        a.post('/v1/x', { schema: { querystring: emptyQuerystringSchema, response: { 200: okResponse, ...standardErrorResponses } } }, () => ({ ok: true })),
    },
    {
      name: 'open body schema',
      register: (a) =>
        a.post(
          '/v1/x',
          {
            schema: {
              querystring: emptyQuerystringSchema,
              body: { type: 'object', properties: {} },
              response: { 200: okResponse, ...standardErrorResponses },
            },
          },
          () => ({ ok: true }),
        ),
    },
    {
      name: 'path param without params schema',
      register: (a) =>
        a.get('/v1/x/:id', { schema: { querystring: emptyQuerystringSchema, response: { 200: okResponse, ...standardErrorResponses } } }, () => ({ ok: true })),
    },
  ];

  for (const c of cases) {
    it(`refuses to start with a route that has ${c.name}`, () => {
      // Registration throws synchronously, so the app can never be built.
      assert.throws(() => buildTestApp({ registerExtraRoutes: c.register }), /violates schema policy/);
    });
  }
});
