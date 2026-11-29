/**
 * Privacy condition b8 (BE-01 acceptance): logs must not contain request body
 * fields, phone, email, OTP or child nickname, whatever the request does and
 * even when route code logs carelessly.
 */
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import type { FastifyInstance } from 'fastify';
import { ALLOWED_LOG_FIELDS, LOG_EVENTS, REDACTED_MESSAGE, createLogger } from '../src/logger.js';
import { standardErrorResponses } from '../src/schemas/common.js';
import { MemoryLogStream, buildTestApp, testConfig } from './helpers.js';

const SENTINELS = {
  phone: '+9647712345678',
  phoneLocal: '07712345678',
  email: 'parent.sentinel@example.com',
  otp: '493817',
  nicknameArabic: 'نجمة',
  nicknameLatin: 'StarSentinelNick',
  bodyField: 'bodyFieldSentinelValue',
} as const;

const FORBIDDEN_KEYS = ['body', 'phone', 'email', 'otp', 'nickname', 'headers', 'query', 'url', 'req', 'res', 'err', 'stack', 'message'];
const BASE_KEYS = new Set(['level', 'time', 'msg']);

/** Deliberately careless test routes, to prove the logger protects us anyway. */
function registerCarelessRoutes(app: FastifyInstance): void {
  const bodySchema = {
    type: 'object',
    additionalProperties: false,
    required: ['phone', 'email', 'otp', 'nickname', 'note'],
    properties: {
      phone: { type: 'string' },
      email: { type: 'string' },
      otp: { type: 'string' },
      nickname: { type: 'string' },
      note: { type: 'string' },
    },
  } as const;
  const emptyQuery = { type: 'object', additionalProperties: false, properties: {} } as const;
  const okResponse = { type: 'object', additionalProperties: false, properties: { ok: { type: 'boolean' } } } as const;

  app.post<{ Body: { phone: string; email: string; otp: string; nickname: string; note: string } }>(
    '/v1/test/careless',
    { schema: { querystring: emptyQuery, body: bodySchema, response: { 200: okResponse, ...standardErrorResponses } } },
    (request) => {
      const b = request.body;
      request.log.info({ body: b, phone: b.phone, email: b.email, otp: b.otp, nickname: b.nickname }, 'careless');
      request.log.info(`phone=${b.phone} otp=${b.otp}`);
      request.log.warn('nickname %s', b.nickname);
      request.log.info({ reqId: b.nickname, route: b.email, ip: b.phone }, LOG_EVENTS.requestCompleted);
      request.log.error(new Error(`failed for ${b.email}`));
      request.log.error({ err: new Error(`otp ${b.otp}`), nested: { phone: b.phone } }, LOG_EVENTS.requestFailed);
      return { ok: true };
    },
  );

  app.post<{ Body: { phone: string; email: string; otp: string; nickname: string; note: string } }>(
    '/v1/test/boom',
    { schema: { querystring: emptyQuery, body: bodySchema, response: { 200: okResponse, ...standardErrorResponses } } },
    (request) => {
      const err = new Error(`could not process ${request.body.email} ${request.body.phone}`);
      (err as Error & { code: string }).code = 'E_TEST_BOOM';
      throw err;
    },
  );
}

function sentinelBody(extra: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    phone: SENTINELS.phone,
    email: SENTINELS.email,
    otp: SENTINELS.otp,
    nickname: SENTINELS.nicknameArabic,
    note: SENTINELS.bodyField,
    ...extra,
  };
}

function assertNoSentinels(text: string): void {
  // reqId is a random UUID; strip it so a 6-digit OTP cannot match by chance.
  const scrubbed = text.replace(/"reqId":"[0-9a-f-]{36}"/g, '"reqId":"<uuid>"');
  for (const [name, value] of Object.entries(SENTINELS)) {
    assert.ok(!scrubbed.includes(value), `log output contains ${name}`);
  }
}

