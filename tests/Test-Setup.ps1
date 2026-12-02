[CmdletBinding(DefaultParameterSetName = 'UpstreamSource')]
param(
    [Parameter(Mandatory, ParameterSetName = 'UpstreamSource')]
    [string] $UpstreamSource,

    [Parameter(Mandatory, ParameterSetName = 'WindowsRuntime')]
    [string] $WindowsRuntime,

    [string] $FixtureParent = [System.IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$setupPath = Join-Path $repoRoot 'Setup.ps1'
$payloadRoot = Join-Path $repoRoot 'payload'
$manifest = Get-Content -LiteralPath (Join-Path $repoRoot 'compatibility.json') -Raw | ConvertFrom-Json
$windowsSource = if ($PSCmdlet.ParameterSetName -eq 'UpstreamSource') {
    Join-Path $UpstreamSource 'windows'
} else {
    $WindowsRuntime
}
$sourceVersionPath = Join-Path $windowsSource 'VERSION'
$sourceVersion = (Get-Content -LiteralPath $sourceVersionPath -Raw).Trim()
if ($sourceVersion -cne $manifest.upstreamVersion) {
    throw "Expected DreamSkin $($manifest.upstreamVersion) in '$windowsSource'. Found $sourceVersion."
}

$powerShellExecutable = if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Join-Path $PSHOME 'powershell.exe'
} else {
    Join-Path $PSHOME 'pwsh.exe'
}

$sentinels = [ordered]@{
    'active-theme/active.css' = 'body { --fixture-accent: teal; }'
    'themes/personal/custom.css' = 'body { --fixture-accent: coral; }'
    'cdp-profile/Default/Preferences' = '{"profile":{"name":"fixture"}}'
    'config.before-dream-skin.toml' = 'model = "fixture"'
    'config.before-dream-skin.toml.appearance.json' = '{"theme":"fixture"}'
    'config.before-dream-skin.toml.origin.json' = '{"existed":true}'
    'config.before-dream-skin.toml.startup-appearance.json' = '{"theme":"fixture-startup"}'
    'theme-preferences.json' = '{"theme":"personal"}'
}

function Get-ChildPath {
    param([string] $Root, [string] $RelativePath)

    $prefix = [System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    $fullPath = [System.IO.Path]::GetFullPath((Join-Path $prefix $RelativePath))
    if (-not $fullPath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Path '$fullPath' is outside '$Root'."
    }
    return $fullPath
}

function Get-DirectoryWithoutReparsePoints {
    param([string] $Path)

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $volume = [System.IO.Path]::GetPathRoot($fullPath)
    $item = Get-Item -LiteralPath $volume -Force
    foreach ($name in ($fullPath.Substring($volume.Length) -split '\\')) {
        if ($name) {
            $item = Get-Item -LiteralPath (Join-Path $item.FullName $name) -Force
            if (-not $item.PSIsContainer -or ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                throw "Expected an ordinary fixture directory at '$($item.FullName)'."
            }
        }
    }
    if ($item.FullName.Length -le $volume.Length) {
        return $volume
    }
    return $item.FullName.TrimEnd('\')
}

function Get-FixtureItems {
    param([string] $Root)

    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push((Get-DirectoryWithoutReparsePoints $Root))
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in (Get-ChildItem -LiteralPath $directory -Force)) {
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                throw "Unexpected reparse point at '$($item.FullName)'."
            }
            if ($item.PSIsContainer) {
                $pending.Push($item.FullName)
            }
            $item
        }
    }
}

function Get-Sha256 {
    param([string] $Path)

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Assert-Hash {
    param([string] $Path, [string] $Expected)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Expected a file at '$Path'."
    }
    $actual = Get-Sha256 $Path
    if ($actual -cne $Expected) {
        throw "Hash mismatch at '$Path'. Expected $Expected and found $actual."
    }
}

function Get-StateSnapshot {
    param([string] $StateRoot)

    foreach ($item in (Get-FixtureItems $StateRoot)) {
        $relative = $item.FullName.Substring($StateRoot.Length + 1)
        if ($item.PSIsContainer) {
            "directory $relative"
        } else {
            "file $relative $(Get-Sha256 $item.FullName)"
        }
    }
}

