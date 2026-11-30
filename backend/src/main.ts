/**
 * Process entry point (review t4). In ESM, static imports are evaluated
 * before the importing module's body, so an error thrown while loading
 * app.js or config.js would bypass handlers installed in server.ts. This
 * module statically imports only the logger and the handlers, installs them,
 * and then loads the rest of the server with a dynamic import.
 */
import { createLogger } from './logger.js';
import { installProcessHandlers } from './process-handlers.js';

installProcessHandlers(createLogger('info'));

await import('./server.js');
