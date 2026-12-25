<#
.SYNOPSIS
    Captures headless WoW: Forever (camelot) UI screenshots of an addon using `wowlua screenshot`.
.DESCRIPTION
    Synthesizes a temporary wowlua package in %TEMP% from `addons/<Addon>/src/`, injects a lightweight
    Blizzard font-object shim (so `GameFontNormal`, `GameFontHighlightSmall`, etc. render cleanly
    without FrameXML), runs a `.test.wowlua` scene script via `wowlua screenshot`, writes the PNG
    to `-Output`, and cleans up %TEMP% so the repo working tree stays completely clean.
.PARAMETER Addon
    Addon folder name under `addons/` (e.g. Harvester, Squawker, Commander, Banker).
.PARAMETER Script
    Path to a `.test.wowlua` script that sets up the UI state to capture.
.PARAMETER Output
    Destination PNG file path.
.PARAMETER Test
    Optional `@test("...")` name filter when the script defines multiple scenes.
.PARAMETER Frame
    Optional global frame name (e.g. `HarvesterVisionCallout`) to crop the screenshot to that frame.
.PARAMETER Scale
    UI render scale multiplier (default: 2).
.PARAMETER World
    Pass `--world` to draw the 3D WoW world behind the UI (requires a local WoW installation).
.PARAMETER WowluaPath
    Explicit path to `wowlua.exe`. Defaults to `$env:WOWLUA_PATH`, PATH, `tools/wowlua/`, or standard install locations.
.EXAMPLE
    .\scripts\wowlua-screenshot.ps1 -Addon Harvester -Script .\scene.test.wowlua -Frame HarvesterVisionCallout -Output .\preview.png
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Addon,
    [Parameter(Mandatory = $true)]
    [string]$Script,
    [Parameter(Mandatory = $true)]
    [string]$Output,
    [string]$Test,
    [string]$Frame,
    [double]$Scale = 2,
    [switch]$World,
    [string]$WowluaPath = $env:WOWLUA_PATH
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonDir = Join-Path (Join-Path $repoRoot "addons") $Addon
$srcDir = Join-Path $addonDir "src"

if (-not (Test-Path -LiteralPath $srcDir -PathType Container)) {
    throw "Addon source directory not found: $srcDir"
}
if (-not (Test-Path -LiteralPath $Script -PathType Leaf)) {
    throw "Screenshot scene script not found: $Script"
}

function Resolve-Wowlua([string]$explicit) {
    if ($explicit -and (Test-Path -LiteralPath $explicit -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $explicit).Path
    }
    $cmd = Get-Command "wowlua" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) {
        return $cmd.Source
    }
    $exeName = if ([System.IO.Path]::DirectorySeparatorChar -eq '/') { "wowlua" } else { "wowlua.exe" }
    $searchRoots = [System.Collections.Generic.List[string]]::new()
    $searchRoots.Add((Join-Path $repoRoot "tools/wowlua"))
    $parentTools = Join-Path (Split-Path -Parent $repoRoot) "wowlua"
    if (Test-Path -LiteralPath $parentTools) {
        $searchRoots.Add($parentTools)
    }
    foreach ($root in $searchRoots) {
        if (Test-Path -LiteralPath $root) {
            $found = Get-ChildItem -LiteralPath $root -Recurse -Filter $exeName -File -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) {
                return $found.FullName
            }
        }
    }
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $env:HOME }
    if ($homeDir) {
        $candidates = @(
            (Join-Path $homeDir ".wowlua/bin/$exeName"),
            (Join-Path $homeDir ".local/bin/$exeName")
        )
        if ($env:LOCALAPPDATA) {
            $candidates += (Join-Path $env:LOCALAPPDATA "Programs\wowlua\$exeName")
            $candidates += (Join-Path $env:LOCALAPPDATA "wowlua\bin\$exeName")
        }
        foreach ($c in $candidates) {
            if (Test-Path -LiteralPath $c -PathType Leaf) {
                return $c
            }
        }
    }
    return $null
}

$wowluaExe = Resolve-Wowlua $WowluaPath
if (-not $wowluaExe) {
    Write-Host "wowlua binary not found." -ForegroundColor Yellow
    Write-Host "Install wowlua or place wowlua.exe under tools\wowlua\." -ForegroundColor DarkGray
    exit 1
}

