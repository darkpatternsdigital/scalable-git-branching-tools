Describe 'command log files' -Tag 'Integration' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/Integration.psm1" -Force

        function Get-CommandLogs($repo) {
            $logs = Join-Path $repo.Path '.git/scaled-git/logs'
            if (-not (Test-Path $logs)) { return @() }
            return @(Get-ChildItem $logs -Filter '*.log' | Sort-Object Name)
        }

        # macOS prints the temp folder's real path (/private/var/...), so
        # compare the file, not the path text.
        function Assert-FullLogLine([string] $line, $repo) {
            $line | Should -BeLike 'Full log: *'
            $printed = $line.Substring('Full log: '.Length)
            Test-Path $printed | Should -BeTrue
            Split-Path $printed -Leaf | Should -Be (Get-CommandLogs $repo)[0].Name
        }
    }

    BeforeEach {
        $repo = New-IntegrationRepo
    }

    AfterEach {
        Remove-IntegrationRepo $repo
    }

    It 'writes a log for a successful command' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0

        $logs = Get-CommandLogs $repo
        $logs.Count | Should -Be 1
        $logs[0].Name | Should -Match '-new\.log$'
        $content = Get-Content $logs[0].FullName
        $content[0] | Should -Be 'Command: git new -branchName feature/a'
        $content | Where-Object { $_ -like '--- git push *' } | Should -Not -BeNullOrEmpty
        $content[-1] | Should -Be 'Result: succeeded'
    }

    It 'writes a log ending with the error for a failed command' {
        (Invoke-GitAlias $repo new feature/a -d does-not-exist).ExitCode | Should -Not -Be 0

        $logs = Get-CommandLogs $repo
        $logs.Count | Should -Be 1
        $content = Get-Content $logs[0].FullName
        $content | Where-Object { $_ -like 'ERR:  *' } | Should -Not -BeNullOrEmpty
        $content[-1] | Should -Be 'Result: failed'
    }

    It 'ends the log with a failed result when a command throws' {
        (Invoke-GitAlias $repo tool-config -remote not-a-remote).ExitCode | Should -Not -Be 0

        $logs = Get-CommandLogs $repo
        $logs.Count | Should -Be 1
        $content = Get-Content $logs[0].FullName
        $content | Should -Contain 'ERR:  not-a-remote not a valid remote for the repo.'
        $content[-1] | Should -Be 'Result: failed'
    }

    It 'shows the error and the log path, not the process log, when a command fails' {
        $result = Invoke-GitAlias $repo new feature/a -d does-not-exist
        $result.ExitCode | Should -Not -Be 0

        $result.Output | Where-Object { $_ -like 'ERR:  *' } | Should -Not -BeNullOrEmpty
        Assert-FullLogLine $result.Output[-1] $repo
        $result.Output | Where-Object { $_ -like 'Logs for *' } | Should -BeNullOrEmpty
    }

    It 'shows the log path when a command throws' {
        $result = Invoke-GitAlias $repo tool-config -remote not-a-remote

        $result.ExitCode | Should -Not -Be 0
        Assert-FullLogLine ($result.Output | Where-Object { $_ -like 'Full log: *' }) $repo
        $result.Output | Where-Object { $_ -like 'Logs for *' } | Should -BeNullOrEmpty
    }

    It 'writes each git call to the console with -Verbose' {
        $result = Invoke-GitAlias $repo new feature/a -Verbose

        $result.ExitCode | Should -Be 0
        $result.Output | Where-Object { $_ -like '*--- git push *' } | Should -Not -BeNullOrEmpty
        $result.Output | Where-Object { $_ -like '*Loading module*' } | Should -BeNullOrEmpty
        (Get-Content (Get-CommandLogs $repo)[0].FullName)[0] | Should -Be 'Command: git new -Verbose -branchName feature/a'
    }

    It 'writes no git calls to the console without -Verbose' {
        $result = Invoke-GitAlias $repo new feature/a

        $result.Output | Where-Object { $_ -like '*--- git *' } | Should -BeNullOrEmpty
    }

    It 'writes the log to the main repository from a worktree' {
        (Invoke-GitAlias $repo new feature/a).ExitCode | Should -Be 0
        $worktree = Join-Path $repo.Root 'worktree'
        git -C $repo.Path checkout -q main
        git -C $repo.Path worktree add -q $worktree feature/a 2>&1 | Out-Null

        git -C $worktree show-deps 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0

        (Get-CommandLogs $repo).Name | Where-Object { $_ -match '-show-deps\.log$' } | Should -Not -BeNullOrEmpty
    }
}
