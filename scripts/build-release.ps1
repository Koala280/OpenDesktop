param(
    [string]$Version = "",
    [ValidateSet("win-x64", "win-arm64", "win-x86")][string]$RuntimeIdentifier = "win-x64",
    [ValidateSet("Release", "Debug")][string]$Configuration = "Release",
    [switch]$SkipInstaller,
    [switch]$IncludeLegacyUpdate,
    [switch]$SignArtifacts,
    [string]$SignToolPath = "",
    [string]$CertificatePath = "",
    [string]$CertificatePassword = "",
    [string]$TimestampUrl = "http://timestamp.digicert.com",
    [string]$DigestAlgorithm = "SHA256"
)

$ErrorActionPreference = "Stop"

function Require-Command {
    param([Parameter(Mandatory = $true)][string]$Name)

    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if (-not $cmd)
    {
        throw "Required command '$Name' was not found in PATH."
    }
}

function Assert-SemVer {
    param([Parameter(Mandatory = $true)][string]$InputVersion)

    # SemVer: MAJOR.MINOR.PATCH with optional -prerelease / +build
    if ($InputVersion -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z\.-]+)?(?:\+[0-9A-Za-z\.-]+)?$')
    {
        throw "Version '$InputVersion' is invalid. Expected format: MAJOR.MINOR.PATCH (optional -prerelease/+build)."
    }
}

function Resolve-SignToolPath {
    param([string]$RequestedPath)

    if (-not [string]::IsNullOrWhiteSpace($RequestedPath))
    {
        if (-not (Test-Path $RequestedPath))
        {
            throw "Configured SignToolPath does not exist: $RequestedPath"
        }
        return $RequestedPath
    }

    $candidates = @()
    if ($env:ProgramFiles)
    {
        $candidates += Join-Path $env:ProgramFiles "Windows Kits\10\bin"
    }
    $programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
    if ($programFilesX86)
    {
        $candidates += Join-Path $programFilesX86 "Windows Kits\10\bin"
    }

    foreach ($base in $candidates)
    {
        if (-not (Test-Path $base)) { continue }

        $found = Get-ChildItem -Path $base -Recurse -Filter signtool.exe -File -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending |
            Select-Object -First 1
        if ($found)
        {
            return $found.FullName
        }
    }

    throw "SignArtifacts was requested, but signtool.exe could not be found. Provide -SignToolPath."
}

function Sign-File {
    param(
        [Parameter(Mandatory = $true)][string]$ToolPath,
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string]$CertPath,
        [Parameter(Mandatory = $true)][string]$CertPassword,
        [Parameter(Mandatory = $true)][string]$Timestamp,
        [Parameter(Mandatory = $true)][string]$Digest
    )

    if (-not (Test-Path $FilePath))
    {
        throw "Cannot sign missing file: $FilePath"
    }

    Write-Host "Signing $FilePath ..."
    & $ToolPath sign /fd $Digest /td $Digest /tr $Timestamp /f $CertPath /p $CertPassword $FilePath
    if ($LASTEXITCODE -ne 0)
    {
        throw "Code signing failed for '$FilePath'."
    }
}

function Write-ChecksumFile {
    param(
        [Parameter(Mandatory = $true)][string]$OutputPath,
        [Parameter(Mandatory = $true)][string[]]$ArtifactPaths
    )

    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($artifact in $ArtifactPaths)
    {
        if (-not (Test-Path -LiteralPath $artifact -PathType Leaf)) { throw "Missing artifact: $artifact" }
        $hash = (Get-FileHash -Algorithm SHA256 -Path $artifact).Hash.ToLowerInvariant()
        $name = Split-Path -Leaf $artifact
        $lines.Add("$hash *$name")
    }

    $lines | Set-Content -Path $OutputPath -Encoding UTF8
}

