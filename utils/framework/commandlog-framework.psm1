Import-Module -Scope Local "$PSScriptRoot/processlog-framework.psm1"

$toolsRoot = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
$keepLogCount = 20

function Get-CommandLogDirectory {
    $gitCommonDir = Invoke-ProcessLogs 'git rev-parse --git-common-dir' -quiet {
        git rev-parse --git-common-dir
    } -allowSuccessOutput
    $root = ($global:LASTEXITCODE -eq 0 -and $gitCommonDir) `
        ? [IO.Path]::GetFullPath([IO.Path]::Combine((Get-Location).ProviderPath, $gitCommonDir)) `
        : [IO.Path]::GetTempPath()
    return [IO.Path]::Combine($root, 'scaled-git', 'logs')
}

function Format-CommandLine([string] $commandName, [System.Collections.IDictionary] $parameters) {
    $parts = @("git $commandName")
    foreach ($key in $parameters.Keys) {
        $value = $parameters[$key]
        if ($value -is [switch] -or $value -is [bool]) {
            if ($value) { $parts += "-$key" }
            continue
        }
        $text = ($value -is [array]) ? ($value -join ',') : "$value"
        $parts += "-$key"
        $parts += ($text -match '\s' -or $text -eq '') ? "'$($text.Replace("'", "''"))'" : $text
    }
    return $parts -join ' '
}

function Get-CommandLogHeader([string] $commandName, [System.Collections.IDictionary] $parameters, [DateTime] $startedAt) {
    $toolsVersion = Invoke-ProcessLogs "git describe --tags --always --long" -quiet {
        git -C $toolsRoot describe --tags --always --long
    } -allowSuccessOutput
    $gitVersion = Invoke-ProcessLogs 'git --version' -quiet {
        git --version
    } -allowSuccessOutput

    "Command: $(Format-CommandLine $commandName $parameters)"
    "Tools version: $($toolsVersion ?? 'unknown')"
    "Git version: $($gitVersion ?? 'unknown')"
    "PowerShell version: $($PSVersionTable.PSVersion)"
    "OS: $([Runtime.InteropServices.RuntimeInformation]::OSDescription)"
    "Working directory: $((Get-Location).ProviderPath)"
    "Started: $($startedAt.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [cultureinfo]::InvariantCulture))"
    ''
}

function Remove-OldCommandLogs([string] $directory) {
    Get-ChildItem -Path $directory -Filter '*.log' -File |
        Sort-Object Name -Descending |
        Select-Object -Skip $keepLogCount |
        Remove-Item -Force
}

function Get-IsCommandLogEnabled {
    return $true
}

function Start-CommandLog(
    [Parameter(Mandatory)][string] $scriptPath,
    [Parameter()][System.Collections.IDictionary] $parameters = @{}
) {
    Set-CommandLogPath $null
    if (-not (Get-IsCommandLogEnabled)) { return $null }
    $ErrorActionPreference = 'Stop'
    try {
        $commandName = [IO.Path]::GetFileNameWithoutExtension($scriptPath) -replace '^git-', ''
        $startedAt = [DateTime]::UtcNow
        $directory = Get-CommandLogDirectory
        $header = Get-CommandLogHeader $commandName $parameters $startedAt
        New-Item -ItemType Directory -Force $directory | Out-Null
        $path = [IO.Path]::Combine($directory, "$($startedAt.ToString('yyyyMMddTHHmmss.fffZ', [cultureinfo]::InvariantCulture))-$commandName.log")
        Set-CommandLogPath $path
        Write-CommandLog $header
        if ($null -eq (Get-CommandLogPath)) { return $null }
        Remove-OldCommandLogs $directory
        return Get-CommandLogPath
    } catch {
        Write-Warning "Could not start the command log: $($_.Exception.Message)"
        Set-CommandLogPath $null
        return $null
    }
}

Export-ModuleMember -Function Start-CommandLog
