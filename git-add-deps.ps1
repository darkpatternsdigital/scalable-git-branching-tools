#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter(Mandatory, Position=0)][Alias('d')][Alias('dependency')][Alias('dependencies')][String[]] $dependencyBranches,
    [Parameter()][String] $target,
    [Parameter()][Alias('message')][Alias('m')][string] $comment,
    [switch] $dryRun
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/input.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/scripting.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

Invoke-JsonScript -scriptPath "$PSScriptRoot/git-add-deps.json" -params @{
    target = ($target ? $target : (Get-CurrentBranch ?? ''));
    dependencyBranches = Expand-StringArray $dependencyBranches;
    comment = $comment ?? '';
} -dryRun:$dryRun

Stop-CommandLog
