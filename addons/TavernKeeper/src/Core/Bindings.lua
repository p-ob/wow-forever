---@type string, TavernKeeperNS
local _, ns = ...

---@class TavernKeeperBindings
local Bindings = {}
ns.Bindings = Bindings

-- WoW Keybindings UI header & display names (paired with src/Bindings.xml)
_G["BINDING_HEADER_TAVERNKEEPER"] = "TavernKeeper"
_G["BINDING_NAME_TAVERNKEEPER_TOGGLE_WINDOW"] = "Toggle TavernKeeper Window"
_G["BINDING_NAME_TAVERNKEEPER_TOGGLE_COLLAPSE"] = "Minimize / Expand TavernKeeper"
_G["BINDING_NAME_TAVERNKEEPER_OPEN_CHAT"] = "Open Chat"
_G["BINDING_NAME_TAVERNKEEPER_OPEN_SOCIAL"] = "Open Social"
_G["BINDING_NAME_TAVERNKEEPER_OPEN_ANALYTICS"] = "Open Analytics"
_G["BINDING_NAME_TAVERNKEEPER_NEXT_UNREAD"] = "Jump to Next Unread Thread"

---Toggle the main TavernKeeper window (combat-safe: non-protected frame).
function Bindings.ToggleWindow()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.Toggle then
        ui.MainWindow.Toggle()
    elseif ui.Toggle then
        ui.Toggle()
    end
end

---Minimize or expand the main TavernKeeper window (combat-safe).
function Bindings.ToggleCollapse()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.ToggleCollapse then
        ui.MainWindow.ToggleCollapse()
    elseif ui.ToggleCollapse then
        ui.ToggleCollapse()
    end
end

---Open/toggle TavernKeeper to the Chat tab (combat-safe).
function Bindings.OpenChat()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.ToggleTab then
        ui.MainWindow.ToggleTab("chat")
    elseif ui.ChatWindow and ui.ChatWindow.Toggle then
        ui.ChatWindow.Toggle()
    elseif ui.Toggle then
        ui.Toggle()
    end
end

---Open/toggle TavernKeeper to the Social tab (combat-safe).
function Bindings.OpenSocial()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.ToggleTab then
        ui.MainWindow.ToggleTab("social")
    elseif ui.Toggle then
        ui.Toggle()
    end
end

---Open/toggle TavernKeeper to the Analytics tab (combat-safe).
function Bindings.OpenAnalytics()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.ToggleTab then
        ui.MainWindow.ToggleTab("analytics")
    elseif ui.Toggle then
        ui.Toggle()
    end
end

---Jump to the next unread conversation thread in Chat (combat-safe).
---@return boolean jumped, string? threadId
function Bindings.JumpToNextUnread()
    local ui = ns.UI
    if ui and ui.ChatWindow and ui.ChatWindow.JumpToNextUnread then
        return ui.ChatWindow.JumpToNextUnread()
    end
    return false, nil
end

-- Global entrypoints invoked by src/Bindings.xml
_G["TavernKeeper_ToggleWindow"] = Bindings.ToggleWindow
_G["TavernKeeper_ToggleCollapse"] = Bindings.ToggleCollapse
_G["TavernKeeper_OpenChat"] = Bindings.OpenChat
_G["TavernKeeper_OpenSocial"] = Bindings.OpenSocial
_G["TavernKeeper_OpenAnalytics"] = Bindings.OpenAnalytics
_G["TavernKeeper_JumpToNextUnread"] = Bindings.JumpToNextUnread
