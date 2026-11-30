/**
 * Configuration is read from environment variables only (no config files,
 * no dotenv). Secrets have no default values: if any is missing, empty or
 * still a placeholder, loadConfig() throws and the server refuses to start.
 *
 * Error messages name the offending variables only and never echo values.
 */

export const APP_ENVS = ['development', 'test', 'staging', 'production'] as const;
export type AppEnv = (typeof APP_ENVS)[number];

export const LOG_LEVELS = ['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'] as const;
export type LogLevel = (typeof LOG_LEVELS)[number];

export interface Secrets {
  readonly databaseUrl: string;
}

export interface Config {
  readonly appEnv: AppEnv;
  readonly host: string;
  readonly port: number;
  readonly logLevel: LogLevel;
  readonly trustProxy: boolean;
  readonly bodyLimitBytes: number;
  readonly requestTimeoutMs: number;
  readonly connectionTimeoutMs: number;
  readonly keepAliveTimeoutMs: number;
  readonly secrets: Secrets;
}

/** Names of every environment variable that holds a secret. */
export const SECRET_ENV_VARS = ['DATABASE_URL'] as const;

/**
 * Marker used in .env.example; a secret containing it (any case, with or
 * without separators: CHANGE_ME, change-me, ChangeMe) is treated as missing.
 */
export const PLACEHOLDER_MARKER = 'CHANGE_ME';

/**
 * Marker carried by fake test values (secrets-policy 8.1 rule 5). Such values
 * are accepted only when APP_ENV=test.
 */
export const TEST_ONLY_MARKER = /test[-_]only[-_]not[-_]a[-_]secret/i;

export class ConfigError extends Error {
  readonly missing: readonly string[];
  readonly invalid: readonly string[];

  constructor(missing: readonly string[], invalid: readonly string[]) {
    const parts: string[] = [];
    if (missing.length > 0) parts.push(`missing or placeholder: ${missing.join(', ')}`);
    if (invalid.length > 0) parts.push(`invalid: ${invalid.join(', ')}`);
    super(`Invalid configuration (${parts.join('; ')})`);
    this.name = 'ConfigError';
    this.missing = missing;
    this.invalid = invalid;
  }
}

type Env = Readonly<Record<string, string | undefined>>;

interface IntRule {
  readonly name: string;
  readonly fallback: number;
  readonly min: number;
  readonly max: number;
}

const INT_RULES = {
  // 0 asks the OS for a free port (used by tests).
  port: { name: 'PORT', fallback: 3000, min: 0, max: 65535 },
  bodyLimitBytes: { name: 'BODY_LIMIT_BYTES', fallback: 16 * 1024, min: 1024, max: 1024 * 1024 },
  requestTimeoutMs: { name: 'REQUEST_TIMEOUT_MS', fallback: 10_000, min: 1_000, max: 60_000 },
  connectionTimeoutMs: { name: 'CONNECTION_TIMEOUT_MS', fallback: 10_000, min: 1_000, max: 60_000 },
  keepAliveTimeoutMs: { name: 'KEEP_ALIVE_TIMEOUT_MS', fallback: 5_000, min: 1_000, max: 60_000 },
} as const satisfies Record<string, IntRule>;

function isOneOf<T extends string>(values: readonly T[], value: string): value is T {
  return (values as readonly string[]).includes(value);
}

export function loadConfig(env: Env): Config {
  const missing: string[] = [];
  const invalid: string[] = [];

  // APP_ENV is required: a forgotten value must not silently become "development".
  const rawAppEnv = env['APP_ENV']?.trim() ?? '';
  let appEnv: AppEnv = 'production';
  if (rawAppEnv === '') missing.push('APP_ENV');
  else if (isOneOf(APP_ENVS, rawAppEnv)) appEnv = rawAppEnv;
  else invalid.push('APP_ENV');

  const host = env['HOST']?.trim() || '127.0.0.1';

  const rawLogLevel = env['LOG_LEVEL']?.trim() || 'info';
  let logLevel: LogLevel = 'info';
  if (isOneOf(LOG_LEVELS, rawLogLevel)) logLevel = rawLogLevel;
  else invalid.push('LOG_LEVEL');

  const rawTrustProxy = env['TRUST_PROXY']?.trim() || 'false';
  let trustProxy = false;
  if (rawTrustProxy === 'true') trustProxy = true;
  else if (rawTrustProxy !== 'false') invalid.push('TRUST_PROXY');

  const readInt = (rule: IntRule): number => {
    const raw = env[rule.name]?.trim();
    if (raw === undefined || raw === '') return rule.fallback;
    if (!/^\d+$/.test(raw)) {
      invalid.push(rule.name);
      return rule.fallback;
    }
    const value = Number(raw);
    if (value < rule.min || value > rule.max) {
      invalid.push(rule.name);
      return rule.fallback;
    }
    return value;
  };

  const port = readInt(INT_RULES.port);
  const bodyLimitBytes = readInt(INT_RULES.bodyLimitBytes);
  const requestTimeoutMs = readInt(INT_RULES.requestTimeoutMs);
  const connectionTimeoutMs = readInt(INT_RULES.connectionTimeoutMs);
  const keepAliveTimeoutMs = readInt(INT_RULES.keepAliveTimeoutMs);

  // Secrets: no defaults, placeholders rejected.
  const readSecret = (name: (typeof SECRET_ENV_VARS)[number]): string => {
    const value = env[name];
    if (value === undefined || value.trim() === '' || value.toUpperCase().replace(/[-_\s]/g, '').includes('CHANGEME')) {
      missing.push(name);
      return '';
    }
    return value;
  };

  const databaseUrl = readSecret('DATABASE_URL');
  if (databaseUrl !== '') {
    const wellFormed = /^postgres(ql)?:\/\/[^\s]+$/.test(databaseUrl);
    const testValueOutsideTest = appEnv !== 'test' && TEST_ONLY_MARKER.test(databaseUrl);
    if (!wellFormed || testValueOutsideTest) invalid.push('DATABASE_URL');
  }

  if (missing.length > 0 || invalid.length > 0) {
    throw new ConfigError(missing, invalid);
  }

  return Object.freeze({
    appEnv,
    host,
    port,
    logLevel,
    trustProxy,
    bodyLimitBytes,
    requestTimeoutMs,
    connectionTimeoutMs,
    keepAliveTimeoutMs,
    secrets: Object.freeze({ databaseUrl }),
  });
}
