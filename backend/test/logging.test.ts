/**
 * Privacy condition b8 (BE-01 acceptance): logs must not contain request body
 * fields, phone, email, OTP or child nickname, whatever the request does and
 * even when route code logs carelessly.
 */
import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import type { FastifyInstance } from 'fastify';
import type { Logger } from 'pino';
import { ALLOWED_LOG_FIELDS, LOG_EVENTS, REDACTED_MESSAGE, createLogger, registerRouteTemplate } from '../src/logger.js';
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
      (request.log as unknown as Logger).setBindings({ nickname: b.nickname, phone: b.phone, email: b.email, otp: b.otp });
      request.log.info({ body: b, phone: b.phone, email: b.email, otp: b.otp, nickname: b.nickname }, 'careless');
      request.log.info(`phone=${b.phone} otp=${b.otp}`);
      request.log.warn('nickname %s', b.nickname);
      request.log.info({ reqId: b.nickname, route: b.email, ip: b.phone }, LOG_EVENTS.requestCompleted);
      request.log.error(new Error(`failed for ${b.email}`));
      request.log.error({ err: new Error(`otp ${b.otp}`), nested: { phone: b.phone } }, LOG_EVENTS.requestFailed);
      return { ok: true };
    },
  );

  // Forgetting `return reply` makes Fastify warn with FST_ERR_REP_ALREADY_SENT,
  // whose message contains the raw URL including the query string.
  app.get(
    '/v1/test/twice',
    {
      schema: {
        querystring: {
          type: 'object',
          additionalProperties: false,
          properties: { phone: { type: 'string' }, nickname: { type: 'string' } },
        },
        response: { 200: okResponse, ...standardErrorResponses },
      },
    },
    async (_request, reply) => {
      await reply.send({ ok: true });
      await reply.send({ ok: true });
    },
  );

  app.post<{ Body: { phone: string; email: string; otp: string; nickname: string; note: string } }>(
    '/v1/test/boom',
    { schema: { querystring: emptyQuery, body: bodySchema, response: { 200: okResponse, ...standardErrorResponses } } },
    (request) => {
      const err = new Error(`could not process ${request.body.email} ${request.body.phone}`);
      (err as Error & { code: string }).code = 'ERR_INVALID_STATE';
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
      // reply sent twice: Fastify's own warning carries the raw URL
      await app.inject({
        method: 'GET',
        url: `/v1/test/twice?phone=${encodeURIComponent(SENTINELS.phone)}&nickname=${encodeURIComponent(SENTINELS.nicknameArabic)}`,
      }),
      // body on DELETE is rejected before parsing
      await app.inject({ method: 'DELETE', url: '/v1/health', payload: sentinelBody() }),
    ];

    assert.deepEqual(
      responses.map((r) => r.statusCode),
      [200, 400, 400, 413, 415, 500, 400, 404, 200, 200, 400],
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
        msg === REDACTED_MESSAGE || Object.values(LOG_EVENTS).includes(msg as never),
        `unexpected message ${String(msg)}`,
      );
    }
  });

  it('logs one request_completed line per request with the route template, never the raw URL', () => {
    const completed = logs.records().filter((r) => r['msg'] === LOG_EVENTS.requestCompleted && typeof r['statusCode'] === 'number');
    assert.equal(completed.length, 11);
    const routes = new Set(completed.map((r) => r['route']));
    assert.deepEqual(
      [...routes].sort(),
      ['/v1/health', '/v1/test/boom', '/v1/test/careless', '/v1/test/twice', 'unmatched'].sort(),
    );
  });

  it('request.log.setBindings does not leak into request_completed (review j1)', () => {
    const careless = logs
      .records()
      .filter((r) => r['route'] === '/v1/test/careless' && r['msg'] === LOG_EVENTS.requestCompleted && typeof r['statusCode'] === 'number');
    assert.ok(careless.length > 0);
    for (const record of careless) {
      assert.deepEqual(
        Object.keys(record).filter((k) => !BASE_KEYS.has(k)).sort(),
        ['ip', 'method', 'reqId', 'responseTimeMs', 'route', 'statusCode'],
      );
    }
  });

  it('logs the double-send warning without its message (review c1)', () => {
    const warning = logs.records().find((r) => r['errorCode'] === 'FST_ERR_REP_ALREADY_SENT');
    assert.ok(warning, 'expected the Fastify double-send warning to be logged');
    assert.equal(warning['msg'], REDACTED_MESSAGE);
    assert.equal(warning['level'], 'warn');
  });

  it('logs server errors by type and code only', () => {
    const failed = logs.records().filter((r) => r['msg'] === LOG_EVENTS.requestFailed && r['errorCode'] === 'ERR_INVALID_STATE');
    assert.equal(failed.length, 1);
    assert.equal(failed[0]?.['errorType'], 'Error');
  });
});

