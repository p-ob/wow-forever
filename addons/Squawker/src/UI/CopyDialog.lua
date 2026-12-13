---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local SharedWidgets = _G["POBUI"].Widgets

ns.UI = ns.UI or {}
---@type SquawkerCopyDialog
local CopyDialog = SharedWidgets.CreateCopyDialog({
    name = "SquawkerCopyDialog",
    defaultTitle = "Copy Link (Ctrl+C)",
    hintText = "Press Ctrl+C to copy (closes automatically)",
    playSound = Util.PlayUISound,
})
ns.UI.CopyDialog = CopyDialog
