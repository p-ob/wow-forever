---@type string, YapperNS
local _, ns = ...

local Theme = ns.Theme
local Util = ns.Util
local Widgets = ns.Widgets

ns.UI = ns.UI or {}
---@class YapperCopyDialog
local CopyDialog = {}
ns.UI.CopyDialog = CopyDialog

---@type Frame?
local dialogFrame
---@type FontString
local titleFS
---@type Frame
local inputWrap
---@type EditBox
local editBox

local function buildDialog()
    dialogFrame = Widgets.CreateWowFrame("YapperCopyDialog", UIParent, Theme.BORDER_GOLD)
    dialogFrame:SetSize(360, 96)
    dialogFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    dialogFrame:SetFrameStrata("DIALOG")
    dialogFrame:SetMovable(true)
    dialogFrame:SetClampedToScreen(true)
    dialogFrame:EnableMouse(true)

    local header = Widgets.CreateHeaderBar(dialogFrame, 24)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() dialogFrame:StartMoving() end)
    header:SetScript("OnDragStop", function() dialogFrame:StopMovingOrSizing() end)

    titleFS = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("LEFT", header, "LEFT", 8, 0)
    titleFS:SetText("Copy Link (Ctrl+C)")
    titleFS:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(header, function()
        CopyDialog.Hide()
    end)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -3, 0)

    inputWrap = CreateFrame("Frame", nil, dialogFrame)
    inputWrap:SetPoint("TOPLEFT", dialogFrame, "TOPLEFT", 12, -36)
    inputWrap:SetPoint("TOPRIGHT", dialogFrame, "TOPRIGHT", -12, -36)
    inputWrap:SetHeight(24)
    Widgets.StylePanel(inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    editBox = CreateFrame("EditBox", nil, inputWrap)
    editBox:SetPoint("TOPLEFT", inputWrap, "TOPLEFT", 6, -4)
    editBox:SetPoint("BOTTOMRIGHT", inputWrap, "BOTTOMRIGHT", -6, 4)
    editBox:SetFontObject("GameFontHighlightSmall")
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEscapePressed", function()
        CopyDialog.Hide()
    end)
    editBox:SetScript("OnEnterPressed", function()
        CopyDialog.Hide()
    end)
    editBox:SetScript("OnKeyDown", function(_, key)
        if (key == "C" or key == "c") and ((IsControlKeyDown and IsControlKeyDown()) or (IsMetaKeyDown and IsMetaKeyDown())) then
            if C_Timer and C_Timer.After then
                C_Timer.After(0, CopyDialog.Hide)
            else
                CopyDialog.Hide()
            end
        end
    end)

    local hint = dialogFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOMLEFT", dialogFrame, "BOTTOMLEFT", 12, 10)
    hint:SetText("Press Ctrl+C to copy (closes automatically)")

    dialogFrame:Hide()
    Widgets.RegisterEscClosable("YapperCopyDialog")
end

---@param text string
---@param heading? string
function CopyDialog.Show(text, heading)
    if not dialogFrame then
        buildDialog()
    end
    if not dialogFrame or not titleFS or not editBox then
        return
    end
    local str = tostring(text or "")
    local _, newlineCount = str:gsub("\n", "")
    local isMultiLine = newlineCount > 0
    if editBox.SetMultiLine then
        editBox:SetMultiLine(isMultiLine)
    end
    if isMultiLine then
        local lines = math.min(12, newlineCount + 1)
        local wrapH = math.max(44, lines * 14 + 10)
        inputWrap:SetHeight(wrapH)
        dialogFrame:SetSize(420, wrapH + 72)
    else
        inputWrap:SetHeight(24)
        dialogFrame:SetSize(360, 96)
    end
    titleFS:SetText(heading or "Copy Link (Ctrl+C)")
    local wasShown = dialogFrame:IsShown()
    dialogFrame:Show()
    if not wasShown then
        Util.PlayUISound("open")
    end
    editBox:SetText(str)
    editBox:SetFocus()
    editBox:HighlightText()
end

function CopyDialog.Hide()
    if dialogFrame then
        local wasShown = dialogFrame:IsShown()
        editBox:ClearFocus()
        dialogFrame:Hide()
        if wasShown then
            Util.PlayUISound("close")
        end
    end
end
