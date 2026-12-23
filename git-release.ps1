#!/usr/bin/env pwsh

[CmdletBinding()]
Param(
    [Parameter(Mandatory)][Alias('sourceBranch')][String] $source,
    [Parameter(Mandatory)][Alias('targetBranch')][String] $target,
    [Parameter()][Alias('message')][Alias('m')][string] $comment,
    [Parameter()][String[]] $preserve = @(),
    [switch] $cleanupOnly,
    [switch] $force,
    [switch] $noFetch,
    [switch] $quiet,
    [switch] $dryRun
)

# -Verbose is read from $PSBoundParameters by Start-CommandLog; this keeps PowerShell's own module loading messages off the console.
$VerbosePreference = 'SilentlyContinue'

Import-Module -Scope Local "$PSScriptRoot/utils/input.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/query-state.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/utils/actions.psm1"

Start-CommandLog $PSCommandPath $PSBoundParameters | Out-Null
trap { Stop-CommandLog -failed -errorRecord $_; break }

[string[]] $preserve = Expand-StringArray $preserve

$diagnostics = New-Diagnostics
$config = Get-Configuration
if (-not $noFetch) {
    Update-GitRemote -quiet:$quiet
}

$commonParams = @{
    diagnostics = $diagnostics
}

# When cleaning up, branches may have already been deleted; they cannot be
# checked for being up-to-date, nor do they need to be deleted again.
function Test-BranchDeleted([string] $branch) {
    return $cleanupOnly -AND $null -eq (Get-BranchCommit (Get-RemoteBranchRef $branch))
}

# Assert up-to-date
# a) if $cleanupOnly, ensure no commits are in source that are not in target
# b) otherwise, ensure no commits are in target that are not in source
if (-not $force -AND -not (Test-BranchDeleted $source)) {
    Invoke-LocalAction @commonParams @{
        type = 'assert-updated'
        parameters = $cleanupOnly `
            ? @{ dependants = $target; dependency = $source }
            : @{ dependants = $source; dependency = $target }
    }
    Assert-Diagnostics $diagnostics
}

# $toRemove = (git show-deps $source -recurse) without ($target, git show-deps $target -recurse, $preserve)
$sourceDependency = Invoke-LocalAction @commonParams @{
    type = 'get-dependency'
    parameters = @{ target = $source; recurse = $true }
}
Assert-Diagnostics $diagnostics

$targetDependency = Invoke-LocalAction @commonParams @{
    type = 'get-dependency'
    parameters = @{ target = $target; recurse = $true }
}
Assert-Diagnostics $diagnostics

# get-dependency returns $null for a branch with no tracked dependencies, and
# `@(x) + $null` appends a $null entry that the [string[]] cast turns into ''.
# Drop empty entries so an untracked source does not add a branch named ''.
[string[]]$keep = (@($target) + $targetDependency + $preserve) | Where-Object { $_ }
[string[]]$toRemove = (@($source) + $sourceDependency) | Where-Object { $_ -AND $_ -notin $keep }
[string[]]$alreadyDeleted = $toRemove | Where-Object { Test-BranchDeleted $_ }

# Assert all branches removed are up-to-date, unless $force is set
if (-not $force) {
    foreach ($branch in $toRemove) {
        if ($branch -eq $source) { continue }
        if ($branch -in $alreadyDeleted) { continue }
        Invoke-LocalAction @commonParams @{
            type = 'assert-updated'
            parameters = @{ dependants = $cleanupOnly ? $target : $source; dependency = $branch }
        }
    }
    Assert-Diagnostics $diagnostics
}

# For all branches:
#    1. Replace $toRemove branches with $target
#    2. Simplify

$originalDependencies = Invoke-LocalAction @commonParams @{
    type = 'get-all-dependencies'
    parameters= @{}
}
Assert-Diagnostics $diagnostics

$resultDependencies = @{}
foreach ($branch in $originalDependencies.Keys) {
    if ($branch -in $toRemove) {
        $resultDependencies[$branch] = $null
        continue
    }

    if ($originalDependencies[$branch] | Where-Object { $_ -in $toRemove }) {
        $resultDependencies[$branch] = Invoke-LocalAction @commonParams @{
            type = 'filter-branches'
            parameters = @{
                include = @($target) + $originalDependencies[$branch]
                exclude = $toRemove
            }
        }
        Assert-Diagnostics $diagnostics
    }
}

$keys = @() + $resultDependencies.Keys
foreach ($branch in $keys) {
    if (-not $resultDependencies[$branch]) { continue }
    $resultDependencies[$branch] = Invoke-LocalAction @commonParams @{
        type = 'simplify-dependency'
        parameters = @{
            dependencyBranches = $resultDependencies[$branch]
            overrideDependencies = $resultDependencies
            branchName = $branch
        }
    }
    Assert-Diagnostics $diagnostics
}

$dependencyHash = Invoke-LocalAction @commonParams @{
    type = 'set-dependency'
    parameters = @{
        dependencyBranches = $resultDependencies
        message = "Release $($source) to $($target)$($comment -eq '' ? '' : " for $($params.comment)")"
    }
}
Assert-Diagnostics $diagnostics

# Finalize:
#    1. Push the following:
#        - Update $dependencies
#        - Delete $toRemove branches
#        - If not $cleanupOnly, push $source commitish to $target

$commonParams = @{
    diagnostics = $diagnostics
    dryRun = $dryRun
}

$resultBranches = @{
    "$($config.dependencyBranch)" = $dependencyHash.commit
}
foreach ($branch in $toRemove) {
    if ($branch -in $alreadyDeleted) { continue }
    $resultBranches[$branch] = $null
}
if (-not $cleanupOnly) {
    $resultBranches[$target] = Get-BranchCommit (Get-RemoteBranchRef $source)
}

Invoke-FinalizeAction @commonParams @{
    type = 'set-branches'
    parameters = @{
        branches = $resultBranches
    }
}
Assert-Diagnostics $diagnostics

Stop-CommandLog
