# Helpers for integration tests: each test gets a temporary repository with a
# local bare remote, runs the tools in child processes against real git, and
# checks the resulting state.

$toolsPath = (Resolve-Path "$PSScriptRoot/..").Path

# Environment variables set for every repository, so the user's own git
# configuration (signing, hooks, aliases) cannot affect the tests.
function Get-IsolatedEnvironment([string] $root) {
    return [ordered]@{
        GIT_CONFIG_GLOBAL = (Join-Path $root 'gitconfig')
        GIT_CONFIG_NOSYSTEM = '1'
        GIT_AUTHOR_NAME = 'Integration Test'
        GIT_AUTHOR_EMAIL = 'integration@example.com'
        GIT_COMMITTER_NAME = 'Integration Test'
        GIT_COMMITTER_EMAIL = 'integration@example.com'
    }
}

function Invoke-QuietGit {
    & git @args 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "git $args failed with exit code $LASTEXITCODE" }
}

# Creates a repository with an initial commit on `main`, pushed to a local bare
# remote named `origin`, with the tools' aliases installed by `init.ps1`.
function New-IntegrationRepo {
    $root = Join-Path ([IO.Path]::GetTempPath()) "sgbt-integration-$([Guid]::NewGuid().ToString('n').Substring(0, 8))"
    New-Item -ItemType Directory $root | Out-Null

    $environment = Get-IsolatedEnvironment $root
    $savedEnvironment = @{}
    foreach ($key in $environment.Keys) {
        $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $environment[$key])
    }
    New-Item -ItemType File $environment.GIT_CONFIG_GLOBAL | Out-Null

    $repo = [pscustomobject]@{
        Root = $root
        Remote = (Join-Path $root 'remote.git')
        Path = (Join-Path $root 'repo')
        SavedEnvironment = $savedEnvironment
    }
    try {
        Invoke-QuietGit init -q --bare -b main $repo.Remote
        Invoke-QuietGit init -q -b main $repo.Path
        Invoke-QuietGit -C $repo.Path commit -q --allow-empty -m 'Initial commit'
        Invoke-QuietGit -C $repo.Path remote add origin $repo.Remote
        Invoke-QuietGit -C $repo.Path push -q -u origin main

        $init = Invoke-ToolScript $repo 'init.ps1'
        if ($init.ExitCode -ne 0) { throw "init.ps1 failed: $($init.Output)" }
    } catch {
        # Setup failed, so the caller never gets $repo to clean up.
        Remove-IntegrationRepo $repo
        throw
    }
    return $repo
}

# Restores the environment and deletes the repository. Safe to call with $null,
# such as from AfterEach when New-IntegrationRepo threw.
function Remove-IntegrationRepo($repo) {
    if ($null -eq $repo) { return }
    foreach ($key in $repo.SavedEnvironment.Keys) {
        # PowerShell passes $null to a string parameter as '', which would leave
        # the variable set but empty; NullString deletes it.
        $value = $repo.SavedEnvironment[$key] ?? [NullString]::Value
        [Environment]::SetEnvironmentVariable($key, $value)
    }
    try {
        Remove-Item -Recurse -Force $repo.Root -ErrorAction Stop
    } catch {
        Write-Warning "Could not delete integration test repository $($repo.Root): $_"
    }
}

# Invoke-GitAlias and Invoke-ToolScript are simple functions on purpose: an
# advanced function (any [Parameter] attribute) gets PowerShell's common
# parameters, so a tool option such as `-d` would be taken as `-Debug` and never
# reach the tool. In a simple function, options that don't match a declared
# parameter pass through in $args. The declared parameters have names no tool
# option abbreviates to.

# Typed directly, PowerShell passes `a,b` to a native command as one argument,
# 'a,b'. Splatting an array argument would pass 'a' and 'b' separately, so join
# array arguments with commas first, as typing the command would. The leading
# comma stops `return` unrolling a one-element array to a string, which a splat
# would pass as its first character.
function ConvertTo-NativeArguments([object[]] $arguments) {
    return , [string[]]@($arguments | ForEach-Object { $_ -is [array] ? ($_ -join ',') : "$_" })
}

# Runs a git alias installed by init.ps1, such as `new` or `add-deps`:
#     Invoke-GitAlias $repo new feature/c -d feature/a,feature/b
function Invoke-GitAlias($integrationRepo) {
    $arguments = ConvertTo-NativeArguments $args
    return Invoke-CommandResult { & git -C $integrationRepo.Path @arguments }
}

# Runs one of the tools' scripts directly in a new process of the running
# PowerShell, the way automation does:
#     Invoke-ToolScript $repo git-new.ps1 feature/c -d feature/a,feature/b
function Invoke-ToolScript($integrationRepo, $toolScriptName) {
    $arguments = ConvertTo-NativeArguments $args
    $pwsh = (Get-Process -Id $PID).Path
    return Invoke-CommandResult { & $pwsh -NoProfile -WorkingDirectory $integrationRepo.Path -File (Join-Path $toolsPath $toolScriptName) @arguments }
}

# Runs several of the tools' scripts in one PowerShell session, to catch state
# that carries over between commands. $commands is PowerShell in which $tools is
# the tools folder; the result's exit code is that of the last command:
#     Invoke-ToolSession $repo '& $tools/git-new.ps1 feature/b; & $tools/git-show-deps.ps1'
function Invoke-ToolSession($integrationRepo, [string] $commands) {
    $pwsh = (Get-Process -Id $PID).Path
    $session = "`$tools = '$($toolsPath.Replace("'", "''"))'`n$commands`nexit `$LASTEXITCODE"
    return Invoke-CommandResult { & $pwsh -NoProfile -WorkingDirectory $integrationRepo.Path -Command $session }
}

# Runs a native command and returns its exit code and combined output lines.
function Invoke-CommandResult([scriptblock] $command) {
    $output = & $command 2>&1 | ForEach-Object { "$_" }
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

function Get-RemoteBranches([Parameter(Mandatory)] $repo) {
    return [string[]](git -C $repo.Remote for-each-ref '--format=%(refname:short)' refs/heads)
}

# Reads the dependency graph from the remote's `$dependencies` branch, as a
# hashtable of branch name to its dependencies. Throws if a branch has more
# than one entry, which would mean the tools corrupted the tree.
function Get-RemoteDependencies([Parameter(Mandatory)] $repo) {
    $result = @{}
    # -z: NUL-separated entries with unquoted paths, so any branch name parses.
    $entries = (git -C $repo.Remote ls-tree -r -z '$dependencies' 2>$null) -join "`n" -split "`0" | Where-Object { $_ }
    foreach ($entry in $entries) {
        $record, $name = $entry.Split("`t", 2)
        if ($result.ContainsKey($name)) { throw "`$dependencies has more than one entry for '$name'" }
        $hash = $record.Split(' ')[2]
        $result[$name] = [string[]](git -C $repo.Remote cat-file -p $hash | Where-Object { $_ })
    }
    return $result
}

Export-ModuleMember -Function New-IntegrationRepo, Remove-IntegrationRepo, Invoke-GitAlias, Invoke-ToolScript, Invoke-ToolSession, Get-RemoteBranches, Get-RemoteDependencies
