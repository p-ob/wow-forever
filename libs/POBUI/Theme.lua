-- Shared P-OB UI Theme palette, textures, and UI sound definitions.
-- Uses a LibStub-style version guard so the newest embedded copy wins when
-- multiple P-OB addons are installed side-by-side.

local THEME_VERSION = 1

---@type POBUILib
local lib = _G["POBUI"]
if type(lib) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    lib = {}
    _G["POBUI"] = lib
end
if (lib._themeVersion or 0) >= THEME_VERSION then
    return
end
lib._themeVersion = THEME_VERSION

local theme = lib.Theme
if type(theme) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    theme = {}
    lib.Theme = theme
end

local DEFAULTS = {
    PANEL_BG = { 0.18, 0.16, 0.14, 0.95 },
    PANEL_VEIL = { 0.04, 0.03, 0.02, 0.58 },
    HEADER_BG = { 0.15, 0.12, 0.09, 0.96 },
    HEADER_MARBLE = { 0.24, 0.19, 0.14, 0.95 },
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
    TEXT_GOLD = { 1.00, 0.82, 0.00 },
    TEXT_PARCHMENT = { 0.92, 0.86, 0.72 },
    TEXT_MUTED = { 0.68, 0.62, 0.50 },
    STATUSBAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar",
    PANEL_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Rock",
    PANEL_EDGE_TEXTURE = "Interface\\Tooltips\\UI-Tooltip-Border",
    HEADER_BG_TEXTURE = "Interface\\FrameGeneral\\UI-Background-Marble",
    SEARCH_ICON_TEXTURE = "Interface\\Common\\UI-Searchbox-Icon",
    CHEVRON_TEXTURE = "Interface\\ChatFrame\\ChatFrameExpandArrow",
    CLEAR_ICON_TEXTURE = "Interface\\Buttons\\UI-StopButton",
    UI_SOUNDS = {
        open = { soundKitKey = "IG_MAINMENU_OPEN", fallbackId = 850 },
        close = { soundKitKey = "IG_MAINMENU_CLOSE", fallbackId = 851 },
        tab = { soundKitKey = "IG_CHARACTER_INFO_TAB", fallbackId = 841 },
        click = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_ON", fallbackId = 856 },
        select = { soundKitKey = "U_CHAT_SCROLL_BUTTON", fallbackId = 1115 },
        checkOn = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_ON", fallbackId = 856 },
        checkOff = { soundKitKey = "IG_MAINMENU_OPTION_CHECKBOX_OFF", fallbackId = 857 },
    },
}

local function mergeInPlace(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then
            for existingKey in pairs(dst[k]) do
                if v[existingKey] == nil then
                    dst[k][existingKey] = nil
                end
            end
            mergeInPlace(dst[k], v)
        else
            dst[k] = v
        end
    end
end

mergeInPlace(theme, DEFAULTS)
