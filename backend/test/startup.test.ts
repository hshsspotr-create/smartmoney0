/** The compiled server must refuse to boot when a secret is missing. */
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { describe, it } from 'node:test';
import { SECRET_ENV_VARS } from '../src/config.js';
import { TEST_ENV } from './helpers.js';

const SERVER = fileURLToPath(new URL('../src/main.js', import.meta.url));

function runServer(env: Record<string, string>) {
  return spawnSync(process.execPath, [SERVER], {
    env: { PATH: process.env['PATH'] ?? '', ...env },
    encoding: 'utf8',
    timeout: 15_000,
  });
}

describe('server startup', () => {
  for (const name of SECRET_ENV_VARS) {
    it(`exits with code 1 when ${name} is missing`, () => {
      const env = Object.fromEntries(
        Object.entries(TEST_ENV).filter(([key]) => key !== name),
      );
      const result = runServer(env);
      assert.equal(result.status, 1);
      assert.match(result.stderr, new RegExp(`startup_failed: .*${name}`));
      assert.equal(result.stdout, '');
    });
  }

  it('does not print secret values when a secret is malformed', () => {
    const result = runServer({ ...TEST_ENV, DATABASE_URL: 'mysql://user:test-only-not-a-secret@host/db' });
    assert.equal(result.status, 1);
    assert.ok(!result.stderr.includes('test-only-not-a-secret'));
    assert.match(result.stderr, /invalid: .*DATABASE_URL/);
  });
});

describe('server boot with complete configuration', () => {
  it('serves /v1/health and shuts down cleanly on SIGTERM', async () => {
    const { spawn } = await import('node:child_process');
    const child = spawn(process.execPath, [SERVER], {
      env: { PATH: process.env['PATH'] ?? '', ...TEST_ENV, PORT: '0', HOST: '127.0.0.1' },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let stdout = '';
    child.stdout.setEncoding('utf8');
    const url = await new Promise<string>((resolve, reject) => {
      const timer = setTimeout(() => {
        reject(new Error('server did not start'));
      }, 10_000);
      child.stdout.on('data', (chunk: string) => {
        stdout += chunk;
        const match = /"msg":"Server listening at (http:\/\/[^"]+)"/.exec(stdout);
        if (match?.[1] !== undefined) {
          clearTimeout(timer);
          resolve(match[1]);
        }
      });
      child.once('exit', () => {
        reject(new Error('server exited early'));
      });
    });

    const res = await fetch(`${url}/v1/health`);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { status: 'ok' });

    const exited = new Promise<number | null>((resolve) => child.once('exit', resolve));
    child.kill('SIGTERM');
    assert.equal(await exited, 0);
    assert.match(stdout, /"msg":"server_started"/);
    assert.match(stdout, /"msg":"server_stopped"/);
    assert.ok(!/test[-_]only[-_]not[-_]a[-_]secret/i.test(stdout), 'secret value in stdout');
  });
});

describe('process crash handlers (review m7)', () => {
  const FIXTURE = fileURLToPath(new URL('./fixtures/crash.js', import.meta.url));
  for (const kind of ['exception', 'rejection', 'import']) {
    it(`logs only type and code on an unhandled ${kind}, then exits 1`, () => {
      const result = spawnSync(process.execPath, [FIXTURE, kind], {
        env: { PATH: process.env['PATH'] ?? '' },
        encoding: 'utf8',
        timeout: 15_000,
      });
      assert.equal(result.status, 1);
      const output = result.stdout + result.stderr;
      for (const value of ['9647712345678', 'StarSentinelNick', '493817', 'at ']) {
        assert.ok(!output.includes(value), `crash output contains "${value}"`);
      }
      assert.equal(result.stderr, '');
      const record = JSON.parse(result.stdout.trim()) as Record<string, unknown>;
      assert.equal(record['level'], 'fatal');
      assert.equal(record['msg'], 'process_crashed');
      const expectedType = { exception: 'RangeError', rejection: 'TypeError', import: 'SyntaxError' }[kind];
      assert.equal(record['errorType'], expectedType);
      assert.equal(record['errorCode'], 'ERR_INVALID_STATE');
    });
  }
});
