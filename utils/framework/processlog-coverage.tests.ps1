# ADR 03: every git call runs inside an Invoke-ProcessLogs script block, so it
# is recorded in the process log. This test parses the tools' code and lists
# every git call (or Invoke-PipeToProcess call, which starts git processes)
# that is not inside one.

Describe 'process log coverage' {
    BeforeAll {
        $root = Resolve-Path "$PSScriptRoot/../.."
        $sourceFiles = @(
            # All root scripts, including init.ps1, which git-tool-update.ps1 also runs.
            Get-ChildItem -Path $root -Filter '*.ps1'
            Get-ChildItem -Path (Join-Path $root 'utils'), (Join-Path $root 'migration') -Recurse -Include '*.ps1', '*.psm1'
        ) | Where-Object {
            $_.Name -notmatch '\.(tests|mocks)\.ps' -and
            $_.Name -notmatch 'test-helper' -and
            $_.FullName -notmatch '[\\/]utils[\\/]testing' -and
            # Invoke-PipeToProcess is defined here; its callers are checked instead.
            $_.Name -ne 'Invoke-PipeToProcess.psm1'
        }

        # True if $node is inside a script block passed to Invoke-ProcessLogs
        # (not, for example, inside its description string).
        function Test-InsideProcessLogsBlock($node) {
            for ($current = $node; $null -ne $current.Parent; $current = $current.Parent) {
                if ($current -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -and
                    $current.Parent -is [System.Management.Automation.Language.CommandAst] -and
                    $current.Parent.GetCommandName() -eq 'Invoke-ProcessLogs') {
                    return $true
                }
            }
            return $false
        }
    }

    It 'runs every git call inside Invoke-ProcessLogs' {
        $uncovered = foreach ($file in $sourceFiles) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $calls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.GetCommandName() -in @('git', 'git.exe', 'Invoke-PipeToProcess')
            }, $true)
            foreach ($call in $calls) {
                if (-not (Test-InsideProcessLogsBlock $call)) {
                    "$([IO.Path]::GetRelativePath($root, $file.FullName)):$($call.Extent.StartLineNumber): $($call.Extent.Text)"
                }
            }
        }

        $uncovered | Should -BeNullOrEmpty
    }
}
