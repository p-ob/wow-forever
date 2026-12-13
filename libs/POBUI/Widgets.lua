-- Shared P-OB UI widget primitives.
-- Uses a LibStub-style version guard so the newest embedded copy wins when
-- multiple P-OB addons are installed side-by-side.

local WIDGETS_VERSION = 1

---@type POBUILib
local lib = _G["POBUI"]
if type(lib) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    lib = {}
    _G["POBUI"] = lib
end
if (lib._widgetsVersion or 0) >= WIDGETS_VERSION then
    return
end
lib._widgetsVersion = WIDGETS_VERSION

local Theme = lib.Theme
local Widgets = lib.Widgets
if type(Widgets) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    Widgets = {}
    lib.Widgets = Widgets
end

---@param soundKey? string
---@param shouldPlayFn? fun(): boolean
function Widgets.PlaySound(soundKey, shouldPlayFn)
    if shouldPlayFn and not shouldPlayFn() then
        return
    end
    local playSound = _G["PlaySound"]
    if type(playSound) ~= "function" then
        return
    end
    local sounds = Theme and Theme.UI_SOUNDS or nil
    local def = sounds and soundKey and sounds[soundKey] or nil
    if not def then
        return
    end
    local kit = _G["SOUNDKIT"]
    local soundId = (type(kit) == "table" and def.soundKitKey and kit[def.soundKitKey]) or def.fallbackId
    if soundId then
        pcall(playSound, soundId, "Master")
    end
end

---@param onClick? fun(self: any, ...)
---@param soundKey? string|false
---@param playSoundFn? fun(key: string)
---@return fun(self: any, ...)?
local function wrapClickSound(onClick, soundKey, playSoundFn)
    if soundKey == false or not onClick then
        return onClick
    end
    local key = soundKey or "click"
    local play = playSoundFn or Widgets.PlaySound
    return function(self, ...)
        play(key)
        return onClick(self, ...)
    end
end

---@param texture Texture
---@param rgba POBUIRGBA
function Widgets.SetColor(texture, rgba)
    if texture and texture.SetColorTexture and rgba then
        texture:SetColorTexture(rgba[1], rgba[2], rgba[3], rgba[4] or 1)
    end
end

---@param frame? Region
---@param fallback number
---@return number
function Widgets.GetMeasuredWidth(frame, fallback)
    local w = frame and frame.GetWidth and frame:GetWidth() or 0
    return (type(w) == "number" and w > 0) and w or fallback
end

---@param frame? Region
---@param fallback number
---@return number
function Widgets.GetMeasuredHeight(frame, fallback)
    local h = frame and frame.GetHeight and frame:GetHeight() or 0
    return (type(h) == "number" and h > 0) and h or fallback
end

---@param obj FontString|EditBox?
---@param size number
function Widgets.SetFontSize(obj, size)
    if not obj or not obj.GetFont then
        return
    end
    local path, curSize, flags = obj:GetFont()
    if path and (type(curSize) ~= "number" or math.abs(curSize - size) >= 0.01) then
        obj:SetFont(path, size, flags or "")
    end
end

local CHEVRON_ROTATIONS = {
    right = 0,
    down = -math.pi * 0.5,
    left = math.pi,
    up = math.pi * 0.5,
}

---@param texture Texture
---@param direction "right"|"down"|"left"|"up"
function Widgets.SetChevronDirection(texture, direction)
    if not texture then
        return
    end
    (texture --[[@as table]])._chevronDir = direction
    if texture.SetRotation then
        texture:SetRotation(CHEVRON_ROTATIONS[direction] or 0)
    end
end

---@param parent Frame
---@param size? number
---@param direction? "right"|"down"|"left"|"up"
---@return Texture
function Widgets.CreateChevronTexture(parent, size, direction)
    local sz = size or 10
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(sz, sz)
    tex:SetTexture(Theme.CHEVRON_TEXTURE)
    Widgets.SetChevronDirection(tex, direction or "down")
    return tex
end

---@param parent Frame
---@param size? number
---@return Texture
function Widgets.CreateClearIconTexture(parent, size)
    local sz = size or 11
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetSize(sz, sz)
    tex:SetTexture(Theme.CLEAR_ICON_TEXTURE)
    return tex
end

---@param btn POBUIStyledButton
---@return Texture chevron
function Widgets.AttachDropdownChevron(btn)
    local chevron = Widgets.CreateChevronTexture(btn, 9, "down")
    chevron:SetPoint("RIGHT", btn, "RIGHT", -7, -1)
    if chevron.SetVertexColor then
        chevron:SetVertexColor(1.0, 0.84, 0.24, 0.95)
    end
    if btn._label then
        btn._label:ClearAllPoints()
        btn._label:SetPoint("LEFT", btn, "LEFT", 10, 0)
        btn._label:SetPoint("RIGHT", chevron, "LEFT", -4, 0)
        btn._label:SetJustifyH("LEFT")
        if btn._label.SetWordWrap then
            btn._label:SetWordWrap(false)
        end
    end
    btn._chevron = chevron
    return chevron
end

---@param frameName string
function Widgets.RegisterEscClosable(frameName)
    local special = _G["UISpecialFrames"]
    if type(special) ~= "table" or type(frameName) ~= "string" or frameName == "" then
        return
    end
    for i = 1, #special do
        if special[i] == frameName then
            return
        end
    end
    table.insert(special, frameName)
end

---@param frame? Frame
---@param savePosition? fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number)
function Widgets.AnchorToTopLeft(frame, savePosition)
    if not frame or not UIParent then
        return
    end
    local left = frame:GetLeft()
    local top = frame:GetTop()
    local uiTop = UIParent:GetTop()
    if left and top and uiTop then
        local offsetX = math.floor(left + 0.5)
        local offsetY = math.floor((top - uiTop) + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", offsetX, offsetY)
        if savePosition then
            savePosition("TOPLEFT", "TOPLEFT", offsetX, offsetY)
        end
    end
end

---@param frame? Frame
---@param savePosition? fun(point: FramePoint, relativePoint: FramePoint, x: number, y: number)
function Widgets.AnchorToBottomLeft(frame, savePosition)
    if not frame or not UIParent then
        return
    end
    local left = frame:GetLeft()
    local bottom = frame:GetBottom()
    if left and bottom then
        local offsetX = math.floor(left + 0.5)
        local offsetY = math.floor(bottom + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", offsetX, offsetY)
        if savePosition then
            savePosition("BOTTOMLEFT", "BOTTOMLEFT", offsetX, offsetY)
        end
    end
end

---@param frame Frame
---@param title string|fun(): string
---@param description string|fun(): string
---@param anchor? TooltipAnchor
function Widgets.AttachTooltip(frame, title, description, anchor)
    frame:HookScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local heading = (type(title) == "function") and title() or (title --[[@as string?]])
        local body = (type(description) == "function") and description() or (description --[[@as string?]])
        if not heading or heading == "" then
            return
        end
        GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
        GameTooltip:AddLine(heading, Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        if body and body ~= "" then
            GameTooltip:AddLine(body, Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3], true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

---@param frame Frame
---@param color? POBUIRGBA
---@return Texture[]
function Widgets.AddBorder(frame, color)
    local c = color or Theme.BORDER

    local top = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(top, c)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(1)

    local bottom = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(bottom, c)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)

    local left = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(left, c)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -1)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 1)
    left:SetWidth(1)

    local right = frame:CreateTexture(nil, "BORDER")
    Widgets.SetColor(right, c)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 1)
    right:SetWidth(1)

    return { top, bottom, left, right }
end

---@param frame Frame
---@param bgColor? POBUIRGBA
---@param borderColor? POBUIRGBA
---@return Texture
function Widgets.StylePanel(frame, bgColor, borderColor)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    Widgets.SetColor(bg, bgColor or Theme.CONTROL_BG)
    ---@cast frame POBUIStyledFrame
    frame._bg = bg
    frame._borders = Widgets.AddBorder(frame, borderColor or Theme.BORDER_SUBTLE)
    return bg
