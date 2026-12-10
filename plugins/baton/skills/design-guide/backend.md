# Backend: APIs, security, reliability and operations

Server-side concerns beyond how the code is organized (for that, `code.md`) and
how data is shaped (`database.md`). Same rule: a smell found in the real code,
logs or traffic, never a rule applied by name. The brakes in `SKILL.md` apply
before any row.

## Smell → strategy → when NOT to apply

### API and HTTP

| Smell (found by reading)                                                      | Consider                                                                                              | Do NOT when                                                        |
| ----------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| Each endpoint returns errors in its own shape and status codes                | One error format (status, code, message, field errors) produced by a central exception handler        | A single endpoint.                                                 |
| A change to a response or field breaks clients you do not deploy together     | Additive-only changes, or a versioned API with a deprecation window                                   | An internal API whose only client ships in the same release.       |
| A list endpoint returns everything, or accepts any filter and sort            | Pagination (cursor for large or changing sets), a maximum page size, allowlisted filters and sorts    | A small bounded list.                                              |
| Handlers copy every request field into a model (mass assignment)              | An explicit allowlist: a request object/DTO that names the accepted fields                            | Never: assume users send fields you did not expect.                |
| A client that retries (or double-clicks) creates duplicate payments or orders | An idempotency key on the write, stored with its result                                               | The operation is naturally idempotent (a `PUT` of the same state). |
| A slow request makes the client wait or time out                              | Reply `202` with a job/status resource the client can poll, or notify when done                       | The work is fast.                                                  |
| A webhook is processed inside the request that receives it                    | Verify the signature, answer fast, enqueue, and dedupe by event id                                    | The processing is trivial and safe to repeat.                      |
| A costly or abusable endpoint has no limit                                    | Rate limiting per user, key or IP, with `429` and `Retry-After`                                       | A low-volume internal endpoint.                                    |
| Uploaded files are trusted by name or declared type                           | Check size and real type on the server, random names, store outside the web root or in object storage | Files that are never served back or executed.                      |
| The contract lives only in the heads of the people who wrote it               | A machine-readable contract (OpenAPI or schemas) and contract tests                                   | One internal caller and a handful of endpoints.                    |

### Security and operations

| Smell (found by reading)                                                                  | Consider                                                                                              | Do NOT when                                                  |
| ----------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| SQL built by concatenating input                                                          | Parameterized queries everywhere, including `ORDER BY` through an allowlist                           | Never.                                                       |
| An object is fetched by an id from the request and used without an ownership check (IDOR) | Authorize per object (policy or scoped query), not only per route                                     | Public data.                                                 |
| Passwords, sessions or tokens implemented by hand                                         | The framework's or a vetted library's hashing (argon2/bcrypt), sessions and token expiry and rotation | Always applies: hand-rolled crypto is never the smaller fix. |
| Cookie sessions with state-changing forms or `GET` actions and no token                   | CSRF tokens or `SameSite` cookies, no state change on `GET`, a CORS allowlist                         | A pure token-based API with no cookies.                      |
| User-supplied URLs are fetched or redirected to                                           | An allowlist of hosts, blocking internal address ranges (SSRF)                                        | Fixed, trusted destinations.                                 |
| Secrets in the repository, in images or in logs                                           | Environment or a secret store, rotation, and redaction in logs; `.env` never committed                | Never: if one leaked, rotate it.                             |
| A failure leaves nothing to investigate                                                   | Structured logs with a request/correlation id, metrics (rate, errors, latency), health checks         | A throwaway script.                                          |
| A request loads every row or file into memory                                             | Stream, chunk or batch with a cursor                                                                  | Bounded and small.                                           |
| A deploy needs downtime or cannot be undone                                               | Backward-compatible changes (see expand/contract in `database.md`), feature flags, a rollback plan    | A prototype with no users.                                   |

### Data, reliability and cost

| Smell (found by reading)                                                          | Consider                                                                                    | Do NOT when                                               |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- | --------------------------------------------------------- |
| Cross-cutting wrapping (transaction, lock, logging) copy-pasted around operations | Execute-around helper, decorator or middleware                                              | It happens once.                                          |
| The same validation rules rewritten per endpoint                                  | One validation object at the boundary                                                       | A single endpoint.                                        |
| Slow work (mail, reports, imports) runs inside the request                        | A queue/job, with retries that are safe to repeat                                           | It is fast and the user needs the result right now.       |
| A DB write and a message or call to another system must both happen               | Transactional outbox (write the event with the data, publish afterwards)                    | Best effort is acceptable, or there is one system.        |
| Calls to an unreliable external service with no limits                            | Timeout, bounded retry with backoff, and an idempotency key; a circuit breaker if it is hot | An in-process call, or a cheap read that can simply fail. |
| An expensive read repeated with the same inputs, and measured to be a problem     | A cache with an explicit invalidation rule and a TTL                                        | The read must be fresh, or the cost was never measured.   |
| Reports and screens slow down because they share the write model's shape          | A read model, view or query object tuned for reading (CQRS-lite)                            | Small data, or the read and write shapes match.           |
| Settings read from the environment inline all over the code                       | One config object built at startup and injected                                             | A script with two settings.                               |

## Principles as lenses

| Principle                        | Look for                                                                            | Brake / do NOT when                                     |
| -------------------------------- | ----------------------------------------------------------------------------------- | ------------------------------------------------------- |
| Least privilege, secure defaults | Broad permissions, open-by-default endpoints, secrets in code                       | -                                                       |
| Make it observable               | A failure that leaves no log, metric or trace to find it                            | A throwaway script.                                     |
| Design for failure               | Calls with no timeout, no retry limit, and no plan when the dependency is down      | An in-process call.                                     |
| Idempotent by default            | Writes that duplicate their effect when repeated                                    | A truly one-shot operation that is guarded another way. |
| Defense in depth                 | One check (the UI, one route, one layer) as the only barrier                        | -                                                       |
| Stateless processes              | Per-request state kept in memory or on local disk, which breaks the second instance | A single instance by decision.                          |
| Config separate from code        | Environment-specific values and secrets in the source                               | Constants that never change per environment.            |
| Explicit contracts               | Behavior callers depend on that is written nowhere                                  | An internal function with one caller.                   |
| Backward compatible by default   | Renames or removals shipped in one step to a live system                            | A system stopped during the change, by agreement.       |
