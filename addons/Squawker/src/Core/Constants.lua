---@type string, SquawkerNS
local addonName, ns = ...

ns.addonName = addonName

---@type SquawkerConfigConstants
ns.Config = {
    VERSION = 6,
    DEFAULT_MAX_PER_PLAYER = 200,
    DEFAULT_MAX_TOTAL_MESSAGES = 25000,
    MAX_FEED_MESSAGES = 5000,
    MAX_ARCHIVED_PARTIES = 20,
    MAX_PARTY_MESSAGES = 100,
    MAX_RAID_MESSAGES = 300,
    MAX_SYSTEM_MESSAGES = 200,
    MAX_COMBAT_MESSAGES = 300,
    SPAM_FOLD_WINDOW_SECONDS = 120,
    DAILY_RETENTION_DAYS = 14,
    INACTIVE_PLAYER_RETENTION_DAYS = 90,
    INACTIVE_PLAYER_MAX_MSGS = 3,
    REFRESH_THROTTLE_SECONDS = 0.10,
    MAX_RECENT_LINE_IDS = 64,
    ICON_PATH = "Interface\\AddOns\\Squawker\\icon.tga",
    PIN_ICON_PATH = "Interface\\AddOns\\Squawker\\pin.tga",
    LINK_ICON_PATH = "Interface\\AddOns\\Squawker\\link.tga",
}

ns.Timeframes = {
    ORDER = { "session", "today", "7d", "all" },
    LABELS = {
        session = "Session",
        today = "Today",
        ["7d"] = "7d",
        all = "All",
    },
}

ns.SortModes = {
    ORDER = { "msgs", "words", "recent" },
    LABELS = {
        msgs = "Msgs",
        words = "Words",
        recent = "Recent",
    },
}

ns.Theme = {
    PANEL_BG = { 0.18, 0.16, 0.14, 0.95 },
    HEADER_BG = { 0.15, 0.12, 0.09, 0.96 },
    CONTROL_BG = { 0.07, 0.06, 0.05, 0.92 },
    CONTROL_HOVER = { 0.16, 0.13, 0.09, 0.96 },
    DROPDOWN_BG = { 0.12, 0.10, 0.08, 0.98 },
    TAB_IDLE = { 0.11, 0.09, 0.07, 0.92 },
    TAB_HOVER = { 0.22, 0.16, 0.11, 0.95 },
    TAB_ACTIVE = { 0.34, 0.13, 0.09, 0.96 },
    BORDER = { 0.72, 0.59, 0.36, 0.95 },
    BORDER_SUBTLE = { 0.44, 0.36, 0.23, 0.92 },
    BORDER_GOLD = { 0.85, 0.70, 0.35, 1.00 },
    DROPDOWN_BORDER = { 0.76, 0.62, 0.38, 0.98 },
    ACCENT = { 1.00, 0.82, 0.00, 0.95 },
    SCROLL_TRACK = { 0.04, 0.03, 0.02, 0.65 },
    SCROLL_THUMB = { 0.70, 0.56, 0.30, 0.85 },
    SCROLL_THUMB_HOVER = { 0.94, 0.78, 0.36, 1.00 },
    ROW_BG = { 0.07, 0.06, 0.04, 0.68 },
    ROW_HOVER = { 0.75, 0.62, 0.35, 0.12 },
    ROW_ACTIVE = { 0.36, 0.16, 0.10, 0.82 },
    ROW_SIDEBAR_HOVER = { 0.32, 0.24, 0.14, 0.45 },
    ROW_MATCH = { 1.00, 0.84, 0.30, 0.12 },
    DANGER = { 0.95, 0.46, 0.42, 1.00 },
    SUCCESS = { 0.45, 0.90, 0.56, 1.00 },
    WARNING = { 0.95, 0.72, 0.36, 1.00 },
    GOLD_HIGHLIGHT = { 1.00, 0.84, 0.28, 1.00 },
    DIVIDER = { 0.72, 0.59, 0.36, 0.22 },
    CLOSE_HOVER = { 0.72, 0.16, 0.12, 0.75 },
    DEFAULT_CLASS_COLOR = { 0.82, 0.74, 0.58 },
    ALLIANCE_BAR = { 0.16, 0.46, 0.88, 0.80 },
    HORDE_BAR = { 0.80, 0.17, 0.17, 0.80 },
    ALLIANCE_TEXT = { 0.54, 0.80, 1.00 },
    HORDE_TEXT = { 1.00, 0.48, 0.48 },
    TEXT_GOLD = { 1.00, 0.82, 0.00 },
    TEXT_PARCHMENT = { 0.92, 0.86, 0.72 },
    TEXT_MUTED = { 0.68, 0.62, 0.50 },
    STATUSBAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar",
    PANEL_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Rock",
    PANEL_EDGE_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border",
    HEADER_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Marble",
    SEARCH_ICON_TEXTURE = "Interface\\Common\\UI-Searchbox-Icon",
}

