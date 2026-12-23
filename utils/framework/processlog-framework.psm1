Import-Module -Scope Local "$PSScriptRoot/../core/ConvertTo-RedactedText.psm1"

$processLogs = New-Object -TypeName 'System.Collections.ArrayList'
$commandLogPath = $null
$verboseOutput = $false

function Write-ProcessLogs {
    [OutputType([string])]
    Param (
        [Parameter(Mandatory)][hashtable]$next,
        [Parameter(Mandatory, ValueFromPipeline = $true)][AllowNull()][object]$inputLog,
        [Switch] $allowSuccessOutput
    )

    PROCESS
    {
        # https://stackoverflow.com/a/71444848/195653 - can get ErrorRecord and many other types
        if ($inputLog -is [string]) {
            $next.stdout.Add($inputLog) *> $null
            if ($allowSuccessOutput) { return $inputLog }
        } elseif ($inputLog -is [System.Management.Automation.ErrorRecord]) {
            $next.stderr.Add($inputLog.ToString()) *> $null
        }
        $next.logs.Add($inputLog) *>$nil
    }
    END {
    }
}

function Invoke-ProcessLogs {
    Param (
        [Parameter(Mandatory)][string]$processDescription,
        [Parameter(Mandatory)][scriptblock]$process,
        [Switch] $allowSuccessOutput,
        [Switch] $quiet,
        [Parameter()] $beginThreshold = 0.5
    )
    $state = @{ isRunning = $true; hasOutput = $false; quiet = $quiet }
    $quiet = $quiet -OR (Get-IsQuiet)
    $timer = [Diagnostics.Stopwatch]::StartNew()
    if (-not $quiet) {
        $reportProgress = {
            param ($state, $processDescription, $beginThreshold)

            Start-Sleep -Seconds $beginThreshold
            if ($state.isRunning -AND -not $state.quiet) {
                $state.hasOutput = $true
                Write-Host "Working on '$($processDescription)'..."
            }
        }
        $job = Start-ThreadJob $reportProgress -StreamingHost $Host -ArgumentList @($state, $processDescription, $beginThreshold)
    } else {
        $job = $null
    }
    $next = @{
        name = $processDescription
        logs = New-Object -TypeName 'System.Collections.ArrayList'
        exitCode = 0
        workingDirectory = (Get-Location).ProviderPath
        duration = [TimeSpan]::Zero
        stdout = [System.Collections.Generic.List[string]]::new()
        stderr = [System.Collections.Generic.List[string]]::new()
    }
    $processLogs.Add($next) *> $null
    $tempErrorActionPreference = $global:ErrorActionPreference
    try {
        # Since we want to capture error output inside this, don't just stop...
        $global:ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = 0
        & $process *>&1 | Write-ProcessLogs -next $next -allowSuccessOutput:$allowSuccessOutput
        $next.exitCode = $global:LASTEXITCODE
    } finally {
        $global:ErrorActionPreference = $tempErrorActionPreference
        $state.isRunning = $false
        $timer.Stop()
        $next.duration = $timer.Elapsed
        if ($null -ne $job -AND $job.jobstateinfo.state -ne 'Completed') {
            Stop-Job $job *>$null
            Remove-Job $job -Force
        }
        if ($state.hasOutput) {
            Write-Host "End '$processDescription'. ($([math]::Round($timer.Elapsed.TotalSeconds, 1))s)"
        }
        $entryLines = Format-ProcessLogEntry $next
        Write-CommandLog $entryLines
        if ($script:verboseOutput) {
            Write-Verbose (ConvertTo-RedactedText ($entryLines -join "`n")) -Verbose
        }
    }
}

function Set-ProcessLogVerbose([bool] $enabled) {
    $script:verboseOutput = $enabled
}

function Format-ProcessLogEntry([hashtable] $entry) {
    "--- $($entry.name)"
    "directory: $($entry.workingDirectory)"
    "exit code: $($entry.exitCode) ($($entry.duration.TotalSeconds.ToString('0.000', [cultureinfo]::InvariantCulture))s)"
    if ($entry.stdout.Count -gt 0) {
        'stdout:'
        $entry.stdout | ForEach-Object { "    $_" }
    }
    if ($entry.stderr.Count -gt 0) {
        'stderr:'
        $entry.stderr | ForEach-Object { "    $_" }
    }
    $other = @($entry.logs | Where-Object { $_ -isnot [string] -and $_ -isnot [System.Management.Automation.ErrorRecord] })
    if ($other.Count -gt 0) {
        'other output:'
        $other | ForEach-Object { "    $_" }
    }
}

function Set-CommandLogPath([AllowNull()][AllowEmptyString()][string] $path) {
    $script:commandLogPath = [string]::IsNullOrEmpty($path) ? $null : $path
}

function Get-CommandLogPath {
    return $script:commandLogPath
}

function ConvertTo-CommandLogText([AllowNull()][AllowEmptyCollection()][string[]] $lines) {
    return ($lines | ForEach-Object { "$(ConvertTo-RedactedText $_)`n" }) -join ''
}

function New-CommandLogFile([Parameter(Mandatory)][string] $path, [string[]] $lines) {
    $script:commandLogPath = $null
    [System.IO.File]::WriteAllText($path, (ConvertTo-CommandLogText $lines))
    $script:commandLogPath = $path
}

function Write-CommandLog([AllowNull()][AllowEmptyCollection()][string[]] $lines) {
    if ($null -eq $script:commandLogPath) { return }
    try {
        [System.IO.File]::AppendAllText($script:commandLogPath, (ConvertTo-CommandLogText $lines))
    } catch {
        Write-Warning "Could not write the command log to $($script:commandLogPath): $($_.Exception.Message)"
        $script:commandLogPath = $null
    }
}

function Stop-CommandLog([switch] $failed, [System.Management.Automation.ErrorRecord] $errorRecord) {
    if ($null -ne $errorRecord) {
        Write-CommandLog "ERR:  $($errorRecord.Exception.Message)"
    }
    Write-CommandLog @('', "Result: $($failed ? 'failed' : 'succeeded')")
    if ($failed) {
        if ($null -ne $script:commandLogPath) {
            Write-Host "Full log: $($script:commandLogPath)"
        } else {
            Show-ProcessLogs
        }
    }
    $script:commandLogPath = $null
    $script:verboseOutput = $false
}

function Get-IsQuiet {
    return $false
}

function Clear-ProcessLogs {
    $processLogs.Clear()
}

function Get-ProcessLogs {
    return @(,$processLogs.Clone())
}

function Show-ProcessLogs {
    foreach ($entry in $processLogs) {
        Write-Host "Logs for '$($entry.name)':"
        foreach ($inner in $entry.logs) {
            Write-Host "    $inner"
        }
    }
}

Export-ModuleMember -Function Clear-ProcessLogs, Get-ProcessLogs, Invoke-ProcessLogs `
    , Set-CommandLogPath, Get-CommandLogPath, New-CommandLogFile, Write-CommandLog, Stop-CommandLog, Set-ProcessLogVerbose
