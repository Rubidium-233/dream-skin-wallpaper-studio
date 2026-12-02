[CmdletBinding()]
param(
  [ValidateSet('Install', 'Uninstall')][string]$Mode = 'Install',
  [string]$StateRoot = (Join-Path $env:LOCALAPPDATA 'CodexDreamSkin')
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($StateRoot).TrimEnd('\', '/')
$payloadRoot = Join-Path $PSScriptRoot 'payload'
$backupRoot = Join-Path $root 'wallpaper-studio-install'
$receiptPath = Join-Path $backupRoot 'receipt.json'
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Assert-OrdinaryPath {
  param([string]$Path)
  for ($current = [IO.Path]::GetFullPath($Path); $current; $current = [IO.Path]::GetDirectoryName($current)) {
    $item = Get-Item -LiteralPath $current -Force -ErrorAction SilentlyContinue
    if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "A managed path is a Windows link or junction: $current"
    }
  }
}

function Resolve-ManagedFile {
  param([string]$Base, [string]$Relative)
  if ($Relative -cnotmatch '\A(?:engine/(?:assets|scripts)/[a-z0-9][a-z0-9.-]+|wallpaper-studio/[a-z0-9][a-z0-9.-]+)\z') {
    throw "Invalid add-on file path: $Relative"
  }
  $path = [IO.Path]::GetFullPath((Join-Path $Base $Relative))
  if (-not $path.StartsWith($Base.TrimEnd('\', '/') + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "An add-on file escaped its managed directory: $Relative"
  }
  Assert-OrdinaryPath -Path $path
  return $path
}

function Get-ContentHash {
  param([string]$Path)
  Assert-OrdinaryPath -Path $Path
  if (-not (Test-Path -LiteralPath $Path)) { return $null }
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Expected a file: $Path" }
  $stream = [IO.File]::OpenRead($Path)
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
  } finally {
    $sha.Dispose()
    $stream.Dispose()
  }
}

function Set-ManagedFile {
  param([string]$Path, [string]$Source, [AllowNull()][string]$ExpectedHash)
  # PowerShell binds a null argument to a string parameter as an empty string.
  $actual = Get-ContentHash -Path $Path
  if ([string]$actual -cne [string]$ExpectedHash) { throw "A managed file changed during setup: $Path" }
  if (-not $Source) {
    if ($actual) { Remove-Item -LiteralPath $Path }
    return
  }
  $directory = Split-Path -Parent $Path
  Assert-OrdinaryPath -Path $directory
  $null = [IO.Directory]::CreateDirectory($directory)
  $temporary = Join-Path $directory ('.wallpaper-write-' + [guid]::NewGuid().ToString('N'))
  $previous = $temporary + '.previous'
  try {
    [IO.File]::Copy($Source, $temporary, $false)
    if ($actual) {
      [IO.File]::Replace($temporary, $Path, $previous)
    } else {
      Move-Item -LiteralPath $temporary -Destination $Path
    }
  } finally {
    Remove-Item -LiteralPath $temporary,$previous -Force -ErrorAction SilentlyContinue
  }
}

function Remove-BackupFiles {
  param([string]$Directory, [object[]]$Changes)
  Assert-OrdinaryPath -Path $Directory
  foreach ($name in @('receipt.json') + @($Changes | Where-Object originalSha256 | ForEach-Object {
    $_.originalSha256 + '.original'
  })) {
    $path = Join-Path $Directory $name
    Assert-OrdinaryPath -Path $path
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
  }
  if ((Test-Path -LiteralPath $Directory -PathType Container) -and
      -not (Get-ChildItem -LiteralPath $Directory -Force | Select-Object -First 1)) {
    [IO.Directory]::Delete($Directory)
  }
}

$manifestFile = Join-Path $PSScriptRoot 'compatibility.json'
Assert-OrdinaryPath -Path $manifestFile
$manifest = [IO.File]::ReadAllText($manifestFile, $utf8) | ConvertFrom-Json
if ($manifest.schemaVersion -ne 1 -or -not $manifest.files -or
    $manifest.upstreamVersion -cnotmatch '\A\d+\.\d+\.\d+\z' -or $manifest.addonVersion -cnotmatch '\A\d+\.\d+\.\d+\z') {
  throw 'The add-on release manifest is invalid.'
}
$files = [ordered]@{}
foreach ($entry in $manifest.files) {
  if ($entry.addonSha256 -cnotmatch '\A[a-f0-9]{64}\z' -or $files.Contains($entry.path) -or
      ($entry.baseSha256 -and $entry.baseSha256 -cnotmatch '\A[a-f0-9]{64}\z') -or
      ($entry.baseCrLfSha256 -and $entry.baseCrLfSha256 -cnotmatch '\A[a-f0-9]{64}\z') -or
      ([bool]$entry.baseSha256 -ne $entry.path.StartsWith('engine/'))) {
    throw 'A file in the release manifest has an invalid hash or path.'
  }
  $target = Resolve-ManagedFile -Base $root -Relative $entry.path
  $source = Resolve-ManagedFile -Base $payloadRoot -Relative $entry.path
  if ($Mode -eq 'Install' -and (Get-ContentHash -Path $source) -cne $entry.addonSha256) {
    throw "The release file is missing or damaged: $($entry.path)"
  }
  $files[$entry.path] = [pscustomobject]@{ Entry = $entry; Target = $target; Source = $source }
}

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$mutex = [Threading.Mutex]::new($false, "Local\CodexDreamSkin.$sid.Operation")
$acquired = $false
try {
  try { $acquired = $mutex.WaitOne(8000) } catch [Threading.AbandonedMutexException] { $acquired = $true }
  if (-not $acquired) { throw 'Dream Skin is busy. Wait for the current operation and retry.' }
  Assert-OrdinaryPath -Path $receiptPath
  $hasReceipt = Test-Path -LiteralPath $receiptPath -PathType Leaf
  if ($Mode -eq 'Uninstall' -and -not $hasReceipt) {
    Write-Output 'No installation made by this setup was found.'
    return
  }

  $versionPath = Join-Path $root 'engine\VERSION'
  Assert-OrdinaryPath -Path $versionPath
  if (-not (Test-Path -LiteralPath $versionPath -PathType Leaf)) {
    throw "Install Codex Dream Skin $($manifest.upstreamVersion) before running this setup."
  }
  $version = [IO.File]::ReadAllText($versionPath, $utf8).Trim()
  if ($version -cne $manifest.upstreamVersion) {
    throw "Unsupported Dream Skin version $version. This release expects $($manifest.upstreamVersion)."
  }

  $changes = [ordered]@{}
  $studioDirectory = Join-Path $root 'wallpaper-studio'
  $createdStudioDirectory = -not (Test-Path -LiteralPath $studioDirectory -PathType Container)
  if ($hasReceipt) {
    $receipt = [IO.File]::ReadAllText($receiptPath, $utf8) | ConvertFrom-Json
    if ($receipt.schemaVersion -ne 1 -or $receipt.upstreamVersion -cne $manifest.upstreamVersion -or
        $receipt.addonVersion -cne $manifest.addonVersion -or -not $receipt.changes) {
      throw 'The backup belongs to a different add-on release. Use its matching uninstaller.'
    }
    $createdStudioDirectory = $receipt.createdStudioDirectory -eq $true
    foreach ($change in $receipt.changes) {
      if (-not $files.Contains($change.path) -or $changes.Contains($change.path)) {
        throw 'The add-on backup receipt contains an invalid file path.'
      }
      $baseline = $files[$change.path].Entry
      if ($change.originalSha256 -cne $baseline.baseSha256 -and
          (-not $baseline.baseCrLfSha256 -or $change.originalSha256 -cne $baseline.baseCrLfSha256)) {
        throw "The backup identity is invalid: $($change.path)"
      }
      if ($change.originalSha256 -and (Get-ContentHash -Path (
          Join-Path $backupRoot ($change.originalSha256 + '.original'))) -cne $change.originalSha256) {
        throw "The original file backup is missing or damaged: $($change.path)"
      }
      $changes[$change.path] = $change
    }
  } elseif (Test-Path -LiteralPath $backupRoot) {
    throw "A backup folder already exists without a setup receipt: $backupRoot"
  }

  foreach ($path in $files.Keys) {
    $file = $files[$path]
    $current = Get-ContentHash -Path $file.Target
    if ($current -ceq $file.Entry.addonSha256) { continue }
    if ($hasReceipt -and $changes.Contains($path) -and $current -ceq $changes[$path].originalSha256) { continue }
    if ($Mode -eq 'Uninstall' -and -not $changes.Contains($path)) { continue }
    if ($hasReceipt -or ($current -cne $file.Entry.baseSha256 -and
        (-not $file.Entry.baseCrLfSha256 -or $current -cne $file.Entry.baseCrLfSha256))) {
      throw "A local change or an incompatible upstream file was found: $path"
    }
    $changes[$path] = [pscustomobject]@{ path = $path; originalSha256 = $current }
  }

  if (-not $hasReceipt) {
    if ($changes.Count -eq 0) {
      Write-Output 'Wallpaper Studio files are already present.'
      return
    }
    $stage = Join-Path $root ('.wallpaper-studio-backup-' + [guid]::NewGuid().ToString('N'))
    Assert-OrdinaryPath -Path $stage
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
      foreach ($change in $changes.Values) {
        if (-not $change.originalSha256) { continue }
        $copy = Join-Path $stage ($change.originalSha256 + '.original')
        if (-not (Test-Path -LiteralPath $copy -PathType Leaf)) {
          [IO.File]::Copy($files[$change.path].Target, $copy, $false)
        }
        if ((Get-ContentHash -Path $copy) -cne $change.originalSha256) {
          throw "The original file changed during backup: $($change.path)"
        }
      }
      $record = [ordered]@{
        schemaVersion = 1; addonVersion = $manifest.addonVersion; upstreamVersion = $manifest.upstreamVersion
        createdStudioDirectory = $createdStudioDirectory
        changes = @($changes.Values)
      }
      [IO.File]::WriteAllText((Join-Path $stage 'receipt.json'), ($record | ConvertTo-Json -Depth 5), $utf8)
      if ([IO.Path]::GetDirectoryName($stage) -cne $root -or
          [IO.Path]::GetDirectoryName($backupRoot) -cne $root -or (Test-Path -LiteralPath $backupRoot)) {
        throw 'Could not safely publish the setup backup.'
      }
      Move-Item -LiteralPath $stage -Destination $backupRoot
    } finally {
      if (Test-Path -LiteralPath $stage -PathType Container) {
        Remove-BackupFiles -Directory $stage -Changes @($changes.Values)
      }
    }
  }

  $paths = @($changes.Keys)
  if ($Mode -eq 'Uninstall') { [array]::Reverse($paths) }
  foreach ($path in $paths) {
    $file = $files[$path]
    $original = $changes[$path].originalSha256
    $current = Get-ContentHash -Path $file.Target
    if ($Mode -eq 'Install' -and $current -cne $file.Entry.addonSha256) {
      Set-ManagedFile -Path $file.Target -Source $file.Source -ExpectedHash $original
      if ((Get-ContentHash -Path $file.Target) -cne $file.Entry.addonSha256) {
        throw "Could not verify the installed file: $path"
      }
    } elseif ($Mode -eq 'Uninstall' -and $current -cne $original) {
      $source = if ($original) { Join-Path $backupRoot ($original + '.original') } else { $null }
      Set-ManagedFile -Path $file.Target -Source $source -ExpectedHash $file.Entry.addonSha256
      if ((Get-ContentHash -Path $file.Target) -cne $original) { throw "Could not verify restoration: $path" }
    }
  }
  if ($Mode -eq 'Uninstall') {
    Remove-BackupFiles -Directory $backupRoot -Changes @($changes.Values)
    if ($createdStudioDirectory -and (Test-Path -LiteralPath $studioDirectory -PathType Container)) {
      Assert-OrdinaryPath -Path $studioDirectory
      if (-not (Get-ChildItem -LiteralPath $studioDirectory -Force | Select-Object -First 1)) {
        [IO.Directory]::Delete($studioDirectory)
      }
    }
    Write-Output 'Wallpaper Studio was removed. Launch Dream Skin to use the restored files.'
  } else {
    Write-Output 'Wallpaper Studio was installed. Launch Dream Skin and select Wallpaper in the Codex menu bar.'
  }
} finally {
  if ($acquired) { $mutex.ReleaseMutex() }
  $mutex.Dispose()
}
