BeforeAll {
    . "$PSScriptRoot/../utils/testing.ps1"
    Import-Module -Scope Local "$PSScriptRoot/Invoke-Migration.mocks.psm1"
    Import-Module -Scope Local "$PSScriptRoot/Invoke-Migration.psm1"

    # User-interface commands are a bit noisy; TODO: add quiet option and test it by making this throw
    Mock -CommandName Write-Host -ModuleName 'Invoke-Migration' { throw 'Ran something it shouldn''t have' }
    Mock -CommandName Write-Debug -ModuleName 'Invoke-Migration' {}
}

Describe 'Invoke-Migration' {
    It 'runs no migrations unless configured' {
        $commit = 'baadf00d'
        $mock = Initialize-RunNoMigrations $commit

        Invoke-Migration -from $commit

        Invoke-VerifyMock $mock -Times 1
    }

    It 'runs a migration if newer' {
        $commit = 'baadf00d'
        $mock = Initialize-RunNoMigrations $commit
        Initialize-RunMigration $commit 'cd9b27ecd32526716f7b374ba05780ce49366cc8'

        $paramFilter = { $object -eq 'Running migration, such as updating local configuration.' }
        Mock -CommandName Write-Host -ModuleName 'Invoke-Migration' -ParameterFilter $paramFilter

        Invoke-Migration -from $commit

        Invoke-VerifyMock $mock -Times 1
        Should -Invoke -CommandName Write-Host -ModuleName 'Invoke-Migration' -ParameterFilter $paramFilter -Times 1
    }

    Context 'line/v0 migration' {
        BeforeAll {
            $lineV0Commit = '59880bc724c10717818512c1351f77c51582ca67'
            function Initialize-MigrationGit([string] $gitCli, [object] $result) {
                $mock = New-VerifiableMock `
                    -ModuleName 'Invoke-Migration' `
                    -CommandName git `
                    -ParameterFilter $([scriptblock]::Create("(`$args -join ' ') -eq '$gitCli'"))
                Invoke-WrapMock $mock -MockWith {
                    $global:LASTEXITCODE = 0
                    $result
                }.GetNewClosure()
                return $mock
            }
        }

        It 'moves an install that tracks main onto line/v0' {
            $commit = 'baadf00d'
            Initialize-RunNoMigrations $commit
            Initialize-RunMigration $commit $lineV0Commit
            $paramFilter = { $object -like "git-tools moved from 'main' to 'line/v0'*" }
            Mock -CommandName Write-Host -ModuleName 'Invoke-Migration' -ParameterFilter $paramFilter

            $mocks = @(
                Initialize-MigrationGit 'branch --show-current' 'main'
                Initialize-MigrationGit 'config branch.main.remote' 'origin'
                Initialize-MigrationGit 'fetch origin line/v0'
                Initialize-MigrationGit 'branch -m main line/v0'
                Initialize-MigrationGit 'branch --set-upstream-to origin/line/v0 line/v0'
            )

            Invoke-Migration -from $commit

            Invoke-VerifyMock $mocks -Times 1
            Should -Invoke -CommandName Write-Host -ModuleName 'Invoke-Migration' -ParameterFilter $paramFilter -Times 1
        }

        It 'leaves an install on another branch alone' {
            $commit = 'baadf00d'
            Initialize-RunNoMigrations $commit
            Initialize-RunMigration $commit $lineV0Commit
            $mock = Initialize-MigrationGit 'branch --show-current' 'feature/something'

            Invoke-Migration -from $commit

            Invoke-VerifyMock $mock -Times 1
        }

        It 'leaves a main without a remote alone' {
            $commit = 'baadf00d'
            Initialize-RunNoMigrations $commit
            Initialize-RunMigration $commit $lineV0Commit
            $mocks = @(
                Initialize-MigrationGit 'branch --show-current' 'main'
                Initialize-MigrationGit 'config branch.main.remote' $null
            )

            Invoke-Migration -from $commit

            Invoke-VerifyMock $mocks -Times 1
        }
    }
}
