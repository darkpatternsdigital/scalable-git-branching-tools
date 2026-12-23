#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter()][String] $sourceBranch
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/git.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

try {
    Push-Location $PSScriptRoot
    try {
        Assert-CleanWorkingDirectory

        $currentBranch = Get-CurrentBranch

        Invoke-PreserveBranch {
            $oldCommit = Invoke-ProcessLogs "git rev-parse --verify HEAD" -quiet {
                git rev-parse --verify HEAD
            } -allowSuccessOutput

            if ($sourceBranch -ne '') {
                # Change branch
                Invoke-ProcessLogs "git checkout $sourceBranch" {
                    git checkout $sourceBranch
                }
                if ($Global:LASTEXITCODE -ne 0) {
                    throw "Could not switch to $sourceBranch"
                }
            } elseif ($currentBranch -eq $nil) {
                throw "Tools are not currently on a branch - you must specify one via -sourceBranch."
            } else {
                $sourceBranch = $currentBranch
            }
            Write-Host "Updating git-tools to latest on $($sourceBranch)"
            Invoke-ProcessLogs "git pull --ff-only" {
                git pull --ff-only
            }
            if ($Global:LASTEXITCODE -ne 0) {
                throw "Could not pull latest for $($sourceBranch)"
            }

            # Ideally, we'd force reloading of this, but it breaks mocks, and
            # realistically, this script is being run in its own scope due to
            # how git will invoke it. This should be safe.
            Import-Module -Scope Local "$PSScriptRoot/migration/Invoke-Migration.psm1"
            Invoke-Migration -from $oldCommit

            Write-Host $oldBranch
        } -onlyIfError

    } finally {
        Pop-Location
    }
    . $PSScriptRoot/init.ps1
} finally {
}

Stop-CommandLog
