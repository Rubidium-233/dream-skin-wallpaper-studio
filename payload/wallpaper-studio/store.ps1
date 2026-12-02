[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$StateRoot)

$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
# The parent process can inherit PowerShell 7's module paths.
Import-Module -Name (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1')
$engineScripts = Join-Path (Split-Path -Parent $PSScriptRoot) 'engine\scripts'
. (Join-Path $engineScripts 'common-windows.ps1')
. (Join-Path $engineScripts 'theme-windows.ps1')
. (Join-Path $engineScripts 'apply-community-theme.ps1') -FunctionsOnly

$baseColors = [ordered]@{
  background = '#0d0d0e'; panel = '#171513'; panelAlt = '#211d18'
  accent = '#c8a55a'; accentAlt = '#e3c27a'; secondary = '#74352e'
  highlight = '#8a2f27'; text = '#f3ead7'; muted = '#b5a386'; line = '#a39074'
}
$baseOpacity = [ordered]@{ sidebar = 84; workspace = 16; menu = 88; composer = 70; message = 46; dialog = 90 }
$styleParts = [ordered]@{
  sidebar = @{ Part = 'sidebar'; Color = 'panel' }
  workspace = @{ Part = 'main'; Color = 'background' }
  menu = @{ Part = 'menu-bar'; Color = 'background' }
  composer = @{ Part = 'composer'; Color = 'panel' }
  message = @{ Part = 'message'; Color = 'panelAlt' }
  dialog = @{ Part = 'dialog'; Color = 'panel' }
}
$imageTypes = @{ 'image/png' = '.png'; 'image/jpeg' = '.jpg'; 'image/webp' = '.webp' }
$paths = Get-DreamSkinThemePaths -StateRoot $StateRoot

function Get-StudioTheme {
  param([string]$Key)
  if ($Key -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,127}\z') {
    throw 'Invalid wallpaper library key.'
  }
  $location = Join-Path $paths.Saved $Key
  if (-not (Test-DreamSkinThemePathWithin -Path $location -Root $paths.Saved)) {
    throw 'The wallpaper could not be found in the library.'
  }
  Read-DreamSkinTheme -ThemeDirectory $location -SkipImageMetadata
}

function Get-StudioLibrary {
  $activeId = $null
  if (Test-Path -LiteralPath (Join-Path $paths.Active 'theme.json') -PathType Leaf) {
    $activeId = (Read-DreamSkinTheme -ThemeDirectory $paths.Active -SkipImageMetadata).Theme.id
  }
  $themes = @(Get-DreamSkinSavedThemes -StateRoot $paths.Root -SkipImageMetadata | ForEach-Object {
    $key = [IO.Path]::GetFileName($_.Path)
    if ($key -cmatch '\A[A-Za-z0-9][A-Za-z0-9_-]{0,127}\z') {
      [ordered]@{ key = $key; id = $_.Id; name = $_.Name }
    }
  })
  return [ordered]@{ activeThemeId = $activeId; themes = $themes }
}

function Get-StudioRgb {
  param([string]$Hex)
  @(1, 3, 5 | ForEach-Object { [Convert]::ToInt32($Hex.Substring($_, 2), 16) }) -join ', '
}

function Get-StudioThemeDetails {
  param([object]$Entry)
  $colors = [ordered]@{}
  foreach ($field in $baseColors.Keys) {
    $value = if ($Entry.Theme.colors) { [string]$Entry.Theme.colors.$field } else { '' }
    if ($value -cmatch '\A#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?\z') {
      $colors[$field] = $value.Substring(0, 7)
    } elseif ($value -cmatch '\Argba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,[\d.\s]+)?\)\z' -and
        [int]$Matches[1] -le 255 -and [int]$Matches[2] -le 255 -and [int]$Matches[3] -le 255) {
      $colors[$field] = '#{0:x2}{1:x2}{2:x2}' -f [int]$Matches[1], [int]$Matches[2], [int]$Matches[3]
    } else {
      $colors[$field] = $baseColors[$field]
    }
  }
  $opacity = [ordered]@{}
  $cssFile = Join-Path $Entry.Directory 'theme.css'
  $css = ''
  if (Test-Path -LiteralPath $cssFile -PathType Leaf) {
    Assert-DreamSkinNoReparseComponents -Path $cssFile
    if ((Get-Item -LiteralPath $cssFile).Length -le 256KB) { $css = Read-DreamSkinUtf8File -Path $cssFile }
  }
  foreach ($field in $styleParts.Keys) {
    $opacity[$field] = $baseOpacity[$field]
    $part = $styleParts[$field].Part
    $pattern = '\[data-ds-part="' + $part + '"\]\s*\{[^}]*?background-color\s*:\s*rgba\([^,]+,[^,]+,[^,]+,\s*([\d.]+)\s*\)'
    if ($css -match $pattern) {
      $alpha = 0.0
      if ([double]::TryParse($Matches[1], [Globalization.NumberStyles]::AllowDecimalPoint,
          [Globalization.CultureInfo]::InvariantCulture, [ref]$alpha) -and $alpha -ge 0 -and $alpha -le 1) {
        $opacity[$field] = [int][math]::Round($alpha * 100)
      }
    }
  }
  $focusX = if ($null -ne $Entry.Theme.art.focusX) { [int][math]::Round($Entry.Theme.art.focusX * 100) } else { 50 }
  $focusY = if ($null -ne $Entry.Theme.art.focusY) { [int][math]::Round($Entry.Theme.art.focusY * 100) } else { 50 }
  $type = switch ([IO.Path]::GetExtension($Entry.ImagePath).ToLowerInvariant()) {
    '.png' { 'image/png' }
    '.webp' { 'image/webp' }
    default { 'image/jpeg' }
  }
  return [ordered]@{
    name = $Entry.Theme.name
    style = [ordered]@{ colors = $colors; opacity = $opacity; focusX = $focusX; focusY = $focusY }
    image = [ordered]@{ type = $type; data = [Convert]::ToBase64String([IO.File]::ReadAllBytes($Entry.ImagePath)) }
  }
}

