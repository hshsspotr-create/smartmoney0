/**
 * Structured JSON logging with ALLOWLIST redaction (ADR-000 section 3, privacy
 * condition b8).
 *
 * Nothing reaches the log output unless it is explicitly allowed:
 *  - Only the keys in ALLOWED_LOG_FIELDS survive, and only with primitive
 *    values. Anything else (request bodies, headers, query strings, phone,
 *    email, OTP, nickname, nested objects...) is dropped.
 *  - Only messages from LOG_EVENTS (plus Fastify's own "Server listening at"
 *    line) are kept. Any other message, including interpolated strings and
 *    Error messages, is replaced by REDACTED_MESSAGE.
 *  - Fields are filtered BEFORE they reach pino, so pino never sees an `err`
 *    or `msg` key it could promote into the message. A missing message is
 *    always replaced by REDACTED_MESSAGE.
 *  - Every allowlisted key has its own value check (UUID, IP, closed list,
 *    route-template pattern...). A value that fails it becomes "[redacted]".
 *  - Errors are reduced to their type name and a machine code; error
 *    messages and stacks are never logged because they can echo input.
 *
 * Allowed fields follow docs/privacy/data-inventory.md (server logs: time,
 * path, status code, IP address). "route" is the route TEMPLATE
 * (e.g. /v1/children/:id), never the raw URL.
 */
import { isIP } from 'node:net';
import { constants as osConstants } from 'node:os';
import { errorCodes as fastifyErrorCodes } from 'fastify';
import { pino, type DestinationStream, type Logger, type LoggerOptions } from 'pino';
import type { LogLevel } from './config.js';

export const LOG_EVENTS = {
  serverStarted: 'server_started',
  serverStopping: 'server_stopping',
  serverStopped: 'server_stopped',
  requestCompleted: 'request_completed',
  requestFailed: 'request_failed',
  processCrashed: 'process_crashed',
} as const;

export type LogEvent = (typeof LOG_EVENTS)[keyof typeof LOG_EVENTS];

export const REDACTED_MESSAGE = 'redacted_message';
export const REDACTED_VALUE = '[redacted]';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HTTP_METHODS: ReadonlySet<string> = new Set(['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']);
const APP_ENV_VALUES: ReadonlySet<string> = new Set(['development', 'test', 'staging', 'production']);
const ERROR_TYPES: ReadonlySet<string> = new Set([
  'Error',
  'TypeError',
  'RangeError',
  'SyntaxError',
  'ReferenceError',
  'EvalError',
  'URIError',
  'AggregateError',
  'FastifyError',
  'ConfigError',
  'OtherError',
]);
// Error codes come from closed lists only: Node errno names, a fixed list of
// Node ERR_* codes, and Fastify's own FST_ERR_* codes. Any other code is
// logged as OTHER_CODE. PostgreSQL SQLSTATE codes are added with BE-02.
export const OTHER_CODE = 'OTHER';
const ERRNO_NAMES: readonly string[] = Object.keys(osConstants.errno);
const NODE_ERROR_CODES: readonly string[] = [
  'ERR_ASSERTION',
  'ERR_INVALID_ARG_TYPE',
  'ERR_INVALID_ARG_VALUE',
  'ERR_INVALID_STATE',
  'ERR_INVALID_URL',
  'ERR_MODULE_NOT_FOUND',
  'ERR_OUT_OF_RANGE',
  'ERR_STREAM_DESTROYED',
  'ERR_STREAM_PREMATURE_CLOSE',
  'ERR_STREAM_WRITE_AFTER_END',
  'ERR_SOCKET_CLOSED',
  'ERR_HTTP_HEADERS_SENT',
  'ERR_HTTP_REQUEST_TIMEOUT',
  'ERR_TLS_CERT_ALTNAME_INVALID',
  'ERR_UNHANDLED_REJECTION',
  'ERR_UNKNOWN_FILE_EXTENSION',
];
const KNOWN_ERROR_CODES: ReadonlySet<string> = new Set([
  ...ERRNO_NAMES,
  ...NODE_ERROR_CODES,
  ...Object.keys(fastifyErrorCodes).filter((c) => c.startsWith('FST_ERR_')),
  OTHER_CODE,
]);

function isErrorCode(v: unknown): boolean {
  return typeof v === 'string' && KNOWN_ERROR_CODES.has(v);
}

const FASTIFY_LISTENING = /^Server listening at https?:\/\/[\w.:[\]-]{1,100}$/;


// Route templates actually registered on an app (see app.ts onRoute), plus
// "unmatched". Anything else, including a raw URL, is redacted.
const registeredRouteTemplates = new Set<string>(['unmatched']);

export function registerRouteTemplate(url: string): void {
  registeredRouteTemplates.add(url);
}

type Primitive = string | number | boolean;
type Check = (value: unknown) => boolean;

const isString = (re: RegExp): Check => (v) => typeof v === 'string' && re.test(v);
const isInt = (min: number, max: number): Check => (v) =>
  typeof v === 'number' && Number.isInteger(v) && v >= min && v <= max;

