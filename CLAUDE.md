# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

PowerShell 7+ git aliases (`git new`, `git pull-deps`, `git rc`, …) implementing the [Scalable Git Branching Model](https://dekrey.net/articles/scalable-git-branching-model-revisited/). Requires git 2.41+. `init.ps1`, run from inside a target repo, registers each `git-<name>.ps1` at the repo root as `git <name>` via local `git config alias.*`.

## Commands

```powershell
Invoke-Pester                                  # all unit tests (CI runs this on ubuntu, windows and macos)
Invoke-Pester -Path ./git-new.tests.ps1        # one test file
Invoke-Pester -Path ./git-new.tests.ps1 -FullNameFilter '*standard functionality*'  # one test
./reset.ps1                                    # unload this repo's cached modules after editing a .psm1
./integration/Invoke-IntegrationTests.ps1      # integration tests against real git (not run by plain Invoke-Pester)
./integration/Invoke-IntegrationTests.ps1 -Path ./integration/smoke.Integration.ps1  # one integration file
docker build .                                 # end-to-end: runs Pester, then every demos/demo-*.ps1 against real git
```

`Import-Module` caches modules in the session, so edits to `.psm1` files are not picked up until you run `./reset.ps1` or start a new `pwsh`.

Root `*.ps1` files must be committed with the execute bit (mode `100755`). CI fails on any `100644` `.ps1`. For a new script: `git update-index --chmod=+x <file>`.

## Architecture

Read `adr/01-principles.md` (scope: what the tools will and won't do) and `adr/02-code-organization.md` (the pipeline below) before changing behaviour.

### Scripts are thin; JSON scripts hold the logic

Each command `git-<name>.ps1` only validates and normalises input (e.g. `Expand-StringArray` splits comma-delimited strings, because git aliases from bash pass `[string[]]` as one string), then calls `Invoke-JsonScript` on its sibling `git-<name>.json`. `utils/scripting/Invoke-Script.psm1` runs that JSON in three stages:

1. **`local`**: actions run in order. They may run merges and inspect state, but **must not change any local or remote ref**. An action with an `id` exposes its result as `$actions['<id>'].outputs` to later actions. An optional `condition` skips the action.
2. **`finalize`**: actions with side effects (`set-branches`, `track`, `checkout`). With `-dryRun`, they are printed instead of executed.
3. **`output`**: strings written to stdout.

JSON string values are PowerShell expressions evaluated by `utils/scripting/ConvertFrom-Parameterized*` against `$params`, `$config` and `$actions` (e.g. `"$params.branchName"`, `"$($params.branchName) for ..."`). The `recurse` local action runs a secondary JSON script (e.g. `git-pull-deps.recurse.json`); see `utils/actions/local/Register-LocalActionRecurse.md`.

### Adding an action

- Local: `utils/actions/local/Register-LocalAction<Name>.psm1`, registered by type name in `utils/actions/Invoke-LocalAction.psm1`.
- Finalize: `utils/actions/finalize/Register-FinalizeAction<Name>.psm1`, registered in `utils/actions/Invoke-FinalizeAction.psm1`.
- Start from `utils/actions/template/` (module, `.mocks.psm1`, `.tests.ps1`).

### Module layout

`utils/<area>.psm1` re-exports every module in `utils/<area>/`. Areas: `input` (validation), `query-state` (config and read-only git queries), `git` (writes: trees, blobs, merges, checkout), `actions`, `scripting`, `framework` (diagnostics and process log), `core`. Scripts import the area module, not individual files.

### Dependency storage

A branch's dependencies ("upstreams") are committed to the repository itself, on a dedicated branch (default `$dependencies`, set by `scaled-git.dependencyBranch`). Other per-clone config lives under `git config scaled-git.*`: `remote`, `defaultServiceLine`, `atomicPushEnabled`. `utils/query-state/Configuration.psm1` reads it.

### Command log

Each command script has `[CmdletBinding()]` on its `Param` block, then `$VerbosePreference = 'SilentlyContinue'` before its imports, starts with `Start-CommandLog $PSCommandPath $PSBoundParameters` and `trap { Stop-CommandLog -failed -errorRecord $_; break }`, and ends with `Stop-CommandLog`. A new command script needs all of them, or it writes no log, never records its result, or floods `-Verbose` with module loading messages. `Start-CommandLog` turns on `-Verbose` output of each git call; on failure, `Stop-CommandLog` prints `Full log: <path>` instead of the process log, for both `Assert-Diagnostics` failures and thrown errors. Logs go to `<git common dir>/scaled-git/logs/`. `utils/framework/commandlog-framework.psm1` creates the file and its header; `utils/framework/processlog-framework.psm1` holds the open file and appends each git call and the result. Unit tests turn the log off: `Register-Framework` does it; a test that doesn't call it calls `Lock-CommandLog`.

### Errors

Errors go through a diagnostics list (`utils/framework/diagnostic-framework.psm1`: `Add-ErrorDiagnostic`, `Assert-Diagnostics`) rather than throwing. `Assert-Diagnostics` exits the process. Tests call `Register-Framework -throwInsteadOfExit` so it throws instead, and check `$fw.assertDiagnosticOutput`.

## Code comments

Don't write comments that describe what the next few lines, the function or the file do, or why they do it; the code and its names already say that. Add a comment only when a reader would otherwise likely change the code wrongly, such as a warning not to rename git's own `--set-upstream-to`.

## Testing conventions

- Every module `X.psm1` has `X.tests.ps1` beside it. Most also have `X.mocks.psm1`, which exports `Initialize-*` helpers that set up Pester mocks for that module and return them so tests can check them with `Invoke-VerifyMock $mocks -Times 1`.
- Test files dot-source `utils/testing.ps1`. It loads `utils/testing/Lock-Git.ps1`, which mocks `git` in every module to throw `Unmocked git command`, and blocks real process creation. Every git call in a unit test must be mocked explicitly, usually through the `Initialize-*` helpers.
- Command-level tests (`git-*.tests.ps1`) mock at the action level (`Initialize-LocalAction*`, `Initialize-FinalizeAction*`), not the raw git level.
- Real-git coverage comes from the integration tests in `integration/` (CI runs them on ubuntu, windows and macos in `pr-integration.yml`; Docker does not) and from `demos/demo-*.ps1`, which `docker build .` runs. Mocks match the exact git command line the code produces, so only real git catches a command git rejects.
- Integration tests are `integration/*.Integration.ps1` files, tagged `Integration`; the extension keeps them out of a plain `Invoke-Pester`. Each test calls `New-IntegrationRepo` (from `integration/Integration.psm1`) for a temp repo with a local bare remote and the aliases installed, runs the tools with `Invoke-GitAlias $repo new feature/b -d feature/a` or `Invoke-ToolScript $repo git-new.ps1 ...` (child processes, isolated from the user's git config; keep these helpers simple functions, or PowerShell takes tool options like `-d` as its own `-Debug`), checks state with `Get-RemoteBranches` / `Get-RemoteDependencies`, and calls `Remove-IntegrationRepo` afterwards. Never load `utils/testing.ps1` in them: it mocks `git`.

## Branching

Branch names, types and release cadence for this repo are in `BRANCHING.md`. The service line is `line/v0`, not `main`. `main` is frozen and kept only so existing installs can migrate: a migration in `migration/Invoke-Migration.psm1` moves them to `line/v0` on their next `git tool-update`. Don't push to `main`.

### Releasing

To release, push an annotated `vX.Y.Z` tag on the line. `.github/workflows/update-version-tags.yml` then moves the floating `vX.Y` and `vX` tags to the newest release in each group. Don't move those tags by hand; to resync them, run that workflow manually with the release tag.

`.github/workflows/release-cleanup.yml` runs `DarkPatternsDigital/scalable-git-branching-actions/release-cleanup` when a PR merges. It deletes the head branch and updates `$dependencies`, so PRs must use merge commits; the repo only allows merge commits.

## Pull requests

When you open a pull request, add the `needs-owner-review` label (`gh pr create --label needs-owner-review`, or `gh pr edit <number> --add-label needs-owner-review`). The repo owner removes it after review. This label is for PRs only; it is not a triage role.

Target the branch's dependency, so the diff shows only its own commits. If the branch depends on another unmerged branch (`git show-deps`), use that branch as `--base`, not the service line. With more than one unmerged dependency, ask which to target. Merge the dependency's PR first: merging a stacked PR first would merge it into its dependency. When the dependency merges, release-cleanup deletes it and re-points its dependants to the service line. Then point each dependant's PR at the service line if GitHub hasn't (`gh pr edit <number> --base line/v0`), and run `git pull-deps` on its branch so the PR diff is current again.

## User docs

Each command has a hand-written page in `docs/<name>.md`, linked from `README.md`. When you add or change parameters or aliases, update both the `.ps1` comment-based help and `docs/<name>.md`.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for darkpatternsdigital/scalable-git-branching-tools (via `gh`). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` at the repo root, ADRs in `adr/`. See `docs/agents/domain.md`.