function Get-StudioPercent {
  param([object]$Value, [int]$Default)
  if ($null -eq $Value) { return $Default }
  if (($Value -isnot [int] -and $Value -isnot [long]) -or $Value -lt 0 -or $Value -gt 100) {
    throw 'Opacity and image positions must be whole numbers between 0 and 100.'
  }
  return [int]$Value
}

function Get-StudioThemeSummary {
  param([object]$Entry, [bool]$Applied)
  [ordered]@{ id = $Entry.Theme.id; key = [IO.Path]::GetFileName($Entry.Directory); name = $Entry.Theme.name; applied = $Applied }
}

function Set-StudioWallpaper {
  param([object]$Entry)
  if (Test-DreamSkinPaused -StateRoot $paths.Root) { throw 'Dream Skin is paused.' }
  $snapshot = $null
  $snapshotReady = $false
  if (Test-Path -LiteralPath (Join-Path $paths.Active 'theme.json') -PathType Leaf) {
    $previous = Get-DreamSkinThemeRuntimeContentFingerprint -ThemeDirectory $paths.Active
    $snapshot = Join-Path $paths.Root ('.wallpaper-rollback-' + [guid]::NewGuid().ToString('N'))
  }
  try {
    if ($snapshot) {
      $null = Copy-DreamSkinActiveThemeSnapshot -Paths $paths -Destination $snapshot
      $snapshotReady = $true
    }
    try {
      $null = Use-DreamSkinSavedTheme -ThemeDirectory $Entry.Directory -StateRoot $paths.Root
    } catch {
      if ($snapshotReady) {
        try {
          $null = Restore-DreamSkinActiveThemeSnapshot -SnapshotDirectory $snapshot -StateRoot $paths.Root -ExpectedContentFingerprint $previous
        } catch {
          $retained = $snapshot
          $snapshot = $null
          throw "Could not restore the original active wallpaper. Recovery copy: $retained"
        }
      }
      throw
    }
  } finally {
    if ($snapshot -and (Test-Path -LiteralPath $snapshot)) {
      try { Remove-DreamSkinManagedDirectoryVerified -Path $snapshot -Root $paths.Root } catch {}
    }
  }
  Get-StudioThemeSummary -Entry $Entry -Applied $true
}