end

---@param frame Frame
---@param color POBUIRGBA
function Widgets.SetBorderColor(frame, color)
    ---@cast frame POBUIStyledFrame
    local borders = frame and frame._borders or nil
    if type(borders) ~= "table" or not color then
        return
    end
    for i = 1, #borders do
        Widgets.SetColor(borders[i], color)
    end
end

---@param name? string
---@param parent Frame
---@param borderColor? POBUIRGBA
---@return Frame
function Widgets.CreateWowFrame(name, parent, borderColor)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local frame = CreateFrame("Frame", name, parent, template)

    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = Theme.PANEL_BG_TEXTURE,
            edgeFile = Theme.PANEL_EDGE_TEXTURE,
            tile = true,
            tileSize = 128,
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        local bg = Theme.PANEL_BG
        local bc = borderColor or Theme.BORDER
        frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
        frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])

        -- Subtle warm dark veil so stone texture stays crisp behind text
        local veil = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        veil:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
        veil:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
        Widgets.SetColor(veil, Theme.PANEL_VEIL)
    else
        Widgets.StylePanel(frame --[[@as Frame]], Theme.PANEL_BG, borderColor or Theme.BORDER)
    end

    return frame --[[@as Frame]]
end

---@param parent Frame
---@param height number
---@return Frame
function Widgets.CreateHeaderBar(parent, height)
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -4)
    header:SetHeight(height)

    local bg = header:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(header)
    bg:SetTexture(Theme.HEADER_BG_TEXTURE, "REPEAT", "REPEAT")
    if bg.SetHorizTile then
        bg:SetHorizTile(true)
    end
    if bg.SetVertTile then
        bg:SetVertTile(true)
    end
    if bg.SetVertexColor then
        local m = Theme.HEADER_MARBLE
        bg:SetVertexColor(m[1], m[2], m[3], m[4])
    end

    local tint = header:CreateTexture(nil, "BACKGROUND", nil, 1)
    tint:SetAllPoints(header)
    Widgets.SetColor(tint, Theme.HEADER_BG)

    local sep = header:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    sep:SetHeight(1)
    Widgets.SetColor(sep, Theme.BORDER)

    return header
end

---@param parent Frame
---@param symbol string
---@param hoverColor? POBUIRGBA
---@param onClick? fun(self: POBUIStyledButton, button?: string)
---@param soundKey? string|false
---@param playSoundFn? fun(key: string)
---@return POBUIStyledButton
function Widgets.CreateTitleButton(parent, symbol, hoverColor, onClick, soundKey, playSoundFn)
    local btn = CreateFrame("Button", nil, parent) --[[@as POBUIStyledButton]]
    btn:SetSize(20, 20)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
    btn._bg = bg
    Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    label:SetText(symbol)
    label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    btn._label = label

    local hColor = hoverColor or Theme.CONTROL_HOVER
    btn:SetScript("OnEnter", function()
        Widgets.SetColor(bg, hColor)
        label:SetTextColor(1, 0.92, 0.60)
    end)
    btn:SetScript("OnLeave", function()
        bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
        label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    end)
    if onClick then
        btn:SetScript("OnClick", wrapClickSound(onClick, soundKey, playSoundFn))
    end
    return btn
end

---@param parent Frame
---@param onClick fun()
---@param soundKey? string|false
---@param playSoundFn? fun(key: string)
---@return POBUIStyledButton
function Widgets.CreateCloseButton(parent, onClick, soundKey, playSoundFn)
    ---@type string|false
    local key = false
    if soundKey ~= nil then
        key = soundKey
    end
    return Widgets.CreateTitleButton(parent, "x", Theme.CLOSE_HOVER, onClick, key, playSoundFn)
end

---@param parent Frame
---@param texturePath string
---@param hoverColor? POBUIRGBA
---@param onClick? fun(self: POBUIStyledButton, button?: string)
---@param soundKey? string|false
---@param playSoundFn? fun(key: string)
---@return POBUIStyledButton
function Widgets.CreateTitleIconButton(parent, texturePath, hoverColor, onClick, soundKey, playSoundFn)
    local btn = CreateFrame("Button", nil, parent) --[[@as POBUIStyledButton]]
    btn:SetSize(20, 20)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
    btn._bg = bg
    Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

    local icon = btn:CreateTexture(nil, "OVERLAY")
    icon:SetSize(13, 13)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexture(texturePath)
    icon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
    btn._icon = icon

    local hColor = hoverColor or Theme.CONTROL_HOVER
    btn:SetScript("OnEnter", function()
        Widgets.SetColor(bg, hColor)
        icon:SetVertexColor(1.0, 0.92, 0.60, 1.0)
    end)
    btn:SetScript("OnLeave", function()
        bg:SetColorTexture(0.10, 0.08, 0.06, 0.65)
        icon:SetVertexColor(0.86, 0.80, 0.66, 0.95)
    end)
    if onClick then
        btn:SetScript("OnClick", wrapClickSound(onClick, soundKey, playSoundFn))
    end
    return btn
end

---Creates a draggable marble window header with optional addon icon, gold title, summary text, and close button.
---@param parent Frame
---@param opts? POBUIWindowHeaderOpts
---@return POBUIWindowHeader
function Widgets.CreateWindowHeader(parent, opts)
    opts = opts or {}
    local header = Widgets.CreateHeaderBar(parent, opts.height or 28) --[[@as POBUIWindowHeader]]

    local dragTarget = opts.movableTarget or parent
    header:EnableMouse(true)
    if header.RegisterForDrag then
        header:RegisterForDrag("LeftButton")
    end
    header:SetScript("OnDragStart", function()
        if opts.onDragStart then
            opts.onDragStart()
        end
        if dragTarget and dragTarget.StartMoving then
            dragTarget:StartMoving()
        end
    end)
    header:SetScript("OnDragStop", function()
        if dragTarget and dragTarget.StopMovingOrSizing then
            dragTarget:StopMovingOrSizing()
        end
        if opts.onDragStop then
            opts.onDragStop()
        end
    end)

    local titleAnchor = header --[[@as Region]]
    local titleAnchorPt = "LEFT"
    local titleOffsetX = 8

    if opts.icon then
        local iconSz = opts.iconSize or 18
        local icon = header:CreateTexture(nil, "ARTWORK")
        icon:SetSize(iconSz, iconSz)
        icon:SetPoint("LEFT", header, "LEFT", 8, 0)
        icon:SetTexture(opts.icon)
        header._icon = icon
        titleAnchor = icon
        titleAnchorPt = "RIGHT"
        titleOffsetX = 6
    end

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", titleAnchor, titleAnchorPt, titleOffsetX, 0)
    if opts.title then
        title:SetText(opts.title)
    end
    title:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    header._title = title

    if opts.summary then
        local summary = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        summary:SetPoint("LEFT", title, "RIGHT", 10, 0)
        summary:SetTextColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3])
        header._summary = summary
    end

    if opts.onClose then
        local closeBtn = Widgets.CreateCloseButton(header, opts.onClose, opts.closeSound, opts.playSound)
        closeBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
        header._closeBtn = closeBtn
    end

    return header
end

---@param parent Frame
---@param label string
---@param width number
---@param height? number
---@param onClick? fun(self: POBUIStyledButton, button?: string)
---@param opts? { sound?: string|false, playSound?: fun(key: string), bgColor?: POBUIRGBA, hoverColor?: POBUIRGBA, borderColor?: POBUIRGBA }
---@return POBUIStyledButton
function Widgets.CreateStyledButton(parent, label, width, height, onClick, opts)
    opts = opts or {}
    local btn = CreateFrame("Button", nil, parent) --[[@as POBUIStyledButton]]
    btn:SetSize(width, height or 22)

    local normalBg = opts.bgColor or Theme.CONTROL_BG
    local hoverBg = opts.hoverColor or Theme.CONTROL_HOVER
    Widgets.StylePanel(btn, normalBg, opts.borderColor or Theme.BORDER_SUBTLE)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label or "")
    fs:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    btn._label = fs

    btn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, hoverBg)
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, normalBg)
    end)
    if onClick then
        local soundKey = opts.sound
        if soundKey == nil then
            soundKey = false
        end
        btn:SetScript("OnClick", wrapClickSound(onClick, soundKey, opts.playSound))
    end
    return btn