ns.Layout = {
    MAIN_WIDTH = 336,
    MAIN_HEIGHT = 404,
    MIN_MAIN_HEIGHT = 240,
    MAX_MAIN_HEIGHT = 760,
    CHAT_WIDTH = 560,
    CHAT_HEIGHT = 420,
    MIN_CHAT_WIDTH = 420,
    MAX_CHAT_WIDTH = 4096,
    MIN_CHAT_HEIGHT = 280,
    MAX_CHAT_HEIGHT = 4096,
    CHAT_SIDEBAR_WIDTH = 160,
    CHAT_SIDEBAR_MAX_WIDTH = 240,
    CHAT_SIDEBAR_VERTICAL_MIN_HEIGHT = 120,
    CHAT_SIDEBAR_VERTICAL_MAX_HEIGHT = 260,
    CHAT_VERTICAL_ASPECT_RATIO = 1.15,
    DETAIL_WIDTH = 330,
    DETAIL_HEIGHT = 404,
    TITLE_HEIGHT = 26,
    TABS_HEIGHT = 22,
    FILTER_HEIGHT = 24,
    SEARCH_HEIGHT = 22,
    FACTION_BAR_HEIGHT = 18,
    ROW_HEIGHT = 22,
    ROW_PITCH = 24,
    VISIBLE_ROWS = 10,
    DRAWER_GAP = 6,
}

ns.SOCIAL_STATUS_META = {
    online = { label = "Online", hex = "40e87a", r = 0.25, g = 0.91, b = 0.48 },
    afk = { label = "AFK", hex = "f0b840", r = 0.94, g = 0.72, b = 0.25 },
    dnd = { label = "DND", hex = "f05454", r = 0.94, g = 0.33, b = 0.33 },
    offline = { label = "Offline", hex = "808896", r = 0.50, g = 0.53, b = 0.59 },
}

ns.FALLBACK_CLASS_COLORS = {
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 },
    PRIEST = { 1.00, 1.00, 1.00 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.25, 0.78, 0.92 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    MONK = { 0.00, 1.00, 0.60 },
    DRUID = { 1.00, 0.49, 0.04 },
    DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.20, 0.58, 0.50 },
}

ns.RACE_TO_FACTION = {
    Human = "Alliance",
    Dwarf = "Alliance",
    NightElf = "Alliance",
    Gnome = "Alliance",
    Draenei = "Alliance",
    Worgen = "Alliance",
    VoidElf = "Alliance",
    LightforgedDraenei = "Alliance",
    DarkIronDwarf = "Alliance",
    KulTiran = "Alliance",
    Mechagnome = "Alliance",
    Orc = "Horde",
    Scourge = "Horde",
    Undead = "Horde",
    Tauren = "Horde",
    Troll = "Horde",
    BloodElf = "Horde",
    Goblin = "Horde",
    Nightborne = "Horde",
    HighmountainTauren = "Horde",
    MagharOrc = "Horde",
    ZandalariTroll = "Horde",
    Vulpera = "Horde",
}

