Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"

function Get-CurrentBranch() {
    return Invoke-ProcessLogs "git branch --show-current" -quiet {
        git branch --show-current
    } -allowSuccessOutput
}
Export-ModuleMember -Function Get-CurrentBranch
