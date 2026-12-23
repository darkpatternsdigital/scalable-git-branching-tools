#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter(Mandatory)][string] $target,
    [Parameter()][Alias('d')][Alias('dependency')][Alias('dependencies')][String[]] $dependencyBranches,
    [Parameter()][Alias('message')][Alias('m')][string] $comment,
    [switch] $force,
    [switch] $allowOutOfDate,
    [switch] $allowNoDependencies,
    [switch] $dryRun
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/input.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/scripting.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

Invoke-JsonScript -scriptPath "$PSScriptRoot/git-rc.json" -params @{
    branchName = $target;
    dependencyBranches = Expand-StringArray $dependencyBranches;
    force = [boolean]$force;
    allowOutOfDate = [boolean]$allowOutOfDate;
    allowNoDependencies = [boolean]$allowNoDependencies;
    comment = $comment ?? '';
} -dryRun:$dryRun

Stop-CommandLog