function Save-StudioWallpaper {
  param([object]$Request)
  $name = ([string]$Request.name).Trim()
  if (-not $name -or $name.Length -gt 80 -or $name -match '[\u0000-\u001f\u007f]') {
    throw 'Wallpaper name must be between 1 and 80 visible characters.'
  }
  if ([bool]$Request.image -eq [bool]$Request.key) {
    throw 'Choose a new image or a wallpaper from the library.'
  }
  $colors = [ordered]@{}
  foreach ($field in $baseColors.Keys) {
    $value = $Request.style.colors.$field
    if ($null -eq $value) { $value = $baseColors[$field] }
    if ($value -isnot [string] -or $value -cnotmatch '\A#[0-9a-fA-F]{6}\z') { throw "Invalid color: $field" }
    $colors[$field] = $value.ToLowerInvariant()
  }
  $rules = foreach ($field in $styleParts.Keys) {
    $opacity = Get-StudioPercent -Value $Request.style.opacity.$field -Default $baseOpacity[$field]
    $part = $styleParts[$field]
    $rgb = Get-StudioRgb -Hex $colors[$part.Color]
    $alpha = ($opacity / 100.0).ToString('0.00', [Globalization.CultureInfo]::InvariantCulture)
    "[data-ds-part=`"$($part.Part)`"] {`n  background-color: rgba($rgb, $alpha);`n}"
  }
  $focusX = Get-StudioPercent -Value $Request.style.focusX -Default 50
  $focusY = Get-StudioPercent -Value $Request.style.focusY -Default 50
  $id = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
  Ensure-DreamSkinManagedDirectory -Path $paths.Saved -Root $paths.Root
  $stage = Join-Path $paths.Saved ('.wallpaper-' + [guid]::NewGuid().ToString('N'))
  $destination = Join-Path $paths.Saved $id
  try {
    Ensure-DreamSkinManagedDirectory -Path $stage -Root $paths.Root
    if ($Request.image) {
      $extension = $imageTypes[[string]$Request.image.type]
      $encoded = $Request.image.data
      if (-not $extension -or $encoded -isnot [string] -or $encoded.Length -lt 4 -or $encoded.Length -gt 13981016) {
        throw 'Choose a JPEG, PNG, or WebP image no larger than 10 MiB.'
      }
      $bytes = [Convert]::FromBase64String($encoded)
      if ($bytes.Length -gt 10MB) { throw 'The image exceeds the 10 MiB limit.' }
      $imageName = 'art' + $extension
      [IO.File]::WriteAllBytes((Join-Path $stage $imageName), $bytes)
    } else {
      $old = Get-StudioTheme -Key $Request.key
      $imageName = 'art' + [IO.Path]::GetExtension($old.ImagePath).ToLowerInvariant()
      Copy-Item -LiteralPath $old.ImagePath -Destination (Join-Path $stage $imageName)
    }
    $theme = [pscustomobject]@{
      schemaVersion = 1; id = $id; name = $name; image = $imageName; appearance = 'dark'
      art = [pscustomobject]@{ focusX = $focusX / 100.0; focusY = $focusY / 100.0; safeArea = 'left'; taskMode = 'ambient' }
      colors = [pscustomobject]$colors
    }
    $cssPath = Join-Path $stage 'theme.css'
    [IO.File]::WriteAllText($cssPath, (($rules -join "`n`n") + "`n"), [Text.UTF8Encoding]::new($false))
    Assert-DreamSkinSafeCssFile -Path $cssPath
    Write-DreamSkinTheme -ThemeDirectory $stage -Theme $theme
    $null = Read-DreamSkinTheme -ThemeDirectory $stage
    Assert-DreamSkinNoReparseComponents -Path $destination
    if (-not (Test-DreamSkinThemePathWithin -Path $stage -Root $paths.Saved) -or
        [IO.Path]::GetDirectoryName($destination) -cne $paths.Saved -or (Test-Path -LiteralPath $destination)) {
      throw 'The wallpaper could not be published into the library.'
    }
    Move-Item -LiteralPath $stage -Destination $destination
  } finally {
    if (Test-Path -LiteralPath $stage) {
      Remove-DreamSkinManagedDirectoryVerified -Path $stage -Root $paths.Saved
    }
  }
  $entry = Get-StudioTheme -Key $id
  if ($Request.apply -eq $true) {
    try { return Set-StudioWallpaper -Entry $entry } catch {
      $saved = Get-StudioThemeSummary -Entry $entry -Applied $false
      $saved['warning'] = $_.Exception.Message
      return $saved
    }
  }
  Get-StudioThemeSummary -Entry $entry -Applied $false
}

$lock = $null
try {
  $line = [Console]::ReadLine()
  if (-not $line -or $line.Length -gt 14000000) { throw 'Invalid wallpaper request.' }
  $request = ConvertFrom-Json -InputObject $line
  $lock = Enter-DreamSkinOperationLock -TimeoutMilliseconds 4000
  $value = switch -CaseSensitive ($request.action) {
    'list' { Get-StudioLibrary }
    'details' { Get-StudioThemeDetails -Entry (Get-StudioTheme -Key $request.args.key) }
    'apply' { Set-StudioWallpaper -Entry (Get-StudioTheme -Key $request.args.key) }
    'save' { Save-StudioWallpaper -Request $request.args }
    default { throw 'Unsupported wallpaper action.' }
  }
  $response = @{ ok = $true; value = $value }
} catch {
  $response = @{ ok = $false; error = $_.Exception.Message }
} finally {
  if ($null -ne $lock) { Exit-DreamSkinOperationLock -Mutex $lock }
}
[Console]::WriteLine(($response | ConvertTo-Json -Depth 12 -Compress))
