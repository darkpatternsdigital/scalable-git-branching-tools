# Logging and Diagnostics

_Status: accepted_

The tools record every git call they make, so any failure can be debugged
after the fact. They report each problem with its cause and what to do next,
and they return a result object that automation can read. This builds on the
local and finalize actions of [ADR 02](./02-code-organization.md).

## Every git call goes through the process log

Every git call runs inside an `Invoke-ProcessLogs` script block, including git
processes started through `Invoke-PipeToProcess`. A test parses the non-test
code and fails if it finds a `git` command outside an `Invoke-ProcessLogs`
block.

For each call, the process log records the description (the git command line),
the working directory, the exit code, stdout, stderr and the duration.

Call sites call `git` inside the script block, rather than passing arguments to
a wrapper function, so unit tests can replace `git` within the calling module.
Integration tests cover real git.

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

- **Success:** the command's normal output.
- **Failure:** warnings and errors, each error with its next steps, then
  `Full log: <path>`. The process log stays in the file, not the console.
- **`-Verbose`:** each git call is written with `Write-Verbose` as it finishes:
  the command line, exit code and output. The root scripts use
  `[CmdletBinding()]`, so `-Verbose` is PowerShell's own common parameter rather
  than a custom switch. As a result, scripts reject parameters they don't
  declare.

## Diagnostics are records with next steps

A diagnostic is a record:

    @{ level; code; message; details; nextSteps }

- `level` is `error` or `warning`.
- `code` is a stable kebab-case identifier, such as `branch-not-pushed` or
  `dirty-working-tree`. Codes are part of the `-PassThru` result, so a published
  code is never renamed or reused.
- `message` is one sentence for people.
- `details` holds the values the message refers to, such as branch names, the
  remote or conflicting files.
- `nextSteps` lists what to do: commands to run, or decisions to make.

The message and next steps for each code are kept in one catalogue module and
filled in from `details`, so the wording stays consistent and tests can check
codes instead of strings. Unexpected exceptions become an `unexpected-error`
diagnostic.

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
result object is the only pipeline output. Without `-PassThru`, the text output
and exit codes are their own interface, which automation parses; `-PassThru`
sits alongside it rather than replacing it. Automation that needs JSON pipes the
object to `ConvertTo-Json`.

The result object's shape is a public interface: fields are added over time but
never removed or renamed.

## Considered options

- **Logs in the system temp folder.** Rejected: hard to find for a given
  repository, mixed across repositories, and cleaned up at unpredictable times.
  The temp folder is only the fallback outside a repository.
- **A wrapper function, such as `Invoke-Git`, that takes git's arguments.** It
  would make the logging seam explicit, but every unit test would have to mock
  the wrapper instead of `git`. Script blocks plus a test that finds direct calls
  give the same coverage.
- **A `-json` switch.** Rejected: `-PassThru` returns objects that PowerShell
  callers use directly, and `ConvertTo-Json` covers callers that need JSON.
- **A custom `-verbose` switch.** Rejected in favour of `[CmdletBinding()]` and
  PowerShell's own `-Verbose`.
