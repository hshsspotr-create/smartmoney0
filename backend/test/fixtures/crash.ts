/** Child-process fixture for the crash-handler test. Not a test file. */
import { createLogger } from '../../src/logger.js';
import { installProcessHandlers } from '../../src/process-handlers.js';

installProcessHandlers(createLogger('info'));

const secretish = 'phone +9647712345678 nickname StarSentinelNick otp 493817';
if (process.argv[2] === 'import') {
  // Same pattern as src/main.ts: handlers first, then a dynamic import.
  await import('./throws-on-import.js');
} else if (process.argv[2] === 'rejection') {
  void Promise.reject(Object.assign(new TypeError(secretish), { code: 'ERR_INVALID_STATE' }));
} else {
  setTimeout(() => {
    throw Object.assign(new RangeError(secretish), { code: 'ERR_INVALID_STATE' });
  }, 0);
}