describe('logger allowlist (unit)', () => {
  it('never promotes err.message into msg when no message is given (review c1)', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    log.error({ err: new Error(`nickname=${SENTINELS.nicknameLatin} phone=${SENTINELS.phone}`) });
    log.error({ err: { message: `otp ${SENTINELS.otp} email ${SENTINELS.email}` } });
    log.warn({ err: Object.assign(new Error(SENTINELS.email), { code: 'ERR_INVALID_ARG_TYPE' }) });
    log.info({ msg: `phone ${SENTINELS.phone}` });
    log.info({ message: SENTINELS.nicknameArabic, error: new Error(SENTINELS.bodyField) });
    log.info({});
    log.info(undefined);
    log.info(42);
    assertNoSentinels(stream.text);
    const records = stream.records();
    assert.equal(records.length, 8);
    for (const record of records) {
      assert.equal(record['msg'], REDACTED_MESSAGE);
      assert.ok(!('err' in record));
    }
    assert.equal(records[0]?.['errorType'], 'Error');
    assert.equal(records[2]?.['errorCode'], 'ERR_INVALID_ARG_TYPE');
  });

  it('applies a per-key value check to every allowlisted field', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    log.info(
      {
        reqId: SENTINELS.otp,
        ip: SENTINELS.phoneLocal,
        route: `/v1/children/${SENTINELS.phoneLocal}`,
        method: SENTINELS.nicknameLatin,
        host: SENTINELS.email,
        appEnv: SENTINELS.nicknameLatin,
        statusCode: Number(SENTINELS.otp),
        port: Number(SENTINELS.otp),
        errorCode: SENTINELS.nicknameLatin.toUpperCase(),
      },
      LOG_EVENTS.requestCompleted,
    );
    registerRouteTemplate('/v1/children/:childId');
    log.info(
      { reqId: '0b9f1c2e-3d4a-4b5c-8d6e-7f8091a2b3c4', ip: '::1', route: '/v1/children/:childId', method: 'GET', statusCode: 200 },
      LOG_EVENTS.requestCompleted,
    );
    assertNoSentinels(stream.text);
    const [bad, good] = stream.records();
    for (const key of ['reqId', 'ip', 'route', 'method', 'appEnv', 'statusCode', 'errorCode']) {
      assert.equal(bad?.[key], '[redacted]', key);
    }
    // host and port are not allowlisted at all.
    assert.ok(!('host' in (bad ?? {})) && !('port' in (bad ?? {})));
    assert.equal(good?.['ip'], '::1');
    assert.equal(good['route'], '/v1/children/:childId');
    assert.equal(good['statusCode'], 200);
  });

  it('accepts only registered route templates, closed error types and strict error codes (review t1)', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    const cases: Record<string, unknown>[] = [
      { route: '/v1/children/sara' },
      { route: '/v1/sara' },
      { errorType: 'Sara' },
      { errorCode: 'A9647701234567' },
      { errorCode: 'ERR_9647701234567' },
      { errorCode: 'SARA' },
      { errorCode: 'ESARA' },
      { errorCode: 'ERR_SARA' },
      { errorCode: 'FST_ERR_SARA' },
      { errorCode: '96477' },
      { errorCode: '23505' },
    ];
    for (const fields of cases) log.info(fields, LOG_EVENTS.requestCompleted);
    for (const [i, record] of stream.records().entries()) {
      const key = Object.keys(cases[i] ?? {})[0] ?? '';
      assert.equal(record[key], '[redacted]', JSON.stringify(cases[i]));
    }
    assert.ok(!/sara|9647701234567/i.test(stream.text));

    const ok = new MemoryLogStream();
    const okLog = createLogger('info', ok);
    for (const errorCode of ['ENOENT', 'ECONNREFUSED', 'ERR_INVALID_ARG_TYPE', 'FST_ERR_REP_ALREADY_SENT', 'FST_ERR_CTP_BODY_TOO_LARGE', 'OTHER']) {
      okLog.info({ errorCode }, LOG_EVENTS.requestFailed);
    }
    assert.ok(ok.records().every((r) => r['errorCode'] !== '[redacted]'));
  });

  it('reports unknown error codes on errors as OTHER (review t10)', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    for (const code of ['ERR_SARA', '96477', '23505', 'FST_ERR_SARA', 12345]) {
      log.error(Object.assign(new Error('x'), { code }));
    }
    log.error(Object.assign(new Error('x'), { code: 'FST_ERR_REP_ALREADY_SENT' }));
    const codes = stream.records().map((r) => r['errorCode']);
    assert.deepEqual(codes, ['OTHER', 'OTHER', 'OTHER', 'OTHER', 'OTHER', 'FST_ERR_REP_ALREADY_SENT']);
    assert.ok(!/SARA|96477|23505|12345/.test(stream.text));
  });

  it('reports custom error names as OtherError', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    class SaraError extends Error {
      override name = 'Sara';
    }
    log.error(new SaraError('x'));
    assert.equal(stream.records()[0]?.['errorType'], 'OtherError');
    assert.ok(!stream.text.includes('Sara'));
  });

  it('filters setBindings on root and child loggers (review j1)', () => {
    const stream = new MemoryLogStream();
    const root = createLogger('info', stream);
    const child = root.child({});
    const grandchild = child.child({});
    for (const log of [root, child, grandchild]) {
      log.setBindings({ nickname: SENTINELS.nicknameLatin, phone: SENTINELS.phone, reqId: SENTINELS.otp });
      log.info(LOG_EVENTS.requestCompleted);
    }
    assertNoSentinels(stream.text);
    assert.equal(stream.records().length, 3);
  });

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
      { route: '/v1/health' },
      { msgPrefix: `${SENTINELS.phone} `, formatters: { log: (o: object) => o } },
    );
    log.info({ email: SENTINELS.email }, LOG_EVENTS.requestCompleted);
    assertNoSentinels(stream.text);
  });

  it('filters child bindings too', () => {
    const stream = new MemoryLogStream();
    const reqId = '0b9f1c2e-3d4a-4b5c-8d6e-7f8091a2b3c4';
    const log = createLogger('info', stream).child({ reqId, phone: SENTINELS.phone });
    log.info(LOG_EVENTS.requestCompleted);
    assertNoSentinels(stream.text);
    assert.equal(stream.records()[0]?.['reqId'], reqId);
  });

  it('drops error messages and stacks, keeps type and code', () => {
    const stream = new MemoryLogStream();
    const log = createLogger('info', stream);
    const err = Object.assign(new TypeError(`bad ${SENTINELS.phone}`), { code: 'ERR_OUT_OF_RANGE' });
    log.error(err);
    log.error(err, `while handling ${SENTINELS.email}`);
    assertNoSentinels(stream.text);
    for (const record of stream.records()) {
      assert.equal(record['errorType'], 'TypeError');
      assert.equal(record['errorCode'], 'ERR_OUT_OF_RANGE');
    }
    const [withoutMessage, withMessage] = stream.records();
    assert.equal(withoutMessage?.['msg'], REDACTED_MESSAGE);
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
