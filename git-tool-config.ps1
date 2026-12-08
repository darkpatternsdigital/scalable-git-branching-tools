#!/usr/bin/env pwsh

Param(
    [Parameter()][String] $remote,
    [Parameter()][String] $dependencyBranch,
    [Parameter()][String] $defaultServiceLine,
	[Switch] $enableAtomicPush,
	[Switch] $disableAtomicPush
)

Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"

$oldConfig = Get-Configuration

if ($remote -ne '') {
    if ((Invoke-ProcessLogs "git remote" -quiet { git remote } -allowSuccessOutput) -notcontains $remote) {
        throw "$remote not a valid remote for the repo."
    } else {
        Invoke-ProcessLogs "git config scaled-git.remote $remote" -quiet { git config scaled-git.remote $remote }
    }
    Write-Host "Set remote: $remote"
} else {
    $remote = $oldConfig.remote
    Write-Host "Using previous remote: $remote"
}

if ($dependencyBranch -ne '') {
    Invoke-ProcessLogs "git config scaled-git.dependencyBranch $dependencyBranch" -quiet { git config scaled-git.dependencyBranch $dependencyBranch }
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
    Invoke-ProcessLogs "git config scaled-git.defaultServiceLine $defaultServiceLine" -quiet { git config scaled-git.defaultServiceLine $defaultServiceLine }
    Write-Host "Set default service line: $defaultServiceLine"
} else {
    Write-Host "Using previous default service line: $($oldConfig.defaultServiceLine)"
}

if ($enableAtomicPush) {
	Invoke-ProcessLogs "git config scaled-git.atomicPushEnabled true" -quiet { git config scaled-git.atomicPushEnabled true }
	Write-Host "Enabling atomic push"
}

if ($disableAtomicPush) {
	Invoke-ProcessLogs "git config scaled-git.atomicPushEnabled false" -quiet { git config scaled-git.atomicPushEnabled false }
	Write-Host "Disabling atomic push"
}
