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
  Every call is reduced to `[fields, message]` *before* pino sees it, so pino
  can never promote `err.message` into `msg` (this covered Fastify's own
  "Reply was already sent" warning, which carries the raw URL). Only
  allowlisted keys pass, each with its own value check (UUID, IP, closed
  method list, route templates actually registered on the app, closed list of
  error types, error codes from closed Node and Fastify lists, any other code logged as `OTHER`); a failing value becomes
  `[redacted]`. Only allowlisted messages pass; anything else, including a
  missing message, becomes `redacted_message`. Errors are logged by type name
  and code only, never message or stack. The route template is logged, never
  the raw URL or query string. Bindings passed to `child()` and
  `setBindings()` (including `request.log.setBindings`) are filtered too.
- **Crashes**: `uncaughtException` and `unhandledRejection` are logged as
  `process_crashed` with error type and code only, then the process exits 1
  (no raw stack on stderr). The entry point is `src/main.ts`: it installs the
  handlers first and loads `server.ts` with a dynamic import, so import-time
  errors are covered too.
- **No unvalidated bodies**: only POST/PUT/PATCH may carry a body (and must
  declare a closed schema). A body on GET/HEAD/DELETE/OPTIONS is rejected with
  400 before parsing.
- **Limits**: body limit 16 KiB, request timeout 10 s, connection timeout 10 s,
  keep-alive 5 s (configurable within bounds). JSON only (415 otherwise).
- Responses carry `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.

## Not here yet (later tasks)

Database and schema (BE-02), OTP and `MessageSender` with its sandbox adapter
(BE-03), sessions (BE-04), consent (BE-05) and everything after.
