import { randomUUID } from 'node:crypto';
import Fastify, {
  LogController,
  type FastifyBaseLogger,
  type FastifyError,
  type FastifyInstance,
  type RouteOptions,
} from 'fastify';
import type { DestinationStream } from 'pino';
import type { Config } from './config.js';
import { LOG_EVENTS, createLogger, errorFields, registerRouteTemplate } from './logger.js';
import { METHODS_WITH_BODY, routeSchemaProblems } from './route-policy.js';
import { registerHealthRoutes } from './routes/health.js';
import { errorBody, type ErrorCode } from './schemas/common.js';

export interface BuildAppOptions {
  /** Log destination; defaults to stdout. Tests pass an in-memory stream. */
  readonly logDestination?: DestinationStream;
  /**
   * Extra routes registered after the built-in ones and subject to the same
   * schema policy. Used by tests only.
   */
  readonly registerExtraRoutes?: (app: FastifyInstance) => void;
}

export interface RegisteredRoute {
  readonly method: string;
  readonly url: string;
  readonly schema: RouteOptions['schema'];
}

const routeRegistry = new WeakMap<FastifyInstance, RegisteredRoute[]>();

/** Every route registered on the app (including automatic HEAD routes). */
export function registeredRoutes(app: FastifyInstance): readonly RegisteredRoute[] {
  return routeRegistry.get(app) ?? [];
}

function classifyError(error: FastifyError): { status: number; code: ErrorCode } {
  if (error.validation !== undefined) return { status: 400, code: 'validation_failed' };
  const status = typeof error.statusCode === 'number' ? error.statusCode : 500;
  switch (status) {
    case 404:
      return { status, code: 'not_found' };
    case 405:
      return { status, code: 'method_not_allowed' };
    case 413:
      return { status, code: 'payload_too_large' };
    case 415:
      return { status, code: 'unsupported_media_type' };
    case 429:
      return { status, code: 'rate_limited' };
    default:
      if (status >= 400 && status < 500) return { status: 400, code: 'bad_request' };
      return { status: 500, code: 'internal_error' };
  }
}

export function buildApp(config: Config, options: BuildAppOptions = {}): FastifyInstance {
  const logger: FastifyBaseLogger = createLogger(config.logLevel, options.logDestination);

  const app = Fastify({
    loggerInstance: logger,
    // Fastify's built-in request logging would include the raw URL (and so the
    // query string). We log our own allowlisted line in onResponse instead.
    logController: new LogController({ disableRequestLogging: true, requestIdLogLabel: 'reqId' }),
    genReqId: () => randomUUID(),
    requestIdHeader: false,
    trustProxy: config.trustProxy,
    bodyLimit: config.bodyLimitBytes,
    requestTimeout: config.requestTimeoutMs,
    connectionTimeout: config.connectionTimeoutMs,
    keepAliveTimeout: config.keepAliveTimeoutMs,
    return503OnClosing: true,
    forceCloseConnections: true,
    ajv: {
      customOptions: {
        // Reject unknown fields instead of silently stripping them.
        removeAdditional: false,
        coerceTypes: false,
        useDefaults: false,
        allErrors: false,
      },
    },
  });

  const routes: RegisteredRoute[] = [];
  routeRegistry.set(app, routes);

  app.addHook('onRoute', (route) => {
    const problems = routeSchemaProblems(route);
    if (problems.length > 0) {
      throw new Error(`Route ${String(route.method)} ${route.url} violates schema policy: ${problems.join('; ')}`);
    }
    registerRouteTemplate(route.url);
    const methods = Array.isArray(route.method) ? route.method : [route.method];
    for (const method of methods) {
      routes.push({ method: String(method).toUpperCase(), url: route.url, schema: route.schema });
    }
  });

  // JSON only. text/plain is accepted by Fastify by default; we do not.
  app.removeContentTypeParser('text/plain');

  // Fastify parses JSON bodies for DELETE and OPTIONS too, but the schema
  // policy forbids body schemas there, so such a body would reach the handler
  // unvalidated. Reject any body on methods that do not declare one, before
  // it is parsed.
  app.addHook('onRequest', async (request, reply) => {
    if (METHODS_WITH_BODY.has(request.method)) return;
    const length = request.headers['content-length'];
    const hasBody =
      request.headers['transfer-encoding'] !== undefined ||
      (length !== undefined && length !== '0');
    if (hasBody) {
      await reply.status(400).send(errorBody('bad_request'));
    }
  });

  app.addHook('onSend', async (_request, reply, payload) => {
    void reply.header('cache-control', 'no-store');
    void reply.header('x-content-type-options', 'nosniff');
    return payload;
  });

  app.addHook('onResponse', async (request, reply) => {
    request.log.info(
      {
        method: request.method,
        // Route template only, never the raw URL (which may hold identifiers or a query string).
        route: request.routeOptions.url ?? 'unmatched',
        statusCode: reply.statusCode,
        responseTimeMs: Math.round(reply.elapsedTime),
        ip: request.ip,
      },
      LOG_EVENTS.requestCompleted,
    );
  });

  app.setNotFoundHandler((_request, reply) => {
    void reply.status(404).send(errorBody('not_found'));
  });

  app.setErrorHandler<FastifyError>((error, request, reply) => {
    const { status, code } = classifyError(error);
    if (status >= 500) {
      request.log.error(
        { ...errorFields(error), route: request.routeOptions.url ?? 'unmatched' },
        LOG_EVENTS.requestFailed,
      );
    }
    void reply.status(status).send(errorBody(code));
  });

  registerHealthRoutes(app);
  options.registerExtraRoutes?.(app);

  return app;
}
