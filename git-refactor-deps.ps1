#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter(Mandatory)][string] $source,
    [Parameter(Mandatory)][string] $target,
    [switch] $rename,
    [switch] $combine,
    [switch] $remove,
    [Parameter()][Alias('message')][Alias('m')][string] $comment,
    [switch] $dryRun
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/input.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/scripting.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

Invoke-JsonScript -scriptPath "$PSScriptRoot/git-refactor-deps.json" -params @{
    source = $source;
    target = $target;
    rename = $rename;
    combine = $combine;
    remove = $remove;
    comment = $comment ?? '';
} -dryRun:$dryRun

Stop-CommandLog
