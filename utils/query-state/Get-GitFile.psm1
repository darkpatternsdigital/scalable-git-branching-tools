Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"

function Get-GitFile([Parameter()]$path, [Parameter()]$branch) {
    return Invoke-ProcessLogs "git cat-file -p $($branch):$($path)" -quiet {
        git cat-file -p "$($branch):$($path)"
    } -allowSuccessOutput
}
Export-ModuleMember -Function Get-GitFile
