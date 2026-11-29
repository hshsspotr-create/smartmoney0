import { Writable } from 'node:stream';
import { buildApp, type BuildAppOptions } from '../src/app.js';
import { loadConfig, type Config } from '../src/config.js';

/** Fake, test-only values. Not secrets. */
export const TEST_ENV: Readonly<Record<string, string>> = {
  APP_ENV: 'test',
  LOG_LEVEL: 'info',
  DATABASE_URL: 'postgres://test_user:test_only_not_a_secret@127.0.0.1:5432/test_db',
};

export function testConfig(overrides: Record<string, string | undefined> = {}): Config {
  return loadConfig({ ...TEST_ENV, ...overrides });
}

/** In-memory destination that captures every emitted log line. */
export class MemoryLogStream extends Writable {
  readonly lines: string[] = [];

  override _write(chunk: Buffer, _enc: BufferEncoding, cb: (error?: Error | null) => void): void {
    for (const line of chunk.toString('utf8').split('\n')) {
      if (line.trim() !== '') this.lines.push(line);
    }
    cb();
  }

  get text(): string {
    return this.lines.join('\n');
  }

  records(): Record<string, unknown>[] {
    return this.lines.map((l) => JSON.parse(l) as Record<string, unknown>);
  }
}

export function buildTestApp(
  options: Omit<BuildAppOptions, 'logDestination'> = {},
  configOverrides: Record<string, string | undefined> = {},
) {
  const logs = new MemoryLogStream();
  const app = buildApp(testConfig(configOverrides), { ...options, logDestination: logs });
  return { app, logs };
}
