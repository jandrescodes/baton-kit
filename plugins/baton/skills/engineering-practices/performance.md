# Performance and concurrency

Make it correct, then measure, then change one thing. Concurrency is the part
of performance that breaks correctness, so the two live together.

## The method

1. **Define the target.** A number and a percentile (for example p95 under 300 ms
   at 200 requests per second), or a memory limit. No target, no "slow".
2. **Measure a baseline** with realistic data and load.
3. **Find the bottleneck** with a profiler, traces, a query plan or logs, not a guess.
4. **Change one thing**, measure again, keep it only if it helped.
5. **Keep a guard**: a benchmark or alert on the critical path so it does not creep back.

## Performance: situation → practice → when NOT to apply

| Situation (found in the real work)                          | Practice                                                                                            | Do NOT when                                                |
| ----------------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| "It is slow" with no numbers                                | Pick the metric and target, measure a baseline under realistic load                                 | A visible, obvious defect you can fix in minutes.          |
| Guessing which part is slow                                 | Profile (CPU, memory, traces, `EXPLAIN`); fix the largest share first                               | Never skip the measurement.                                |
| A loop makes a query or a call per item                     | Batch, join or prefetch; compare the query count before and after                                   | A handful of items that will never grow.                   |
| Work grows faster than the data (nested loops over lists)   | A better structure (hash map or set, index, sort then merge); check the complexity at the real size | `n` is small and bounded.                                  |
| The same work is repeated with the same inputs              | Memoize or cache with an invalidation rule (see `design-guide`'s `backend.md`)                                       | The cost was never measured, or the result must be fresh.  |
| Responses and payloads are huge                             | Pagination, field selection, compression, streaming                                                 | Small, bounded responses.                                  |
| Independent calls run one after another                     | Run them in parallel and wait for all; set timeouts                                                 | They share a rate limit or must be ordered.                |
| The average looks fine and users complain                   | Look at percentiles (p95, p99): queues, cold starts, garbage collection, a slow dependency          | A batch job where only total time matters.                 |
| Throughput and latency pull in opposite directions          | Batching raises throughput and hurts latency; choose by the requirement and say which               | There is no requirement yet: ask.                          |
| The load test says everything is fine and production is not | Production-like data volume, concurrency, cold and warm starts; test a copy, not live production    | A quick smoke test with a stated limit.                    |
| Performance slowly gets worse                               | A benchmark or latency alert on the critical path in CI or monitoring, judged on a trend            | Noisy shared CI hardware: compare trends, not single runs. |
| A whole dataset is loaded into memory                       | Stream, iterate with a cursor, bound caches by size and age                                         | The data is small and bounded.                             |
| Unsure whether it is waiting or computing                   | I/O-bound: overlap the waits (async, concurrency). CPU-bound: a better algorithm or more processes  | Mixing both fixes before measuring.                        |
| A micro-optimization makes code harder to read              | Keep the readable version unless a profile shows it matters                                         | A measured hot path.                                       |

## Concurrency: situation → practice → when NOT to apply

| Situation (found in the real work)                                     | Practice                                                                                                  | Do NOT when                                                          |
| ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| State is shared and changed by several threads, workers or requests    | Avoid sharing: immutable data, per-request state, message passing; if shared, give it one owner or a lock | The state is read-only after startup.                                |
| Check, then act (read a value, decide, write it back)                  | One atomic operation: an atomic `UPDATE`, a unique constraint, compare-and-swap or a lock                 | A single writer by construction.                                     |
| Two users or workers edit the same record                              | Optimistic locking with a version, or a row lock for short critical sections                              | Append-only data.                                                    |
| The same job can be processed twice                                    | Idempotent consumers plus a dedupe key and a lease or visibility timeout                                  | The effect is naturally repeatable.                                  |
| Deadlocks or "it hangs sometimes"                                      | A fixed lock order, short locks, no I/O while holding one, timeouts on acquiring                          | A single lock.                                                       |
| One task or thread per item, with no limit                             | Bounded pools or semaphores; bounded queues with backpressure (slow or reject the producer)               | A small fixed number of items.                                       |
| Failures trigger synchronized retries that overload the dependency     | Exponential backoff with jitter and a retry budget; a circuit breaker for a hot dependency                | An operation that must not be retried.                               |
| Async code freezes because one call blocks                             | Keep the event loop free: move CPU-bound or blocking work to workers                                      | A script that runs one thing.                                        |
| Order matters across messages                                          | Partition by key so related messages are handled in order; do not assume global order                     | Order does not matter.                                               |
| Shutdowns lose work, or operations hang forever                        | Deadlines and cancellation passed down; graceful shutdown that drains in-flight work                      | A disposable batch job.                                              |
| A race only shows up in production                                     | Make it reproducible: stress with many iterations, barriers in tests, a race detector or sanitizer        | Deterministic, single-threaded code.                                 |
| A distributed lock is used for correctness                             | Prefer a database constraint or a fencing token; a lock needs an expiry and can still fail                | Best-effort deduplication where an occasional duplicate is harmless. |
| Many callers rebuild the same expired cache entry at once (a stampede) | Single-flight (one rebuilds, the rest wait), jittered expiry, serve stale while refreshing                | Cheap to rebuild.                                                    |
| Isolation level or transaction scope was never chosen                  | Choose the isolation level on purpose for each critical operation; keep transactions short                | Read-only reporting that accepts slightly stale data.                |

## Principles as lenses

| Principle                        | Look for                                                              | Brake / do NOT when                             |
| -------------------------------- | --------------------------------------------------------------------- | ----------------------------------------------- |
| Measure, do not guess            | An optimization with no before and after                              | -                                               |
| Correct first, then fast         | Speed bought by dropping a check or an invariant                      | -                                               |
| Design for the tail              | Averages used to judge user experience                                | Throughput-only batch work.                     |
| Bound everything                 | Queues, pools, retries, memory, time and payloads with no upper limit | A bounded-by-construction local script.         |
| Avoid shared mutable state       | A global, a singleton with state, a cache mutated from many places    | Guarded by one owner or a lock, on purpose.     |
| Make operations idempotent       | An effect that doubles when repeated                                  | A truly one-shot operation guarded another way. |
| Prefer simple concurrency models | Hand-rolled locks and flags where a queue or a worker would do        | A measured need for finer control.              |
| Architecture before micro-tuning | Tuning loops while the design makes a network call per item           | The design is already sound.                    |
