Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/Configuration.psm1"

function Get-DependencyBranch(
    [switch] $fetch
) {
    $config = Get-Configuration
    $dependencyBranch = $config.remote -eq $nil ? $config.dependencyBranch : "$($config.remote)/$($config.dependencyBranch)"

    if ($config.remote -ne $nil -AND $fetch) {
        Invoke-ProcessLogs "git fetch $($config.remote) $($config.dependencyBranch)" {
            git fetch $config.remote $config.dependencyBranch
        }
    }

    return $dependencyBranch
}
Export-ModuleMember -Function Get-DependencyBranch
