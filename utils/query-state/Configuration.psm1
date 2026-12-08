Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"

function Get-Configuration() {
    try {
        $remote = Get-ConfiguredRemote
        return @{
            remote = $remote
            dependencyBranch = Get-ConfiguredDependencyBranch
            defaultServiceLine = Get-ConfiguredDefaultServiceLine -remote $remote
            atomicPushEnabled = Get-ConfiguredAtomicPushEnabled
        }
    } finally {
        $Global:LASTEXITCODE = 0
    }
}

function Get-GitConfigValue([string] $key) {
    return Invoke-ProcessLogs "git config $key" -quiet {
        git config $key
    } -allowSuccessOutput
}

function Get-ConfiguredRemote() {
    $result = Get-GitConfigValue scaled-git.remote
    if ($null -ne $result) { return $result }
    return Invoke-ProcessLogs "git remote" -quiet {
        git remote
    } -allowSuccessOutput | Select-Object -First 1
}

function Get-ConfiguredDependencyBranch() {
    $result = Get-GitConfigValue scaled-git.dependencyBranch
    if ($null -ne $result) {
        return $result;
    }
    return '$dependencies'
}

function Get-ConfiguredDefaultServiceLine([string]$remote) {
    $result = Get-GitConfigValue scaled-git.defaultServiceLine
    if ($null -ne $result) { return $result }

    $mainRef = $null -eq $remote -OR $remote -eq '' ? 'main' : "$($remote)/main"
    Invoke-ProcessLogs "git rev-parse --verify $mainRef -q" -quiet {
        git rev-parse --verify $mainRef -q
    }
    if ($LASTEXITCODE -eq 0) {
        return "main"
    }
    return $null
}

function Get-ConfiguredAtomicPushEnabled() {
	$result = Get-GitConfigValue scaled-git.atomicPushEnabled
	if ($null -ne $result) { return [bool]::Parse($result) }
	return $true
}

Export-ModuleMember -Function Get-Configuration
