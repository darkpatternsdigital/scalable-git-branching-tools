Import-Module -Scope Local "$PSScriptRoot/../testing.psm1"
Import-Module -Scope Local "$PSScriptRoot/commandlog-framework.psm1"

function Initialize-CommandLogGit([AllowNull()][string] $gitCommonDir) {
    $toolsRoot = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
    if ($null -eq $gitCommonDir) {
        Mock -ModuleName 'commandlog-framework' -CommandName git -ParameterFilter { ($args -join ' ') -eq 'rev-parse --git-common-dir' } {
            $global:LASTEXITCODE = 128
        }
    } else {
        Invoke-MockGitModule -ModuleName 'commandlog-framework' -gitCli 'rev-parse --git-common-dir' -MockWith $gitCommonDir
    }
    Invoke-MockGitModule -ModuleName 'commandlog-framework' -gitCli "-C $toolsRoot describe --tags --always --long" -MockWith 'v0.1.1-3-gabc1234'
    Invoke-MockGitModule -ModuleName 'commandlog-framework' -gitCli '--version' -MockWith 'git version 2.47.0'
}

function Lock-CommandLog {
    Mock -ModuleName commandlog-framework -CommandName Get-IsCommandLogEnabled { return $false }
}

Export-ModuleMember -Function Initialize-CommandLogGit, Lock-CommandLog
