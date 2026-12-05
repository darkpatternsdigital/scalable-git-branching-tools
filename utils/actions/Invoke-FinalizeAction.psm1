Import-Module -Scope Local "$PSScriptRoot/../core.psm1"
Import-Module -Scope Local "$PSScriptRoot/../framework.psm1"
Import-Module -Scope Local "$PSScriptRoot/../query-state.psm1"
Import-Module -Scope Local "$PSScriptRoot/finalize/Register-FinalizeActionCheckout.psm1"
Import-Module -Scope Local "$PSScriptRoot/finalize/Register-FinalizeActionSetBranches.psm1"
Import-Module -Scope Local "$PSScriptRoot/finalize/Register-FinalizeActionTrack.psm1"

$finalizeActions = @{
    'checkout' = ${function:Invoke-CheckoutFinalizeAction}
    'set-branches' = ${function:Invoke-SetBranchesFinalizeAction}
    'track' = ${function:Invoke-TrackFinalizeAction}
}

function Invoke-FinalizeAction(
    [PSObject] $actionDefinition,
    [Parameter()][AllowNull()][AllowEmptyCollection()][System.Collections.ArrayList] $diagnostics,
    [switch] $dryRun
) {
    $actionDefinition = ConvertTo-Hashtable $actionDefinition

    # look up type
    $targetAction = $finalizeActions[$actionDefinition.type]
    if ($null -eq $targetAction) {
        Add-ErrorDiagnostic $diagnostics "Could not find finalize action type '$($actionDefinition.type)'"
        return $null
    }

    # if a condition is specified, ensure it is truthy
    if ($actionDefinition.Keys -contains 'condition' -AND -not $actionDefinition.condition) {
        return $null
    }

    # run
    $parameters = ConvertTo-Hashtable $actionDefinition.parameters
    try {
        $outputs = & $targetAction @parameters -diagnostics $diagnostics -dryRun:$dryRun
    } catch {
        Add-ErrorDiagnostic $diagnostics "Unhandled exception occurred while running '$(ConvertTo-Json $actionDefinition -Depth 10)':"
        Add-ErrorException $diagnostics $_
    }

    return $outputs
}

function Get-CachedCurrentBranch([Hashtable] $state) {
    # Only look up the current branch if an action needs it.
    if (-not $state.ContainsKey('currentBranch')) { $state.currentBranch = Get-CurrentBranch }
    return $state.currentBranch
}

function Test-FinalizeActionChangesWorkingDirectory([Hashtable] $actionDefinition, [Hashtable] $state, $config) {
    $parameters = $null -eq $actionDefinition.parameters ? @{} : (ConvertTo-Hashtable $actionDefinition.parameters)
    switch ($actionDefinition.type) {
        'checkout' { return $true }
        'track' {
            # track runs `git reset --hard` when a branch is the current branch
            if ($null -eq $config.remote) { return $false }
            $currentBranch = Get-CachedCurrentBranch $state
            if (-not $currentBranch) { return $false }
            foreach ($branch in $parameters.branches) {
                if ($branch -eq $currentBranch) { return $true }
                if ((Get-LocalBranchForRemote $branch) -eq $currentBranch) { return $true }
            }
        }
        'set-branches' {
            # without a remote, set-branches runs `git reset --hard` for the current branch
            if ($null -ne $config.remote) { return $false }
            $currentBranch = Get-CachedCurrentBranch $state
            if (-not $currentBranch) { return $false }
            return (ConvertTo-Hashtable $parameters.branches).Keys -contains $currentBranch
        }
    }
    return $false
}

# Finalize actions push before they update the working directory. Check the
# working directory before any of them runs, so a dirty working directory stops
# the command before it changes the remote.
function Assert-FinalizeActionsCanRun(
    [Parameter()][AllowNull()][AllowEmptyCollection()][PSObject[]] $actionDefinitions,
    [Parameter()][AllowNull()][AllowEmptyCollection()][System.Collections.ArrayList] $diagnostics
) {
    $config = Get-Configuration
    $state = @{}
    foreach ($definition in $actionDefinitions) {
        $definition = ConvertTo-Hashtable $definition
        if ($definition.Keys -contains 'condition' -AND -not $definition.condition) { continue }
        if (Test-FinalizeActionChangesWorkingDirectory $definition $state $config) {
            Assert-CleanWorkingDirectory -diagnostics $diagnostics
            return
        }
    }
}

Export-ModuleMember -Function Invoke-FinalizeAction, Assert-FinalizeActionsCanRun
