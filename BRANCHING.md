# Branching strategy

This repo publishes the tools from one line. Users install by cloning a line or pinning a release tag, so branches exist only to isolate changes until they merge.

_Model: [A scalable Git branching model, Revisited](https://dekrey.net/articles/scalable-git-branching-model-revisited/)_

## Maintained service lines

**Latest version**: `line/v0`
The only line; it carries the newest 0.x release. Each release is a full version tag (`v0.1.0`) plus the floating `v<major>` and `v<major>.<minor>` tags, all on the line. A new major gets its own `line/v<major>`, which depends on the previous line while that one is maintained.
_Avoid_: `main` (frozen; kept only until existing installs have migrated), `master`, `release/*` branches, branches named `v<major>` (they would clash with the floating tags)

## Release cadence

**Per change**:
Each merged change can be tagged as a release on its own. **Release candidates** are not used.
_Avoid_: scheduled batch releases

## Naming

Prefix the slug with the GitHub issue number when one exists, for example `feature/12-git-new-from-current`; branches without an issue omit it.

**Feature**: `feature/[<issue>-]<slug>`
The default for code changes: new or changed behaviour, refactors and improvements.
_Avoid_: `refactor/`, `improve/`, unprefixed branch names

**Bug fix**: `bugfix/[<issue>-]<slug>`
A **Feature** sub-type that corrects existing behaviour without adding new behaviour.
_Avoid_: `fix/`, `hotfix/`

**Infrastructure**: `infra/[<issue>-]<slug>`
A **Feature** sub-type for CI, Docker, test infrastructure and dependency updates, kept separate so other work can depend on it.
_Avoid_: `ci/`, `chore/`

**Integration**: `integrate/<a>-<b>`
Named after the slugs (or issue numbers) of the conflicting dependencies.
