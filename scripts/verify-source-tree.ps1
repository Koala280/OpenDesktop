$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    # Git still publishes previously tracked files that match an ignore rule.
    $tracked = @(git ls-files --cached)
    if ($LASTEXITCODE -ne 0 -or !$tracked.Count) { throw 'Cannot read the Git index.' }
    $conflicts = @(git ls-files --cached --ignored --exclude-per-directory=.gitignore)
    if ($LASTEXITCODE -ne 0 -or $conflicts.Count) {
        throw "Tracked files excluded by the source rules: $($conflicts -join ', ')"
    }

    $required = @(
        'Cargo.toml', 'Cargo.lock', '.cargo/config.toml', 'LICENSE',
        'native/open-desktop-core/Cargo.toml', 'native/open-desktop-core/src/lib.rs',
        'native/open-desktop-app/Cargo.toml', 'native/open-desktop-app/src/main.rs',
        'native/open-desktop-app/src/update/tests.rs', 'native/open-desktop-app/build.rs',
        'native/open-desktop-app/app.rc', 'native/open-desktop-app/app.manifest',
        'native/open-desktop-app/assets/languages.json', 'Resources/icon.png',
        'Resources/open_desktop_icon.ico', 'installer/OpenDesktop.iss',
        'scripts/build-native.ps1', 'scripts/build-release.ps1', 'scripts/verify-native-binary.ps1',
        '.github/workflows/ci.yml', '.github/workflows/release.yml'
    )
    foreach ($path in $required) {
        if ($tracked -cnotcontains $path -or !(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Required source file is missing from the checkout or index: $path"
        }
    }
    $allowed = $tracked + @(
        'native/open-desktop-core/tests/new_test.rs',
        'native/open-desktop-app/src/new_module/submodule.rs',
        'native/open-desktop-app/src/bin/example.rs'
    )
    $excluded = @(git check-ignore --no-index -- @allowed)
    if ($LASTEXITCODE -ne 1 -or $excluded.Count) {
        throw "Required source paths would be ignored: $($excluded -join ', ')"
    }
    $local = @(
        '.env', '.env.local', '.cargo/credentials.toml', '.codex/settings.json',
        '.vscode/settings.json', 'native/open-desktop-app/settings.json',
        'DesktopPlus_Settings.json', 'OpenDesktop_Settings.json', 'data/Updates/pending.json',
        'native/open-desktop-app/assets/private.json', 'scripts/sign.local.ps1',
        'secrets/key.pem', 'signing.pfx', 'trace.log', 'temp.tmp', 'sample.wav',
        'track.flac', 'take.mp3', 'session.flp', 'private.png', 'local.zip',
        'artifacts/publish/win-x64/OpenDesktop.exe', 'target/debug/OpenDesktop.exe',
        'target/release/OpenDesktop.pdb', 'native/open-desktop-app/src/target/generated.rs'
    )
    $ignored = @(git check-ignore --no-index -- @local)
    if ($LASTEXITCODE -ne 0 -or (Compare-Object $local $ignored)) {
        throw 'A local, private or generated file could enter the source tree.'
    }
    Write-Host "Verified $($tracked.Count) tracked files and $($local.Count) local exclusions."
} finally {
    Pop-Location
}
