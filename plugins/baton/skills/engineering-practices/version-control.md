# Version control: commits, branches, review and releases

History is documentation and a safety net. Keep changes small enough to review,
revert and bisect, and never rewrite history other people already have.

## Situation → practice → when NOT to apply

| Situation (found in the real work)                             | Practice                                                                                                               | Do NOT when                                                              |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| One commit mixes a refactor, a feature and formatting          | Atomic commits: one logical change each, with its tests, and the build passes at every commit                          | A first import of existing code.                                         |
| Messages like "fix stuff"                                      | A one-line subject in the imperative (type and scope if the repo uses them) and, if needed, a body saying why          | A repository with its own written convention: follow it.                 |
| Mass formatting or renames mixed with logic changes            | A separate commit for the mechanical change; list it in `.git-blame-ignore-revs`                                       | A tiny file.                                                             |
| A pull request nobody wants to review                          | Small and single-purpose; context and test evidence in the description; stack dependent PRs                            | A mechanical change (rename, generated code) that is large but isolated. |
| Review turns into a style debate                               | Automate style with a formatter and linter in CI; reviewers look at correctness, design, tests and security            | There is no automation yet: start with that.                             |
| A branch lives for weeks and keeps conflicting                 | Short-lived branches; merge or rebase the main branch often; hide unfinished work behind a flag                        | A release branch for a version that is still supported.                  |
| A secret was committed                                         | Rotate it first, then remove it from history; add secret scanning and ignore rules                                     | Never: deleting it in a later commit does not help.                      |
| History on a shared branch needs fixing                        | Add a revert or a fix commit; rebase and amend only what is not published; use `--force-with-lease` on your own branch | Never force-push a shared branch.                                        |
| Choosing how to merge                                          | One strategy per repository, written down: squash (noisy branches), merge commit (keep context), rebase (linear)       | The team already agreed on one.                                          |
| A bug appeared and nobody knows when                           | `git bisect` with a test as the oracle (see `debugging.md`)                                                            | There is no known good commit.                                           |
| Work seems lost                                                | `git reflog` shows where each ref was; recover before running anything else                                            | -                                                                        |
| A release                                                      | Semantic version in one place, a changelog entry, an annotated tag on the main branch after CI is green                | Never move or delete a published tag; publish a new version.             |
| Dependencies drift                                             | A lockfile committed for applications; automated update PRs, reviewed and tested                                       | A library that must support a wide version range.                        |
| Build output, large binaries or local config in the repository | Ignore rules; artifacts in a registry; large files in LFS or object storage                                            | A binary that is source (a fixture, an icon).                            |
| An urgent production fix                                       | Branch from the released tag, fix, tag, then merge the fix forward                                                     | The main branch is the release.                                          |
| Anyone can push to the main branch                             | Branch protection, required checks, code owners for sensitive areas                                                    | A personal repository.                                                   |

## Principles as lenses

| Principle                       | Look for                                                          | Brake / do NOT when                                 |
| ------------------------------- | ----------------------------------------------------------------- | --------------------------------------------------- |
| Small batches                   | Changes that take days to review or cannot be reverted alone      | An unavoidable large migration, done behind a flag. |
| The main branch is releasable   | A broken main, or "we'll fix it after merge"                      | -                                                   |
| History is documentation        | Commits that say what changed but never why                       | Throwaway branches that are squashed.               |
| Never rewrite published history | A rebase or force-push on a branch others have                    | A private branch no one else has pulled.            |
| Automate the boring parts       | Humans checking format, versions or links that a script can check | -                                                   |
| Review for design, not syntax   | Comments about spacing while the data model goes unquestioned     | -                                                   |
| Reversible by default           | A change you could not undo without a rewrite                     | -                                                   |
