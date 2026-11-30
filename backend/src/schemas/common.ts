/**
 * Shared JSON Schemas. Every schema here is mirrored in openapi.yaml under
 * components.schemas; test/contract.test.ts fails if they drift apart.
 *
 * Request schemas always use additionalProperties: false, and Ajv is
 * configured not to strip unknown properties, so unknown fields are REJECTED
 * rather than silently dropped.
 */

export const ERROR_CODES = [
  'bad_request',
  'validation_failed',
  'not_found',
  'method_not_allowed',
  'payload_too_large',
  'unsupported_media_type',
  'rate_limited',
  'internal_error',
] as const;

export type ErrorCode = (typeof ERROR_CODES)[number];

export const errorResponseSchema = {
  type: 'object',
  additionalProperties: false,
  required: ['error'],
  properties: {
    error: {
      type: 'object',
      additionalProperties: false,
      required: ['code'],
      properties: {
        code: { type: 'string', enum: [...ERROR_CODES] },
      },
    },
  },
} as const;

/** For routes that accept no query parameters at all. */
export const emptyQuerystringSchema = {
  type: 'object',
  additionalProperties: false,
  properties: {},
} as const;

/** Every route merges these into its response map. */
export const standardErrorResponses = {
  '4xx': errorResponseSchema,
  '5xx': errorResponseSchema,
} as const;

export interface ErrorBody {
  error: { code: ErrorCode };
}

export function errorBody(code: ErrorCode): ErrorBody {
  return { error: { code } };
}