$tocFile = Get-ChildItem -LiteralPath $srcDir -Filter "$Addon.toc" -File -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $tocFile) {
    $tocFile = Get-ChildItem -LiteralPath $srcDir -Filter "*.toc" -File -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 1
}
if (-not $tocFile) {
    throw "No .toc file found in $srcDir"
}

$title = $Addon
$version = "0.1.0"
$author = "P-OB"
$savedVars = [System.Collections.Generic.List[string]]::new()
$savedVarsPerChar = [System.Collections.Generic.List[string]]::new()
$tocFiles = [System.Collections.Generic.List[string]]::new()

foreach ($rawLine in (Get-Content -LiteralPath $tocFile.FullName)) {
    $line = $rawLine.Trim()
    if (-not $line) { continue }
    if ($line.StartsWith("##")) {
        if ($line -match '^##\s*Title\s*:\s*(.+)$') {
            $title = $Matches[1].Trim()
        } elseif ($line -match '^##\s*Version\s*:\s*(\d+\.\d+\.\d+)') {
            $version = $Matches[1].Trim()
        } elseif ($line -match '^##\s*Author\s*:\s*(.+)$') {
            $author = $Matches[1].Trim()
        } elseif ($line -match '^##\s*SavedVariables\s*:\s*(.+)$') {
            foreach ($sv in ($Matches[1] -split ',')) {
                $svTrim = $sv.Trim()
                if ($svTrim) { $savedVars.Add($svTrim) }
            }
        } elseif ($line -match '^##\s*SavedVariablesPerCharacter\s*:\s*(.+)$') {
            foreach ($sv in ($Matches[1] -split ',')) {
                $svTrim = $sv.Trim()
                if ($svTrim) { $savedVarsPerChar.Add($svTrim) }
            }
        }
        continue
    }
    if ($line.StartsWith("#")) { continue }
    $tocFiles.Add($line.Replace('\', '/'))
}

$absScript = (Resolve-Path -LiteralPath $Script).Path
$absOutput = [System.IO.Path]::GetFullPath($Output)
$outParent = Split-Path -Parent $absOutput
if ($outParent -and -not (Test-Path -LiteralPath $outParent)) {
    New-Item -ItemType Directory -Path $outParent -Force | Out-Null
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("wow-wowlua-shot-" + $Addon.ToLowerInvariant() + "-" + [System.Guid]::NewGuid().ToString("N"))
$tempSrc = Join-Path $tempDir "src"
$tempTests = Join-Path $tempDir "tests"
New-Item -ItemType Directory -Path $tempTests -Force | Out-Null

try {
    # Copy src/ excluding gitignored Libs/ junctions (which appear as dangling symlinks inside Linux containers)
    New-Item -ItemType Directory -Path $tempSrc -Force | Out-Null
    foreach ($child in @(Get-ChildItem -LiteralPath $srcDir | Where-Object { $_.Name -ine "Libs" })) {
        Copy-Item -LiteralPath $child.FullName -Destination (Join-Path $tempSrc $child.Name) -Recurse -Force
    }

    # Populate any Libs/<LibName>/ referenced by the TOC directly from repo libs/
    # (Copy-Item -LiteralPath does not dereference local directory junctions reliably in PS 5.1)
    $repoLibs = Join-Path $repoRoot "libs"
    $copiedLibs = @{}
    foreach ($rel in $tocFiles) {
        if ($rel -match '^Libs/([^/]+)/') {
            $libName = $Matches[1]
            if ($copiedLibs.ContainsKey($libName)) { continue }
            $copiedLibs[$libName] = $true
            $dstLib = Join-Path (Join-Path $tempSrc "Libs") $libName
            $srcLib = Join-Path $repoLibs $libName
            if (Test-Path -LiteralPath $srcLib) {
                if (Test-Path -LiteralPath $dstLib) {
                    Remove-Item -LiteralPath $dstLib -Recurse -Force
                }
                New-Item -ItemType Directory -Path (Split-Path -Parent $dstLib) -Force | Out-Null
                Copy-Item -LiteralPath $srcLib -Destination $dstLib -Recurse -Force
            }
        }
    }

    # Remove non-runtime lib tests and LuaLS Types.lua so wowlua doesn't compile them
    $tempLibs = Join-Path $tempSrc "Libs"
    if (Test-Path -LiteralPath $tempLibs) {
        Get-ChildItem -LiteralPath $tempLibs -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq "tests" -or $_.Name -eq "Types.lua" } |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }

    # Lightweight font-object shim for headless camelot rendering without Blizzard FrameXML
    $fontShim = @'
local function ensureFont(name, size)
    if not _G[name] then
        local f = CreateFont(name)
        f:SetFont("Fonts\\FRIZQT__.TTF", size, "")
        _G[name] = f
    end
end
ensureFont("GameFontNormal", 12)
ensureFont("GameFontNormalLarge", 16)
ensureFont("GameFontNormalSmall", 10)
ensureFont("GameFontHighlight", 12)
ensureFont("GameFontHighlightSmall", 10)
ensureFont("GameFontDisable", 12)
ensureFont("GameFontDisableSmall", 10)
ensureFont("ChatFontNormal", 12)
'@
    [System.IO.File]::WriteAllText((Join-Path $tempSrc "_wowlua_fonts.lua"), $fontShim, [System.Text.UTF8Encoding]::new($false))

    $loadOrder = [System.Collections.Generic.List[string]]::new()
    $loadOrder.Add("src/_wowlua_fonts.lua")
    foreach ($rel in $tocFiles) {
        $loadOrder.Add("src/" + $rel)
    }

    # Stage non-code binary assets (.tga, .png, .blp, .mp3, .ogg) at the package root and register
    # them in build.assets (matching sandbox/server.mjs) so Interface\AddOns\<Addon>\... resolves.
    $textExts = @(".lua", ".xml", ".toc", ".txt", ".json", ".md")
    $assetPaths = [System.Collections.Generic.List[string]]::new()
    $tempSrcFull = (Resolve-Path -LiteralPath $tempSrc).Path
    foreach ($f in @(Get-ChildItem -LiteralPath $tempSrcFull -Recurse -File)) {
        $ext = $f.Extension.ToLowerInvariant()
        if ($textExts -contains $ext) { continue }
        $rel = $f.FullName.Substring($tempSrcFull.Length).TrimStart('\', '/').Replace('\', '/')
        $dstAsset = Join-Path $tempDir ($rel.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
        $dstParent = Split-Path -Parent $dstAsset
        if ($dstParent -and -not (Test-Path -LiteralPath $dstParent)) {
            New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
        }
        Copy-Item -LiteralPath $f.FullName -Destination $dstAsset -Force
        $assetPaths.Add($rel)
    }

    $addonMeta = [ordered]@{ title = $title }
    if ($savedVars.Count -gt 0) {
        $addonMeta["saved-variables"] = @($savedVars)
    }
    if ($savedVarsPerChar.Count -gt 0) {
        $addonMeta["saved-variables-per-character"] = @($savedVarsPerChar)
    }

    $buildMeta = [ordered]@{
        "load-order" = @($loadOrder)
    }
    if ($assetPaths.Count -gt 0) {
        $buildMeta["assets"] = @($assetPaths)
    }

    $manifest = [ordered]@{
        package = [ordered]@{
            name    = $Addon.ToLowerInvariant()
            version = $version
            authors = @($author)
            wowlua  = "^0.13"
        }
        addon   = $addonMeta
        flavors = [ordered]@{
            camelot = @{}
        }
        check   = [ordered]@{
            lua = $true
        }
        build   = $buildMeta
    }

    $manifestPath = Join-Path $tempDir "wowlua.json"
    [System.IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))

    $tempScene = Join-Path $tempTests "screenshot.test.wowlua"
    Copy-Item -LiteralPath $absScript -Destination $tempScene -Force

    $argsList = [System.Collections.Generic.List[string]]::new()
    $argsList.Add("screenshot")
    $argsList.Add("--flavor")
    $argsList.Add("camelot")
    $argsList.Add("--scale")
    $argsList.Add(([string]$Scale))
    if ($Test) {
        $argsList.Add("--test")
        $argsList.Add($Test)
    }
    if ($Frame) {
        $argsList.Add("--frame")
        $argsList.Add($Frame)
    }
    if ($World) {
        $argsList.Add("--world")
    }
    $argsList.Add("--output")
    $argsList.Add($absOutput)
    $argsList.Add("tests/screenshot.test.wowlua")

    Push-Location $tempDir
    try {
        & $wowluaExe @argsList
        $exitCode = if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 }
    } finally {
        Pop-Location
    }

    if ($exitCode -ne 0) {
        exit $exitCode
    }
} finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
