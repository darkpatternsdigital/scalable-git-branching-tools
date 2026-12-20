function ConvertTo-RedactedText([AllowNull()][AllowEmptyString()][string] $text) {
    return $text `
        -replace '(?<=://)[^/@\s]+@', '***@' `
        -replace '(?im)(Authorization:\s*).*$', '$1***'
}

Export-ModuleMember -Function ConvertTo-RedactedText
