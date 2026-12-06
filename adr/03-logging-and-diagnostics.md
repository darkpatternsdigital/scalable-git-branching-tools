# Logging and Diagnostics

_Status: proposed_

When a command fails, the tools print every git call's output to the console,
then a one-line error with no cause and no fix. When a command succeeds, that
output is discarded and nothing says what changed. Exit codes, arguments and
working directories are never recorded, and some git calls bypass the log
entirely. This makes obscure git failures hard to debug, and leaves engineers
without next steps when they must act by hand, such as resolving a conflict.

This ADR sets how the tools record what they do, how they report problems, and
what automation can read back. It builds on the local and finalize actions of
[ADR 02](./02-code-organization.md).

## Every git call goes through the process log

Every git call runs inside an `Invoke-ProcessLogs` script block. That includes
calls in `Configuration`, `Set-GitFiles`, `git-tool-config` and the migrations,
which call git directly today, and the git processes that `Invoke-WriteBlob` and
`Invoke-WriteTree` start through `Invoke-PipeToProcess`. A test parses the
non-test code and fails if it finds a `git` command outside an
`Invoke-ProcessLogs` block.

For each call, the process log records the description (the git command line),
the working directory, the exit code, stdout, stderr and the duration.

Call sites keep calling `git` inside the script block, rather than passing
arguments to a new `Invoke-Git` function. This keeps every existing mock, which
replaces `git` within the calling module, working unchanged. Real-git coverage
comes from the integration tests (#14).

## Each command writes a log file

Each command writes its process log to a file:

    <git common dir>/scaled-git/logs/<UTC timestamp>-<command>.log

- **Location.** Using the git common dir (`git rev-parse --git-common-dir`)
  keeps the logs with the repository they describe, shared by its worktrees, and
  never committed. If the command is not running inside a repository, the logs
  go to `scaled-git/logs` in the system temp folder.
- **Contents.** A header records the command line with its parameters, the
  tools version (the tools clone's commit and nearest tag), the git and
  PowerShell versions, the OS, the working directory and the start time. Then
  each git call follows, in order, with the fields above. The file ends with the
  diagnostics and whether the command succeeded.
- **Format.** Plain text, readable by people and agents without tooling.
- **Written as the command runs.** Each git call is appended when it finishes, so
  a crash still leaves a log.
- **Retention.** Each command keeps the 20 newest log files and deletes older
  ones.
- **Redaction.** Credentials are removed before writing: the user and password
  in URLs (`https://user:token@host` becomes `https://***@host`) and the values of
  `Authorization` headers.
- **Never fatal.** If the log cannot be written, the command continues and warns
  once.

## Console output

- **Success:** the command's normal output, unchanged. Summaries of what changed
  come later (#18).
- **Failure:** warnings and errors, each error with its next steps, then
  `Full log: <path>`. The process log is no longer printed to the console.
- **`-Verbose`:** each git call is written with `Write-Verbose` as it finishes:
  the command line, exit code and output. The root scripts gain
  `[CmdletBinding()]`, so `-Verbose` is PowerShell's own common parameter rather
  than a custom switch.

`[CmdletBinding()]` makes PowerShell reject parameters a script does not
declare. Today, scripts silently ignore them, so a mistyped parameter name may
now fail where it was ignored before.

## Diagnostics are records with next steps

A diagnostic is a record:

    @{ level; code; message; details; nextSteps }

- `level` is `error` or `warning`.
- `code` is a stable kebab-case identifier, such as `branch-not-pushed` or
  `dirty-working-tree`. Codes are part of the `-PassThru` result, so a published
  code is not renamed or reused.
- `message` is one sentence for people.
- `details` holds the values the message refers to, such as branch names, the
  remote or conflicting files.
- `nextSteps` lists what to do: commands to run, or decisions to make.

The message and next steps for each code are kept in one catalogue module and
filled in from `details`, so the wording stays consistent and tests can check
codes instead of strings. `Add-ErrorDiagnostic` and `Add-WarningDiagnostic`
keep working for messages not yet in the catalogue. Unexpected exceptions become
an `unexpected-error` diagnostic.

**Checks are reported together.** Local actions that only check state
(`assert-*` and `validate-*`, and the clean working tree check before finalize
actions) are registered as checks. `Invoke-Script` runs consecutive checks
before stopping, so a single run reports every failed check. Scripts list their
checks before the actions that compute changes.

## Results for automation

Each command accepts `-PassThru`. With it, the command writes one result object
to the pipeline:

    @{ command; success; diagnostics; logPath }

The object is written even on failure, before the command exits with code 1.
With `-PassThru`, the command's usual text goes to the console only, so the
result object is the only pipeline output. Without `-PassThru`, output and exit
codes are unchanged, because automation already parses them. Automation that
needs JSON pipes the object to `ConvertTo-Json`.

The result object's shape is a public interface: fields are added, such as
`changes` (#18) and `conflicts` (#17), but never removed or renamed.

## Considered options

- **Logs in the system temp folder.** Rejected: hard to find for a given
  repository, mixed across repositories, and cleaned up at unpredictable times.
  The temp folder is only the fallback outside a repository.
- **A new `Invoke-Git` function that takes arguments.** It would make the
  logging seam explicit, but it would change every call site and every mock in
  the unit tests. The script-block approach plus a test that finds direct calls
  gets the same coverage.
- **A `-json` switch.** Rejected: `-PassThru` returns objects that PowerShell
  callers use directly, and `ConvertTo-Json` covers callers that need JSON.
- **A custom `-verbose` switch.** Rejected in favour of `[CmdletBinding()]` and
  PowerShell's own `-Verbose`.
