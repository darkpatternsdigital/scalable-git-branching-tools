Describe 'commandlog-framework' {
    BeforeAll {
        . "$PSScriptRoot/../testing.ps1"
        Import-Module -Scope Local "$PSScriptRoot/commandlog-framework.psm1"
        Import-Module -Scope Local "$PSScriptRoot/commandlog-framework.mocks.psm1"
        Import-Module -Scope Local "$PSScriptRoot/processlog-framework.psm1"
        Import-Module -Scope Local "$PSScriptRoot/processlog-framework.mocks.psm1"
    }

    BeforeEach {
        Register-ProcessLog
        $repo = Join-Path $TestDrive "repo-$([Guid]::NewGuid().ToString('n').Substring(0, 8))"
        New-Item -ItemType Directory $repo -Force | Out-Null
        Push-Location $repo
    }

    AfterEach {
        Pop-Location
        Set-CommandLogPath $null
    }

    It 'writes the log under the git common dir, named by time and command' {
        Initialize-CommandLogGit '.git'

        $path = Start-CommandLog '/tools/git-new.ps1' @{ branchName = 'feature/a' }

        Split-Path $path | Should -Be (Join-Path (Get-Item $repo).FullName '.git/scaled-git/logs').Replace('/', [IO.Path]::DirectorySeparatorChar)
        Split-Path $path -Leaf | Should -Match '^\d{8}T\d{6}\.\d{3}Z-new\.log$'
        Get-CommandLogPath | Should -Be $path
    }

    It 'turns on verbose output for the command''s -Verbose' {
        Initialize-CommandLogGit '.git'
        Start-CommandLog '/tools/git-new.ps1' @{ branchName = 'feature/a'; Verbose = [switch]$true } 4>$null | Out-Null

        $records = Invoke-ProcessLogs 'git status' -quiet { 'clean' } 4>&1
        Stop-CommandLog

        @($records | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Count | Should -Be 1
    }

    It 'uses an absolute git common dir as given, as from a worktree' {
        $commonDir = Join-Path $TestDrive 'main-clone/.git'
        Initialize-CommandLogGit $commonDir

        $path = Start-CommandLog '/tools/git-new.ps1'

        Split-Path $path | Should -Be ([IO.Path]::GetFullPath((Join-Path $commonDir 'scaled-git/logs')))
    }

    It 'starts the file with the command line and versions' {
        Initialize-CommandLogGit '.git'

        $path = Start-CommandLog '/tools/git-new.ps1' ([ordered]@{
            branchName = 'feature/a'
            dependencyBranches = [string[]]@('feature/b', 'feature/c')
            comment = 'two words'
            dryRun = [switch]$true
        })

        $log = Get-Content $path
        $log[0] | Should -Be "Command: git new -branchName feature/a -dependencyBranches feature/b,feature/c -comment 'two words' -dryRun"
        $log[1] | Should -Be 'Tools version: v0.1.1-3-gabc1234'
        $log[2] | Should -Be 'Git version: git version 2.47.0'
        $log[3] | Should -Be "PowerShell version: $($PSVersionTable.PSVersion)"
        $log[4] | Should -BeLike 'OS: ?*'
        $log[5] | Should -Be "Working directory: $((Get-Item $repo).FullName)"
        $log[6] | Should -Match '^Started: \d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$'
    }

    It 'appends later git calls to the file' {
        Initialize-CommandLogGit '.git'
        $path = Start-CommandLog '/tools/git-new.ps1'

        Invoke-ProcessLogs 'later call' -quiet { }

        Get-Content $path | Should -Contain '--- later call'
    }

    It 'keeps the 20 newest log files' {
        Initialize-CommandLogGit '.git'
        $logs = Join-Path $repo '.git/scaled-git/logs'
        New-Item -ItemType Directory $logs -Force | Out-Null
        1..25 | ForEach-Object { New-Item -ItemType File (Join-Path $logs ('20000101T0000{0:00}.000Z-new.log' -f $_)) | Out-Null }

        $path = Start-CommandLog '/tools/git-new.ps1'

        $remaining = Get-ChildItem $logs -Filter '*.log' | Sort-Object Name
        $remaining.Count | Should -Be 20
        $remaining[0].Name | Should -Be '20000101T000007.000Z-new.log'
        $remaining.FullName | Should -Contain $path
    }

    It 'warns and continues without a log when the folder cannot be created' {
        Initialize-CommandLogGit '.git'
        $warnings = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName 'commandlog-framework' -CommandName 'Write-Warning' { $warnings.Add($Message) }.GetNewClosure()
        Mock -ModuleName 'processlog-framework' -CommandName 'Write-Warning' { $warnings.Add($Message) }.GetNewClosure()
        Set-Content -Path (Join-Path $repo '.git') -Value 'a file, not a folder'

        $path = Start-CommandLog '/tools/git-new.ps1'

        $path | Should -BeNullOrEmpty
        Get-CommandLogPath | Should -BeNullOrEmpty
        $warnings.Count | Should -Be 1
    }

    It 'writes to the temp folder outside a repository' {
        Initialize-CommandLogGit $null

        $path = Start-CommandLog '/tools/git-tool-config.ps1'
        try {
            Split-Path $path | Should -Be ([IO.Path]::Combine([IO.Path]::GetTempPath(), 'scaled-git', 'logs'))
        } finally {
            Set-CommandLogPath $null
            Remove-Item $path -ErrorAction SilentlyContinue
        }
    }
}
