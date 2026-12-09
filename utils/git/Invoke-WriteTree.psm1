Import-Module -Scope Local "$PSScriptRoot/../core.psm1"
Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"

function Invoke-WriteTree([String[]]$treeEntries) {
    # -z: NUL-terminated entries with unquoted names, matching `ls-tree -z`.
    $InputVar = ($treeEntries | ForEach-Object { "$_`0" }) -join ''

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'git'
    $startInfo.Arguments = 'mktree -z'

    return Invoke-ProcessLogs "git mktree -z" -quiet {
        Invoke-PipeToProcess `
            -ProcessStartInfo $startInfo `
            -Action {
                param([System.IO.Stream] $StdinStream, [System.IO.Stream] $StdoutStream)

                $reader = New-Object System.IO.StreamReader $StdoutStream

                try
                {
                    [byte[]]$InputBytes = [Text.Encoding]::UTF8.GetBytes($InputVar)
                    $StdinStream.Write($InputBytes, 0, $InputBytes.Length)
                    $StdinStream.Flush()
                    $StdinStream.Close()
                    return $reader.ReadToEnd().Trim()
                }
                finally
                {
                    # Close streams
                    $StdinStream.Close()
                    $reader.Dispose()
                }
            }
    } -allowSuccessOutput
}

Export-ModuleMember -Function Invoke-WriteTree
