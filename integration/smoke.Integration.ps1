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

    It 'creates a branch by calling the script directly' {
        Invoke-GitAlias $repo new feature/a | Out-Null
        Invoke-GitAlias $repo new feature/b | Out-Null

        $result = Invoke-ToolScript $repo -Script 'git-new.ps1' feature/c -dependencyBranches 'feature/a,feature/b'

        $result.ExitCode | Should -Be 0
        (Get-RemoteDependencies $repo)['feature/c'] | Should -Be @('feature/a', 'feature/b')
        git -C $repo.Path branch --show-current | Should -Be 'feature/c'
    }
}