describe('logs contain no personal or child data (b8)', () => {
  let app: FastifyInstance;
  let logs: MemoryLogStream;

  before(async () => {
    ({ app, logs } = buildTestApp({ registerExtraRoutes: registerCarelessRoutes }));
    await app.ready();

    const headers = {
      'x-phone': SENTINELS.phone,
      'user-agent': `agent ${SENTINELS.email}`,
      authorization: `Bearer ${SENTINELS.otp}`,
      cookie: `nick=${SENTINELS.nicknameLatin}`,
    };

    const responses = [
      // valid request through careless route code
      await app.inject({ method: 'POST', url: '/v1/test/careless', headers, payload: sentinelBody() }),
      // unknown field rejected by schema
      await app.inject({ method: 'POST', url: '/v1/test/careless', payload: sentinelBody({ extra: SENTINELS.nicknameLatin }) }),
      // malformed JSON echoing data
      await app.inject({
        method: 'POST',
        url: '/v1/test/careless',
        headers: { 'content-type': 'application/json' },
        payload: `{"phone":"${SENTINELS.phone}","email":"${SENTINELS.email}",`,
      }),
      // oversized body
      await app.inject({
        method: 'POST',
        url: '/v1/test/careless',
        payload: sentinelBody({ note: SENTINELS.bodyField.repeat(2000) }),
      }),
      // wrong content type
      await app.inject({
        method: 'POST',
        url: '/v1/test/careless',
        headers: { 'content-type': 'text/plain' },
        payload: `${SENTINELS.phone} ${SENTINELS.otp}`,
      }),
      // handler throws with data in the error message
      await app.inject({ method: 'POST', url: '/v1/test/boom', payload: sentinelBody() }),
      // undeclared query string
      await app.inject({ method: 'GET', url: `/v1/health?phone=${encodeURIComponent(SENTINELS.phone)}&otp=${SENTINELS.otp}`, headers }),
      // unknown route with data in path and query
      await app.inject({
        method: 'GET',
        url: `/v1/children/${encodeURIComponent(SENTINELS.nicknameArabic)}/${SENTINELS.phoneLocal}?email=${encodeURIComponent(SENTINELS.email)}`,
      }),
      // normal health check
      await app.inject({ method: 'GET', url: '/v1/health', headers }),
    ];

    assert.deepEqual(
      responses.map((r) => r.statusCode),
      [200, 400, 400, 413, 415, 500, 400, 404, 200],
    );
  });

  after(async () => {
    await app.close();
  });

  it('writes structured JSON lines', () => {
    assert.ok(logs.lines.length > 0);
    for (const record of logs.records()) {
      assert.equal(typeof record['level'], 'string');
      assert.equal(typeof record['time'], 'string');
    }
  });

  it('never contains phone, email, OTP, nickname or body values', () => {
    assertNoSentinels(logs.text);
  });

  it('only contains allowlisted keys with primitive values', () => {
    for (const record of logs.records()) {
      for (const [key, value] of Object.entries(record)) {
        assert.ok(BASE_KEYS.has(key) || ALLOWED_LOG_FIELDS.has(key), `unexpected log key "${key}"`);
        assert.ok(!FORBIDDEN_KEYS.includes(key), `forbidden log key "${key}"`);
        assert.ok(['string', 'number', 'boolean'].includes(typeof value), `non-primitive value for "${key}"`);
      }
    }
  });

  it('replaces non-allowlisted messages', () => {
    const messages = new Set(logs.records().map((r) => r['msg']));
    assert.ok(messages.has(REDACTED_MESSAGE));
    for (const msg of messages) {
      assert.ok(
        msg === undefined || msg === REDACTED_MESSAGE || Object.values(LOG_EVENTS).includes(msg as never),
        `unexpected message ${String(msg)}`,
      );
    }
  });

  it('logs one request_completed line per request with the route template, never the raw URL', () => {
    const completed = logs.records().filter((r) => r['msg'] === LOG_EVENTS.requestCompleted && typeof r['statusCode'] === 'number');
    assert.equal(completed.length, 9);
    const routes = new Set(completed.map((r) => r['route']));
    assert.deepEqual([...routes].sort(), ['/v1/health', '/v1/test/boom', '/v1/test/careless', 'unmatched'].sort());
  });

  it('logs server errors by type and code only', () => {
    const failed = logs.records().filter((r) => r['msg'] === LOG_EVENTS.requestFailed && r['errorCode'] === 'E_TEST_BOOM');
    assert.equal(failed.length, 1);
    assert.equal(failed[0]?.['errorType'], 'Error');
  });
});

describe('logger allowlist (unit)', () => {
  it('drops keys and nested objects outside the allowlist', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    log.info({ phone: SENTINELS.phone, nested: { email: SENTINELS.email }, statusCode: 200 }, LOG_EVENTS.requestCompleted);
    const [record] = stream.records();
    assert.deepEqual(Object.keys(record ?? {}).sort(), ['level', 'msg', 'statusCode', 'time']);
  });

  it('redacts allowlisted keys holding unsafe string values', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    log.info({ route: SENTINELS.email, method: SENTINELS.nicknameArabic }, LOG_EVENTS.requestCompleted);
    assertNoSentinels(stream.text);
  });

  it('ignores child options that could bypass the allowlist', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream).child(
      { reqId: 'abc' },
      { msgPrefix: `${SENTINELS.phone} `, formatters: { log: (o: object) => o } },
    );
    log.info({ email: SENTINELS.email }, LOG_EVENTS.requestCompleted);
    assertNoSentinels(stream.text);
  });

  it('filters child bindings too', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream).child({ reqId: 'abc', phone: SENTINELS.phone });
    log.info(LOG_EVENTS.requestCompleted);
    assertNoSentinels(stream.text);
    assert.equal(stream.records()[0]?.['reqId'], 'abc');
  });

  it('drops error messages and stacks, keeps type and code', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    const err = Object.assign(new TypeError(`bad ${SENTINELS.phone}`), { code: 'E_BAD' });
    log.error(err);
    log.error(err, `while handling ${SENTINELS.email}`);
    assertNoSentinels(stream.text);
    for (const record of stream.records()) {
      assert.equal(record['errorType'], 'TypeError');
      assert.equal(record['errorCode'], 'E_BAD');
    }
    const [withoutMessage, withMessage] = stream.records();
    assert.equal(withoutMessage?.['msg'], undefined);
    assert.equal(withMessage?.['msg'], REDACTED_MESSAGE);
  });
});

describe('secret values never reach the logs (secrets-policy 8.1 rule 4)', () => {
  it('drops secrets even when the whole config is logged by mistake', async () => {
    const { app, logs } = buildTestApp();
    await app.ready();
    const config = testConfig();
    app.log.info({ config, secrets: config.secrets, databaseUrl: config.secrets.databaseUrl }, LOG_EVENTS.serverStarted);
    app.log.info(config.secrets.databaseUrl);
    app.log.error(new Error(`connect failed ${config.secrets.databaseUrl}`));
    await app.inject({ method: 'GET', url: '/v1/health' });
    await app.close();
    assert.ok(logs.lines.length >= 4);
    assert.ok(!/test[-_]only[-_]not[-_]a[-_]secret/i.test(logs.text));
    assert.ok(!logs.text.includes('postgres://'));
  });
});
