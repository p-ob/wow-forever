<#
.SYNOPSIS
    Runs static checks, Lua 5.1 compilation checks, and unit tests for WoW: Forever addons.
.DESCRIPTION
    Cross-platform (Windows PowerShell 5.1 and PowerShell 7 on Windows/Linux/macOS).
    Requires a Lua 5.1 interpreter on PATH as `lua5.1`, `lua51`, `luajit`, or a `lua` that reports 5.1.
.PARAMETER SkipStatic
    Skips PowerShell static checks and runs only Lua 5.1 compilation + unit tests.
.PARAMETER Addon
    Limits checks and tests to one or more addon folder names (e.g. -Addon Squawker or -Addon Banker,Dowser).
.PARAMETER Filter
    Case-insensitive substring filter applied to test suite and test names (e.g. -Filter Events).
.PARAMETER Quiet
    Compact output: suppresses individual PASS lines and prints only failures plus summary.
.PARAMETER TypeCheck
    Also runs headless LuaLS diagnostics (`lua-language-server --check`) if installed on PATH.
#>
[CmdletBinding()]
param(
    [switch]$SkipStatic,
    [string[]]$Addon,
    [string]$Filter,
    [switch]$Quiet,
    [switch]$TypeCheck
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
$addonsRoot = Join-Path $repoRoot "addons"
$libsRoot = Join-Path $repoRoot "libs"

# Repo-relative path with forward slashes (works on every OS and in Lua's loadfile).
function Get-RelativePath([string]$fullPath) {
    return $fullPath.Substring($repoRoot.Length).TrimStart('\', '/').Replace('\', '/')
}

function Resolve-Lua51 {
    foreach ($candidate in @("lua5.1", "lua51", "luajit")) {
        $cmd = Get-Command $candidate -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) {
            return $cmd.Source
        }
    }
    $luaCmd = Get-Command "lua" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($luaCmd) {
        $ver = & $luaCmd.Source -v 2>&1
        if ("$ver" -match "Lua 5\.1") {
            return $luaCmd.Source
        }
    }
    # Default location used by scripts/install-lua.ps1 (works even if this shell predates the PATH update)
    if ($env:LOCALAPPDATA) {
        $installed = Join-Path $env:LOCALAPPDATA "Programs\Lua51\lua5.1.exe"
        if (Test-Path $installed) {
            return $installed
        }
    }
    return $null
}

$addonDirs = @(Get-ChildItem $addonsRoot -Directory | Sort-Object Name)
$requestedAddons = @($Addon | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($requestedAddons.Count -gt 0) {
    $selectedDirs = @()
    foreach ($req in $requestedAddons) {
        $match = @($addonDirs | Where-Object { $_.Name -ieq $req })
        if ($match.Count -eq 0) {
            Write-Host "FAIL: Addon '$req' not found under $addonsRoot" -ForegroundColor Red
            exit 1
        }
        $selectedDirs += $match
    }
    $addonDirs = @($selectedDirs | Sort-Object Name -Unique)
}

$failures = 0

if (-not $SkipStatic) {
    Write-Host "`n=== Static Checks ===" -ForegroundColor Cyan

    # 1. Verify every .toc references only files that exist on disk, and no orphaned src/*.lua files exist
    foreach ($addonDirObj in $addonDirs) {
        $srcDir = Join-Path $addonDirObj.FullName "src"
        if (-not (Test-Path $srcDir)) {
            continue
        }
        $tocFiles = @(Get-ChildItem $srcDir -Filter "*.toc" | Sort-Object FullName)
        $referencedSet = @{}

        foreach ($toc in $tocFiles) {
            $entries = @(Get-Content $toc.FullName | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith("#") })
            $tocFailures = 0
            foreach ($entry in $entries) {
                # TOC entries use backslashes; normalize so the check also works on case-sensitive Unix filesystems.
                $rel = $entry.Trim().Replace('\', '/')
                $referencedSet[$rel.ToLowerInvariant()] = $true
                if ($rel -match '^(?i)Libs/([^/]+)/(.+)$') {
                    $target = Join-Path (Join-Path $libsRoot $Matches[1]) $Matches[2]
                } else {
                    $target = Join-Path $srcDir $rel
                }
                if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                    Write-Host "  FAIL: $($toc.Name) references missing file: $rel" -ForegroundColor Red
                    $tocFailures++
                }
            }
            if ($tocFailures -eq 0) {
                Write-Host "  PASS: $($toc.Name) ($($entries.Count) files verified)" -ForegroundColor Green
            }
            $failures += $tocFailures
        }

        # Reverse TOC check: ensure every non-meta .lua file under src/ is listed in at least one .toc
        if ($tocFiles.Count -gt 0) {
            $orphanFailures = 0
            $srcLuaFiles = @(Get-ChildItem $srcDir -Recurse -Filter "*.lua" | Where-Object {
                $r = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/').Replace('\', '/')
                $r -notmatch '^(?i)Libs/'
            } | Sort-Object FullName)
            foreach ($f in $srcLuaFiles) {
                $relFromSrc = $f.FullName.Substring($srcDir.Length).TrimStart('\', '/').Replace('\', '/')
                if ($f.Name -ieq "Types.lua") {
                    continue
                }
                $firstLine = (Get-Content $f.FullName -TotalCount 1 -ErrorAction SilentlyContinue)
                if ($firstLine -and $firstLine -match '^\s*---@meta\b') {
                    continue
                }
                if (-not $referencedSet.ContainsKey($relFromSrc.ToLowerInvariant())) {
                    Write-Host "  FAIL: $(Get-RelativePath $f.FullName) is not referenced by any .toc in $($addonDirObj.Name)/src" -ForegroundColor Red
                    $orphanFailures++
                }
            }
            if ($orphanFailures -eq 0) {
                Write-Host "  PASS: $($addonDirObj.Name) TOC completeness ($($srcLuaFiles.Count) Lua files checked)" -ForegroundColor Green
            }
            $failures += $orphanFailures
        }

        # Validate Bindings.xml if present (WoW auto-loads it; it must be valid XML and must NOT be listed in a .toc)
        $bindingsXmlPath = Join-Path $srcDir "Bindings.xml"
        if (Test-Path -LiteralPath $bindingsXmlPath -PathType Leaf) {
            $xmlFailures = 0
            if ($referencedSet.ContainsKey("bindings.xml")) {
                Write-Host "  FAIL: $($addonDirObj.Name)/src/Bindings.xml must NOT be listed in any .toc (WoW loads Bindings.xml automatically)" -ForegroundColor Red
                $xmlFailures++
            }
            try {
                [xml]$xmlDoc = Get-Content -LiteralPath $bindingsXmlPath -Raw
                if (-not $xmlDoc.Bindings) {
                    Write-Host "  FAIL: $($addonDirObj.Name)/src/Bindings.xml missing root <Bindings> element" -ForegroundColor Red
                    $xmlFailures++
                } else {
                    $bindingNodes = @($xmlDoc.Bindings.SelectNodes("Binding"))
                    if ($bindingNodes.Count -eq 0) {
                        Write-Host "  FAIL: $($addonDirObj.Name)/src/Bindings.xml defines no <Binding> entries" -ForegroundColor Red
                        $xmlFailures++
                    }
                    foreach ($node in $bindingNodes) {
                        $bName = $node.GetAttribute("name")
                        if (-not $bName -or -not $bName.Trim()) {
                            Write-Host "  FAIL: $($addonDirObj.Name)/src/Bindings.xml contains a <Binding> without a name attribute" -ForegroundColor Red
                            $xmlFailures++
                        }
                    }
                    if ($xmlFailures -eq 0) {
                        Write-Host "  PASS: $($addonDirObj.Name)/src/Bindings.xml ($($bindingNodes.Count) bindings validated)" -ForegroundColor Green
                    }
                }
            } catch {
                Write-Host "  FAIL: $($addonDirObj.Name)/src/Bindings.xml is not valid XML: $($_.Exception.Message)" -ForegroundColor Red
                $xmlFailures++
            }
            $failures += $xmlFailures
        }
    }

    # 2. Scan addon source files and shared libs for Lua 5.2+ constructs and WoW: Forever engine gotchas
    $luaFiles = @()
    foreach ($addonDirObj in $addonDirs) {
        $srcDir = Join-Path $addonDirObj.FullName "src"
        if (Test-Path $srcDir) {
            $luaFiles += @(Get-ChildItem $srcDir -Recurse -Filter "*.lua" | Where-Object {
                $r = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/').Replace('\', '/')
                $r -notmatch '^(?i)Libs/'
            } | Sort-Object FullName)
        }
    }
    if ($requestedAddons.Count -eq 0 -and (Test-Path $libsRoot)) {
        $luaFiles += @(Get-ChildItem $libsRoot -Recurse -Filter "*.lua" | Where-Object {
            $r = $_.FullName.Substring($libsRoot.Length).TrimStart('\', '/').Replace('\', '/')
            $r -notmatch '(?i)(^|/)tests/'
        } | Sort-Object FullName)
    }
    $preFilterRegex = [regex]::new(
        'UNIT_HEALTH_FREQUENT|table\.unpack|\bgoto\s+[A-Za-z_]|GetSpellInfo|GetContainerItemInfo|UnitAura|WOW_PROJECT_MAINLINE',
        [System.Text.RegularExpressions.RegexOptions]::Compiled -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
    $scanFailures = 0
    foreach ($f in $luaFiles) {
        $content = [System.IO.File]::ReadAllText($f.FullName)
        if (-not $preFilterRegex.IsMatch($content)) {
            continue
        }
        $relPath = Get-RelativePath $f.FullName
        $lines = $content -split "\r?\n"
        $lineNo = 0
        foreach ($raw in $lines) {
            $lineNo++
            $noComment = $raw -replace '--.*$', ''
            if ($noComment -match 'UNIT_HEALTH_FREQUENT') {
                Write-Host "  FAIL: ${relPath}:${lineNo} uses removed Classic event UNIT_HEALTH_FREQUENT (use UNIT_HEALTH)" -ForegroundColor Red
                $scanFailures++
            }
            $code = $noComment -replace '"([^"\\]|\\.)*"', '""'
            $code = $code -replace "'([^'\\]|\\.)*'", "''"
            if ($code -match '\btable\.unpack\b') {
                Write-Host "  FAIL: ${relPath}:${lineNo} uses Lua 5.2+ table.unpack (use unpack)" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '\bgoto\s+[A-Za-z_]') {
                Write-Host "  FAIL: ${relPath}:${lineNo} uses Lua 5.2+ goto" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '(?:(?<!(?:\.|:)\s*)|(?<=\b_G\s*\.\s*))\bGetSpellInfo\s*\(') {
                Write-Host "  FAIL: ${relPath}:${lineNo} calls removed Classic global GetSpellInfo (use C_Spell.GetSpellInfo)" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '(?:(?<!(?:\.|:)\s*)|(?<=\b_G\s*\.\s*))\bGetContainerItemInfo\s*\(') {
                Write-Host "  FAIL: ${relPath}:${lineNo} calls removed Classic global GetContainerItemInfo (use C_Container.GetContainerItemInfo)" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '(?:(?<!(?:\.|:)\s*)|(?<=\b_G\s*\.\s*))\bUnitAura\s*\(') {
                Write-Host "  FAIL: ${relPath}:${lineNo} calls removed Classic global UnitAura (use C_UnitAuras)" -ForegroundColor Red
                $scanFailures++
            }
            if ($code -match '\bWOW_PROJECT_MAINLINE\b') {
                Write-Host "  FAIL: ${relPath}:${lineNo} references WOW_PROJECT_MAINLINE (WoW: Forever reports Classic project ID; feature-detect APIs instead)" -ForegroundColor Red
                $scanFailures++
            }
        }
    }
    if ($scanFailures -eq 0) {
        Write-Host "  PASS: Lua 5.1 & WoW: Forever compatibility scan ($($luaFiles.Count) files)" -ForegroundColor Green
    }
    $failures += $scanFailures
}

if ($TypeCheck) {
    Write-Host "`n=== LuaLS Type Check ===" -ForegroundColor Cyan
    $luals = Get-Command "lua-language-server" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $luals) {
        Write-Host "  SKIP: lua-language-server not found on PATH" -ForegroundColor Yellow
    } else {
        Push-Location $repoRoot
        try {
            & $luals.Source --check $repoRoot --checklevel=Warning
            if ($LASTEXITCODE -ne 0) {
                Write-Host "  FAIL: LuaLS reported diagnostics" -ForegroundColor Red
                $failures++
            } else {
                Write-Host "  PASS: LuaLS type check clean" -ForegroundColor Green
            }
        } finally {
            Pop-Location
        }
    }
}

$luaExe = Resolve-Lua51
if (-not $luaExe) {
    Write-Host "`nFAIL: Lua 5.1 interpreter not found on PATH (looked for lua5.1, lua51, luajit, or lua -v reporting 5.1)." -ForegroundColor Red
    Write-Host "Install Lua 5.1 and make sure it is on PATH, then re-run. On Windows: .\scripts\install-lua.ps1 (see README.md > Running Tests)." -ForegroundColor Yellow
    exit 1
}

# Discover addon source files and test suites per bucket (scripts + libs + each addon) so each
# bucket runs in its own isolated Lua 5.1 subprocess in parallel.
$buckets = @()

$scriptsTestsRoot = Join-Path $PSScriptRoot "tests"
if ($requestedAddons.Count -eq 0 -and (Test-Path $scriptsTestsRoot)) {
    $scriptTests = @()
    foreach ($f in @(Get-ChildItem $scriptsTestsRoot -Recurse -Filter "*.tests.lua" | Sort-Object FullName)) {
        $scriptTests += Get-RelativePath $f.FullName
    }
    if ($scriptTests.Count -gt 0) {
        $buckets += [pscustomobject]@{
            Name         = "scripts"
            CompileFiles = @()
            TestFiles    = $scriptTests
        }
    }
}

if (Test-Path $libsRoot) {
    $libCompile = @()
    foreach ($f in @(Get-ChildItem $libsRoot -Recurse -Filter "*.lua" | Where-Object {
        $r = $_.FullName.Substring($libsRoot.Length).TrimStart('\', '/').Replace('\', '/')
        $r -notmatch '(?i)(^|/)tests/'
    } | Sort-Object FullName)) {
        $libCompile += Get-RelativePath $f.FullName
    }
    $libTests = @()
    if ($requestedAddons.Count -eq 0) {
        foreach ($f in @(Get-ChildItem $libsRoot -Recurse -Filter "*.tests.lua" | Sort-Object FullName)) {
            $libTests += Get-RelativePath $f.FullName
        }
    }
    if ($libCompile.Count -gt 0 -or $libTests.Count -gt 0) {
        $buckets += [pscustomobject]@{
            Name         = "libs"
            CompileFiles = $libCompile
            TestFiles    = $libTests
        }
    }
}

foreach ($addonDirObj in $addonDirs) {
    $addonCompile = @()
    $srcDir = Join-Path $addonDirObj.FullName "src"
    if (Test-Path $srcDir) {
        foreach ($f in @(Get-ChildItem $srcDir -Recurse -Filter "*.lua" | Where-Object {
            $r = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/').Replace('\', '/')
            $r -notmatch '^(?i)Libs/'
        } | Sort-Object FullName)) {
            $addonCompile += Get-RelativePath $f.FullName
        }
    }
    $addonTests = @()
    $testsDir = Join-Path $addonDirObj.FullName "tests"
    if (Test-Path $testsDir) {
        foreach ($f in @(Get-ChildItem $testsDir -Recurse -Filter "*.tests.lua" | Sort-Object FullName)) {
            $addonTests += Get-RelativePath $f.FullName
        }
    }
    if ($addonCompile.Count -gt 0 -or $addonTests.Count -gt 0) {
        $buckets += [pscustomobject]@{
            Name         = $addonDirObj.Name
            CompileFiles = $addonCompile
            TestFiles    = $addonTests
        }
    }
}

function Format-WindowsArg {
    param([string]$Value)
    if ($Value -match '[\s"]') {
        return '"' + ($Value -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }
    return $Value
}

Write-Host "`n=== Lua 5.1 Compile + Unit Tests ($luaExe | $($buckets.Count) isolated worker(s)) ===" -ForegroundColor Cyan
$runner = "scripts/lib/run_tests.lua"
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("wow-tests-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$workers = @()
try {
    $idx = 0
    foreach ($bucket in $buckets) {
        $idx++
        $outFile = Join-Path $tempDir ("{0:D2}-{1}.out.txt" -f $idx, $bucket.Name)
        $errFile = Join-Path $tempDir ("{0:D2}-{1}.err.txt" -f $idx, $bucket.Name)
        $statsFile = Join-Path $tempDir ("{0:D2}-{1}.stats.txt" -f $idx, $bucket.Name)

        $procArgs = @($runner, "no_summary=1", "allow_zero_filter=1", "stats_out=$statsFile")
        if ($Quiet) {
            $procArgs += "quiet=1"
        }
        if ($Filter) {
            $procArgs += "filter=$Filter"
        }
        foreach ($c in $bucket.CompileFiles) {
            $procArgs += "compile=$c"
        }
        foreach ($t in $bucket.TestFiles) {
            $procArgs += "test=$t"
        }

        if ($PSVersionTable.PSVersion.Major -lt 6) {
            $argPayload = ($procArgs | ForEach-Object { Format-WindowsArg $_ }) -join " "
            $proc = Start-Process -FilePath $luaExe -ArgumentList $argPayload -WorkingDirectory $repoRoot -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
        } else {
            $proc = Start-Process -FilePath $luaExe -ArgumentList $procArgs -WorkingDirectory $repoRoot -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
        }
        # Cache Handle before WaitForExit so ExitCode is always populated on Windows PowerShell 5.1.
        $null = $proc.Handle

        $workers += [pscustomobject]@{
            Name      = $bucket.Name
            Process   = $proc
            OutFile   = $outFile
            ErrFile   = $errFile
            StatsFile = $statsFile
        }
    }

    foreach ($w in $workers) {
        $w.Process.WaitForExit()
    }
    $stopwatch.Stop()

    $grandPassed = 0
    $grandFailed = 0
    $grandSkipped = 0
    $grandTestsExecuted = 0

    foreach ($w in $workers) {
        if (Test-Path -LiteralPath $w.OutFile) {
            $outText = [System.IO.File]::ReadAllText($w.OutFile)
            if ($outText.Length -gt 0) {
                [Console]::Out.Write($outText)
            }
        }
        if (Test-Path -LiteralPath $w.ErrFile) {
            $errText = [System.IO.File]::ReadAllText($w.ErrFile)
            if ($errText.Length -gt 0) {
                [Console]::Error.Write($errText)
            }
        }
        if (Test-Path -LiteralPath $w.StatsFile) {
            foreach ($line in [System.IO.File]::ReadAllLines($w.StatsFile)) {
                if ($line -match '^passed=(\d+)$') { $grandPassed += [int]$Matches[1] }
                elseif ($line -match '^failed=(\d+)$') { $grandFailed += [int]$Matches[1] }
                elseif ($line -match '^skipped=(\d+)$') { $grandSkipped += [int]$Matches[1] }
                elseif ($line -match '^tests_executed=(\d+)$') { $grandTestsExecuted += [int]$Matches[1] }
            }
        }
        if ($w.Process.ExitCode -ne 0) {
            $failures++
        }
    }

    $elapsedSec = $stopwatch.Elapsed.TotalSeconds.ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
    if ($Filter) {
        Write-Host ("`nSummary: {0} passed, {1} failed, {2} skipped (filter=`"{3}`", {4}s | {5} parallel worker(s))" -f $grandPassed, $grandFailed, $grandSkipped, $Filter, $elapsedSec, $workers.Count)
    } else {
        Write-Host ("`nSummary: {0} passed, {1} failed ({2}s | {3} parallel worker(s))" -f $grandPassed, $grandFailed, $elapsedSec, $workers.Count)
    }

    if ($Filter -and $grandTestsExecuted -eq 0) {
        Write-Host ('FAIL: filter "{0}" matched 0 tests' -f $Filter) -ForegroundColor Red
        $failures++
    } elseif ($grandPassed -eq 0 -and $grandFailed -eq 0) {
        Write-Host "FAIL: no compile checks or tests were run" -ForegroundColor Red
        $failures++
    }
} finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures -gt 0) {
    Write-Host "`nTEST SUITE FAILED" -ForegroundColor Red
    exit 1
}

Write-Host "`nALL CHECKS PASSED" -ForegroundColor Green
exit 0
