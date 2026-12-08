Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/../query-state.psm1"

function Set-RemoteTracking([String]$branchName) {
    $config = Get-Configuration
    # `--set-upstream-to` is git's own option for the tracking branch (see
    # GLOSSARY.md); it is not a dependency, so don't rename it.
    Invoke-ProcessLogs "git branch --set-upstream-to=refs/remotes/$($config.remote)/$($branchName) $($branchName)" {
        git branch --set-upstream-to="refs/remotes/$($config.remote)/$($branchName)" $($branchName)
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Could not set  '$branchName' from '$($source)'"
    }
}
Export-ModuleMember -Function Set-RemoteTracking
