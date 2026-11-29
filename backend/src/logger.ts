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
 *  - Errors are reduced to their type name and a machine code; error
 *    messages and stacks are never logged because they can echo input.
 *
 * Allowed fields follow docs/privacy/data-inventory.md (server logs: time,
 * path, status code, IP address). "route" is the route TEMPLATE
 * (e.g. /v1/children/:id), never the raw URL.
 */
import { pino, type DestinationStream, type Logger, type LoggerOptions } from 'pino';
import type { LogLevel } from './config.js';

export const LOG_EVENTS = {
  serverStarted: 'server_started',
  serverStopping: 'server_stopping',
  serverStopped: 'server_stopped',
  requestCompleted: 'request_completed',
  requestFailed: 'request_failed',
} as const;

export type LogEvent = (typeof LOG_EVENTS)[keyof typeof LOG_EVENTS];

export const REDACTED_MESSAGE = 'redacted_message';
export const REDACTED_VALUE = '[redacted]';

export const ALLOWED_LOG_FIELDS: ReadonlySet<string> = new Set([
  'reqId',
  'method',
  'route',
  'statusCode',
  'responseTimeMs',
  'ip',
  'errorType',
  'errorCode',
  'appEnv',
  'host',
  'port',
]);

const ALLOWED_MESSAGES: ReadonlySet<string> = new Set(Object.values(LOG_EVENTS));
const FASTIFY_LISTENING = /^Server listening at https?:\/\/[\w.:[\]-]{1,100}$/;
const SAFE_STRING = /^[\w.:/[\]%*-]{0,200}$/;
const ERROR_CODE = /^[A-Z][A-Z0-9_]{0,63}$/;
const ERROR_TYPE = /^[A-Za-z]{1,64}$/;

export function isAllowedMessage(msg: string): boolean {
  return ALLOWED_MESSAGES.has(msg) || FASTIFY_LISTENING.test(msg);
}

type Primitive = string | number | boolean;

function safeValue(value: unknown): Primitive | undefined {
  if (typeof value === 'number') return Number.isFinite(value) ? value : undefined;
  if (typeof value === 'boolean') return value;
  if (typeof value === 'string') return SAFE_STRING.test(value) ? value : REDACTED_VALUE;
  return undefined;
}

/** Keeps allowlisted keys with primitive, pattern-checked values only. */
export function filterLogFields(input: Record<string, unknown>): Record<string, Primitive> {
  const out: Record<string, Primitive> = {};
  for (const key of Object.keys(input)) {
    if (!ALLOWED_LOG_FIELDS.has(key)) continue;
    const value = safeValue(input[key]);
    if (value !== undefined) out[key] = value;
  }
  return out;
}

/** Reduces an error to a type name and machine code. Never the message. */
export function errorFields(err: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (err instanceof Error) {
    if (ERROR_TYPE.test(err.name)) out['errorType'] = err.name;
    const code: unknown = (err as { code?: unknown }).code;
    if (typeof code === 'string' && ERROR_CODE.test(code)) out['errorCode'] = code;
  }
  return out;
}

function sanitizeArgs(args: readonly unknown[]): [Record<string, unknown>, string?] {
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
    fields = { ...obj, ...errorFields(obj['err']) };
    msg = second;
  }

  if (msg === undefined) return [fields];
  if (typeof msg === 'string' && isAllowedMessage(msg)) return [fields, msg];
  return [fields, REDACTED_MESSAGE];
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
  // bindings. Child loggers inherit from the instance they were created from,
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
  return logger;
}
