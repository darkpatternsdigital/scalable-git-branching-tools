Describe 'ConvertTo-RedactedText' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/ConvertTo-RedactedText.psm1"
    }

    It 'removes the user and password from a URL' {
        ConvertTo-RedactedText 'fatal: unable to access ''https://user:ghp_token@github.com/org/repo.git/''' |
            Should -Be 'fatal: unable to access ''https://***@github.com/org/repo.git/'''
    }

    It 'removes a user without a password from a URL' {
        ConvertTo-RedactedText 'remote: https://token@example.com/repo' | Should -Be 'remote: https://***@example.com/repo'
    }

    It 'removes a password that contains an @ from a URL' {
        ConvertTo-RedactedText 'https://user:p@ss@example.com/repo' | Should -Be 'https://***@example.com/repo'
    }

    It 'removes the value of an Authorization header' {
        ConvertTo-RedactedText 'git -c http.extraHeader=Authorization: Basic dXNlcjpwYXNz fetch' |
            Should -Be 'git -c http.extraHeader=Authorization: ***'
    }

    It 'leaves text without credentials unchanged' {
        ConvertTo-RedactedText 'git push origin feature/a git@github.com:org/repo.git' |
            Should -Be 'git push origin feature/a git@github.com:org/repo.git'
    }
}
