#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter()][String] $remote,
    [Parameter()][String] $dependencyBranch,
    [Parameter()][String] $defaultServiceLine,
	[Switch] $enableAtomicPush,
	[Switch] $disableAtomicPush
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

$oldConfig = Get-Configuration

function Set-ToolSetting([string] $key, [string] $value) {
    Invoke-ProcessLogs "git config $key $value" -quiet { git config $key $value }
    if ($LASTEXITCODE -ne 0) {
        throw "Could not set $key"
    }
}

if ($remote -ne '') {
    if ((Invoke-ProcessLogs "git remote" -quiet { git remote } -allowSuccessOutput) -notcontains $remote) {
        throw "$remote not a valid remote for the repo."
    } else {
        Set-ToolSetting scaled-git.remote $remote
    }
    Write-Host "Set remote: $remote"
} else {
    $remote = $oldConfig.remote
    Write-Host "Using previous remote: $remote"
}

if ($dependencyBranch -ne '') {
    Set-ToolSetting scaled-git.dependencyBranch $dependencyBranch
    Write-Host "Set dependency tracking branch: $dependencyBranch"
} else {
    Write-Host "Using previous dependency tracking branch: $($oldConfig.dependencyBranch)"
}

if ($defaultServiceLine -ne '') {
    $expected = $remote -eq $nil ? $defaultServiceLine : "$remote/$defaultServiceLine"
    $branches = $remote -eq $nil `
        ? (Invoke-ProcessLogs "git branch" -quiet { git branch --format '%(refname:short)' } -allowSuccessOutput) `
        : (Invoke-ProcessLogs "git branch -r" -quiet { git branch -r --format '%(refname:short)' } -allowSuccessOutput)
    if ($branches -notcontains $expected) {
        throw "$expected is not found"
    }
    Set-ToolSetting scaled-git.defaultServiceLine $defaultServiceLine
    Write-Host "Set default service line: $defaultServiceLine"
} else {
    Write-Host "Using previous default service line: $($oldConfig.defaultServiceLine)"
}

if ($enableAtomicPush) {
	Set-ToolSetting scaled-git.atomicPushEnabled true
	Write-Host "Enabling atomic push"
}

if ($disableAtomicPush) {
	Set-ToolSetting scaled-git.atomicPushEnabled false
	Write-Host "Disabling atomic push"
}

Stop-CommandLog
