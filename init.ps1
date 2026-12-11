#!/usr/bin/env pwsh

Import-Module -Scope Local "$PSScriptRoot/utils/framework.psm1"

$dir = $PSScriptRoot -replace '\\','/' -replace ' ', '\ '

function Set-ToolAlias([string] $name, [string] $script) {
    Invoke-ProcessLogs "git config alias.$name !$dir/$script" -quiet {
        git config "alias.$name" "!$dir/$script"
    }
}

# Configure tool settings
Set-ToolAlias tool-config git-tool-config.ps1

# Allow self-updating on the current branch
Set-ToolAlias tool-update git-tool-update.ps1

# Check the dependency branch configuration for branches that no longer exist
Set-ToolAlias tool-audit-prune git-tool-audit-prune.ps1

# Check the dependency branch configuration for references to deeper dependencies and simplify
Set-ToolAlias tool-audit-simplify git-tool-audit-simplify.ps1

# Create a new branch
Set-ToolAlias new git-new.ps1

# Update current branch from its dependency/parent branches
Set-ToolAlias pull-deps git-pull-deps.ps1

# List branches directly dependants from a branch
Set-ToolAlias show-dependants git-show-dependants.ps1

# List branches directly dependency from a branch
Set-ToolAlias show-deps git-show-deps.ps1

# Adds an dependency branch
Set-ToolAlias add-deps git-add-deps.ps1

# Build a release candidate from other branches
Set-ToolAlias rc git-rc.ps1

# Rebuild a branch from its dependencies
Set-ToolAlias rebuild-rc git-rebuild-rc.ps1

# Verify that a branch has all of its dependency up-to-date
Set-ToolAlias verify-updated git-verify-updated.ps1

# Refactor dependency branches to redirect dependencies from "source" to "target"
Set-ToolAlias refactor-deps git-refactor-deps.ps1

# Release an RC branch to a service line
Set-ToolAlias release git-release.ps1

# Get the git version and warn about older versions
$fullVersion = Invoke-ProcessLogs "git version" -quiet { git version } -allowSuccessOutput
[double]$ver = ((($fullVersion -split ' ')[2]) -split '\.',3 | Select-Object -First 2) -join '.'
if ($ver -lt 2.41) {
    throw "Git version installed should be at least 2.41 (found '$fullVersion'); unexpected issues may occur. Please update git."
}