end

---@param parent Frame
---@param width number
---@param onClick? fun(self: POBUIStyledButton, button?: string)
---@param opts? { height?: number, label?: string, sound?: string|false, playSound?: fun(key: string) }
---@return POBUIStyledButton
function Widgets.CreateDropdownButton(parent, width, onClick, opts)
    opts = opts or {}
    local btn = Widgets.CreateStyledButton(parent, opts.label or "", width, opts.height or 22, onClick, opts)
    Widgets.AttachDropdownChevron(btn)
    return btn
end

---@param parent Frame
---@param text string
---@param onClick? fun(self: POBUIStyledButton, button?: string)
---@param soundKey? string|false
---@param playSoundFn? fun(key: string)
---@return POBUIStyledButton
function Widgets.CreateActionButton(parent, text, onClick, soundKey, playSoundFn)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") --[[@as POBUIStyledButton]]
    btn:SetNormalFontObject("GameFontNormalSmall")
    btn:SetHighlightFontObject("GameFontHighlightSmall")
    btn:SetDisabledFontObject("GameFontDisableSmall")
    if btn.SetMotionScriptsWhileDisabled then
        btn:SetMotionScriptsWhileDisabled(true)
    end
    btn:SetText(text)
    btn._label = btn:GetFontString()
    if onClick then
        btn:SetScript("OnClick", wrapClickSound(onClick, soundKey, playSoundFn))
    end
    return btn
end

---@param btn? POBUIStyledButton
---@param enabled boolean
function Widgets.SetActionButtonEnabled(btn, enabled)
    if not btn then
        return
    end
    if enabled then
        if btn.Enable then
            btn:Enable()
        end
        btn:SetAlpha(1.0)
    else
        if btn.Disable then
            btn:Disable()
        end
        btn:SetAlpha(0.50)
    end
end

---@param btn? POBUITabButton|POBUIStyledButton
---@param active boolean
---@param labelText? string
function Widgets.SetTabActive(btn, active, labelText)
    if not btn then
        return
    end
    btn._isActive = active and true or false
    if btn._bg then
        Widgets.SetColor(btn._bg, btn._isActive and Theme.TAB_ACTIVE or Theme.TAB_IDLE)
    end
    if btn._accent then
        btn._accent:SetShown(btn._isActive)
    end
    if btn._label then
        if labelText ~= nil then
            btn._label:SetText(labelText)
        end
        if btn._isActive then
            btn._label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
        else
            btn._label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
        end
    end
end

