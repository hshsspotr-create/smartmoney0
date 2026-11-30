import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { ConfigError, SECRET_ENV_VARS, loadConfig } from '../src/config.js';
import { TEST_ENV } from './helpers.js';

function expectConfigError(env: Record<string, string | undefined>): ConfigError {
  try {
    loadConfig(env);
  } catch (err) {
    assert.ok(err instanceof ConfigError, 'expected ConfigError');
    return err;
  }
  assert.fail('loadConfig should have thrown');
}

describe('loadConfig', () => {
  it('loads a complete configuration', () => {
    const config = loadConfig(TEST_ENV);
    assert.equal(config.appEnv, 'test');
    assert.equal(config.secrets.databaseUrl, TEST_ENV['DATABASE_URL']);
    assert.ok(Object.isFrozen(config));
  });

  it('applies safe defaults for non-secret limits', () => {
    const config = loadConfig(TEST_ENV);
    assert.equal(config.bodyLimitBytes, 16384);
    assert.equal(config.requestTimeoutMs, 10000);
    assert.equal(config.connectionTimeoutMs, 10000);
    assert.equal(config.keepAliveTimeoutMs, 5000);
    assert.equal(config.trustProxy, false);
  });

  for (const name of SECRET_ENV_VARS) {
    it(`refuses to load when secret ${name} is missing (no default)`, () => {
      const err = expectConfigError({ ...TEST_ENV, [name]: undefined });
      assert.deepEqual(err.missing, [name]);
    });

    it(`refuses to load when secret ${name} is empty`, () => {
      const err = expectConfigError({ ...TEST_ENV, [name]: '   ' });
      assert.deepEqual(err.missing, [name]);
    });

    it(`refuses to load when secret ${name} still holds the .env.example placeholder`, () => {
      const err = expectConfigError({ ...TEST_ENV, [name]: 'postgres://CHANGE_ME_USER:CHANGE_ME_PASSWORD@localhost:5432/CHANGE_ME_DB' });
      assert.deepEqual(err.missing, [name]);
    });
  }

  for (const placeholder of ['change_me', 'ChangeMe', 'change-me-please']) {
    it(`treats placeholder "${placeholder}" as missing, whatever the case`, () => {
      const err = expectConfigError({ ...TEST_ENV, DATABASE_URL: `postgres://test-only-not-a-secret:${placeholder}@localhost/db` });
      assert.deepEqual(err.missing, ['DATABASE_URL']);
    });
  }

  for (const appEnv of ['development', 'staging', 'production']) {
    it(`rejects test-only secret values outside APP_ENV=test (${appEnv})`, () => {
      const err = expectConfigError({ ...TEST_ENV, APP_ENV: appEnv });
      assert.deepEqual(err.invalid, ['DATABASE_URL']);
    });
  }

  it('follows the secret naming convention of secrets-policy 8.1', () => {
    for (const name of SECRET_ENV_VARS) {
      assert.match(name, /^(DATABASE_URL|[A-Z0-9_]+_(SECRET|PASSWORD|PEPPER|HMAC_KEY|API_KEY))$/);
    }
  });

  it('requires APP_ENV (no silent default to development)', () => {
    const err = expectConfigError({ ...TEST_ENV, APP_ENV: undefined });
    assert.deepEqual(err.missing, ['APP_ENV']);
  });

  it('rejects unknown APP_ENV and malformed values', () => {
    const err = expectConfigError({
      ...TEST_ENV,
      APP_ENV: 'prod',
      PORT: '80a',
      BODY_LIMIT_BYTES: '99999999',
      TRUST_PROXY: 'yes',
      DATABASE_URL: 'mysql://user:test-only-not-a-secret@host/db',
    });
    assert.deepEqual(
      [...err.invalid].sort(),
      ['APP_ENV', 'BODY_LIMIT_BYTES', 'DATABASE_URL', 'PORT', 'TRUST_PROXY'].sort(),
    );
  });

  it('never includes secret values in the error message', () => {
    const secret = 'mysql://user:test-only-not-a-secret@host/db';
    const err = expectConfigError({ ...TEST_ENV, DATABASE_URL: secret, APP_ENV: undefined });
    assert.ok(!err.message.includes('test-only-not-a-secret'));
    assert.ok(!err.message.includes(secret));
    assert.match(err.message, /DATABASE_URL/);
  });
});