/** Allowlisted keys and the check each value must pass. */
const FIELD_CHECKS: ReadonlyMap<string, Check> = new Map<string, Check>([
  ['reqId', isString(UUID)],
  ['method', (v) => typeof v === 'string' && HTTP_METHODS.has(v)],
  ['route', (v) => typeof v === 'string' && registeredRouteTemplates.has(v)],
  ['statusCode', isInt(100, 599)],
  ['responseTimeMs', isInt(0, 3_600_000)],
  ['ip', (v) => typeof v === 'string' && isIP(v) !== 0],
  ['errorType', (v) => typeof v === 'string' && ERROR_TYPES.has(v)],
  ['errorCode', isErrorCode],
  ['appEnv', (v) => typeof v === 'string' && APP_ENV_VALUES.has(v)],
]);

export const ALLOWED_LOG_FIELDS: ReadonlySet<string> = new Set(FIELD_CHECKS.keys());

const ALLOWED_MESSAGES: ReadonlySet<string> = new Set(Object.values(LOG_EVENTS));

export function isAllowedMessage(msg: string): boolean {
  return ALLOWED_MESSAGES.has(msg) || FASTIFY_LISTENING.test(msg);
}

/** Keeps allowlisted keys whose values pass their per-key check. */
export function filterLogFields(input: Record<string, unknown>): Record<string, Primitive> {
  const out: Record<string, Primitive> = {};
  for (const key of Object.keys(input)) {
    const check = FIELD_CHECKS.get(key);
    if (check === undefined) continue;
    const value = input[key];
    if (value === undefined || value === null) continue;
    out[key] = check(value) ? (value as Primitive) : REDACTED_VALUE;
  }
  return out;
}

/** Reduces an error to a type name and machine code. Never the message. */
export function errorFields(err: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (err instanceof Error) {
    out['errorType'] = ERROR_TYPES.has(err.name) ? err.name : 'OtherError';
    const code: unknown = (err as { code?: unknown }).code;
    if (code !== undefined && code !== null) out['errorCode'] = isErrorCode(code) ? (code as string) : OTHER_CODE;
  }
  return out;
}

/**
 * Turns any pino call shape into exactly [filteredFields, allowedMessage].
 * Filtering happens here, before pino: pino promotes `err.message` into `msg`
 * when no message is given, so `err` (and `msg`) must never reach it.
 */
export function sanitizeArgs(args: readonly unknown[]): [Record<string, Primitive>, string] {
  const [first, second] = args;
  let fields: Record<string, unknown> = {};
  let msg: unknown;

  if (typeof first === 'string') {
    msg = first;
  } else if (first instanceof Error) {
    fields = errorFields(first);
    msg = second;
  } else if (first !== null && typeof first === 'object') {
    const obj = first as Record<string, unknown>;
    fields = { ...obj, ...errorFields(obj['err']), ...errorFields(obj['error']) };
    msg = second;
  }

  const safeMsg = typeof msg === 'string' && isAllowedMessage(msg) ? msg : REDACTED_MESSAGE;
  return [filterLogFields(fields), safeMsg];
}

export function loggerOptions(level: LogLevel): LoggerOptions {
  return {
    level,
    base: null,
    timestamp: pino.stdTimeFunctions.isoTime,
    // Serializers are replaced so that Fastify's req/res/err objects can never
    // be expanded; the allowlist below drops them anyway.
    serializers: {
      req: () => undefined,
      res: () => undefined,
      err: () => undefined,
    },
    formatters: {
      level: (label) => ({ level: label }),
      bindings: (bindings) => filterLogFields(bindings),
      log: (obj) => filterLogFields(obj),
    },
    hooks: {
      logMethod(inputArgs, method) {
        const sanitized = sanitizeArgs(inputArgs);
        // Interpolation arguments are deliberately dropped.
        method.apply(this, sanitized as Parameters<typeof method>);
      },
    },
  };
}

export function createLogger(level: LogLevel, destination?: DestinationStream): Logger {
  const logger =
    destination === undefined ? pino(loggerOptions(level)) : pino(loggerOptions(level), destination);

  // Pino applies formatters.bindings to the root logger only, not to child()
  // or setBindings() bindings. Child loggers inherit from the instance they were created from,
  // so patching child() here filters the bindings of every descendant
  // (including Fastify's per-request loggers). Child options are reduced to
  // `level`: formatters, serializers, redact or msgPrefix could bypass the
  // allowlist.
  type ChildFn = (this: Logger, bindings: Record<string, unknown>, options?: { level?: string }) => Logger;
  const proto = Object.getPrototypeOf(logger) as { child: ChildFn };
  const sanitizedChild: ChildFn = function (bindings, options) {
    const level = options?.level;
    return proto.child.call(this, filterLogFields(bindings), level === undefined ? undefined : { level });
  };
  Object.defineProperty(logger, 'child', { value: sanitizedChild, writable: false, configurable: false });

  // setBindings() on any descendant (e.g. request.log) would otherwise attach
  // unfiltered values to every later line of that logger (review j1).
  type SetBindingsFn = (this: Logger, bindings: Record<string, unknown>) => void;
  const protoSetBindings = (Object.getPrototypeOf(logger) as { setBindings: SetBindingsFn }).setBindings;
  const sanitizedSetBindings: SetBindingsFn = function (bindings) {
    protoSetBindings.call(this, filterLogFields(bindings));
  };
  Object.defineProperty(logger, 'setBindings', {
    value: sanitizedSetBindings,
    writable: false,
    configurable: false,
  });
  return logger;
}
