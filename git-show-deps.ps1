#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter()][String] $target,
    [switch] $recurse,
    [switch] $includeRemote,
    [switch] $noFetch,
    [switch] $quiet
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/input.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/scripting.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

Invoke-JsonScript -scriptPath "$PSScriptRoot/git-show-deps.json" -params @{
    target = ($target ? $target : (Get-CurrentBranch ?? ''));
    recurse = $recurse;
    includeRemote = $includeRemote;
} -dryRun:$dryRun -noFetch:$noFetch -quiet:$quiet

Stop-CommandLog
