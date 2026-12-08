# ADR 03: every git call runs inside an Invoke-ProcessLogs script block, so it
# is recorded in the process log. This test parses the tools' code and lists
# every git call (or Invoke-PipeToProcess call, which starts git processes)
# that is not inside one.

Describe 'process log coverage' {
    BeforeAll {
        $root = Resolve-Path "$PSScriptRoot/../.."
        $sourceFiles = @(
            Get-ChildItem -Path $root -Filter 'git-*.ps1'
            Get-ChildItem -Path (Join-Path $root 'utils'), (Join-Path $root 'migration') -Recurse -Include '*.ps1', '*.psm1'
        ) | Where-Object {
            $_.Name -notmatch '\.(tests|mocks)\.ps' -and
            $_.Name -notmatch 'test-helper' -and
            $_.FullName -notmatch '[\\/]utils[\\/]testing' -and
            # Invoke-PipeToProcess is defined here; its callers are checked instead.
            $_.Name -ne 'Invoke-PipeToProcess.psm1'
        }
    }

    It 'runs every git call inside Invoke-ProcessLogs' {
        $uncovered = foreach ($file in $sourceFiles) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $calls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.GetCommandName() -in @('git', 'Invoke-PipeToProcess')
            }, $true)
            foreach ($call in $calls) {
                $parent = $call.Parent
                $covered = $false
                while ($null -ne $parent) {
                    if ($parent -is [System.Management.Automation.Language.CommandAst] -and $parent.GetCommandName() -eq 'Invoke-ProcessLogs') {
                        $covered = $true
                        break
                    }
                    $parent = $parent.Parent
                }
                if (-not $covered) {
                    "$([IO.Path]::GetRelativePath($root, $file.FullName)):$($call.Extent.StartLineNumber): $($call.Extent.Text)"
                }
            }
        }

        $uncovered | Should -BeNullOrEmpty
    }
}
