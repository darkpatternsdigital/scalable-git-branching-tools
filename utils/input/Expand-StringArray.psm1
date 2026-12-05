
function Expand-StringArray {
    [OutputType([System.Collections.Generic.List[string]])]
    Param (
        [Parameter()][string[]]$strings
    )

    if ($strings -eq $nil) {
        # Powershell unwraps the empty list to $nil unless we do this
        return ,@();
    }
    # Git aliases pass a list as one string, such as 'a,b' or 'a, b'. Split it
    # the way PowerShell array syntax would: trim spaces, ignore empty values.
    return ,[string[]]@($strings | ForEach-Object {
        if ($null -eq $_) { return }
        $_.split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    )
}

Export-ModuleMember -Function Expand-StringArray