---@param parent Frame
---@param labelText string
---@param onClick fun(self: POBUITabButton)
---@param opts? { width?: number, height?: number, fontObject?: string, sound?: string|false, playSound?: fun(key: string) }
---@return POBUITabButton
function Widgets.CreateTabButton(parent, labelText, onClick, opts)
    opts = opts or {}
    local btn = CreateFrame("Button", nil, parent) --[[@as POBUITabButton]]
    if opts.width and opts.height then
        btn:SetSize(opts.width, opts.height)
    elseif opts.height then
        btn:SetHeight(opts.height)
    elseif opts.width then
        btn:SetWidth(opts.width)
    end

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    Widgets.SetColor(bg, Theme.TAB_IDLE)
    btn._bg = bg
    Widgets.AddBorder(btn, Theme.BORDER_SUBTLE)

    local accent = btn:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    accent:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    accent:SetHeight(2)
    Widgets.SetColor(accent, Theme.ACCENT)
    accent:Hide()
    btn._accent = accent

    local label = btn:CreateFontString(nil, "OVERLAY", opts.fontObject or "GameFontHighlightSmall")
    label:SetPoint("LEFT", btn, "LEFT", 2, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
    label:SetJustifyH("CENTER")
    if label.SetWordWrap then
        label:SetWordWrap(false)
    end
    label:SetText(labelText or "")
    label:SetTextColor(Theme.TEXT_PARCHMENT[1], Theme.TEXT_PARCHMENT[2], Theme.TEXT_PARCHMENT[3])
    btn._label = label
    btn._isActive = false

    btn:SetScript("OnEnter", function(self)
        if not self._isActive then
            Widgets.SetColor(self._bg, Theme.TAB_HOVER)
            self._label:SetTextColor(0.95, 0.94, 0.88)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetTabActive(self, self._isActive)
    end)
    ---@type string|false
    local tabSound = "tab"
    if opts.sound ~= nil then
        tabSound = opts.sound
    end
    btn:SetScript("OnClick", wrapClickSound(onClick, tabSound, opts.playSound))

    return btn
end

---@param parent Frame
---@param opts? { placeholder?: string, maxLetters?: integer, onEnter?: fun(text: string, editBox: EditBox), onEscape?: fun(editBox: EditBox), onChanged?: fun(text: string, userInput?: boolean), onBlur?: fun(text: string, editBox: EditBox), registerFocusGuard?: fun(editBox: EditBox) }
---@return POBUITextInput wrapper
function Widgets.CreateTextInput(parent, opts)
    opts = opts or {}
    local wrap = CreateFrame("Frame", nil, parent) --[[@as POBUITextInput]]
    Widgets.StylePanel(wrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local editBox = CreateFrame("EditBox", nil, wrap)
    editBox:SetPoint("TOPLEFT", wrap, "TOPLEFT", 8, -2)
    editBox:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", -8, 2)
    if editBox.SetFontObject then
        editBox:SetFontObject("GameFontHighlightSmall")
    end
    if editBox.SetAutoFocus then
        editBox:SetAutoFocus(false)
    end
    if opts.maxLetters and editBox.SetMaxLetters then
        editBox:SetMaxLetters(opts.maxLetters)
    end

    local placeholderFS = wrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholderFS:SetPoint("LEFT", wrap, "LEFT", 8, 0)
    placeholderFS:SetPoint("RIGHT", wrap, "RIGHT", -8, 0)
    placeholderFS:SetJustifyH("LEFT")
    if placeholderFS.SetWordWrap then
        placeholderFS:SetWordWrap(false)
    end
    placeholderFS:SetText(opts.placeholder or "")

    editBox:SetScript("OnTextChanged", function(self, userInput)
        local txt = self:GetText() or ""
        placeholderFS:SetShown(txt == "")
        if opts.onChanged then
            opts.onChanged(txt, userInput)
        end
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        if opts.onEscape then
            opts.onEscape(self)
        elseif self.ClearFocus then
            self:ClearFocus()
        end
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        if opts.onEnter then
            opts.onEnter(self:GetText() or "", self)
        elseif self.ClearFocus then
            self:ClearFocus()
        end
    end)
    if opts.onBlur then
        editBox:SetScript("OnEditFocusLost", function(self)
            opts.onBlur(self:GetText() or "", self)
        end)
    end
    if opts.registerFocusGuard then
        opts.registerFocusGuard(editBox)
    end

    wrap.editBox = editBox
    wrap.placeholder = placeholderFS
    function wrap:GetText()
        return editBox:GetText() or ""
    end
    function wrap:SetText(text)
        editBox:SetText(tostring(text or ""))
        placeholderFS:SetShown((editBox:GetText() or "") == "")
    end
    function wrap:SetFocus()
        editBox:SetFocus()
    end
    function wrap:ClearFocus()
        editBox:ClearFocus()
    end
    function wrap:HasFocus()
        return editBox:HasFocus()
    end
    function wrap:SetEnabled(enabled)
        if editBox.SetEnabled then
            editBox:SetEnabled(enabled)
        end
        wrap:SetAlpha(enabled and 1.0 or 0.55)
    end
    function wrap:HighlightText()
        editBox:HighlightText()
    end

    return wrap
end

---@param parent Frame
---@param placeholder string
---@param onChanged fun(text: string)
---@param debounceSeconds? number
---@param opts? { registerFocusGuard?: fun(editBox: EditBox) }
---@return POBUISearchBox
function Widgets.CreateSearchBox(parent, placeholder, onChanged, debounceSeconds, opts)
    opts = opts or {}
    local box = CreateFrame("Frame", nil, parent) --[[@as POBUISearchBox]]
    Widgets.StylePanel(box, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

    local searchIcon = box:CreateTexture(nil, "ARTWORK")
    searchIcon:SetSize(11, 11)
    searchIcon:SetPoint("LEFT", box, "LEFT", 6, 0)
    searchIcon:SetTexture(Theme.SEARCH_ICON_TEXTURE)
    if searchIcon.SetVertexColor then
        searchIcon:SetVertexColor(0.75, 0.66, 0.46, 0.85)
    end

    local clearBtn = CreateFrame("Button", nil, box)
    clearBtn:SetSize(18, 18)
    clearBtn:SetPoint("RIGHT", box, "RIGHT", -2, 0)
    clearBtn:Hide()

    local clearIcon = Widgets.CreateClearIconTexture(clearBtn, 11)
    clearIcon:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    if clearIcon.SetVertexColor then
        clearIcon:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.90)
    end

    clearBtn:SetScript("OnEnter", function()
        if clearIcon.SetVertexColor then
            clearIcon:SetVertexColor(1, 0.85, 0.30, 1.0)
        end
    end)
    clearBtn:SetScript("OnLeave", function()
        if clearIcon.SetVertexColor then
            clearIcon:SetVertexColor(Theme.TEXT_MUTED[1], Theme.TEXT_MUTED[2], Theme.TEXT_MUTED[3], 0.90)
        end
    end)

    local editBox = CreateFrame("EditBox", nil, box)
    editBox:SetPoint("TOPLEFT", box, "TOPLEFT", 21, -2)
    editBox:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -22, 2)
    if editBox.SetFontObject then
        editBox:SetFontObject("GameFontHighlightSmall")
    end
    if editBox.SetAutoFocus then
        editBox:SetAutoFocus(false)
    end
    if editBox.SetMaxLetters then
        editBox:SetMaxLetters(128)
    end

    local placeholderFS = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholderFS:SetPoint("LEFT", editBox, "LEFT", 0, 0)
    placeholderFS:SetPoint("RIGHT", box, "RIGHT", -6, 0)
    placeholderFS:SetJustifyH("LEFT")
    if placeholderFS.SetWordWrap then
        placeholderFS:SetWordWrap(false)
    end
    placeholderFS:SetText(placeholder)
    placeholderFS:SetTextColor(0.56, 0.50, 0.40)

    local function syncVisuals(text)
        local hasText = (text ~= nil and text ~= "")
        if placeholderFS.SetShown then
            placeholderFS:SetShown(not hasText)
        elseif hasText then
            placeholderFS:Hide()
        else
            placeholderFS:Show()
        end
        if clearBtn.SetShown then
            clearBtn:SetShown(hasText or (box._alwaysShowClear == true))
        elseif hasText or (box._alwaysShowClear == true) then
            clearBtn:Show()
        else
            clearBtn:Hide()
        end
    end

    local delay = (debounceSeconds == nil) and 0.12 or debounceSeconds
    local changeToken = 0
    local lastDelivered = ""

    local function emitChanged(text, immediate)
        changeToken = changeToken + 1
        if immediate or delay <= 0 or text == "" or not (C_Timer and C_Timer.After) then
            if text ~= lastDelivered then
                lastDelivered = text
                onChanged(text)
            end
            return
        end
        local token = changeToken
        C_Timer.After(delay, function()
            if token ~= changeToken then
                return
            end
            if text ~= lastDelivered then
                lastDelivered = text
                onChanged(text)
            end
        end)
    end

    editBox:SetScript("OnTextChanged", function(self)
        local text = (self.GetText and self:GetText()) or ""
        syncVisuals(text)
        emitChanged(text, false)
    end)
    editBox:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then
            self:ClearFocus()
        end
    end)
    if opts.registerFocusGuard then
        opts.registerFocusGuard(editBox)
    end
    editBox:SetScript("OnEnterPressed", function(self)
        emitChanged((self.GetText and self:GetText()) or "", true)
        if self.ClearFocus then
            self:ClearFocus()
        end
    end)
    editBox:SetScript("OnEditFocusGained", function()
        Widgets.SetBorderColor(box, Theme.BORDER_GOLD)
        if searchIcon.SetVertexColor then
            searchIcon:SetVertexColor(1.0, 0.82, 0.0, 1.0)
        end
    end)
    editBox:SetScript("OnEditFocusLost", function()
        Widgets.SetBorderColor(box, Theme.BORDER_SUBTLE)
        if searchIcon.SetVertexColor then
            searchIcon:SetVertexColor(0.75, 0.66, 0.46, 0.85)
        end
    end)

    clearBtn:SetScript("OnClick", function()
        if editBox.SetText then
            editBox:SetText("")
        end
        if editBox.ClearFocus then
            editBox:ClearFocus()
        end
    end)

    box.editBox = editBox
    box.placeholder = placeholderFS
    box.clearBtn = clearBtn

    function box:SetPlaceholder(text)
        placeholderFS:SetText(text)
    end

    function box:Clear()
        if editBox.SetText then
            editBox:SetText("")
        end
        if editBox.ClearFocus then
            editBox:ClearFocus()
        end
    end

    function box:GetText()
        return (editBox.GetText and editBox:GetText()) or ""
    end

    return box
end

---@param targetFrame Frame
---@param onResizeStart? fun()
---@param onResizeStop? fun()
---@param tooltipBody? string
---@return Button
function Widgets.CreateResizeHandle(targetFrame, onResizeStart, onResizeStop, tooltipBody)
    local handle = CreateFrame("Button", nil, targetFrame)
    handle:SetSize(14, 14)
    handle:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", -3, 3)
    handle:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    handle:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    handle:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    handle:SetFrameLevel((targetFrame:GetFrameLevel() or 1) + 5)

    handle:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            if onResizeStart then
                onResizeStart()
            end
            targetFrame:StartSizing("BOTTOMRIGHT")
        end
    end)
    handle:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then
            targetFrame:StopMovingOrSizing()
            if onResizeStop then
                onResizeStop()
            end
        end
    end)

    Widgets.AttachTooltip(handle, "Resize", tooltipBody or "Drag to resize.")
    return handle
end