-- Overrides where Blizzard's raceicon-<key>-<gender> atlas name differs from englishRace:lower()
ns.RACE_ATLAS_KEYS = {
    Scourge = "undead",
    HighmountainTauren = "highmountain",
    LightforgedDraenei = "lightforged",
    ZandalariTroll = "zandalari",
}

-- Classic sprite sheet coordinates (Interface\Glues\CharacterCreate\UI-CharacterCreate-Races)
ns.CLASSIC_RACE_TCOORDS = {
    male = {
        Human = { 0.000, 0.125, 0.000, 0.250 },
        Dwarf = { 0.125, 0.250, 0.000, 0.250 },
        Gnome = { 0.250, 0.375, 0.000, 0.250 },
        NightElf = { 0.375, 0.500, 0.000, 0.250 },
        Tauren = { 0.000, 0.125, 0.250, 0.500 },
        Scourge = { 0.125, 0.250, 0.250, 0.500 },
        Undead = { 0.125, 0.250, 0.250, 0.500 },
        Troll = { 0.250, 0.375, 0.250, 0.500 },
        Orc = { 0.375, 0.500, 0.250, 0.500 },
    },
    female = {
        Human = { 0.000, 0.125, 0.500, 0.750 },
        Dwarf = { 0.125, 0.250, 0.500, 0.750 },
        Gnome = { 0.250, 0.375, 0.500, 0.750 },
        NightElf = { 0.375, 0.500, 0.500, 0.750 },
        Tauren = { 0.000, 0.125, 0.750, 1.000 },
        Scourge = { 0.125, 0.250, 0.750, 1.000 },
        Undead = { 0.125, 0.250, 0.750, 1.000 },
        Troll = { 0.250, 0.375, 0.750, 1.000 },
        Orc = { 0.375, 0.500, 0.750, 1.000 },
    },
}

-- Fallback coordinates for Interface\GLUES\CHARACTERCREATE\UI-CHARACTERCREATE-CLASSES
ns.CLASSIC_CLASS_TCOORDS = {
    WARRIOR = { 0.00, 0.25, 0.00, 0.25 },
    MAGE = { 0.25, 0.50, 0.00, 0.25 },
    ROGUE = { 0.50, 0.75, 0.00, 0.25 },
    DRUID = { 0.75, 1.00, 0.00, 0.25 },
    HUNTER = { 0.00, 0.25, 0.25, 0.50 },
    SHAMAN = { 0.25, 0.50, 0.25, 0.50 },
    PRIEST = { 0.50, 0.75, 0.25, 0.50 },
    WARLOCK = { 0.75, 1.00, 0.25, 0.50 },
    PALADIN = { 0.00, 0.25, 0.50, 0.75 },
    DEATHKNIGHT = { 0.25, 0.50, 0.50, 0.75 },
    MONK = { 0.50, 0.75, 0.50, 0.75 },
    DEMONHUNTER = { 0.75, 1.00, 0.50, 0.75 },
}

ns.FACTION_FALLBACK_ICONS = {
    Alliance = "Interface\\Icons\\Inv_BannerPVP_02",
    Horde = "Interface\\Icons\\Inv_BannerPVP_01",
}

-- Only channels in this allowlist treat a " - <Suffix>" tail as an in-game zone
ns.ZONE_SCOPED_CHANNELS = {
    General = true,
    LocalDefense = true,
    Trade = true,
    Services = true,
    ["Trade (Services)"] = true,
    ["Trade (Local)"] = true,
    Local = true,
}

-- City-only channels that WoW automatically pauses outside capital cities
ns.CITY_ONLY_CHANNELS = {
    Trade = true,
    Services = true,
    ["Trade (Services)"] = true,
    ["Trade (Local)"] = true,
}

