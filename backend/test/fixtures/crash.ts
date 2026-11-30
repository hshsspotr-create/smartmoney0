/** Child-process fixture for the crash-handler test. Not a test file. */
import { createLogger } from '../../src/logger.js';
import { installProcessHandlers } from '../../src/process-handlers.js';

installProcessHandlers(createLogger('info'));

const secretish = 'phone +9647712345678 nickname StarSentinelNick otp 493817';
if (process.argv[2] === 'rejection') {
  void Promise.reject(Object.assign(new TypeError(secretish), { code: 'E_FIXTURE' }));
} else {
  setTimeout(() => {
    throw Object.assign(new RangeError(secretish), { code: 'E_FIXTURE' });
  }, 0);
}