---@param targetFrame Frame
---@param onResizeStart? fun()
---@param onResizeStop? fun()
---@return { handles: table<string, Button>, SetShown: fun(self: table, shown: boolean), Hide: fun(self: table), Show: fun(self: table) }
function Widgets.CreateResizeEdges(targetFrame, onResizeStart, onResizeStop)
    local EDGE_THICKNESS = 6
    local CORNER_SIZE = 10
    local level = (targetFrame:GetFrameLevel() or 1) + 4
    local hoverColor = { Theme.BORDER_GOLD[1], Theme.BORDER_GOLD[2], Theme.BORDER_GOLD[3], 0.55 }
    local idleColor = { 0, 0, 0, 0 }

    ---@type table<string, Button>
    local handles = {}
    ---@type table<string, Texture>
    local highlights = {}

    ---@param point FramePoint
    ---@param setupFn fun(btn: Button, hl: Texture)
    local function makeEdge(point, setupFn)
        local btn = CreateFrame("Button", nil, targetFrame)
        btn:SetFrameLevel(level)
        btn:EnableMouse(true)

        local hl = btn:CreateTexture(nil, "OVERLAY")
        Widgets.SetColor(hl, idleColor)
        highlights[point] = hl
        setupFn(btn, hl)

        btn:SetScript("OnEnter", function(self)
            if not self:IsShown() then
                return
            end
            Widgets.SetColor(hl, hoverColor)
        end)
        btn:SetScript("OnLeave", function()
            Widgets.SetColor(hl, idleColor)
        end)
        btn:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" and self:IsShown() then
                if onResizeStart then
                    onResizeStart()
                end
                targetFrame:StartSizing(point)
            end
        end)
        btn:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then
                targetFrame:StopMovingOrSizing()
                Widgets.SetColor(hl, idleColor)
                if onResizeStop then
                    onResizeStop()
                end
            end
        end)

        handles[point] = btn
    end

    makeEdge("TOP", function(btn, hl)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", CORNER_SIZE, 2)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", -CORNER_SIZE, 2)
        btn:SetHeight(EDGE_THICKNESS)
        hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, -2)
        hl:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, -2)
        hl:SetHeight(2)
    end)
    makeEdge("BOTTOM", function(btn, hl)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", CORNER_SIZE, -2)
        btn:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", -16, -2)
        btn:SetHeight(EDGE_THICKNESS)
        hl:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 2)
        hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 2)
        hl:SetHeight(2)
    end)
    makeEdge("LEFT", function(btn, hl)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", -2, -CORNER_SIZE)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", -2, CORNER_SIZE)
        btn:SetWidth(EDGE_THICKNESS)
        hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, 0)
        hl:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 0)
        hl:SetWidth(2)
    end)
    makeEdge("RIGHT", function(btn, hl)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", 2, -CORNER_SIZE)
        btn:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", 2, 16)
        btn:SetWidth(EDGE_THICKNESS)
        hl:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -2, 0)
        hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 0)
        hl:SetWidth(2)
    end)
    makeEdge("TOPLEFT", function(btn, hl)
        btn:SetSize(CORNER_SIZE, CORNER_SIZE)
        btn:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", -2, 2)
        hl:SetAllPoints(btn)
    end)
    makeEdge("TOPRIGHT", function(btn, hl)
        btn:SetSize(8, 8)
        btn:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", 2, 2)
        hl:SetAllPoints(btn)
    end)
    makeEdge("BOTTOMLEFT", function(btn, hl)
        btn:SetSize(CORNER_SIZE, CORNER_SIZE)
        btn:SetPoint("BOTTOMLEFT", targetFrame, "BOTTOMLEFT", -2, -2)
        hl:SetAllPoints(btn)
    end)

    local group = { handles = handles }
    function group:SetShown(shown)
        for point, btn in pairs(handles) do
            if not shown and highlights[point] then
                Widgets.SetColor(highlights[point], idleColor)
            end
            btn:SetShown(shown)
        end
    end
    function group:Hide()
        self:SetShown(false)
    end
    function group:Show()
        self:SetShown(true)
    end
    return group
end

---@param parent Frame
---@param width? number
---@param onScroll? fun(ratio: number)
---@return POBUIScrollbarTrack
function Widgets.CreateScrollbar(parent, width, onScroll)
    local barWidth = width or 6
    local track = CreateFrame("Frame", nil, parent) --[[@as POBUIScrollbarTrack]]
    track:SetWidth(barWidth)
    track:EnableMouse(true)
    if track.SetHitRectInsets then
        track:SetHitRectInsets(-4, -2, 0, 0)
    end

    local trackBg = track:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints(track)
    Widgets.SetColor(trackBg, Theme.SCROLL_TRACK)

    local thumb = track:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(barWidth)
    Widgets.SetColor(thumb, Theme.SCROLL_THUMB)

    track._thumb = thumb
    track._onScroll = onScroll
    track._dragging = false
    track._dragOffset = 0
    track._lastRatio = nil

    local function applyDragPosition()
        if not track._onScroll then
            return
        end
        local trackTop = track:GetTop()
        local trackHeight = track:GetHeight()
        local thumbHeight = thumb:GetHeight()
        if not trackTop or not trackHeight or not thumbHeight then
            return
        end
        local travel = trackHeight - thumbHeight
        if travel <= 0 then
            if track._lastRatio ~= 0 then
                track._lastRatio = 0
                track._onScroll(0)
            end
            return
        end
        local _, cursorY = GetCursorPosition()
        local scale = track:GetEffectiveScale()
        if scale and scale > 0 then
            cursorY = cursorY / scale
        end
        local desiredThumbTop = cursorY + (track._dragOffset or 0)
        local ratio = math.max(0, math.min(1, (trackTop - desiredThumbTop) / travel))
        if track._lastRatio ~= nil and math.abs(ratio - track._lastRatio) < 1e-4 then
            return
        end
        track._lastRatio = ratio
        track._onScroll(ratio)
    end

    track:SetScript("OnEnter", function()
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
    end)
    track:SetScript("OnLeave", function()
        if not track._dragging then
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
        end
    end)
    track:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not track._onScroll then
            return
        end
        local _, cursorY = GetCursorPosition()
        local scale = track:GetEffectiveScale()
        if scale and scale > 0 then
            cursorY = cursorY / scale
        end
        local thumbTop = thumb:GetTop()
        local thumbBottom = thumb:GetBottom()
        local thumbHeight = thumb:GetHeight() or 20

        if thumbTop and thumbBottom and cursorY <= thumbTop and cursorY >= thumbBottom then
            track._dragOffset = thumbTop - cursorY
        else
            track._dragOffset = thumbHeight * 0.5
        end

        track._dragging = true
        track._lastRatio = nil
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
        applyDragPosition()
        track:SetScript("OnUpdate", applyDragPosition)
    end)
    track:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then
            return
        end
        track._dragging = false
        track:SetScript("OnUpdate", nil)
        if track:IsMouseOver() then
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB_HOVER)
        else
            Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
        end
    end)
    track:SetScript("OnHide", function()
        track._dragging = false
        track:SetScript("OnUpdate", nil)
        Widgets.SetColor(thumb, Theme.SCROLL_THUMB)
    end)

    track:Hide()
    return track
end

---@param track? POBUIScrollbarTrack
---@param visibleSpan number
---@param totalSpan number
---@param currentOffset number
function Widgets.UpdateScrollbar(track, visibleSpan, totalSpan, currentOffset)
    if not track or not track._thumb then
        return
    end
    local maxOffset = totalSpan - visibleSpan
    if maxOffset <= 0.5 then
        track:Hide()
        return
    end

    track:Show()
    local trackHeight = track:GetHeight()
    if not trackHeight or trackHeight <= 0 then
        return
    end
    local thumbHeight = math.min(trackHeight, math.max(20, math.floor(trackHeight * (visibleSpan / totalSpan))))
    local ratio = math.max(0, math.min(1, currentOffset / maxOffset))
    local yOffset = math.max(0, math.floor((trackHeight - thumbHeight) * ratio))

    track._thumb:SetHeight(thumbHeight)
    track._thumb:ClearAllPoints()
    track._thumb:SetPoint("TOP", track, "TOP", 0, -yOffset)
end

