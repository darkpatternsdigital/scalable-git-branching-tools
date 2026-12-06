#!/usr/bin/env pwsh
# Runs the integration tests, which run the tools against real git repositories.
# They use the `.Integration.ps1` extension so a plain `Invoke-Pester` skips them.
Param(
    [Parameter()][string[]] $path = @("$PSScriptRoot"),
    [Parameter()][ValidateSet('None', 'Normal', 'Detailed', 'Diagnostic')][string] $verbosity = 'Normal'
)

Import-Module Pester -MinimumVersion 5.0

$config = New-PesterConfiguration
$config.Run.Path = $path
$config.Run.TestExtension = '.Integration.ps1'
# Not Run.Exit: Pester would call `exit` from its own module, which closes an
# interactive shell. Exiting from this script only ends the script.
$config.Run.PassThru = $true
$config.Output.Verbosity = $verbosity
$result = Invoke-Pester -Configuration $config
exit ($result.Result -eq 'Passed' ? 0 : 1)