ns.CHANNEL_COLORS = {
    General = "e6c384",
    Trade = "f0a45d",
    ["Trade (Local)"] = "d98b5f",
    ["Trade (Services)"] = "c97a9e",
    Services = "c97a9e",
    LFG = "5ec9b5",
    LookingForGroup = "5ec9b5",
    World = "7ab8f5",
    LocalDefense = "e06c64",
    WorldDefense = "e8524a",
    Whisper = "ff80ff",
    Local = "f0f0f0",
    Party = "aaaaff",
    Instance = "ff7f00",
    Raid = "ff7f00",
    RaidWarning = "ff4800",
    BossEmote = "ff9900",
    BGAlert = "7ec8e3",
    LootAlert = "ff4d4d",
    Roll = "ffd100",
    Guild = "40ff40",
    Officer = "40c040",
    System = "ffdf5d",
    Combat = "e87a5a",
    Say = "f0f0f0",
    Yell = "ff4c4c",
    WhisperInform = "ffb3ff",
    BNetWhisper = "52c8ff",
    BNetWhisperInform = "82d8ff",
}

---@type { key: string, label: string, path: string }[]
ns.CHAT_FONTS = {
    { key = "default",  label = "WoW Default (Friz Quadrata)", path = "Fonts\\FRIZQT__.TTF" },
    { key = "arialn",   label = "Arial Narrow",                path = "Fonts\\ARIALN.TTF" },
    { key = "morpheus", label = "Morpheus",                    path = "Fonts\\MORPHEUS.TTF" },
    { key = "skurri",   label = "Skurri",                      path = "Fonts\\SKURRI.TTF" },
}

---@type { value: "none"|"shadow"|"outline", label: string }[]
ns.CHAT_FONT_STYLES = {
    { value = "none",    label = "None" },
    { value = "shadow",  label = "Shadow" },
    { value = "outline", label = "Outline" },
}

---@type SquawkerAlertSoundOption[]
local ALERT_SOUND_OPTIONS = {
    { value = "none", label = "Off" },
    { value = "tell", label = "Whisper Ping", soundKitKey = "TELL_MESSAGE", fallbackId = 3081 },
    { value = "bnet", label = "BNet Toast", soundKitKey = "UI_BNET_TOAST", fallbackId = 18019 },
    { value = "ping", label = "Minimap Ping", soundKitKey = "MAP_PING", fallbackId = 3175 },
    { value = "invite", label = "Group Invite", soundKitKey = "IG_PLAYER_INVITE", fallbackId = 880 },
    { value = "ready", label = "Ready Check", soundKitKey = "READY_CHECK", fallbackId = 8960 },
}

---@type table<string, SquawkerAlertSoundOption>
local ALERT_SOUND_BY_KEY = {}
for i = 1, #ALERT_SOUND_OPTIONS do
    ALERT_SOUND_BY_KEY[ALERT_SOUND_OPTIONS[i].value] = ALERT_SOUND_OPTIONS[i]
end

ns.AlertSounds = {
    DEFAULT = "tell",
    OPTIONS = ALERT_SOUND_OPTIONS,
    BY_KEY = ALERT_SOUND_BY_KEY,
}

---@type table<string, SquawkerUISoundDef>
ns.UISounds = {
    open = { soundKitKey = "IG_MAINMENU_OPEN", fallbackId = 850 },
    close = { soundKitKey = "IG_MAINMENU_CLOSE", fallbackId = 851 },
    tab = { soundKitKey = "IG_CHARACTER_INFO_TAB", fallbackId = 841 },
    click = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_ON", fallbackId = 856 },
    select = { soundKitKey = "U_CHAT_SCROLL_BUTTON", fallbackId = 1115 },
    checkOn = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_ON", fallbackId = 856 },
    checkOff = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_OFF", fallbackId = 857 },
}