---@param parent Frame
---@param opts? POBUIScrollPaneOpts
---@return ScrollFrame scroll, Frame child, POBUIScrollbarTrack track, fun(contentHeight: number): number updateFn
function Widgets.CreateScrollPane(parent, opts)
    opts = opts or {}
    local trackW = opts.trackWidth or 6
    local wheelStep = opts.wheelStep or 36
    local currentContentH = 1

    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", opts.left or 2, opts.top or -2)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", opts.right or -(trackW + 4), opts.bottom or 2)
    if scroll.EnableMouseWheel then
        scroll:EnableMouseWheel(true)
    end

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(opts.childWidth or 200, 1)
    if scroll.SetScrollChild then
        scroll:SetScrollChild(child)
    end

    ---@type POBUIScrollbarTrack
    local track

    local function getMaxScroll()
        local viewH = scroll:GetHeight() or 1
        return math.max(0, currentContentH - viewH)
    end

    local function syncTrack()
        local viewH = scroll:GetHeight() or 1
        local cur = scroll:GetVerticalScroll() or 0
        local maxScroll = getMaxScroll()
        Widgets.UpdateScrollbar(track, viewH, math.max(viewH, currentContentH), cur)
        if opts.onScroll then
            opts.onScroll(cur, maxScroll)
        end
        return maxScroll
    end

    track = Widgets.CreateScrollbar(parent, trackW, function(ratio)
        if opts.onBeforeScroll then
            opts.onBeforeScroll()
        end
        scroll:SetVerticalScroll(ratio * getMaxScroll())
        syncTrack()
    end)
    track:SetPoint("TOPRIGHT", parent, "TOPRIGHT", opts.trackRight or -2, opts.trackTop or (opts.top or -2))
    track:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", opts.trackRight or -2, opts.trackBottom or (opts.bottom or 2))

    scroll:SetScript("OnMouseWheel", function(self, delta)
        if opts.onBeforeScroll then
            opts.onBeforeScroll()
        end
        if opts.onWheel then
            opts.onWheel()
        end
        local maxScroll = getMaxScroll()
        if maxScroll <= 0 then
            return
        end
        local nextScroll = math.max(0, math.min(maxScroll, (self:GetVerticalScroll() or 0) - (delta * wheelStep)))
        self:SetVerticalScroll(nextScroll)
        syncTrack()
    end)

    local function update(contentHeight)
        currentContentH = math.max(1, contentHeight or 1)
        return syncTrack()
    end

    return scroll, child, track, update
end

---@param scroll ScrollFrame
---@param child Frame
---@param updateFn fun(contentHeight: number): number
---@param contentHeight number
---@return number maxScroll
function Widgets.ApplyScrollHeight(scroll, child, updateFn, contentHeight)
    local h = math.max(1, contentHeight or 1)
    child:SetHeight(h)
    local maxScroll = updateFn(h)
    local cur = scroll:GetVerticalScroll() or 0
    if cur > maxScroll then
        scroll:SetVerticalScroll(maxScroll)
        updateFn(h)
    end
    return maxScroll
end

---@param parent Frame
---@param yOffset number
---@param title string
---@param insetX? number
---@param lineColor? number[]
---@return number nextY
function Widgets.CreateSectionHeader(parent, yOffset, title, insetX, lineColor)
    local pad = insetX or 14
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", pad, -yOffset)
    fs:SetText(title)
    fs:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", pad, -(yOffset + 15))
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -pad, -(yOffset + 15))
    line:SetHeight(1)
    Widgets.SetColor(line, lineColor or Theme.BORDER_SUBTLE)

    return yOffset + 22
end

---@param pool POBUIGroupHeaderFrame[]
---@param parent Frame
---@param idx integer
---@param height? number
---@return POBUIGroupHeaderFrame
function Widgets.GetOrCreateGroupHeader(pool, parent, idx, height)
    local h = pool[idx]
    if h then
        return h
    end
    h = CreateFrame("Frame", nil, parent) --[[@as POBUIGroupHeaderFrame]]
    h:SetHeight(height or 22)
    local bg = h:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(h)
    bg:SetColorTexture(0.14, 0.11, 0.08, 0.65)
    local label = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", h, "LEFT", 8, 0)
    label:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])
    h._label = label
    pool[idx] = h
    return h
end

---@param parent Frame
---@param label string
---@param isPrimary boolean
---@param onClick fun()
---@param playSoundFn? fun(key: string)
---@return POBUIStyledButton
function Widgets.CreateDialogButton(parent, label, isPrimary, onClick, playSoundFn)
    local btn = CreateFrame("Button", nil, parent) --[[@as POBUIStyledButton]]
    btn:SetHeight(28)
    local normalBg = isPrimary and Theme.TAB_ACTIVE or Theme.CONTROL_BG
    local hoverBg = isPrimary and { 0.34, 0.16, 0.10, 0.98 } or Theme.CONTROL_HOVER
    local border = isPrimary and Theme.BORDER_GOLD or Theme.BORDER
    Widgets.StylePanel(btn, normalBg, border)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(label)
    local tc = isPrimary and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT
    fs:SetTextColor(tc[1], tc[2], tc[3])
    btn._label = fs

    btn:SetScript("OnEnter", function(self)
        Widgets.SetColor(self._bg, hoverBg)
    end)
    btn:SetScript("OnLeave", function(self)
        Widgets.SetColor(self._bg, normalBg)
    end)
    local play = playSoundFn or Widgets.PlaySound
    btn:SetScript("OnClick", function()
        play("click")
        onClick()
    end)
    return btn
end

---@param opts POBUIModalDialogOpts
---@return Frame frame, Frame header, FontString titleFS
function Widgets.CreateModalDialog(opts)
    local frame = Widgets.CreateWowFrame(opts.name, UIParent, Theme.BORDER_GOLD)
    frame:SetSize(opts.width, opts.height)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, opts.yOffset or 80)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)

    local header = Widgets.CreateHeaderBar(frame, 24)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)

    local titleFS = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("LEFT", header, "LEFT", 8, 0)
    if opts.title then
        titleFS:SetText(opts.title)
    end
    titleFS:SetTextColor(Theme.TEXT_GOLD[1], Theme.TEXT_GOLD[2], Theme.TEXT_GOLD[3])

    local closeBtn = Widgets.CreateCloseButton(header, opts.onClose, false, opts.playSound)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -3, 0)

    local play = opts.playSound or Widgets.PlaySound
    frame:Hide()
    frame:SetScript("OnHide", function()
        play("close")
    end)
    Widgets.RegisterEscClosable(opts.name)
    return frame, header, titleFS
end

