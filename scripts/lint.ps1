<#
.SYNOPSIS
    Runs LuaLS (lua-language-server) static diagnostics across addons/ and fails on any Warning or Error.
.DESCRIPTION
    Resolves lua-language-server and Ketho's WoW API annotations automatically (from PATH,
    Antigravity/VS Code extensions, or explicit parameters/env vars), merges them with .luarc.json,
    and runs `lua-language-server --check addons --checklevel=Warning`.
.EXAMPLE
    .\scripts\lint.ps1
    .\scripts\lint.ps1 -Addon Banker
    .\scripts\lint.ps1 -Addon Banker,Harvester
    .\scripts\lint.ps1 -LuaLSPath /tmp/luals/bin/lua-language-server -WowApiDir /tmp/wow-api/Annotations/Core
#>
[CmdletBinding()]
param(
    [string]$LuaLSPath = $env:LUALS_PATH,
    [string]$WowApiDir = $env:WOW_API_ANNOTATIONS_DIR,
    [ValidateSet("Error", "Warning", "Information", "Hint")]
    [string]$CheckLevel = "Warning",
    [string[]]$Addon,
    [switch]$SkipLibs,
    [string]$JsonOut
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$luarcPath = Join-Path $repoRoot ".luarc.json"
$addonsDir = Join-Path $repoRoot "addons"
$libsDir = Join-Path $repoRoot "libs"
$typesDir = Join-Path $repoRoot "types"

function Resolve-LuaLS([string]$explicit) {
    if ($explicit -and (Test-Path -LiteralPath $explicit)) {
        return (Resolve-Path -LiteralPath $explicit).Path
    }
    $cmd = Get-Command "lua-language-server" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $env:HOME }
    if ($homeDir) {
        $extRoots = @(
            (Join-Path $homeDir ".antigravity-ide/extensions"),
            (Join-Path $homeDir ".antigravity/extensions"),
            (Join-Path $homeDir ".vscode/extensions"),
            (Join-Path $homeDir ".cursor/extensions")
        )
        foreach ($root in $extRoots) {
            if (Test-Path -LiteralPath $root) {
                $dirs = @(Get-ChildItem -LiteralPath $root -Directory -Filter "sumneko.lua-*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
                foreach ($d in $dirs) {
                    $exeName = if ([System.IO.Path]::DirectorySeparatorChar -eq '/') { "lua-language-server" } else { "lua-language-server.exe" }
                    $candidate = Join-Path $d.FullName "server/bin/$exeName"
                    if (Test-Path -LiteralPath $candidate) {
                        return $candidate
                    }
                }
            }
        }
    }
    return $null
}

function Resolve-WowApiDir([string]$explicit) {
    if ($explicit -and (Test-Path -LiteralPath $explicit)) {
        return (Resolve-Path -LiteralPath $explicit).Path
    }
    foreach ($systemCandidate in @(
        "/opt/wow-api/Annotations/Core",
        "/usr/local/share/wow-api/Annotations/Core"
    )) {
        if (Test-Path -LiteralPath $systemCandidate) {
            return (Resolve-Path -LiteralPath $systemCandidate).Path
        }
    }
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $env:HOME }
    if ($homeDir) {
        $extRoots = @(
            (Join-Path $homeDir ".antigravity-ide/extensions"),
            (Join-Path $homeDir ".antigravity/extensions"),
            (Join-Path $homeDir ".vscode/extensions"),
            (Join-Path $homeDir ".cursor/extensions")
        )
        foreach ($root in $extRoots) {
            if (Test-Path -LiteralPath $root) {
                $dirs = @(Get-ChildItem -LiteralPath $root -Directory -Filter "ketho.wow-api-*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
                foreach ($d in $dirs) {
                    $candidate = Join-Path $d.FullName "Annotations/Core"
                    if (Test-Path -LiteralPath $candidate) {
                        return $candidate
                    }
                }
            }
        }
    }
    return $null
}

$luals = Resolve-LuaLS $LuaLSPath
if (-not $luals) {
    throw "lua-language-server not found. Install LuaLS or pass -LuaLSPath / set LUALS_PATH."
}

$wowApi = Resolve-WowApiDir $WowApiDir
if (-not $wowApi) {
    throw "Ketho WoW API annotations not found. Install the ketho.wow-api extension or pass -WowApiDir / set WOW_API_ANNOTATIONS_DIR."
}

if (-not (Test-Path -LiteralPath (Join-Path $typesDir "WowForeverAPI.lua"))) {
    Write-Host "types/WowForeverAPI.lua not found; refreshing from WoW: Forever API dump..." -ForegroundColor Yellow
    & (Join-Path $PSScriptRoot "query-api.ps1") -Update
}

$requestedAddons = @($Addon | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Sort-Object -Unique)
$addonTargets = @()
if ($requestedAddons.Count -gt 0) {
    foreach ($req in $requestedAddons) {
        $candidate = Join-Path $addonsDir $req
        if (-not (Test-Path -LiteralPath $candidate -PathType Container)) {
            throw "Addon '$req' not found under $addonsDir"
        }
        $addonTargets += [PSCustomObject]@{ Name = $req; Path = (Resolve-Path -LiteralPath $candidate).Path }
    }
}
$checkLibs = (-not $SkipLibs) -and ($requestedAddons.Count -eq 0) -and (Test-Path -LiteralPath $libsDir)

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("wow-luals-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
$tmpConfig = Join-Path $tempDir "luarc.json"
$checkOut = Join-Path $tempDir "check.json"

try {
    $cfgObj = Get-Content -LiteralPath $luarcPath -Raw | ConvertFrom-Json
    $baseLibs = [System.Collections.Generic.List[string]]::new()
    $baseLibs.Add($wowApi)
    if (Test-Path -LiteralPath $typesDir) {
        $baseLibs.Add($typesDir)
    }
    $addonLibs = [System.Collections.Generic.List[string]]::new($baseLibs)
    if (Test-Path -LiteralPath $libsDir) {
        $addonLibs.Add($libsDir)
    }
    $builtinDisable = [ordered]@{
        basic   = "disable"
        debug   = "disable"
        io      = "disable"
        math    = "disable"
        os      = "disable"
        package = "disable"
        string  = "disable"
        table   = "disable"
        utf8    = "disable"
    }
    if ($cfgObj.PSObject.Properties["runtime.builtin"]) {
        $cfgObj."runtime.builtin" = $builtinDisable
    } else {
        $cfgObj | Add-Member -NotePropertyName "runtime.builtin" -NotePropertyValue $builtinDisable
    }
    if ($cfgObj.PSObject.Properties["workspace.library"]) {
        $cfgObj."workspace.library" = @($addonLibs)
    } else {
        $cfgObj | Add-Member -NotePropertyName "workspace.library" -NotePropertyValue @($addonLibs)
    }
    $cfgObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $tmpConfig -Encoding utf8

    $libsConfig = Join-Path $tempDir "luarc-libs.json"
    $libsCheckOut = Join-Path $tempDir "check-libs.json"
    if ($checkLibs) {
        $cfgObj."workspace.library" = @($baseLibs)
        $cfgObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $libsConfig -Encoding utf8
    }

    $metaDir = Join-Path $tempDir "meta"
    New-Item -ItemType Directory -Path $metaDir -Force | Out-Null

    $scopeLabel = if ($addonTargets.Count -gt 0) {
        ($addonTargets | ForEach-Object { "addons/$($_.Name)" }) -join ", "
    } elseif ($checkLibs) {
        "addons/ and libs/"
    } else {
        "addons/"
    }

    Write-Host "=== LuaLS Diagnostics ($CheckLevel+ | $scopeLabel) ===" -ForegroundColor Cyan
    Write-Host "  LuaLS:   $luals" -ForegroundColor DarkGray
    Write-Host "  WoW API: $wowApi" -ForegroundColor DarkGray

    $checkFiles = @()
    if ($addonTargets.Count -gt 0) {
        foreach ($target in $addonTargets) {
            $safeName = $target.Name -replace '[^A-Za-z0-9_-]', '_'
            $targetLogDir = Join-Path $tempDir ("log-" + $safeName)
            New-Item -ItemType Directory -Path $targetLogDir -Force | Out-Null
            $targetCheckOut = Join-Path $tempDir ("check-" + $safeName + ".json")
            $lualsOutput = & $luals --check $target.Path --checklevel=$CheckLevel --configpath=$tmpConfig --logpath=$targetLogDir --metapath=$metaDir --check_out_path=$targetCheckOut 2>&1
            if ($LASTEXITCODE -ne 0 -and -not (Test-Path -LiteralPath $targetCheckOut)) {
                $lualsOutput | ForEach-Object { Write-Host $_ -ForegroundColor DarkYellow }
                throw "lua-language-server ($($target.Name)) exited with code $LASTEXITCODE without producing $targetCheckOut"
            }
            $checkFiles += $targetCheckOut
        }
    } else {
        $lualsOutput = & $luals --check $addonsDir --checklevel=$CheckLevel --configpath=$tmpConfig --logpath=$tempDir --metapath=$metaDir --check_out_path=$checkOut 2>&1
        if ($LASTEXITCODE -ne 0 -and -not (Test-Path -LiteralPath $checkOut)) {
            $lualsOutput | ForEach-Object { Write-Host $_ -ForegroundColor DarkYellow }
            throw "lua-language-server exited with code $LASTEXITCODE without producing $checkOut"
        }
        $checkFiles += $checkOut
    }

    if ($checkLibs) {
        $libsLogDir = Join-Path $tempDir "libs-log"
        New-Item -ItemType Directory -Path $libsLogDir -Force | Out-Null
        $libsOutput = & $luals --check $libsDir --checklevel=$CheckLevel --configpath=$libsConfig --logpath=$libsLogDir --metapath=$metaDir --check_out_path=$libsCheckOut 2>&1
        if ($LASTEXITCODE -ne 0 -and -not (Test-Path -LiteralPath $libsCheckOut)) {
            $libsOutput | ForEach-Object { Write-Host $_ -ForegroundColor DarkYellow }
            throw "lua-language-server (libs/) exited with code $LASTEXITCODE without producing $libsCheckOut"
        }
        $checkFiles += $libsCheckOut
    }

    $total = 0
    $fileCount = 0
    $repoUriPrefix = ([System.Uri]::new($repoRoot + [System.IO.Path]::DirectorySeparatorChar)).AbsoluteUri
    $mergedDiags = [ordered]@{}

    foreach ($cf in $checkFiles) {
        if (-not (Test-Path -LiteralPath $cf)) { continue }
        $raw = Get-Content -LiteralPath $cf -Raw
        if ([string]::IsNullOrWhiteSpace($raw) -or $raw.Trim() -eq "[]") { continue }
        $results = $raw | ConvertFrom-Json
        foreach ($prop in $results.PSObject.Properties) {
            $diags = @($prop.Value)
            if ($diags.Count -eq 0) { continue }
            if ($mergedDiags.Contains($prop.Name)) {
                $mergedDiags[$prop.Name] = @($mergedDiags[$prop.Name]) + $diags
            } else {
                $mergedDiags[$prop.Name] = $diags
            }
            $fileCount++
            $relPath = [System.Uri]::UnescapeDataString($prop.Name)
            if ($relPath.StartsWith($repoUriPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $relPath = $relPath.Substring($repoUriPrefix.Length)
            } else {
                $relPath = $relPath -replace '^file:///?', ''
            }
            foreach ($d in $diags) {
                $total++
                $line = ($d.range.start.line + 1)
                $col = ($d.range.start.character + 1)
                $sev = if ($d.severity -eq 1) { "Error" } else { "Warning" }
                $msg = ($d.message -replace "`r?`n", " ")
                Write-Host ("  {0}:{1}:{2} [{3}] ({4}) {5}" -f $relPath, $line, $col, $sev, $d.code, $msg) -ForegroundColor Red
            }
        }
    }

    if ($JsonOut) {
        if ($mergedDiags.Count -gt 0) {
            $mergedDiags | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $JsonOut -Encoding utf8
        } else {
            "[]" | Set-Content -LiteralPath $JsonOut -Encoding utf8
        }
    }

    if ($total -gt 0) {
        Write-Host "`nFAIL: $total LuaLS diagnostic(s) in $fileCount file(s)." -ForegroundColor Red
        exit 1
    }

    Write-Host "  PASS: 0 warnings/errors across $scopeLabel" -ForegroundColor Green
    exit 0
}
finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
