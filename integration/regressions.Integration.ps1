Describe 'regressions caught only by real git' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1" -Force

        # Creates a branch from main with one commit, without the tools, and pushes it.
        function New-UntrackedBranch($repo, [string] $branch, [switch] $noUpstream) {
            git -C $repo.Path checkout -q -b $branch main
            git -C $repo.Path commit -q --allow-empty -m "Work on $branch"
            if ($noUpstream) { git -C $repo.Path push -q origin $branch } else { git -C $repo.Path push -q -u origin $branch }
        }

        function Merge-IntoMain($repo, [string] $branch) {
            git -C $repo.Path checkout -q main
            git -C $repo.Path merge -q --no-ff "origin/$branch" -m "Merge $branch"
            git -C $repo.Path push -q origin main
        }

        function Get-RemoteCommit($repo, [string] $branch) {
            return git -C $repo.Remote rev-parse --verify -q $branch
        }
    }

    BeforeEach {
        $repo = New-IntegrationRepo
    }

    AfterEach {
        Remove-IntegrationRepo $repo
    }

    It 'tracks the remote for a branch that was pushed without -u' {
        New-UntrackedBranch $repo feature/p -noUpstream

        $result = Invoke-GitAlias $repo add-deps main

        $result.ExitCode | Should -Be 0
        git -C $repo.Path rev-parse --abbrev-ref 'feature/p@{u}' | Should -Be 'origin/feature/p'
    }

    It 'changes nothing on the remote when the working directory is dirty' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0
        (Invoke-GitAlias $repo new feature/p).ExitCode | Should -Be 0
        Set-Content (Join-Path $repo.Path 'uncommitted.txt') 'work in progress'
        $dependenciesBefore = Get-RemoteCommit $repo '$dependencies'
        $branchBefore = Get-RemoteCommit $repo feature/p

        $result = Invoke-GitAlias $repo add-deps feature/a

        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Contain 'ERR:  Git working directory is not clean.'
        Get-RemoteCommit $repo '$dependencies' | Should -Be $dependenciesBefore
        Get-RemoteCommit $repo feature/p | Should -Be $branchBefore
    }

    It 'releases a branch that has no tracked dependencies' {
        New-UntrackedBranch $repo feature/u
        $released = Get-RemoteCommit $repo feature/u

        $result = Invoke-GitAlias $repo release feature/u main

        $result.ExitCode | Should -Be 0
        Get-RemoteCommit $repo main | Should -Be $released
        Get-RemoteBranches $repo | Should -Not -Contain 'feature/u'
    }

    It 'cleans up a merged branch that has no tracked dependencies' {
        New-UntrackedBranch $repo feature/u
        Merge-IntoMain $repo feature/u

        $result = Invoke-GitAlias $repo release feature/u main -cleanupOnly

        $result.ExitCode | Should -Be 0
        Get-RemoteBranches $repo | Should -Not -Contain 'feature/u'
    }

    It 'sees changes from earlier commands in the same PowerShell session' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0

        $result = Invoke-ToolSession $repo @'
& $tools/git-new.ps1 feature/d -d feature/a
& $tools/git-new.ps1 feature/e -d feature/d
& $tools/git-verify-updated.ps1
'@

        $result.ExitCode | Should -Be 0
        $result.Output | Should -Contain 'feature/e is up-to-date with its dependencies'
    }

    It 'splits comma lists passed through the git aliases' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0
        (Invoke-GitAlias $repo new feature/b).ExitCode | Should -Be 0
        (Invoke-GitAlias $repo new feature/c -d 'feature/a, feature/b').ExitCode | Should -Be 0
        (Get-RemoteDependencies $repo)['feature/c'] | Should -Be @('feature/a', 'feature/b')
        Merge-IntoMain $repo feature/c

        $result = Invoke-GitAlias $repo release feature/c main -cleanupOnly -preserve 'feature/a,feature/b'

        $result.ExitCode | Should -Be 0
        $branches = Get-RemoteBranches $repo
        $branches | Should -Not -Contain 'feature/c'
        $branches | Should -Contain 'feature/a'
        $branches | Should -Contain 'feature/b'
    }
}
