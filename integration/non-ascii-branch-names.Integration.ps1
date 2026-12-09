Describe 'branches with non-ASCII names' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1" -Force
    }

    BeforeEach {
        $repo = New-IntegrationRepo
        (Invoke-GitAlias $repo new 'feature/ünïcode').ExitCode | Should -Be 0
    }

    AfterEach {
        Remove-IntegrationRepo $repo
    }

    It 'records a non-ASCII branch as a dependency' {
        $result = Invoke-GitAlias $repo new feature/x -d 'feature/ünïcode'

        $result.ExitCode | Should -Be 0
        (Get-RemoteDependencies $repo)['feature/x'] | Should -Be @('feature/ünïcode')
    }

    It 'shows the dependencies of a non-ASCII branch' {
        $result = Invoke-GitAlias $repo show-deps -target 'feature/ünïcode'

        $result.ExitCode | Should -Be 0
        $result.Output | Should -Contain 'main'
    }

    It 'updates the dependencies of a non-ASCII branch in place' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0
        (Invoke-GitAlias $repo checkout -q 'feature/ünïcode').ExitCode | Should -Be 0

        $result = Invoke-GitAlias $repo add-deps feature/a

        $result.ExitCode | Should -Be 0
        $dependencies = Get-RemoteDependencies $repo
        @($dependencies.Keys | Where-Object { $_ -eq 'feature/ünïcode' }).Count | Should -Be 1
        $dependencies['feature/ünïcode'] | Should -Contain 'feature/a'
    }
}
