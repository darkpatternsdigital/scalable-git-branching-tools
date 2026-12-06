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

    $remote = Join-Path $root 'remote.git'
    $path = Join-Path $root 'repo'
    Invoke-QuietGit init -q --bare -b main $remote
    Invoke-QuietGit init -q -b main $path
    Invoke-QuietGit -C $path commit -q --allow-empty -m 'Initial commit'
    Invoke-QuietGit -C $path remote add origin $remote
    Invoke-QuietGit -C $path push -q -u origin main

    $repo = [pscustomobject]@{
        Root = $root
        Remote = $remote
        Path = $path
        SavedEnvironment = $savedEnvironment
    }
    $init = Invoke-ToolScript $repo -Script 'init.ps1'
    if ($init.ExitCode -ne 0) { throw "init.ps1 failed: $($init.Output)" }
    return $repo
}

function Remove-IntegrationRepo([Parameter(Mandatory)] $repo) {
    foreach ($key in $repo.SavedEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key, $repo.SavedEnvironment[$key])
    }
    Remove-Item -Recurse -Force $repo.Root -ErrorAction SilentlyContinue
}

# Runs a git alias installed by init.ps1, such as `new` or `add-deps`.
function Invoke-GitAlias(
    [Parameter(Mandatory, Position = 0)] $repo,
    [Parameter(ValueFromRemainingArguments)][string[]] $Arguments
) {
    $output = & git -C $repo.Path @Arguments 2>&1 | ForEach-Object { "$_" }
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

# Runs one of the tools' scripts directly in a new pwsh process, the way
# automation does. -Script is the file name, such as `git-new.ps1`.
function Invoke-ToolScript(
    [Parameter(Mandatory, Position = 0)] $repo,
    [Parameter(Mandatory)][string] $Script,
    [Parameter(ValueFromRemainingArguments)][string[]] $Arguments
) {
    $output = & pwsh -NoProfile -WorkingDirectory $repo.Path -File (Join-Path $toolsPath $Script) @Arguments 2>&1 | ForEach-Object { "$_" }
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

function Get-RemoteBranches([Parameter(Mandatory)] $repo) {
    return [string[]](git -C $repo.Remote for-each-ref '--format=%(refname:short)' refs/heads)
}

# Reads the dependency graph from the remote's `$dependencies` branch, as a
# hashtable of branch name to its dependencies.
function Get-RemoteDependencies([Parameter(Mandatory)] $repo, [string] $dependencyBranch = '$dependencies') {
    $result = @{}
    $entries = git -C $repo.Remote ls-tree -r $dependencyBranch 2>$null
    foreach ($entry in $entries) {
        $record, $name = $entry.Split("`t")
        $hash = $record.Split(' ')[2]
        $result[$name] = [string[]](git -C $repo.Remote cat-file -p $hash | Where-Object { $_ })
    }
    return $result
}

Export-ModuleMember -Function New-IntegrationRepo, Remove-IntegrationRepo, Invoke-GitAlias, Invoke-ToolScript, Get-RemoteBranches, Get-RemoteDependencies
