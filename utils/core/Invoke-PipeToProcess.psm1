function Invoke-PipeToProcess([System.Diagnostics.ProcessStartInfo]$ProcessStartInfo, [scriptblock]$Action) {
    $ProcessStartInfo.UseShellExecute = $false
    $ProcessStartInfo.RedirectStandardInput = $true
    $ProcessStartInfo.RedirectStandardOutput = $true
    $ProcessStartInfo.RedirectStandardError = $true
    if (-not $ProcessStartInfo.WorkingDirectory) {
        # .NET starts processes in [Environment]::CurrentDirectory, which
        # Push-Location/Set-Location do not change. Use PowerShell's location so
        # git runs in the same repository as the rest of the tools.
        $ProcessStartInfo.WorkingDirectory = (Get-Location -PSProvider FileSystem).ProviderPath
    }

    $Process = $([System.Diagnostics.Process]::new())
    $Process.StartInfo = $ProcessStartInfo

    # Start process
    [void]$Process.Start()

    try {
        $result = & $Action `
            -StdinStream $Process.StandardInput.BaseStream `
            -StdoutStream $Process.StandardOutput.BaseStream `
            -StderrStream $Process.StandardError.BaseStream

        # TODO - do we need to provide the exit code, etc.? Maybe a switch for it?
        return $result
    } finally {
        $Process.Dispose()
    }
}

Export-ModuleMember -Function Invoke-PipeToProcess
