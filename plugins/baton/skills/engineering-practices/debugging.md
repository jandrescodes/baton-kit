# Debugging: from symptom to root cause

Debugging is a method, not a talent. Evidence first, one change at a time, and
the bug is in your code until you have proof it is somewhere else.

## The method

1. **Reproduce.** Get the smallest repeatable case; record the exact input,
   version and environment. If you cannot reproduce it, you cannot know you fixed it.
2. **Observe.** Read the whole error and the first frame that is your code;
   look at logs, a trace, the query plan or a debugger. Do not guess yet.
3. **Hypothesize.** Write one falsifiable guess ("the cache returns a stale row").
4. **Narrow.** Bisect: halve the code path, the input, the config or the commits
   until the cause is in a small place.
5. **Test the hypothesis** by changing one thing and predicting the result.
6. **Find the cause, not the symptom.** Ask why until the answer is a decision or
   a missing rule, not a line that crashed.
7. **Fix, then prove it.** Add a test that fails without the fix. Revert the fix
   once and watch the failure return.
8. **Leave a trace.** A clear commit message, and a note where the team looks
   (`AGENTS.md`, a runbook) if the cause was a convention or a trap.

## Symptom → technique → when NOT to apply

| Symptom                                              | Technique                                                                                                    | Do NOT when                                                   |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------- |
| It worked before and is broken now                   | `git bisect` with a failing test or command as the oracle                                                    | No known good commit: bisect the input or the config instead. |
| Works on my machine, fails in CI or production       | Diff the environments: versions, config, data, time zone, locale, permissions, case-sensitive paths          | Always applies: do not assume the environments are the same.                               |
| Intermittent failure                                 | Capture it when it fails (logs with a correlation id); look for shared state, time, ordering, concurrency    | Always applies: sleeps and retries only hide it.                      |
| A wrong value shows up at the end of a long pipeline | Binary search: inspect the value at the middle, then the half that is wrong; assert the invariants           | A pipeline of two steps.                                      |
| It is slow                                           | Measure first (profiler, `EXPLAIN`, traces); fix the biggest cost, measure again                             | Always applies: do not optimize without a measurement.                         |
| Memory grows over time                               | Compare heap snapshots; look at caches, listeners and unbounded collections                                  | A one-off peak that does not accumulate.                      |
| The error message is vague                           | Read the full trace bottom to top; search the exact message; read the library's source and its version notes | The message already names the cause.                          |
| It cannot be reproduced                              | Add the logging that would answer the question and wait; ask for the exact steps and the data involved       | You can reproduce it: do that instead of waiting.             |
| The fix works but you do not know why                | Keep digging: revert it and see if the failure returns; explain it in one sentence                           | Always applies: do not ship a fix you cannot explain.                          |
| Adding a log makes the bug disappear (a "heisenbug") | Suspect timing or concurrency; use non-intrusive tracing, or reason about the ordering                       | Single-threaded, deterministic code.                          |
| An incident is in progress                           | Mitigate first (roll back, turn the flag off), keep a timeline, diagnose after, then a blameless review      | A bug with no users affected.                                 |
| An unfamiliar codebase                               | Trace one request end to end; read the tests; step through with a debugger                                   | The area is small and well documented.                        |

## Principles as lenses

| Principle               | Look for                                                                       | Brake / do NOT when                             |
| ----------------------- | ------------------------------------------------------------------------------ | ----------------------------------------------- |
| Evidence over intuition | A fix applied because it "feels right"                                         | An obvious typo you can see.                    |
| One change at a time    | Three edits made together, and no idea which one helped                        | -                                               |
| Minimal reproduction    | A bug debugged inside the full application                                     | The bug only appears at scale.                  |
| Read the actual error   | A log skimmed and a guess made                                                 | -                                               |
| Suspect your code first | Blaming the compiler, the framework or the database before checking your input | A known upstream bug, confirmed by its tracker. |
| Root cause, not symptom | A `try/catch`, a null check or a retry added to silence the failure            | A documented, deliberate fallback.              |