---@param opts? { namePrefix?: string, playSound?: fun(key: string) }
---@return POBUIContextMenuController
function Widgets.CreateContextMenuController(opts)
    opts = opts or {}
    local namePrefix = opts.namePrefix or "POBUIContextMenu"
    local play = opts.playSound or Widgets.PlaySound

    local menu = {
        catcher = nil,
        frame = nil,
        titleFS = nil,
        titleDiv = nil,
        rows = {},
        dividers = {},
    }

    ---@diagnostic disable-next-line: missing-fields
    local ctrl = {} --[[@as POBUIContextMenuController]]

    function ctrl.Hide()
        if menu.frame then
            menu.frame:Hide()
        end
        if menu.catcher then
            menu.catcher:Hide()
        end
    end

    function ctrl.IsShown(expectedTitle)
        local shown = (menu.frame and menu.frame:IsShown()) and true or false
        if not shown or expectedTitle == nil then
            return shown
        end
        return menu.titleFS ~= nil and menu.titleFS:GetText() == expectedTitle
    end

    local function ensure()
        if menu.frame then
            return
        end

        local catcher = CreateFrame("Button", namePrefix .. "Catcher", UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("TOOLTIP")
        catcher:SetFrameLevel(90)
        catcher:EnableMouse(true)
        if catcher.EnableMouseWheel then
            catcher:EnableMouseWheel(true)
        end
        catcher:RegisterForClicks("AnyDown", "AnyUp")
        catcher:SetScript("OnMouseDown", function()
            ctrl.Hide()
        end)
        catcher:SetScript("OnMouseWheel", function()
            ctrl.Hide()
        end)
        catcher:Hide()
        menu.catcher = catcher

        local frame = CreateFrame("Frame", namePrefix .. "Frame", UIParent)
        frame:SetFrameStrata("TOOLTIP")
        frame:SetFrameLevel(95)
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        if frame.EnableMouseWheel then
            frame:EnableMouseWheel(true)
        end
        frame:SetScript("OnMouseWheel", function() end)
        Widgets.StylePanel(frame, Theme.PANEL_BG, Theme.BORDER_GOLD)
        frame:Hide()
        menu.frame = frame

        local titleFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        titleFS:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -7)
        titleFS:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -7)
        titleFS:SetJustifyH("LEFT")
        if titleFS.SetWordWrap then
            titleFS:SetWordWrap(false)
        end
        menu.titleFS = titleFS

        local titleDiv = frame:CreateTexture(nil, "ARTWORK")
        titleDiv:SetHeight(1)
        Widgets.SetColor(titleDiv, Theme.BORDER)
        menu.titleDiv = titleDiv
    end

    function ctrl.Show(title, items, anchorOpts)
        if type(items) ~= "table" or #items == 0 then
            return
        end
        ensure()
        if GameTooltip then
            GameTooltip:Hide()
        end

        local frame = menu.frame
        if not frame or not menu.catcher then
            return
        end
        local yOffset = 6
        local maxWidth = 148

        if type(title) == "string" and title ~= "" then
            menu.titleFS:SetText(title)
            menu.titleFS:Show()
            local titleW = (menu.titleFS.GetUnboundedStringWidth and menu.titleFS:GetUnboundedStringWidth())
                or menu.titleFS:GetStringWidth() or 100
            maxWidth = math.max(maxWidth, math.ceil(titleW + 22))
            menu.titleDiv:ClearAllPoints()
            menu.titleDiv:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -24)
            menu.titleDiv:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -24)
            menu.titleDiv:Show()
            yOffset = 28
        else
            menu.titleFS:Hide()
            menu.titleDiv:Hide()
        end

        local rowIdx = 0
        local divIdx = 0
        for i = 1, #items do
            local item = items[i]
            if item.isDivider then
                divIdx = divIdx + 1
                local div = menu.dividers[divIdx]
                if not div then
                    div = frame:CreateTexture(nil, "ARTWORK")
                    div:SetHeight(1)
                    Widgets.SetColor(div, Theme.BORDER_SUBTLE)
                    menu.dividers[divIdx] = div
                end
                div:ClearAllPoints()
                div:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -(yOffset + 3))
                div:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -(yOffset + 3))
                div:Show()
                yOffset = yOffset + 7
            else
                rowIdx = rowIdx + 1
                local row = menu.rows[rowIdx]
                if not row then
                    row = CreateFrame("Button", nil, frame)
                    row:SetHeight(22)
                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    bg:SetColorTexture(0, 0, 0, 0)
                    row._bg = bg
                    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    label:SetPoint("LEFT", row, "LEFT", 10, 0)
                    label:SetPoint("RIGHT", row, "RIGHT", -10, 0)
                    label:SetJustifyH("LEFT")
                    if label.SetWordWrap then
                        label:SetWordWrap(false)
                    end
                    row._label = label
                    row:SetScript("OnEnter", function(self)
                        if not self._disabled then
                            Widgets.SetColor(self._bg, Theme.CONTROL_HOVER)
                        end
                    end)
                    row:SetScript("OnLeave", function(self)
                        self._bg:SetColorTexture(0, 0, 0, 0)
                    end)
                    row:SetScript("OnClick", function(self)
                        if self._disabled then
                            return
                        end
                        local cb = self._onClick
                        play("select")
                        ctrl.Hide()
                        if cb then
                            cb()
                        end
                    end)
                    menu.rows[rowIdx] = row
                end
                row._bg:SetColorTexture(0, 0, 0, 0)
                row._disabled = item.disabled and true or false
                if item.disabled then
                    row._onClick = nil
                else
                    row._onClick = item.onClick
                end
                row._label:SetText(item.label or "")
                if item.disabled then
                    row._label:SetTextColor(0.50, 0.48, 0.44, 0.85)
                else
                    local c = item.color or Theme.TEXT_PARCHMENT
                    row._label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
                end
                local labelW = (row._label.GetUnboundedStringWidth and row._label:GetUnboundedStringWidth())
                    or row._label:GetStringWidth() or 80
                maxWidth = math.max(maxWidth, math.ceil(labelW + 30))
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -yOffset)
                row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -yOffset)
                row:Show()
                yOffset = yOffset + 22
            end
        end

        for i = rowIdx + 1, #menu.rows do
            menu.rows[i]._onClick = nil
            menu.rows[i]:Hide()
        end
        for i = divIdx + 1, #menu.dividers do
            menu.dividers[i]:Hide()
        end

        frame:SetSize(maxWidth, yOffset + 5)

        frame:ClearAllPoints()
        if anchorOpts and anchorOpts.anchor then
            if anchorOpts.upward then
                local pt = anchorOpts.alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT"
                local rel = anchorOpts.alignRight and "TOPRIGHT" or "TOPLEFT"
                frame:SetPoint(pt, anchorOpts.anchor, rel, 0, 4)
            else
                local pt = anchorOpts.alignRight and "TOPRIGHT" or "TOPLEFT"
                local rel = anchorOpts.alignRight and "BOTTOMRIGHT" or "BOTTOMLEFT"
                frame:SetPoint(pt, anchorOpts.anchor, rel, 0, -4)
            end
        else
            local cx, cy = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            if scale and scale > 0 then
                cx = cx / scale
                cy = cy / scale
            end
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.floor(cx + 4), math.floor(cy - 4))
        end

        menu.catcher:Show()
        frame:Show()
    end

    function ctrl.ShowSelect(title, options, currentValue, onSelect, anchorOpts)
        ---@type POBUIContextMenuItem[]
        local items = {}
        for i = 1, #options do
            local opt = options[i]
            if opt.isDivider then
                table.insert(items, { isDivider = true })
            else
                local selected = (opt.value == currentValue)
                table.insert(items, {
                    label = (selected and "* " or "   ") .. (opt.label or ""),
                    color = opt.color or (selected and Theme.TEXT_GOLD or Theme.TEXT_PARCHMENT),
                    onClick = function()
                        onSelect(opt.value, opt)
                    end,
                })
            end
        end
        ctrl.Show(title, items, anchorOpts)
    end

    return ctrl
end

local defaultContextMenu = Widgets.CreateContextMenuController({ namePrefix = "POBUIContextMenu" })
Widgets.ShowContextMenu = defaultContextMenu.Show
Widgets.ShowSelectMenu = defaultContextMenu.ShowSelect
Widgets.HideContextMenu = defaultContextMenu.Hide
Widgets.IsContextMenuShown = defaultContextMenu.IsShown

---@param opts? { name?: string, defaultTitle?: string, hintText?: string, playSound?: fun(key: string) }
---@return POBUICopyDialog
function Widgets.CreateCopyDialog(opts)
    opts = opts or {}
    local frameName = opts.name or "POBUICopyDialog"
    local defaultTitle = opts.defaultTitle or "Copy Text (Ctrl+C)"
    local hintText = opts.hintText or "Press Ctrl+C to copy (closes automatically)"
    local play = opts.playSound or Widgets.PlaySound

    ---@type Frame?
    local dialogFrame
    ---@type FontString?
    local titleFS
    ---@type Frame?
    local inputWrap
    ---@type EditBox?
    local editBox

    ---@diagnostic disable-next-line: missing-fields
    local dialog = {} --[[@as POBUICopyDialog]]

    function dialog.Hide()
        if dialogFrame then
            if editBox and editBox.ClearFocus then
                editBox:ClearFocus()
            end
            dialogFrame:Hide()
        end
    end

    local function buildDialog()
        dialogFrame, _, titleFS = Widgets.CreateModalDialog({
            name = frameName,
            width = 360,
            height = 96,
            title = defaultTitle,
            yOffset = 80,
            onClose = dialog.Hide,
            playSound = play,
        })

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
        editBox:SetScript("OnEscapePressed", dialog.Hide)
        editBox:SetScript("OnEnterPressed", dialog.Hide)
        editBox:SetScript("OnKeyDown", function(_, key)
            if (key == "C" or key == "c") and ((IsControlKeyDown and IsControlKeyDown()) or (IsMetaKeyDown and IsMetaKeyDown())) then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, dialog.Hide)
                else
                    dialog.Hide()
                end
            end
        end)

        local hint = dialogFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("BOTTOMLEFT", dialogFrame, "BOTTOMLEFT", 12, 10)
        hint:SetText(hintText)
    end

    function dialog.Show(text, heading)
        if not dialogFrame then
            buildDialog()
        end
        if not dialogFrame or not titleFS or not editBox or not inputWrap then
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
        titleFS:SetText(heading or defaultTitle)
        local wasShown = dialogFrame:IsShown()
        dialogFrame:Show()
        if not wasShown then
            play("open")
        end
        editBox:SetText(str)
        editBox:SetFocus()
        editBox:HighlightText()
    end

    return dialog
