Describe 'each command''s main path' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1" -Force

        # Adds a commit to a branch and pushes it, without the tools.
        function Add-RemoteCommit($repo, [string] $branch) {
            git -C $repo.Path checkout -q $branch
            git -C $repo.Path commit -q --allow-empty -m "More work on $branch"
            git -C $repo.Path push -q origin $branch
            return git -C $repo.Path rev-parse HEAD
        }

        function Test-RemoteContains($repo, [string] $branch, [string] $commit) {
            git -C $repo.Remote merge-base --is-ancestor $commit $branch
            return $LASTEXITCODE -eq 0
        }

        function Assert-Success($result) {
            $result.ExitCode | Should -Be 0 -Because ($result.Output -join "`n")
        }
    }

    BeforeEach {
        $repo = New-IntegrationRepo
        Assert-Success (Invoke-GitAlias $repo new feature/a)
        $aCommit = Add-RemoteCommit $repo feature/a
    }

    AfterEach {
        Remove-IntegrationRepo $repo
    }

    It 'add-deps adds a dependency to the current branch and merges it' {
        Assert-Success (Invoke-GitAlias $repo new feature/b)

        Assert-Success (Invoke-GitAlias $repo add-deps feature/a)

        (Get-RemoteDependencies $repo)['feature/b'] | Should -Be @('feature/a')
        Test-RemoteContains $repo feature/b $aCommit | Should -BeTrue
    }

    It 'pull-deps merges new dependency commits into the current branch' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)
        $newACommit = Add-RemoteCommit $repo feature/a
        git -C $repo.Path checkout -q feature/b

        Assert-Success (Invoke-GitAlias $repo pull-deps)

        Test-RemoteContains $repo feature/b $newACommit | Should -BeTrue
    }

    It 'pull-deps -recurse updates the dependencies first' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)
        $mainCommit = Add-RemoteCommit $repo main
        git -C $repo.Path checkout -q feature/b

        Assert-Success (Invoke-GitAlias $repo pull-deps -recurse)

        Test-RemoteContains $repo feature/a $mainCommit | Should -BeTrue
        Test-RemoteContains $repo feature/b $mainCommit | Should -BeTrue
    }

    It 'release fast-forwards the target and re-points dependants' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)

        Assert-Success (Invoke-GitAlias $repo release feature/a main)

        git -C $repo.Remote rev-parse main | Should -Be $aCommit
        Get-RemoteBranches $repo | Should -Not -Contain 'feature/a'
        (Get-RemoteDependencies $repo)['feature/b'] | Should -Be @('main')
    }

    It 'release -cleanupOnly removes a merged branch and re-points dependants' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)
        git -C $repo.Path checkout -q main
        git -C $repo.Path merge -q --no-ff origin/feature/a -m 'Merge feature/a'
        git -C $repo.Path push -q origin main

        Assert-Success (Invoke-GitAlias $repo release feature/a main -cleanupOnly)

        Get-RemoteBranches $repo | Should -Not -Contain 'feature/a'
        (Get-RemoteDependencies $repo)['feature/b'] | Should -Be @('main')
    }

    It 'rc builds a release candidate from its dependencies' {
        Assert-Success (Invoke-GitAlias $repo new feature/b)
        $bCommit = Add-RemoteCommit $repo feature/b

        Assert-Success (Invoke-GitAlias $repo rc rc/next -d 'feature/a,feature/b')

        (Get-RemoteDependencies $repo)['rc/next'] | Should -Be @('feature/a', 'feature/b')
        Test-RemoteContains $repo rc/next $aCommit | Should -BeTrue
        Test-RemoteContains $repo rc/next $bCommit | Should -BeTrue
    }

    It 'rebuild-rc rebuilds a release candidate without a dependency' {
        Assert-Success (Invoke-GitAlias $repo new feature/b)
        $bCommit = Add-RemoteCommit $repo feature/b
        Assert-Success (Invoke-GitAlias $repo rc rc/next -d 'feature/a,feature/b')

        Assert-Success (Invoke-GitAlias $repo rebuild-rc rc/next -without feature/b)

        (Get-RemoteDependencies $repo)['rc/next'] | Should -Be @('feature/a')
        Test-RemoteContains $repo rc/next $aCommit | Should -BeTrue
        Test-RemoteContains $repo rc/next $bCommit | Should -BeFalse
    }

    It 'refactor-deps -rename moves dependants to the new branch' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)
        Assert-Success (Invoke-GitAlias $repo new feature/z)

        Assert-Success (Invoke-GitAlias $repo refactor-deps feature/a feature/z -rename)

        (Get-RemoteDependencies $repo)['feature/b'] | Should -Be @('feature/z')
    }

    It 'show-deps -recurse lists dependencies all the way down' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)

        $result = Invoke-GitAlias $repo show-deps -target feature/b -recurse

        Assert-Success $result
        $result.Output | Should -Contain 'feature/a'
        $result.Output | Should -Contain 'main'
    }

    It 'show-dependants lists the branches that depend on a branch' {
        Assert-Success (Invoke-GitAlias $repo new feature/b -d feature/a)

        $result = Invoke-GitAlias $repo show-dependants -target feature/a

        Assert-Success $result
        $result.Output | Should -Contain 'feature/b'
    }
}
