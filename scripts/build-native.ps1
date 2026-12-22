param(
    [Parameter(Mandatory = $true)][string]$TargetTriple,
    [ValidateSet('Release', 'Debug')][string]$Configuration = 'Release',
    [string]$Version = '',
    [switch]$IncludeLegacyUpdate
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$previousFlags = $env:CARGO_ENCODED_RUSTFLAGS
$previousVersion = $env:OPEN_DESKTOP_VERSION
$previousBridge = $env:OPEN_DESKTOP_BRIDGE
$previousTarget = $env:CARGO_TARGET_DIR
Push-Location $repoRoot
try {
    # Rust panic locations can embed a developer's absolute registry path.
    # Encoded flags preserve spaces in paths and take priority over .cargo/config.toml.
    $flags = @('-Ctarget-feature=+crt-static')
    if ($previousFlags) { $flags = @($previousFlags) }
    elseif ($env:RUSTFLAGS) { $flags = @($env:RUSTFLAGS.Trim() -split '\s+') }
    $cargoHome = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $HOME '.cargo' }
    $flags += "--remap-path-prefix=$repoRoot=/source"
    $flags += "--remap-path-prefix=$([IO.Path]::GetFullPath($cargoHome))=/cargo"
    $env:CARGO_ENCODED_RUSTFLAGS = $flags -join [char]31
    $env:CARGO_TARGET_DIR = Join-Path $repoRoot 'target'
    $env:OPEN_DESKTOP_BRIDGE = if ($IncludeLegacyUpdate) { '1' } else { '0' }
    if ($Version) { $env:OPEN_DESKTOP_VERSION = $Version }
    else { Remove-Item Env:OPEN_DESKTOP_VERSION -ErrorAction SilentlyContinue }
    $buildArgs = @('build', '--locked', '-p', 'open-desktop', '--target', $TargetTriple)
    if ($Configuration -eq 'Release') { $buildArgs += '--release' }
    & cargo @buildArgs
    if ($LASTEXITCODE -ne 0) { throw "Cargo build failed for $TargetTriple." }
} finally {
    $env:CARGO_ENCODED_RUSTFLAGS = $previousFlags
    $env:OPEN_DESKTOP_VERSION = $previousVersion
    $env:OPEN_DESKTOP_BRIDGE = $previousBridge
    $env:CARGO_TARGET_DIR = $previousTarget
    Pop-Location
}
