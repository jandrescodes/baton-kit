# Testing: what to test, how, and when a test is worth it

A test earns its place by the risk it covers. A suite that passes but cannot
fail proves nothing: after writing a test for a rule, break the rule on purpose
and confirm the test fails.

## Situation → practice → when NOT to apply

| Situation (found in the real work)                             | Practice                                                                                             | Do NOT when                                                                             |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| Changing code nobody fully understands                         | Characterization tests first (pin what it does today), then change it                                | The behavior is already specified and covered.                                          |
| Pure logic with branches and edge cases                        | Unit tests, parametrized by table: empty, zero, boundaries, very large, unicode, time zones          | Trivial code with no branches.                                                          |
| Code that talks to a database, HTTP or the filesystem          | Integration tests against the real thing (a real database, with a rollback or a reset), few but real | A mock would be faster and the integration is covered elsewhere. Mocks hide mismatches. |
| Tests full of mocks that break on every refactor               | Test behavior through the public interface; prefer fakes; mock only boundaries you own               | The interaction itself is the requirement (the email is sent once).                     |
| A third-party API or another tool's output is read             | Fixtures captured from the real thing, not invented, plus a few contract tests                       | The format is yours and documented.                                                     |
| A bug report arrives                                           | Write the failing test first, then fix, so it cannot return                                          | It cannot be reproduced cheaply: record the manual steps in the fix.                    |
| Rules with clear inputs and outputs, design unclear            | Test-first (TDD): the test is the first user of the API                                              | An exploratory spike: learn, throw it away, then write tests.                           |
| Invariants over wide input (round-trip, ordering, idempotence) | Property-based tests that generate the inputs                                                        | A few fixed cases already cover the rule.                                               |
| The test passes whatever the code does                         | Mutation check: break the rule on purpose; a test that stays green is wrong                          | Always applies to rules about money, security or data deletion.                         |
| Flaky tests (time, order, randomness, shared state, network)   | Find the cause: inject the clock and seed, isolate state; quarantine with an owner and a date        | Always applies: retrying forever or deleting the test only hides the cause.                                    |
| Time-dependent logic                                           | Inject the clock; test month ends, leap days, daylight saving and time zones                         | The logic uses no dates.                                                                |
| Protected actions, deletes and double submits                  | Negative tests: forbidden, not found, duplicated request; one per protected route                    | Public read-only endpoints.                                                             |
| The suite is slow and nobody runs it                           | Many fast unit tests, fewer integration, very few end-to-end; run in parallel                        | A tiny project where the whole suite takes seconds.                                     |
| Interfaces (web, mobile)                                       | Test what the user does (labels, roles, flows); a few end-to-end tests for critical journeys         | Internal styling details.                                                               |
| Test data piles up or collides                                 | Builders or factories with a unique, reserved marker; clean up only what carries the marker          | Read-only reference data seeded once and never changed by tests.                                             |
| A coverage number is the goal                                  | Use coverage to find untested risk, not as a target                                                  | A gate agreed by the team that still requires meaningful tests.                         |

## Principles as lenses

| Principle                      | Look for                                                                 | Brake / do NOT when                     |
| ------------------------------ | ------------------------------------------------------------------------ | --------------------------------------- |
| Test behavior, not structure   | Tests that assert private calls and order                                | The order is the behavior.              |
| Fast, independent, repeatable  | Tests that need another test, a clock, the network or a specific machine | A deliberate slow suite run separately. |
| One reason to fail             | A test that checks five rules and tells you nothing when it breaks       | A scenario test that follows one flow.  |
| Readable: arrange, act, assert | A reader cannot see what is being proved                                 | -                                       |
| Tests are code                 | Copy-pasted setup, magic numbers, no names that explain intent           | -                                       |
| A failure must say why         | `assertTrue(false)` messages, giant snapshots no one reads               | A snapshot that is small and reviewed.  |
| Test at the cheapest level     | An end-to-end test for a rule a unit test could check                    | The integration is the risk.            |