function Write-PortablePackage {
    param([string]$Destination, [string]$EntryName)

    # Keep both the regular archive and the optional update alias limited to
    # the exact same verified executable and the repository's license.
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $stream = [IO.File]::Create($Destination)
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
        try {
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $publishedExe, $EntryName)
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $publishDir 'LICENSE'), 'LICENSE')
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }
    Write-Host "Portable package created: $Destination"
}

Require-Command -Name "cargo"

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptRoot
$manifestFile = Join-Path $repoRoot "Cargo.toml"
if ([string]::IsNullOrWhiteSpace($Version)) {
    $metadata = & cargo metadata --locked --no-deps --format-version 1 --manifest-path $manifestFile | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw "Cannot read the Cargo package version." }
    $Version = ($metadata.packages | Where-Object name -eq 'open-desktop').version
}
Assert-SemVer -InputVersion $Version
$targetTriple = @{ "win-x64" = "x86_64-pc-windows-msvc"; "win-arm64" = "aarch64-pc-windows-msvc"; "win-x86" = "i686-pc-windows-msvc" }[$RuntimeIdentifier]
if (-not $SkipInstaller -and $RuntimeIdentifier -ne "win-x64") {
    throw "The installer targets x64. Use -SkipInstaller for other architectures."
}
$issPath = Join-Path $repoRoot "installer\OpenDesktop.iss"

$artifactsRoot = Join-Path $repoRoot "artifacts"
$publishRoot = Join-Path $artifactsRoot "publish"
$publishDir = Join-Path $publishRoot $RuntimeIdentifier
$installerDir = Join-Path $artifactsRoot "installer"
$portableZip = Join-Path $artifactsRoot "OpenDesktop-$Version-$RuntimeIdentifier-portable.zip"
$legacyZip = Join-Path $artifactsRoot "DesktopPlus-$Version-$RuntimeIdentifier-portable.zip"
$checksumsFile = Join-Path $artifactsRoot "SHA256SUMS.txt"
$manifestPath = Join-Path $artifactsRoot "release-manifest.json"
$publishedExe = Join-Path $publishDir "OpenDesktop.exe"
$installerExe = Join-Path $installerDir "OpenDesktop-Setup-$Version.exe"

if ($SignArtifacts)
{
    if ([string]::IsNullOrWhiteSpace($CertificatePassword))
    {
        $CertificatePassword = [Environment]::GetEnvironmentVariable("OPEN_DESKTOP_SIGN_CERT_PASSWORD")
    }
    # Retain the credential name used by existing signing environments.
    if ([string]::IsNullOrWhiteSpace($CertificatePassword))
    {
        $CertificatePassword = [Environment]::GetEnvironmentVariable("DP_SIGN_CERT_PASSWORD")
    }

    if ([string]::IsNullOrWhiteSpace($CertificatePath) -or [string]::IsNullOrWhiteSpace($CertificatePassword))
    {
        throw "When -SignArtifacts is used, -CertificatePath and -CertificatePassword (or env:OPEN_DESKTOP_SIGN_CERT_PASSWORD) are required."
    }
}

