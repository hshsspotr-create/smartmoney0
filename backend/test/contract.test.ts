/**
 * The server is tested against openapi.yaml (ADR-000 section 3): the set of
 * routes and every request/response schema must match exactly.
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import { parse } from 'yaml';
import { registeredRoutes } from '../src/app.js';
import { buildTestApp } from './helpers.js';

const SPEC_PATH = new URL('../../openapi.yaml', import.meta.url);
const specText = readFileSync(SPEC_PATH, 'utf8');
const spec = parse(specText) as Record<string, unknown>;

type Json = Record<string, unknown>;

function resolveRefs(node: unknown): unknown {
  if (Array.isArray(node)) return node.map(resolveRefs);
  if (node === null || typeof node !== 'object') return node;
  const obj = node as Json;
  const ref = obj['$ref'];
  if (typeof ref === 'string') {
    assert.ok(ref.startsWith('#/'), `only local refs supported: ${ref}`);
    let target: unknown = spec;
    for (const part of ref.slice(2).split('/')) target = (target as Json)[part];
    assert.ok(target !== undefined, `unresolved ref ${ref}`);
    return resolveRefs(target);
  }
  return Object.fromEntries(Object.entries(obj).map(([k, v]) => [k, resolveRefs(v)]));
}

/** Normalises a schema for comparison (JSON round trip drops readonly/const typing). */
function norm(schema: unknown): unknown {
  return JSON.parse(JSON.stringify(schema)) as unknown;
}

const toOpenApiPath = (url: string): string => url.replace(/:(\w+)/g, '{$1}');
const toOpenApiStatus = (code: string): string => code.replace(/xx$/, 'XX');
const HTTP_METHODS = ['get', 'put', 'post', 'delete', 'patch', 'options', 'head'];

describe('openapi.yaml contract', () => {
  it('is OpenAPI 3.1', () => {
    assert.match(String(spec['openapi']), /^3\.1\./);
  });

  it('declares exactly the routes the server registers', async () => {
    const { app } = buildTestApp();
    await app.ready();
    const serverOps = registeredRoutes(app)
      .filter((r) => r.method !== 'HEAD')
      .map((r) => `${r.method} ${toOpenApiPath(r.url)}`)
      .sort();
    const specOps: string[] = [];
    for (const [path, item] of Object.entries(spec['paths'] as Json)) {
      for (const method of Object.keys(item as Json)) {
        if (HTTP_METHODS.includes(method)) specOps.push(`${method.toUpperCase()} ${path}`);
      }
    }
    assert.deepEqual(serverOps, specOps.sort());
    await app.close();
  });

  it('matches every request and response schema', async () => {
    const { app } = buildTestApp();
    await app.ready();
    for (const route of registeredRoutes(app).filter((r) => r.method !== 'HEAD')) {
      const op = resolveRefs(
        ((spec['paths'] as Json)[toOpenApiPath(route.url)] as Json)[route.method.toLowerCase()],
      ) as Json;
      const schema = route.schema as Json;
      const label = `${route.method} ${route.url}`;

      // Responses
      const specResponses = op['responses'] as Json;
      const routeResponses = schema['response'] as Json;
      assert.deepEqual(
        Object.keys(routeResponses).map(toOpenApiStatus).sort(),
        Object.keys(specResponses).sort(),
        `${label}: response codes differ`,
      );
      for (const [code, routeSchema] of Object.entries(routeResponses)) {
        const specSchema = ((specResponses[toOpenApiStatus(code)] as Json)['content'] as Json)['application/json'] as Json;
        assert.deepEqual(norm(routeSchema), norm(specSchema['schema']), `${label} ${code}: schema differs`);
      }

      // Query parameters
      const params = (op['parameters'] as Json[] | undefined) ?? [];
      const specQuery = params.filter((p) => p['in'] === 'query').map((p) => String(p['name'])).sort();
      const routeQuery = Object.keys(((schema['querystring'] as Json)['properties'] as Json | undefined) ?? {}).sort();
      assert.deepEqual(routeQuery, specQuery, `${label}: query parameters differ`);

      // Request body
      const requestBody = op['requestBody'] as Json | undefined;
      if (schema['body'] === undefined) {
        assert.equal(requestBody, undefined, `${label}: spec declares a body the route does not accept`);
      } else {
        const specBody = ((requestBody?.['content'] as Json)['application/json'] as Json)['schema'];
        assert.deepEqual(norm(schema['body']), norm(specBody), `${label}: body schema differs`);
      }
    }
    await app.close();
  });

  it('has no real-money concepts', () => {
    const lowered = specText.toLowerCase();
    for (const word of ['payment', 'topup', 'top_up', 'withdrawal', 'transfer', 'card_number', 'iban']) {
      const occurrences = lowered.split(word).length - 1;
      // The description states the prohibition once; nothing else may mention these words.
      assert.ok(occurrences <= 1, `openapi.yaml mentions "${word}"`);
    }
    for (const match of specText.matchAll(/\b(\w*balance\w*)\b/gi)) {
      assert.equal(match[1], 'simulatedBalance', `balance fields must be named simulatedBalance, found ${match[1] ?? ''}`);
    }
  });
});
