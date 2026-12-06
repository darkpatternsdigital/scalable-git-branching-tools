Describe 'integration smoke tests' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1"
    }

    BeforeEach {
        $repo = New-IntegrationRepo
    }

    AfterEach {
        Remove-IntegrationRepo $repo
    }

    It 'creates a branch through the git alias' {
        $result = Invoke-GitAlias $repo new feature/a

        $result.ExitCode | Should -Be 0
        (Get-RemoteBranches $repo) | Should -Contain 'feature/a'
        (Get-RemoteDependencies $repo)['feature/a'] | Should -Be @('main')
    }
}
