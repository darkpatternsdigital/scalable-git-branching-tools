#!/usr/bin/env pwsh

<#
.SYNOPSIS
    Creates a new branch and checks it out from the specified branches

.PARAMETER branchName
    Specifies the name of the branch.

.PARAMETER comment
    Specifies a comment as part of the commit message for the dependency branch.

.PARAMETER dependencyBranches
    A comma-delimited list of branches (without the remote, if applicable). If not specified, assumes the default service line (see [tool-config](./tool-config.md).)

.PARAMETER dryRun
    If specified, only test merging, do not push the updates.
#>
[CmdletBinding()]
Param(
    [Parameter(Mandatory)][String] $branchName,
    [Parameter()][Alias('m')][Alias('message')][ValidateLength(1,25)][String] $comment,
    [Parameter()][Alias('d')][Alias('dependency')][Alias('dependencies')][String[]] $dependencyBranches,
    [switch][Alias('c')][Alias('fromCurrent')] $fromCurrentBranch,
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

[string[]] $dependencyBranches = Expand-StringArray $dependencyBranches
if ($fromCurrentBranch) {
    [string[]] $dependencyBranches = @($dependencyBranches; Get-CurrentBranch)
}

Invoke-JsonScript -scriptPath "$PSScriptRoot/git-new.json" -params @{
    branchName = $branchName;
    dependencyBranches = $dependencyBranches;
    comment = $comment ?? '';
} -dryRun:$dryRun

Stop-CommandLog
