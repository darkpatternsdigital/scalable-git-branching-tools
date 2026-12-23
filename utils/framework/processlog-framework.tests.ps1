Describe 'processlog-framework' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/processlog-framework.psm1"
        Import-Module -Scope Local "$PSScriptRoot/processlog-framework.mocks.psm1"
        Import-Module -Scope Local "$PSScriptRoot/../testing.psm1"
    }

    BeforeEach {
        Register-ProcessLog
    }

    It 'does not start the progress job for a -quiet call' {
        Mock -ModuleName 'processlog-framework' -CommandName 'Get-IsQuiet' { return $false }
        Mock -ModuleName 'processlog-framework' -CommandName 'Start-ThreadJob' { }

        Invoke-ProcessLogs 'quiet call' { 'output' } -quiet | Out-Null
        Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Start-ThreadJob' -Times 0 -Exactly

        Invoke-ProcessLogs 'normal call' { 'output' } | Out-Null
        Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Start-ThreadJob' -Times 1 -Exactly
    }

    It 'can handle errors as "exceptions"' {
        Invoke-ProcessLogs 'sample error' {
            Write-Error "full error message"
        }
        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'sample error'
        $logs[0].logs[0] | Should -BeOfType System.Management.Automation.ErrorRecord
        $logs[0].logs[0].Exception.Message | Should -Be "full error message"
        $logs.Count | Should -Be 1
    }

    It 'can handle logs' {
        Invoke-ProcessLogs 'script with output' {
            Write-Output "sample output"
        }
        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'script with output'
        $logs[0].logs[0] | Should -BeOfType String
        $logs[0].logs[0] | Should -Be "sample output"
        $logs.Count | Should -Be 1
        $logs[0].logs.Count | Should -Be 1
    }

    It 'can capture string output' {
        $nameRev = Invoke-ProcessLogs 'script with output' {
            Write-Output "sample output"
        } -allowSuccessOutput
        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'script with output'
        $logs[0].logs | Should -BeNullOrEmpty
        $nameRev | Should -Be "sample output"
        $logs.Count | Should -Be 1
    }

    It 'cannot capture object outputs; it cannot tell the difference between streams' {
        $output = Invoke-ProcessLogs 'object' {
            @{ foo = 'bar' }
        } -allowSuccessOutput
        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'object'
        $logs[0].logs | Assert-ShouldBeObject @{ foo = 'bar' }
        $output | Should -BeNullOrEmpty
        $logs.Count | Should -Be 1
        $logs[0].logs.Count | Should -Be 1
    }
    
    It 'preserves error codes' {
        $output = Invoke-ProcessLogs 'error-code test' {
            $global:LASTEXITCODE = 15
        } -allowSuccessOutput
        $global:LASTEXITCODE | Should -Be 15
        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'error-code test'
        $logs[0].logs | Should -BeNullOrEmpty
        $output | Should -BeNullOrEmpty
        $logs.Count | Should -Be 1
    }
    
    It 'records the exit code' {
        Invoke-ProcessLogs 'failing call' { $global:LASTEXITCODE = 128 }
        (Get-ProcessLogs)[0].exitCode | Should -Be 128
    }

    It 'records exit code 0 when the previous call failed' {
        $global:LASTEXITCODE = 1
        Invoke-ProcessLogs 'call without a native command' { }
        (Get-ProcessLogs)[0].exitCode | Should -Be 0
    }

    It 'records how long the call took' {
        Invoke-ProcessLogs 'slow call' { Start-Sleep -Milliseconds 50 } -quiet
        (Get-ProcessLogs)[0].duration | Should -BeOfType TimeSpan
        (Get-ProcessLogs)[0].duration.TotalMilliseconds | Should -BeGreaterOrEqual 50
    }

    It 'records the working directory' {
        Push-Location $TestDrive
        try {
            Invoke-ProcessLogs 'call' { } -quiet
        } finally {
            Pop-Location
        }
        (Get-ProcessLogs)[0].workingDirectory | Should -Be (Get-Item $TestDrive).FullName
    }

    It 'records stdout, including output returned to the caller' {
        $output = Invoke-ProcessLogs 'call' { 'first'; 'second' } -allowSuccessOutput
        $output | Should -Be @('first', 'second')
        (Get-ProcessLogs)[0].stdout | Should -Be @('first', 'second')
    }

    It 'records stderr' {
        Invoke-ProcessLogs 'call' { Write-Error 'fatal: not a git repository' }
        (Get-ProcessLogs)[0].stderr | Should -Be @('fatal: not a git repository')
    }

    Context 'with a command log file' {
        BeforeEach {
            $logPath = Join-Path $TestDrive 'command.log'
            Set-CommandLogPath $logPath
        }

        AfterEach {
            Set-CommandLogPath $null
        }

        It 'appends each call when it finishes' {
            Push-Location $TestDrive
            try {
                Invoke-ProcessLogs 'git rev-parse HEAD' -quiet {
                    'abc123'
                    Write-Error 'warning: something'
                    $global:LASTEXITCODE = 128
                } -allowSuccessOutput | Out-Null
            } finally {
                Pop-Location
            }

            $log = Get-Content $logPath
            $log[0] | Should -Be '--- git rev-parse HEAD'
            $log[1] | Should -Be "directory: $((Get-Item $TestDrive).FullName)"
            $log[2] | Should -Match '^exit code: 128 \(\d+\.\d\d\ds\)$'
            $log[3..6] | Should -Be @('stdout:', '    abc123', 'stderr:', '    warning: something')
        }

        It 'redacts credentials' {
            Invoke-ProcessLogs 'git fetch https://user:token@example.com/repo' -quiet {
                Write-Error "fatal: unable to access 'https://user:token@example.com/repo/'"
            }

            Get-Content $logPath -Raw | Should -Not -Match 'token'
        }

        It 'stops writing and warns once when the file cannot be written' {
            Mock -ModuleName 'processlog-framework' -CommandName 'Write-Warning' { }
            Set-CommandLogPath (Join-Path $TestDrive 'missing-folder/command.log')

            Invoke-ProcessLogs 'first' -quiet { }
            Invoke-ProcessLogs 'second' -quiet { }

            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Warning' -Times 1 -Exactly
            Get-CommandLogPath | Should -BeNullOrEmpty
        }

        It 'ends the file with the error that stopped the command' {
            try { throw 'nope not a valid remote' } catch { $err = $_ }

            Stop-CommandLog -failed -errorRecord $err

            Get-Content $logPath | Select-Object -Last 3 | Should -Be @('ERR:  nope not a valid remote', '', 'Result: failed')
        }

        It 'points to the log file when the command fails' {
            Stop-CommandLog -failed

            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -ParameterFilter { $Object -eq "Full log: $logPath" } -Times 1 -Exactly
            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -ParameterFilter { "$Object" -like 'Logs for*' } -Times 0 -Exactly
        }

        It 'prints nothing when the command succeeds' {
            Invoke-ProcessLogs 'call' -quiet { 'output' }

            Stop-CommandLog

            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -Times 0 -Exactly
        }

        It 'ends the file with the result' {
            Stop-CommandLog -failed

            (Get-Content $logPath)[-1] | Should -Be 'Result: failed'
            Get-CommandLogPath | Should -BeNullOrEmpty
        }
    }

    It 'starts a command log file with redacted lines' {
        $path = Join-Path $TestDrive 'new.log'
        try {
            New-CommandLogFile $path @('Command: git new', 'url: https://user:token@example.com')

            Get-CommandLogPath | Should -Be $path
            Get-Content $path | Should -Be @('Command: git new', 'url: https://***@example.com')
        } finally {
            Set-CommandLogPath $null
        }
    }

    It 'throws and keeps no command log path when the file cannot be created' {
        { New-CommandLogFile (Join-Path $TestDrive 'missing-folder/new.log') @('Command: git new') } | Should -Throw
        Get-CommandLogPath | Should -BeNullOrEmpty
    }

    It 'shows the process logs when a failed command has no log file' {
        Set-CommandLogPath $null
        Invoke-ProcessLogs 'call' -quiet { 'output' }

        Stop-CommandLog -failed

        Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -ParameterFilter { $Object -eq "Logs for 'call':" } -Times 1 -Exactly
    }

    It 'writes each call to the verbose stream when verbose output is on' {
        Set-ProcessLogVerbose $true
        try {
            $records = Invoke-ProcessLogs 'git status' -quiet { 'clean' } 4>&1
        } finally {
            Set-ProcessLogVerbose $false
        }

        $verbose = @($records | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] })
        $verbose.Count | Should -Be 1
        $verbose[0].Message -split "`n" | Select-Object -First 1 | Should -Be '--- git status'
        $verbose[0].Message | Should -Match 'exit code: 0'
        $verbose[0].Message | Should -Match '    clean'
    }

    It 'writes nothing to the verbose stream by default' {
        $records = Invoke-ProcessLogs 'git status' -quiet { 'clean' } 4>&1

        @($records | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Count | Should -Be 0
    }

    It 'turns verbose output off when the command ends' {
        Set-ProcessLogVerbose $true
        Stop-CommandLog

        $records = Invoke-ProcessLogs 'git status' -quiet { 'clean' } 4>&1

        @($records | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Count | Should -Be 0
    }

    It 'writes no file without a command log path' {
        Set-CommandLogPath $null
        Invoke-ProcessLogs 'call' -quiet { }
        Get-CommandLogPath | Should -BeNullOrEmpty
    }

    # Skipping because the "Working on 'sleep'..." cannot be mocked
    It 'can run for a while without logs' -Skip {
        Mock -ModuleName 'processlog-framework' -CommandName 'Get-IsQuiet' { return $false }
        $output = Invoke-ProcessLogs 'sleep' {
            Start-Sleep -Milliseconds 100
        } -beginThreshold 0.05

        $logs = Get-ProcessLogs
        $logs[0].name | Should -Be 'sleep'
        $logs[0].logs | Should -BeNullOrEmpty
        $output | Should -BeNullOrEmpty
        $logs.Count | Should -Be 1

        # Should -ModuleName 'processlog-framework' -Invoke -CommandName 'Write-Host' -ParameterFilter { $Object.StartsWith("Working on 'sleep'...") } -Times 1
        Should -ModuleName 'processlog-framework' -Invoke -CommandName 'Write-Host' -ParameterFilter { $Object.StartsWith("End 'sleep'.") } -Times 1
    }
}
