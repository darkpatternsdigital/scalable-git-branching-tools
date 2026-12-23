Describe 'diagnostic-framework' {
    BeforeAll {
        Import-Module -Scope Local "$PSScriptRoot/diagnostic-framework.psm1"
        Import-Module -Scope Local "$PSScriptRoot/diagnostic-framework.mocks.psm1"
        Import-Module -Scope Local "$PSScriptRoot/processlog-framework.mocks.psm1"
        Register-ProcessLog
    }

    Context 'when a new command starts' {
        It 'starts a new process log, so earlier commands in the session are not reported' {
            Import-Module -Scope Local "$PSScriptRoot/processlog-framework.psm1"
            Invoke-ProcessLogs 'from an earlier command' { 'output' } -quiet | Out-Null
            Get-ProcessLogs | Should -Not -BeNullOrEmpty

            New-Diagnostics | Out-Null

            Get-ProcessLogs | Should -BeNullOrEmpty
        }
    }

    Context 'with a command log file' {
        BeforeAll {
            Import-Module -Scope Local "$PSScriptRoot/processlog-framework.psm1"
        }

        BeforeEach {
            $logPath = Join-Path $TestDrive "$([Guid]::NewGuid().ToString('n')).log"
            Set-CommandLogPath $logPath
        }

        AfterEach {
            Set-CommandLogPath $null
        }

        It 'ends the file with the diagnostics and a failed result' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-ErrorDiagnostic $diag 'Error 1'
            Register-Diagnostics -throwInsteadOfExit | Out-Null
            { Assert-Diagnostics $diag } | Should -Throw

            Get-Content $logPath | Select-Object -Last 4 | Should -Be @('WARN: Warning 1', 'ERR:  Error 1', '', 'Result: failed')
            Get-CommandLogPath | Should -BeNullOrEmpty
        }

        It 'leaves the process logs in the file instead of the console' {
            Invoke-ProcessLogs 'git status' -quiet { 'output' }
            $diag = New-Diagnostics
            Invoke-ProcessLogs 'git status' -quiet { 'output' }
            Add-ErrorDiagnostic $diag 'Error 1'
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Throw

            $output | Should -Be @('ERR:  Error 1')
            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -ParameterFilter { "$Object" -like 'Logs for*' } -Times 0 -Exactly
            Should -Invoke -ModuleName 'processlog-framework' -CommandName 'Write-Host' -ParameterFilter { $Object -eq "Full log: $logPath" } -Times 1 -Exactly
        }

        It 'records warnings and keeps the file open when there is no error' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Register-Diagnostics -throwInsteadOfExit | Out-Null
            Assert-Diagnostics $diag

            Get-Content $logPath | Should -Be @('WARN: Warning 1')
            Get-CommandLogPath | Should -Be $logPath
        }
    }

    Context 'when diagnostics are passed' {
        It 'records diagnostics' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-ErrorDiagnostic $diag 'Error 1'
            Add-WarningDiagnostic $diag 'Warning 2'
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Throw

            $output | Should -Contain 'WARN: Warning 1'
            $output | Should -Contain 'WARN: Warning 2'
            $output | Should -Contain 'ERR:  Error 1'
        }
        
        It 'allows detection of no errors' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-WarningDiagnostic $diag 'Warning 2'

            Get-HasErrorDiagnostic $diag | Should -Be $false
        }
        
        It 'allows detection of errors' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-ErrorDiagnostic $diag 'Error 1'
            Add-WarningDiagnostic $diag 'Warning 2'

            Get-HasErrorDiagnostic $diag | Should -Be $true
        }
        
        It 'throws for errors but reports all diagnostics' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-ErrorDiagnostic $diag 'Error 1'
            Add-WarningDiagnostic $diag 'Warning 2'
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Throw

            $output | Should -Contain 'WARN: Warning 1'
            $output | Should -Contain 'WARN: Warning 2'
            $output | Should -Contain 'ERR:  Error 1'
        }

        It 'does not throw if there are no errors' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-WarningDiagnostic $diag 'Warning 2'
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Not -Throw

            $output | Should -Be @('WARN: Warning 1', 'WARN: Warning 2')
        }

        It 'only outputs warnings once' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-WarningDiagnostic $diag 'Warning 2'
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Not -Throw
            { Assert-Diagnostics $diag } | Should -Not -Throw
            
            $output | Should -Be @('WARN: Warning 1', 'WARN: Warning 2')
        }

        It 'can be empty' {
            $diag = New-Diagnostics
            $output = Register-Diagnostics -throwInsteadOfExit
            { Assert-Diagnostics $diag } | Should -Not -Throw

            $output | Should -BeNullOrEmpty
        }
        
        It 'provides an easy way to access diagnostic strings for testing' {
            $diag = New-Diagnostics
            Add-WarningDiagnostic $diag 'Warning 1'
            Add-WarningDiagnostic $diag 'Warning 2'
            $output = Get-DiagnosticStrings $diag

            $output | Should -Be @('WARN: Warning 1', 'WARN: Warning 2')
        }
    }

    Context 'when diagnostics are not passed' {
        It 'does not throw on warnings' {
            { Add-WarningDiagnostic $nil 'Warning 1' } | Should -Not -Throw
        }

        It 'throws on errors' {
            { Add-ErrorDiagnostic $nil 'Error 1' } | Should -Throw
        }
    }

}