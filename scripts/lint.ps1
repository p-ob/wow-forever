<#
.SYNOPSIS
    Runs LuaLS (lua-language-server) static diagnostics across addons/ and fails on any Warning or Error.
.DESCRIPTION
    Resolves lua-language-server and Ketho's WoW API annotations automatically (from PATH,
    Antigravity/VS Code extensions, or explicit parameters/env vars), merges them with .luarc.json,
    and runs `lua-language-server --check addons --checklevel=Warning`.
.EXAMPLE
    .\scripts\lint.ps1
    .\scripts\lint.ps1 -LuaLSPath /tmp/luals/bin/lua-language-server -WowApiDir /tmp/wow-api/Annotations/Core
#>
[CmdletBinding()]
param(
    [string]$LuaLSPath = $env:LUALS_PATH,
    [string]$WowApiDir = $env:WOW_API_ANNOTATIONS_DIR,
    [ValidateSet("Error", "Warning", "Information", "Hint")]
    [string]$CheckLevel = "Warning",
    [string]$JsonOut
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$luarcPath = Join-Path $repoRoot ".luarc.json"
$addonsDir = Join-Path $repoRoot "addons"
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
            (Join-Path $homeDir ".antigravity-ide\extensions"),
            (Join-Path $homeDir ".antigravity\extensions"),
            (Join-Path $homeDir ".vscode\extensions"),
            (Join-Path $homeDir ".cursor\extensions")
        )
        foreach ($root in $extRoots) {
            if (Test-Path -LiteralPath $root) {
                $dirs = @(Get-ChildItem -LiteralPath $root -Directory -Filter "sumneko.lua-*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
                foreach ($d in $dirs) {
                    $exeName = if ([System.IO.Path]::DirectorySeparatorChar -eq '/') { "lua-language-server" } else { "lua-language-server.exe" }
                    $candidate = Join-Path $d.FullName "server\bin\$exeName"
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
    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } else { $env:HOME }
    if ($homeDir) {
        $extRoots = @(
            (Join-Path $homeDir ".antigravity-ide\extensions"),
            (Join-Path $homeDir ".antigravity\extensions"),
            (Join-Path $homeDir ".vscode\extensions"),
            (Join-Path $homeDir ".cursor\extensions")
        )
        foreach ($root in $extRoots) {
            if (Test-Path -LiteralPath $root) {
                $dirs = @(Get-ChildItem -LiteralPath $root -Directory -Filter "ketho.wow-api-*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
                foreach ($d in $dirs) {
                    $candidate = Join-Path $d.FullName "Annotations\Core"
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

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("yapper-luals-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
$tmpConfig = Join-Path $tempDir "luarc.json"
$checkOut = Join-Path $tempDir "check.json"

try {
    $cfgObj = Get-Content -LiteralPath $luarcPath -Raw | ConvertFrom-Json
    $libs = [System.Collections.Generic.List[string]]::new()
    $libs.Add($wowApi)
    if (Test-Path -LiteralPath $typesDir) {
        $libs.Add($typesDir)
    }
    if ($cfgObj.PSObject.Properties["workspace.library"]) {
        $cfgObj."workspace.library" = @($libs)
    } else {
        $cfgObj | Add-Member -NotePropertyName "workspace.library" -NotePropertyValue @($libs)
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
    $cfgObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $tmpConfig -Encoding utf8

    Write-Host "=== LuaLS Diagnostics ($CheckLevel+) ===" -ForegroundColor Cyan
    Write-Host "  LuaLS:   $luals" -ForegroundColor DarkGray
    Write-Host "  WoW API: $wowApi" -ForegroundColor DarkGray

    $lualsOutput = & $luals --check $addonsDir --checklevel=$CheckLevel --configpath=$tmpConfig --logpath=$tempDir --check_out_path=$checkOut 2>&1
    if ($LASTEXITCODE -ne 0 -and -not (Test-Path -LiteralPath $checkOut)) {
        $lualsOutput | ForEach-Object { Write-Host $_ -ForegroundColor DarkYellow }
        throw "lua-language-server exited with code $LASTEXITCODE without producing $checkOut"
    }

    if ($JsonOut -and (Test-Path -LiteralPath $checkOut)) {
        Copy-Item -LiteralPath $checkOut -Destination $JsonOut -Force
    }

    if (-not (Test-Path -LiteralPath $checkOut)) {
        Write-Host "  PASS: 0 warnings/errors across addons/" -ForegroundColor Green
        exit 0
    }

    $raw = Get-Content -LiteralPath $checkOut -Raw
    if ([string]::IsNullOrWhiteSpace($raw) -or $raw.Trim() -eq "[]") {
        Write-Host "  PASS: 0 warnings/errors across addons/" -ForegroundColor Green
        exit 0
    }

    $results = $raw | ConvertFrom-Json
    $total = 0
    $fileCount = 0
    $repoUriPrefix = ([System.Uri]($repoRoot + [System.IO.Path]::DirectorySeparatorChar)).AbsoluteUri

    foreach ($prop in $results.PSObject.Properties) {
        $diags = @($prop.Value)
        if ($diags.Count -eq 0) { continue }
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

    if ($total -gt 0) {
        Write-Host "`nFAIL: $total LuaLS diagnostic(s) in $fileCount file(s)." -ForegroundColor Red
        exit 1
    }

    Write-Host "  PASS: 0 warnings/errors across addons/" -ForegroundColor Green
    exit 0
}
finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
