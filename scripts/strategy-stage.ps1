# Laptop only. Stage a new revision and print dry-activate. Never switch implicitly.
param(
    [Parameter(Mandatory)][ValidateSet('aliyun','ovh')][string]$Target,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Revision,
    [Parameter(Mandatory)][ValidatePattern('^/[A-Za-z0-9./_-]+$')][string]$Base,
    [string]$Checkout = "$PSScriptRoot/../../strategy-server"
)
$ErrorActionPreference='Stop'
function Assert-StrategyCommand {
    if ($LASTEXITCODE -ne 0) {throw "Strategy staging failed ($LASTEXITCODE)"}
}
if (!$env:GIT_CONFIG_GLOBAL -or $env:GIT_CONFIG_NOSYSTEM -ne '1') {throw 'Set project Git environment'}
Push-Location $Checkout
try {
    $origin = git remote get-url origin
    if ($origin -notin @('git@github.com:dsoyet/strategy-server.git','https://github.com/dsoyet/strategy-server.git')) {throw 'Wrong source'}
    git fetch origin main
    Assert-StrategyCommand
    git merge-base --is-ancestor $Revision origin/main
    Assert-StrategyCommand
    & ./production/bundle.ps1 -Revision $Revision
    $file = "runtime/deploy/$Revision.tgz"
    $hash = (Get-FileHash -Algorithm SHA256 $file).Hash.ToLowerInvariant()
    $root = "/var/lib/strategy-releases/$Revision"
    $fingerprint = uv run --no-project --python 3.13 python "$PSScriptRoot/strategy-verify.py" $file
    Assert-StrategyCommand
    if ($fingerprint -notmatch "^[0-9a-f]{64}$") {throw "Invalid digest"}
    if ($Target -eq 'ovh') {
        scp -q "$PSScriptRoot/../modules/services/trading-server.nix" "$PSScriptRoot/../modules/services/trading-mcp.nix" "$PSScriptRoot/../modules/services/trading-mcp-endpoint.nix" "ovh:"
        Assert-StrategyCommand
    }
    scp -q $file "$PSScriptRoot/strategy-verify.py" "$PSScriptRoot/strategy-build.sh" "${Target}:"
    Assert-StrategyCommand
    ssh $Target "set -e; test -d /var/lib/strategy-deps/b8679893; echo '$hash  $Revision.tgz' | sha256sum -c -; sudo -n mkdir -m 0700 $root; sudo -n tar xzf $Revision.tgz --no-same-owner --no-same-permissions -C $root; sudo -n chmod -R go-w $root; sudo -n chmod 0755 $root"
    Assert-StrategyCommand
    $observed = ssh $Target "sudo -n /nix/store/mfgf8il6inzz4fk90aq1zjha52mn0mjl-python3-3.13.18/bin/python3.13 -I strategy-verify.py $root /var/lib/strategy-deps/b8679893"
    Assert-StrategyCommand
    if ($observed.Count -ne 2 -or $observed[0] -ne $fingerprint -or $observed[1] -ne '534cdb11c17c64493a59484327e2d671c9351ffde83402e8e494125b5b1b6c6a') {throw "Unverified files"}
    ssh $Target "sudo -n bash strategy-build.sh $Revision $Base"
    Assert-StrategyCommand
} finally {
    Pop-Location
}
