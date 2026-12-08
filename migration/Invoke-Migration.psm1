Import-Module -Scope Local "$PSScriptRoot/../utils/framework.psm1"

$migrations = @(
    @{
        commit = "cd9b27ecd32526716f7b374ba05780ce49366cc8";
        script = {
            # This is a sample script. Unless someone manually checks out
            # 699e4b72 as main and runs `git tool-update`, no one will see or
            # run this script.

            Write-Host "Running migration, such as updating local configuration."

            # Migrations can do things like one-time `git config` changes in
            # case our keys change, or adding in dependency tracking support for
            # multiple remotes, etc. This should consider local only to being on
            # the given version; remote does not (at this time) have a version
            # indicator, and will need that to be added for migrations first.
        }
    }
    @{
        commit = "59880bc724c10717818512c1351f77c51582ca67";
        script = {
            # The service line moved from `main` to `line/v0`; `main` is
            # frozen. Move installs that track `main` onto `line/v0`. This runs
            # in the tools' directory, after `git tool-update` pulled `main`.
            $currentBranch = Invoke-ProcessLogs "git branch --show-current" -quiet {
                git branch --show-current
            } -allowSuccessOutput
            if ($currentBranch -ne 'main') { return }
            $remote = Invoke-ProcessLogs "git config branch.main.remote" -quiet {
                git config branch.main.remote
            } -allowSuccessOutput
            if (-not $remote) { return }

            Write-Host "git-tools moved from 'main' to 'line/v0'; switching this install to track $remote/line/v0."
            Invoke-ProcessLogs "git fetch $remote line/v0" { git fetch $remote line/v0 }
            # Each failure shows git's reason, since migrations report failures by throwing.
            if ($Global:LASTEXITCODE -ne 0) { Show-ProcessLogs; throw "Could not fetch line/v0 from $remote" }
            Invoke-ProcessLogs "git branch -m main line/v0" -quiet { git branch -m main line/v0 }
            if ($Global:LASTEXITCODE -ne 0) { Show-ProcessLogs; throw "Could not rename main to line/v0" }
            # `--set-upstream-to` is git's own option for the tracking branch (see
            # GLOSSARY.md); it is not a dependency, so don't rename it.
            Invoke-ProcessLogs "git branch --set-upstream-to $remote/line/v0 line/v0" -quiet {
                git branch --set-upstream-to "$remote/line/v0" line/v0
            }
            if ($Global:LASTEXITCODE -ne 0) { Show-ProcessLogs; throw "Could not track $remote/line/v0" }
        }
    }
)

function Invoke-Migration([Parameter(Mandatory)][String] $from) {
    foreach ($entry in $migrations.GetEnumerator()) {
        $newCommit = $entry.commit
        $scriptBlock = $entry.script

        $diff = Invoke-ProcessLogs "git rev-list --count ^$from $newCommit" -quiet {
            git rev-list --count ^$from $newCommit
        } -allowSuccessOutput
        if ($Global:LASTEXITCODE -ne 0) {
            Show-ProcessLogs
            throw "Unable to run migrations; could not detect what was previously included"
        }
        if ([int]$diff -gt 0) {
            Write-Debug "Running migration for $newCommit"
            & $scriptBlock
        } else {
            Write-Debug "Skipping migration for $newCommit"
        }
    }
}
Export-ModuleMember -Function Invoke-Migration
