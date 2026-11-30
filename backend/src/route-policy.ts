/**
 * Every route must be fully described by JSON Schema (ADR-000 section 3).
 * The check runs in an onRoute hook, so a route that violates it makes
 * app.ready() fail: it cannot be deployed by accident.
 */
import type { RouteOptions } from 'fastify';

/** The only methods that may carry a request body (and must declare its schema). */
export const METHODS_WITH_BODY: ReadonlySet<string> = new Set(['POST', 'PUT', 'PATCH']);

function hasClosedObjectSchema(schema: unknown): boolean {
  if (schema === null || typeof schema !== 'object') return false;
  const s = schema as Record<string, unknown>;
  return s['type'] === 'object' && s['additionalProperties'] === false;
}

export interface RouteDescription {
  readonly method: string | readonly string[];
  readonly url: string;
  readonly schema?: RouteOptions['schema'] | undefined;
}

function methodsOf(route: RouteDescription): string[] {
  return (Array.isArray(route.method) ? route.method : [route.method]).map((m) =>
    String(m).toUpperCase(),
  );
}

/** Returns a list of problems; an empty list means the route is compliant. */
export function routeSchemaProblems(route: RouteDescription): string[] {
  const problems: string[] = [];
  const schema = route.schema as Record<string, unknown> | undefined;
  if (schema === undefined) return ['missing schema'];

  if (!hasClosedObjectSchema(schema['querystring'])) {
    problems.push('querystring schema must be an object with additionalProperties: false');
  }

  if (/[:*]/.test(route.url) && !hasClosedObjectSchema(schema['params'])) {
    problems.push('params schema must be an object with additionalProperties: false');
  }

  const methods = methodsOf(route);
  if (methods.some((m) => METHODS_WITH_BODY.has(m))) {
    if (!hasClosedObjectSchema(schema['body'])) {
      problems.push('body schema must be an object with additionalProperties: false');
    }
  } else if (schema['body'] !== undefined) {
    problems.push(`body schema not allowed for ${methods.join(',')}`);
  }

  const response = schema['response'] as Record<string, unknown> | undefined;
  if (response === undefined) {
    problems.push('missing response schema');
  } else {
    const codes = Object.keys(response);
    if (!codes.some((c) => /^2\d\d$/.test(c))) problems.push('missing 2xx response schema');
    if (!codes.includes('4xx')) problems.push('missing 4xx response schema');
    if (!codes.includes('5xx')) problems.push('missing 5xx response schema');
  }

  return problems;
}
