/**
 * Process-level crash handlers (review m7). Without them Node prints the full
 * error message and stack to stderr, outside the log allowlist (b8). These
 * handlers log the error type and code only, through the allowlisted logger,
 * and then exit with code 1.
 */
import type { Logger } from 'pino';
import { LOG_EVENTS, errorFields } from './logger.js';

export function installProcessHandlers(
  logger: Logger,
  exit: (code: number) => void = (code) => process.exit(code),
): void {
  const crash = (err: unknown): void => {
    try {
      logger.fatal(errorFields(err), LOG_EVENTS.processCrashed);
      logger.flush();
    } finally {
      exit(1);
    }
  };
  process.on('uncaughtException', crash);
  process.on('unhandledRejection', crash);
}