end

---@param opts? { name?: string, playSound?: fun(key: string) }
---@return POBUIPromptDialog
function Widgets.CreatePromptDialog(opts)
    opts = opts or {}
    local frameName = opts.name or "POBUIPromptDialog"
    local play = opts.playSound or Widgets.PlaySound

    local state = {
        frame = nil,
        titleFS = nil,
        editBox = nil,
        okBtn = nil,
        onSubmit = nil,
    }

    ---@diagnostic disable-next-line: missing-fields
    local dialog = {} --[[@as POBUIPromptDialog]]

    function dialog.Hide()
        if state.frame then
            if state.editBox then
                state.editBox:ClearFocus()
            end
            state.onSubmit = nil
            state.frame:Hide()
        end
    end

    function dialog.Show(title, initialText, okLabel, onSubmit)
        if not state.frame then
            local frame, _, titleFS = Widgets.CreateModalDialog({
                name = frameName,
                width = 320,
                height = 108,
                yOffset = 90,
                onClose = dialog.Hide,
                playSound = play,
            })
            state.titleFS = titleFS

            local inputWrap = CreateFrame("Frame", nil, frame)
            inputWrap:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
            inputWrap:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -34)
            inputWrap:SetHeight(24)
            Widgets.StylePanel(inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

            local editBox = CreateFrame("EditBox", nil, inputWrap)
            editBox:SetPoint("TOPLEFT", inputWrap, "TOPLEFT", 6, -2)
            editBox:SetPoint("BOTTOMRIGHT", inputWrap, "BOTTOMRIGHT", -6, 2)
            editBox:SetFontObject("GameFontHighlightSmall")
            editBox:SetAutoFocus(false)
            editBox:SetMaxLetters(200)
            editBox:SetScript("OnEscapePressed", dialog.Hide)
            editBox:SetScript("OnEnterPressed", function(self)
                local cb = state.onSubmit
                local val = self:GetText() or ""
                dialog.Hide()
                if cb then
                    cb(val)
                end
            end)
            state.editBox = editBox

            local cancelBtn = Widgets.CreateActionButton(frame, "Cancel", dialog.Hide, false, play)
            cancelBtn:SetSize(74, 22)
            cancelBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)

            local okBtn = Widgets.CreateActionButton(frame, "Save", function()
                local cb = state.onSubmit
                local val = state.editBox and (state.editBox:GetText() or "") or ""
                dialog.Hide()
                if cb then
                    cb(val)
                end
            end, false, play)
            okBtn:SetSize(74, 22)
            okBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -6, 0)
            state.okBtn = okBtn
            state.frame = frame
        end

        state.onSubmit = onSubmit
        state.titleFS:SetText(title or "Edit")
        if state.okBtn and state.okBtn._label then
            state.okBtn._label:SetText(okLabel or "Save")
        end
        local wasShown = state.frame:IsShown()
        state.frame:Show()
        state.frame:Raise()
        if not wasShown then
            play("open")
        end
        state.editBox:SetText(tostring(initialText or ""))
        state.editBox:SetFocus()
        state.editBox:HighlightText()
    end

    return dialog
end

---@param opts? { name?: string, playSound?: fun(key: string) }
---@return POBUIMultilinePromptDialog
function Widgets.CreateMultilinePromptDialog(opts)
    opts = opts or {}
    local frameName = opts.name or "POBUIMultilinePromptDialog"
    local play = opts.playSound or Widgets.PlaySound

    local state = {
        frame = nil,
        titleFS = nil,
        scrollFrame = nil,
        editBox = nil,
        countFS = nil,
        okBtn = nil,
        onSubmit = nil,
        maxLetters = 500,
    }

    ---@diagnostic disable-next-line: missing-fields
    local dialog = {} --[[@as POBUIMultilinePromptDialog]]

    function dialog.Hide()
        if state.frame then
            if state.editBox then
                state.editBox:ClearFocus()
            end
            state.onSubmit = nil
            state.frame:Hide()
        end
    end

    function dialog.Show(title, initialText, okLabel, onSubmit, maxLetters)
        local limit = (type(maxLetters) == "number" and maxLetters > 0) and maxLetters or 500
        if not state.frame then
            local frame, _, titleFS = Widgets.CreateModalDialog({
                name = frameName,
                width = 380,
                height = 230,
                yOffset = 60,
                onClose = dialog.Hide,
                playSound = play,
            })
            state.titleFS = titleFS

            local inputWrap = CreateFrame("Frame", nil, frame)
            inputWrap:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
            inputWrap:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 44)
            Widgets.StylePanel(inputWrap, Theme.CONTROL_BG, Theme.BORDER_SUBTLE)

            local scrollFrame = CreateFrame("ScrollFrame", nil, inputWrap)
            scrollFrame:SetPoint("TOPLEFT", inputWrap, "TOPLEFT", 6, -6)
            scrollFrame:SetPoint("BOTTOMRIGHT", inputWrap, "BOTTOMRIGHT", -6, 6)
            scrollFrame:EnableMouseWheel(true)
            state.scrollFrame = scrollFrame

            local editBox = CreateFrame("EditBox", nil, scrollFrame)
            editBox:SetWidth(340)
            editBox:SetHeight(140)
            editBox:SetFontObject("GameFontHighlightSmall")
            editBox:SetMultiLine(true)
            editBox:SetAutoFocus(false)
            editBox:SetMaxLetters(limit)
            editBox:SetScript("OnEscapePressed", dialog.Hide)
            editBox:SetScript("OnTextChanged", function(self)
                local txt = self:GetText() or ""
                if state.countFS then
                    state.countFS:SetText(string.format("%d/%d", #txt, state.maxLetters))
                end
            end)
            scrollFrame:SetScrollChild(editBox)
            scrollFrame:SetScript("OnMouseDown", function()
                editBox:SetFocus()
            end)
            scrollFrame:SetScript("OnMouseWheel", function(self, delta)
                local cur = self:GetVerticalScroll() or 0
                local nextVal = math.max(0, cur - (delta * 24))
                self:SetVerticalScroll(nextVal)
            end)
            state.editBox = editBox

            local countFS = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            countFS:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 16)
            state.countFS = countFS

            local cancelBtn = Widgets.CreateActionButton(frame, "Cancel", dialog.Hide, false, play)
            cancelBtn:SetSize(74, 22)
            cancelBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)

            local okBtn = Widgets.CreateActionButton(frame, "Save", function()
                local cb = state.onSubmit
                local val = state.editBox and (state.editBox:GetText() or "") or ""
                dialog.Hide()
                if cb then
                    cb(val)
                end
            end, false, play)
            okBtn:SetSize(74, 22)
            okBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -6, 0)
            state.okBtn = okBtn
            state.frame = frame
        end

        state.maxLetters = limit
        state.editBox:SetMaxLetters(limit)
        state.onSubmit = onSubmit
        state.titleFS:SetText(title or "Edit")
        if state.okBtn and state.okBtn._label then
            state.okBtn._label:SetText(okLabel or "Save")
        end
        local wasShown = state.frame:IsShown()
        state.frame:Show()
        state.frame:Raise()
        if not wasShown then
            play("open")
        end
        local initStr = tostring(initialText or "")
        state.editBox:SetText(initStr)
        if state.countFS then
            state.countFS:SetText(string.format("%d/%d", #initStr, limit))
        end
        if state.scrollFrame then
            state.scrollFrame:SetVerticalScroll(0)
        end
        state.editBox:SetFocus()
    end

    return dialog
end
