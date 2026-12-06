#!/usr/bin/env pwsh
# Runs the integration tests, which run the tools against real git repositories.
# They use the `.Integration.ps1` extension so a plain `Invoke-Pester` skips them.
Param(
    [Parameter()][string[]] $Path = @("$PSScriptRoot"),
    [Parameter()][string] $Output = 'Normal'
)

Import-Module Pester -MinimumVersion 5.0

$config = New-PesterConfiguration
$config.Run.Path = $Path
$config.Run.TestExtension = '.Integration.ps1'
$config.Run.Exit = $true
$config.Filter.Tag = 'Integration'
$config.Output.Verbosity = $Output
Invoke-Pester -Configuration $config
