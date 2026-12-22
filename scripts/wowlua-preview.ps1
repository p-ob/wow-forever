<#
.SYNOPSIS
    Renders headless UI preview screenshots of Squawker using `wowlua screenshot` without launching WoW.
.DESCRIPTION
    Synthesizes a temporary `wowlua.json` and preview scenario in %TEMP% (leaving the repo completely
    untouched with no committed wowlua.json or .wowlua files) and writes 2x-scaled PNG screenshots of
    Squawker's Party Chat, Group Actions menu, Party Roster, and Group Rules menu to build/previews/.
.PARAMETER OutDir
    Output directory for rendered PNG files. Defaults to `<repoRoot>/build/previews`.
.PARAMETER WowluaPath
    Explicit path to `wowlua.exe`. Resolved automatically from PATH, `tools/wowlua/`, or user install dirs.
.PARAMETER Scale
    Render scale multiplier (default: 2).
.EXAMPLE
    .\scripts\wowlua-preview.ps1
    .\scripts\wowlua-preview.ps1 -OutDir C:\temp\squawker-shots
#>
[CmdletBinding()]
param(
    [string]$OutDir,
    [string]$WowluaPath = $env:WOWLUA_PATH,
    [int]$Scale = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) {
    $OutDir = Join-Path $repoRoot "build/previews"
}
$srcDir = Join-Path $repoRoot "addons/Squawker/src"
if (-not (Test-Path -LiteralPath $srcDir)) {
    throw "Squawker source directory not found at $srcDir"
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
    $parent1 = Split-Path -Parent $repoRoot
    if ($parent1) {
        $searchRoots.Add((Join-Path $parent1 "tools/wowlua"))
        $parent2 = Split-Path -Parent $parent1
        if ($parent2) {
            $searchRoots.Add((Join-Path $parent2 "tools/wowlua"))
        }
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
    Write-Host "wowlua binary not found. Place wowlua.exe under tools\wowlua\ or pass -WowluaPath." -ForegroundColor Yellow
    exit 1
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$hasDrawing = $false
try {
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    $hasDrawing = $true
} catch {
    $hasDrawing = $false
}

function Crop-PreviewPng([string]$path, [int]$maxHeight) {
    if (-not $hasDrawing -or -not (Test-Path -LiteralPath $path)) { return }
    $src = [System.Drawing.Bitmap]::new($path)
    try {
        if ($src.Height -le $maxHeight) { return }
        $rect = [System.Drawing.Rectangle]::new(0, 0, $src.Width, $maxHeight)
        $cropped = $src.Clone($rect, $src.PixelFormat)
    } finally {
        $src.Dispose()
    }
    try {
        $cropped.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $cropped.Dispose()
    }
}

$tocPath = Join-Path $srcDir "Squawker.toc"
$loadOrder = [System.Collections.Generic.List[string]]::new()
foreach ($rawLine in (Get-Content -LiteralPath $tocPath)) {
    $line = $rawLine.Trim()
    if (-not $line -or $line.StartsWith("#")) { continue }
    $loadOrder.Add("src/" + $line.Replace('\', '/'))
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("wow-squawker-preview-" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path (Join-Path $tempDir "tests") -Force | Out-Null

try {
    $tempSrc = Join-Path $tempDir "src"
    New-Item -ItemType Directory -Path $tempSrc -Force | Out-Null
    foreach ($child in @(Get-ChildItem -LiteralPath $srcDir | Where-Object { $_.Name -ine "Libs" })) {
        Copy-Item -LiteralPath $child.FullName -Destination (Join-Path $tempSrc $child.Name) -Recurse -Force
    }
    $repoLibs = Join-Path $repoRoot "libs"
    $copiedLibs = @{}
    foreach ($rel in $loadOrder) {
        if ($rel -match '^src/Libs/([^/]+)/') {
            $libName = $Matches[1]
            if ($copiedLibs.ContainsKey($libName)) { continue }
            $copiedLibs[$libName] = $true
            $dstLib = Join-Path (Join-Path $tempSrc "Libs") $libName
            $srcLib = Join-Path $repoLibs $libName
            if (Test-Path -LiteralPath $srcLib) {
                New-Item -ItemType Directory -Path (Split-Path -Parent $dstLib) -Force | Out-Null
                Copy-Item -LiteralPath $srcLib -Destination $dstLib -Recurse -Force
            }
        }
    }
    $tempLibs = Join-Path $tempSrc "Libs"
    if (Test-Path -LiteralPath $tempLibs) {
        Get-ChildItem -LiteralPath $tempLibs -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq "tests" -or $_.Name -eq "Types.lua" } |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }

    $bootLua = @'
local fontDefs = {
    { "GameFontNormal", 12, 1.0, 0.82, 0.0 },
    { "GameFontNormalSmall", 11, 1.0, 0.82, 0.0 },
    { "GameFontNormalLarge", 15, 1.0, 0.82, 0.0 },
    { "GameFontHighlight", 12, 1.0, 1.0, 1.0 },
    { "GameFontHighlightSmall", 11, 1.0, 1.0, 1.0 },
    { "GameFontHighlightLarge", 15, 1.0, 1.0, 1.0 },
    { "GameFontDisable", 12, 0.5, 0.5, 0.5 },
    { "GameFontDisableSmall", 11, 0.5, 0.5, 0.5 },
}
for i = 1, #fontDefs do
    local d = fontDefs[i]
    local fo = _G[d[1]] or (CreateFont and CreateFont(d[1]))
    if fo then
        _G[d[1]] = fo
        if fo.SetFont then pcall(fo.SetFont, fo, "Fonts\\FRIZQT__.TTF", d[2], "") end
        if fo.SetTextColor then pcall(fo.SetTextColor, fo, d[3], d[4], d[5], 1.0) end
    end
end
'@
    [System.IO.File]::WriteAllText((Join-Path $tempDir "src/_preview_boot.lua"), $bootLua, [System.Text.UTF8Encoding]::new($false))
    $loadOrder.Insert(0, "src/_preview_boot.lua")

    $postConstants = @'
_G.__SquawkerNS = ns
ns.Config.ICON_PATH = "Interface\\Icons\\Ability_Hunter_EagleEye"
ns.Config.LINK_ICON_PATH = "Interface\\Icons\\INV_Misc_Note_01"
ns.Config.PIN_ICON_PATH = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
'@
    Add-Content -LiteralPath (Join-Path $tempDir "src/Core/Constants.lua") -Value "`n$postConstants"

    $manifest = [ordered]@{
        package = [ordered]@{
            name    = "squawker"
            version = "1.2.0"
            authors = @("P-OB")
            wowlua  = "^0.13"
        }
        addon = [ordered]@{
            title = "Squawker"
            "saved-variables" = @("SquawkerDB")
        }
        flavors = [ordered]@{ camelot = @{} }
        check   = [ordered]@{ lua = $true }
        build   = [ordered]@{ "load-order" = @($loadOrder) }
    }
    [System.IO.File]::WriteAllText((Join-Path $tempDir "wowlua.json"), ($manifest | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))

    $testCode = @'
import test from "wowlua:test"

local function setupLeaderParty()
    local g: any = _G
    local ns: any = g.__SquawkerNS
    g.IsInGroup = function() return true end
    g.IsInRaid = function() return false end
    g.UnitIsGroupLeader = function(u: any) return u == "player" end
    g.GetRealZoneText = function() return "The Deadmines" end
    ns.Actions.GetShareableQuests = function()
        return {
            { questID = 166, title = "The Defias Brotherhood", isOnMap = true },
            { questID = 214, title = "Red Silk Bandanas", isOnMap = true },
        }
    end
    ns.Actions.GetAvailableLootMethodOptions = function()
        return {
            { id = 3, label = "Group Loot" },
            { id = 4, label = "Need Before Greed" },
            { id = 2, label = "Master Looter" },
            { id = 1, label = "Round Robin" },
            { id = 0, label = "Free for All" },
        }
    end
    ns.Actions.GetPartyLootSettings = function()
        return 3, "Group Loot", 2, "Uncommon+", "1eff00", nil
    end

    local party = ns.Store.SyncActiveParty("Party-PREVIEW-1", true)
    party.title = "The Deadmines"
    party.members = {}

    local selfId = (ns.Util.GetSelfIdentity and ns.Util.GetSelfIdentity()) or "Player"
    local selfKey, selfShort = ns.Util.NormalizePlayer(selfId)
    local selfGuid = (g.UnitGUID and g.UnitGUID("player")) or nil
    party.members[selfKey] = {
        key = selfKey, name = selfShort or "Player", guid = selfGuid,
        class = "PALADIN", race = "Human", sex = 3, level = 20, role = "TANK", isLeader = true, zone = "The Deadmines",
    }
    party.members["Borin-Camelot"] = {
        key = "Borin-Camelot", name = "Borin", class = "HUNTER", race = "Dwarf", sex = 2, level = 19, role = "DAMAGER", zone = "The Deadmines",
    }
    party.members["Elara-Camelot"] = {
        key = "Elara-Camelot", name = "Elara", class = "PRIEST", race = "NightElf", sex = 3, level = 20, role = "HEALER", zone = "The Deadmines",
    }
    party.members["Vex-Camelot"] = {
        key = "Vex-Camelot", name = "Vex", class = "ROGUE", race = "Gnome", sex = 2, level = 18, role = "DAMAGER", zone = "The Deadmines",
    }
    party.members["Zul-Camelot"] = {
        key = "Zul-Camelot", name = "Zul", class = "MAGE", race = "Human", sex = 2, level = 20, role = "DAMAGER", zone = "Westfall",
    }

    party.loot = {
        { id = 1, itemLink = "|cff0070dd|Hitem:5191::::::::20:::::::|h[Cruel Barb]|h|r", itemName = "Cruel Barb", quality = 3, winnerKey = "Vex-Camelot", winnerName = "Vex", winnerClass = "ROGUE" },
        { id = 2, itemLink = "|cff1eff00|Hitem:5196::::::::20:::::::|h[Smite's Reaver]|h|r", itemName = "Smite's Reaver", quality = 2, winnerKey = selfKey, winnerName = selfShort or "Player", winnerClass = "PALADIN" },
    }
    party.messages = {}
    ns.Store.RecordPartyMessage(selfKey, selfShort or "Player", "PALADIN", "ready for VanCleef?", "PARTY")
    ns.Store.RecordPartyMessage("Elara-Camelot", "Elara", "PRIEST", "mana full, pull whenever!", "PARTY")
    ns.Store.RecordPartyMessage("Zul-Camelot", "Zul", "MAGE", "zoning in right now, 10 sec", "PARTY")
    ns.Store.RecordPartyMessage("Vex-Camelot", "Vex", "ROGUE", "cruel barb finally dropped!!", "PARTY")

    if ns.UI.WelcomeView and ns.UI.WelcomeView.Hide then
        ns.UI.WelcomeView.Hide()
    end
    if ns.UI.WhatsNewView and ns.UI.WhatsNewView.Hide then
        ns.UI.WhatsNewView.Hide()
    end
    ns.UI.MainWindow.Show("chat")
    return ns, party, g
end

@test("party_chat")
local function viewChat()
    local ns, party = setupLeaderParty()
    ns.UI.ChatWindow.OpenParty(party.id, "chat")
end

@test("party_group_menu")
local function viewChatMenu()
    local ns, party, g = setupLeaderParty()
    ns.UI.ChatWindow.OpenParty(party.id, "chat")
    local btn = ns._ChatUI.ui.partyActionsBtn
    if btn and btn.GetScript then
        local fn = btn:GetScript("OnClick")
        if fn then fn(btn, "LeftButton") end
    end
    if g.SquawkerContextMenuFrame and g.SquawkerMainFrame then
        g.SquawkerContextMenuFrame:SetParent(g.SquawkerMainFrame)
        g.SquawkerContextMenuFrame:SetFrameStrata("TOOLTIP")
    end
end

@test("party_roster")
local function viewRoster()
    local ns, party = setupLeaderParty()
    ns.UI.ChatWindow.OpenParty(party.id, "roster")
end

@test("party_rules_menu")
local function viewRosterMenu()
    local ns, party, g = setupLeaderParty()
    ns.UI.ChatWindow.OpenParty(party.id, "roster")
    local btn = ns._ChatUI.ui.partyRulesBtn
    if btn and btn.GetScript then
        local fn = btn:GetScript("OnClick")
        if fn then fn(btn, "LeftButton") end
    end
    if g.SquawkerContextMenuFrame and g.SquawkerMainFrame then
        g.SquawkerContextMenuFrame:SetParent(g.SquawkerMainFrame)
        g.SquawkerContextMenuFrame:SetFrameStrata("TOOLTIP")
    end
end
'@
    [System.IO.File]::WriteAllText((Join-Path $tempDir "tests\preview.test.wowlua"), $testCode, [System.Text.UTF8Encoding]::new($false))

    $shots = [ordered]@{
        "party_chat"       = @{ File = "party-chat.png";       MaxH = 428 * $Scale }
        "party_group_menu" = @{ File = "party-group-menu.png"; MaxH = 428 * $Scale }
        "party_roster"     = @{ File = "party-roster.png";     MaxH = 428 * $Scale }
        "party_rules_menu" = @{ File = "party-rules-menu.png"; MaxH = 438 * $Scale }
    }

    Push-Location $tempDir
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        foreach ($key in $shots.Keys) {
            $spec = $shots[$key]
            $outPng = Join-Path $OutDir $spec.File
            Write-Host "  Rendering $key -> $outPng" -ForegroundColor Cyan
            $null = & $wowluaExe -q screenshot --flavor camelot --offline --frame SquawkerMainFrame --scale $Scale --test $key --output $outPng tests/preview.test.wowlua 2>&1
            if ($LASTEXITCODE -ne 0) {
                throw "wowlua screenshot failed for '$key' (exit code $LASTEXITCODE)"
            }
            Crop-PreviewPng -path $outPng -maxHeight ([int]$spec.MaxH)
        }
    } finally {
        $ErrorActionPreference = $prevEap
        Pop-Location
    }

    Write-Host "`nScreenshots saved to: $OutDir" -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $tempDir) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