function Assert-StateUnchanged {
    param([string] $StateRoot, [string[]] $Expected, [string] $Operation)

    $changes = @(Compare-Object -ReferenceObject $Expected -DifferenceObject @(Get-StateSnapshot $StateRoot) -CaseSensitive)
    if ($changes.Count -gt 0) {
        $details = ($changes | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" }) -join "`n"
        throw "$Operation changed fixture contents.`n$details"
    }
}

function Initialize-Fixture {
    param([string] $Name)

    $stateRoot = Get-ChildPath $fixtureRoot $Name
    New-Item -ItemType Directory -Path (Get-ChildPath $stateRoot 'engine') | Out-Null
    Copy-Item -LiteralPath $sourceVersionPath -Destination (Get-ChildPath $stateRoot 'engine/VERSION')
    foreach ($entry in $manifest.files) {
        if ($entry.baseSha256) {
            $target = Get-ChildPath $stateRoot $entry.path
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Copy-Item -LiteralPath $baseFiles[$entry.path] -Destination $target
        }
    }
    foreach ($relative in $sentinels.Keys) {
        $target = Get-ChildPath $stateRoot $relative
        New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
        Set-Content -LiteralPath $target -Value $sentinels[$relative] -Encoding Ascii
    }
    return $stateRoot
}

function Invoke-Setup {
    param([string] $Mode, [string] $StateRoot, [switch] $ShouldFail)

    $ErrorActionPreference = 'Continue'
    $output = & $powerShellExecutable -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $setupPath -Mode $Mode -StateRoot $StateRoot 2>&1
    $exitCode = $LASTEXITCODE
    if ($ShouldFail -and $exitCode -eq 0) {
        throw "$Mode unexpectedly succeeded for '$StateRoot'."
    }
    if (-not $ShouldFail -and $exitCode -ne 0) {
        throw "$Mode exited with code $exitCode for '$StateRoot'.`n$($output -join "`n")"
    }
}

if (-not (Test-Path -LiteralPath $setupPath -PathType Leaf)) {
    throw "Setup.ps1 is missing from '$repoRoot'."
}

$baseFiles = @{}
foreach ($entry in $manifest.files) {
    $payload = Get-ChildPath $payloadRoot $entry.path
    Assert-Hash $payload $entry.addonSha256
    if ($entry.baseSha256) {
        if (-not $entry.path.StartsWith('engine/', [System.StringComparison]::Ordinal)) {
            throw "Cannot locate the upstream source for '$($entry.path)'."
        }
        $source = Join-Path $windowsSource $entry.path.Substring('engine/'.Length)
        $hash = Get-Sha256 $source
        if ($hash -cnotin @($entry.baseSha256, $entry.baseCrLfSha256)) {
            throw "Source file '$source' does not match the clean DreamSkin $($manifest.upstreamVersion) checksums."
        }
        $baseFiles[$entry.path] = $source
    }
}

$baseEntries = @($manifest.files | Where-Object { $_.baseSha256 })
$newEntries = @($manifest.files | Where-Object { -not $_.baseSha256 })
if ($baseEntries.Count -eq 0 -or $newEntries.Count -eq 0) {
    throw 'Expected the manifest to contain both replaced files and added files.'
}
$modifiedEntry = $baseEntries[-1]
$addedEntry = $newEntries[-1]

$parentPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FixtureParent)
$tempParent = Get-DirectoryWithoutReparsePoints $parentPath
$fixtureName = "ds-test-$([System.IO.Path]::GetRandomFileName())"
$fixtureRoot = Get-ChildPath $tempParent $fixtureName
New-Item -ItemType Directory -Path $fixtureRoot | Out-Null
try {
    $lifecycle = Initialize-Fixture 'lifecycle'
    $original = @(Get-StateSnapshot $lifecycle)
    $sentinelHashes = @{}
    foreach ($relative in (@('engine/VERSION') + @($sentinels.Keys))) {
        $sentinelHashes[$relative] = Get-Sha256 (Get-ChildPath $lifecycle $relative)
    }

    Invoke-Setup Install $lifecycle
    foreach ($entry in $manifest.files) {
        Assert-Hash (Get-ChildPath $lifecycle $entry.path) $entry.addonSha256
    }
    foreach ($relative in $sentinelHashes.Keys) {
        Assert-Hash (Get-ChildPath $lifecycle $relative) $sentinelHashes[$relative]
    }

    $installed = @(Get-StateSnapshot $lifecycle)
    Invoke-Setup Install $lifecycle
    Assert-StateUnchanged $lifecycle $installed 'Repeated installation'

    $installedTarget = Get-ChildPath $lifecycle $modifiedEntry.path
    Add-Content -LiteralPath $installedTarget -Value 'fixture edit after installation' -Encoding Ascii
    $beforeRefusedUninstall = @(Get-StateSnapshot $lifecycle)
    Invoke-Setup Uninstall $lifecycle -ShouldFail
    Assert-StateUnchanged $lifecycle $beforeRefusedUninstall 'Rejected uninstall after local modification'
    Copy-Item -LiteralPath (Get-ChildPath $payloadRoot $modifiedEntry.path) -Destination $installedTarget -Force

    Invoke-Setup Uninstall $lifecycle
    Assert-StateUnchanged $lifecycle $original 'Uninstall'
    Invoke-Setup Uninstall $lifecycle
    Assert-StateUnchanged $lifecycle $original 'Repeated uninstall'

    $wrongVersion = Initialize-Fixture 'wrong-version'
    Set-Content -LiteralPath (Get-ChildPath $wrongVersion 'engine/VERSION') -Value '0.0.0' -Encoding Ascii
    $beforeWrongVersion = @(Get-StateSnapshot $wrongVersion)
    Invoke-Setup Install $wrongVersion -ShouldFail
    Assert-StateUnchanged $wrongVersion $beforeWrongVersion 'Rejected installation for an unsupported version'

    $localEdit = Initialize-Fixture 'local-edit'
    Add-Content -LiteralPath (Get-ChildPath $localEdit $modifiedEntry.path) -Value 'fixture edit before installation' -Encoding Ascii
    $beforeLocalEdit = @(Get-StateSnapshot $localEdit)
    Invoke-Setup Install $localEdit -ShouldFail
    Assert-StateUnchanged $localEdit $beforeLocalEdit 'Rejected installation over a locally modified file'

    $collision = Initialize-Fixture 'added-file-collision'
    $collisionTarget = Get-ChildPath $collision $addedEntry.path
    New-Item -ItemType Directory -Path (Split-Path -Parent $collisionTarget) -Force | Out-Null
    Set-Content -LiteralPath $collisionTarget -Value 'personal file' -Encoding Ascii
    $beforeCollision = @(Get-StateSnapshot $collision)
    Invoke-Setup Install $collision -ShouldFail
    Assert-StateUnchanged $collision $beforeCollision 'Rejected installation over a pre-existing file'
} finally {
    $resolvedFixture = Get-DirectoryWithoutReparsePoints $fixtureRoot
    if ($resolvedFixture -ine (Get-ChildPath $tempParent $fixtureName)) {
        throw "Refusing to remove unexpected fixture path '$resolvedFixture'."
    }
    Get-FixtureItems $resolvedFixture | Out-Null
    Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
}

Write-Output 'Setup tests passed.'
