/**
 * GET /v1/health: liveness check used by the app (ADR-001 e3) outside guest
 * mode only. It takes no input, sets no cookies, and returns no data beyond
 * a fixed status.
 */
import type { FastifyInstance } from 'fastify';
import { emptyQuerystringSchema, standardErrorResponses } from '../schemas/common.js';

export const healthResponseSchema = {
  type: 'object',
  additionalProperties: false,
  required: ['status'],
  properties: {
    status: { type: 'string', enum: ['ok'] },
  },
} as const;

export function registerHealthRoutes(app: FastifyInstance): void {
  app.get(
    '/v1/health',
    {
      schema: {
        querystring: emptyQuerystringSchema,
        response: { 200: healthResponseSchema, ...standardErrorResponses },
      },
    },
    () => ({ status: 'ok' as const }),
  );
}