foreach ($directory in @($artifactsRoot, $publishRoot, $publishDir, $installerDir)) {
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    if (((Get-Item -LiteralPath $directory).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Unexpected redirected build directory: $directory"
    }
}

Write-Host "Building native Rust Open Desktop ($Configuration / $targetTriple / version $Version)..."
& (Join-Path $scriptRoot "build-native.ps1") -Configuration $Configuration -TargetTriple $targetTriple -Version $Version -IncludeLegacyUpdate:$IncludeLegacyUpdate
$binary = Join-Path $repoRoot "target\$targetTriple\$($Configuration.ToLowerInvariant())\OpenDesktop.exe"
Copy-Item -LiteralPath $binary -Destination $publishedExe
Copy-Item -LiteralPath (Join-Path $repoRoot "LICENSE") -Destination $publishDir

if (-not (Test-Path $publishedExe))
{
    throw "Expected published executable not found: $publishedExe"
}
& (Join-Path $scriptRoot "verify-native-binary.ps1") -Executable $publishedExe
if ((Get-Item -LiteralPath $publishedExe).VersionInfo.ProductVersion -cne $Version) {
    throw 'The packaged executable version does not match the release manifest.'
}

$resolvedSignTool = $null
if ($SignArtifacts)
{
    $resolvedSignTool = Resolve-SignToolPath -RequestedPath $SignToolPath
    Sign-File `
        -ToolPath $resolvedSignTool `
        -FilePath $publishedExe `
        -CertPath $CertificatePath `
        -CertPassword $CertificatePassword `
        -Timestamp $TimestampUrl `
        -Digest $DigestAlgorithm
}

Write-PortablePackage -Destination $portableZip -EntryName 'OpenDesktop.exe'
if ($IncludeLegacyUpdate) {
    Write-PortablePackage -Destination $legacyZip -EntryName 'DesktopPlus.exe'
}

$builtInstaller = $false
if (-not $SkipInstaller)
{
    $isccCandidates = @()
    if ($env:ProgramFiles)
    {
        $isccCandidates += Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"
    }

    $programFilesX86 = [Environment]::GetEnvironmentVariable("ProgramFiles(x86)")
    if ($programFilesX86)
    {
        $isccCandidates += Join-Path $programFilesX86 "Inno Setup 6\ISCC.exe"
    }

    $isccPath = $isccCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $isccPath)
    {
        throw "Inno Setup 6 not found. Install it or explicitly use -SkipInstaller for a portable-only build."
    }
    else
    {
        Write-Host "Building installer with Inno Setup..."
        & $isccPath `
            "/DMyAppVersion=$Version" `
            "/DMyPublishDir=$publishDir" `
            "/DMyOutputDir=$installerDir" `
            $issPath

        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $installerExe -PathType Leaf))
        {
            throw "Inno Setup build failed."
        }

        if ($SignArtifacts)
        {
            Sign-File `
                -ToolPath $resolvedSignTool `
                -FilePath $installerExe `
                -CertPath $CertificatePath `
                -CertPassword $CertificatePassword `
                -Timestamp $TimestampUrl `
                -Digest $DigestAlgorithm
        }
        $builtInstaller = $true
    }
}
else
{
    Write-Host "Installer build skipped (-SkipInstaller)."
}

$artifactList = New-Object System.Collections.Generic.List[string]
$artifactList.Add($portableZip)
if ($IncludeLegacyUpdate) { $artifactList.Add($legacyZip) }
if ($builtInstaller)
{
    $artifactList.Add($installerExe)
}

Write-ChecksumFile -OutputPath $checksumsFile -ArtifactPaths $artifactList.ToArray()
Write-Host "Checksums written: $checksumsFile"

if (Get-Command git -ErrorAction SilentlyContinue)
{
    try
    {
        $commitSha = (git -C $repoRoot rev-parse --short HEAD 2>$null).Trim()
    }
    catch
    {
        $commitSha = ""
    }
}
else
{
    $commitSha = ""
}

$artifactList.Add($checksumsFile)
$manifest = [ordered]@{
    product = "Open Desktop"
    version = $Version
    runtimeIdentifier = $RuntimeIdentifier
    configuration = $Configuration
    implementation = "Rust / Win32"
    targetTriple = $targetTriple
    buildTimeUtc = (Get-Date).ToUniversalTime().ToString("o")
    commit = $commitSha
    artifacts = @(foreach ($file in $artifactList) {
        # GitHub release assets use basenames. Never publish build-machine paths.
        [ordered]@{ path = (Split-Path -Leaf $file); exists = (Test-Path -LiteralPath $file) }
    })
}

$manifest | ConvertTo-Json -Depth 6 | Set-Content -Path $manifestPath -Encoding UTF8
Write-Host "Release manifest written: $manifestPath"

Write-Host "Release artifacts are ready in: $artifactsRoot"
