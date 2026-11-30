/**
 * Process entry point. Refuses to start if configuration is incomplete
 * (missing secrets have no defaults). Startup errors print variable NAMES
 * only, never values.
 */
import { buildApp } from './app.js';
import { ConfigError, loadConfig, type Config } from './config.js';
import { LOG_EVENTS, createLogger, errorFields } from './logger.js';
import { installProcessHandlers } from './process-handlers.js';

// Installed first, so even a crash during startup never prints a raw stack.
installProcessHandlers(createLogger('info'));

async function main(): Promise<void> {
  let config: Config;
  try {
    config = loadConfig(process.env);
  } catch (err: unknown) {
    if (err instanceof ConfigError) {
      process.stderr.write(`startup_failed: ${err.message}\n`);
      process.exitCode = 1;
      return;
    }
    throw err;
  }

  const app = buildApp(config);

  let stopping = false;
  const stop = (): void => {
    if (stopping) return;
    stopping = true;
    app.log.info(LOG_EVENTS.serverStopping);
    app.close().then(
      () => {
        app.log.info(LOG_EVENTS.serverStopped);
      },
      (closeErr: unknown) => {
        app.log.error(errorFields(closeErr), LOG_EVENTS.serverStopped);
        process.exitCode = 1;
      },
    );
  };
  process.once('SIGTERM', stop);
  process.once('SIGINT', stop);

  await app.listen({ host: config.host, port: config.port });
  app.log.info({ appEnv: config.appEnv }, LOG_EVENTS.serverStarted);
}

main().catch((err: unknown) => {
  const fields = errorFields(err);
  process.stderr.write(`startup_failed: ${fields['errorType'] ?? 'Error'} ${fields['errorCode'] ?? ''}\n`);
  process.exitCode = 1;
});
