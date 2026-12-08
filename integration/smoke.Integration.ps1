Describe 'integration smoke tests' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1" -Force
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
        $result.Output | Should -Contain "Switched to branch 'feature/a'"
        (Get-RemoteBranches $repo) | Should -Contain 'feature/a'
        (Get-RemoteDependencies $repo)['feature/a'] | Should -Be @('main')
    }

    It 'passes short options such as -d through the alias and script helpers' {
        # -d must reach the tools, not be taken as PowerShell's -Debug.
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0

        (Invoke-GitAlias $repo new feature/b -d feature/a).ExitCode | Should -Be 0
        (Invoke-ToolScript $repo 'git-new.ps1' feature/c -d feature/a).ExitCode | Should -Be 0

        $dependencies = Get-RemoteDependencies $repo
        $dependencies['feature/b'] | Should -Be @('feature/a')
        $dependencies['feature/c'] | Should -Be @('feature/a')
    }

    It 'creates a branch by calling the script directly' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0
        (Invoke-GitAlias $repo new feature/b).ExitCode | Should -Be 0

        $result = Invoke-ToolScript $repo 'git-new.ps1' feature/c -dependencyBranches 'feature/a,feature/b'

        $result.ExitCode | Should -Be 0
        $result.Output | Should -Contain "Switched to branch 'feature/c'"
        (Get-RemoteDependencies $repo)['feature/c'] | Should -Be @('feature/a', 'feature/b')
        git -C $repo.Path branch --show-current | Should -Be 'feature/c'
    }
}
