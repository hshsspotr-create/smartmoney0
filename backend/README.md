# backend

Fastify + TypeScript (strict) API server for the lesson app. **No real money**:
any balance is an educational simulated balance named `simulatedBalance`.

- Contract: `openapi.yaml` is the single source of truth. `test/contract.test.ts`
  fails if registered routes or their schemas drift from it.
- Node.js 22 LTS (`.nvmrc`).

## Commands

```sh
npm ci            # install from lockfile
npm run lint      # eslint (typescript-eslint strictTypeChecked)
npm run typecheck # tsc --noEmit, src + test
npm run build     # compile src/ to dist/src/
npm test          # compile src + test, run node:test
npm run ci        # all of the above
npm run dev       # build, then run with `node --env-file=.env`
```

## Configuration

Environment variables only (see `.env.example`, placeholder values only).
`.env` is git-ignored. Secrets have no defaults; the server exits with code 1
and prints only the variable NAMES if a secret is missing, empty, still a
`CHANGE_ME` placeholder, or a `test-only-not-a-secret` value outside
`APP_ENV=test`. Secret names follow `docs/security/secrets-policy.md` 8.1.

## Guarantees enforced in code (and tested)

- **Schema for every route**: an `onRoute` hook rejects any route without a
  closed querystring schema, a closed body schema (POST/PUT/PATCH), a params
  schema for path parameters, and 2xx/4xx/5xx response schemas. Ajv does not
  strip or coerce: unknown fields are rejected.
- **Logs (privacy b8)**: JSON lines through an allowlist (`src/logger.ts`).
  Only allowlisted keys with primitive values and allowlisted messages pass;
  error messages and stacks are never logged; the route template is logged,
  never the raw URL or query string; child-logger bindings are filtered too.
- **Limits**: body limit 16 KiB, request timeout 10 s, connection timeout 10 s,
  keep-alive 5 s (configurable within bounds). JSON only (415 otherwise).
- Responses carry `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.

## Not here yet (later tasks)

Database and schema (BE-02), OTP and `MessageSender` with its sandbox adapter
(BE-03), sessions (BE-04), consent (BE-05) and everything after.
