---@type string, YapperNS
local _, ns = ...

---@class YapperBindings
local Bindings = {}
ns.Bindings = Bindings

-- WoW Keybindings UI header & display names (paired with src/Bindings.xml)
_G["BINDING_HEADER_YAPPER"] = "Yapper"
_G["BINDING_NAME_YAPPER_TOGGLE_WINDOW"] = "Toggle Yapper Window"
_G["BINDING_NAME_YAPPER_TOGGLE_COLLAPSE"] = "Minimize / Expand Yapper"
_G["BINDING_NAME_YAPPER_OPEN_CHAT"] = "Open Chat"
_G["BINDING_NAME_YAPPER_OPEN_FRIENDS"] = "Open Friends"
_G["BINDING_NAME_YAPPER_OPEN_ANALYTICS"] = "Open Analytics"
_G["BINDING_NAME_YAPPER_NEXT_UNREAD"] = "Jump to Next Unread Thread"

---Toggle the main Yapper window (combat-safe: non-protected frame).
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

---Minimize or expand the main Yapper window (combat-safe).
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

---Open/toggle Yapper to the Chat tab (combat-safe).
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

---Open/toggle Yapper to the Friends tab (combat-safe).
function Bindings.OpenFriends()
    local ui = ns.UI
    if not ui then
        return
    end
    if ui.MainWindow and ui.MainWindow.ToggleTab then
        ui.MainWindow.ToggleTab("friends")
    elseif ui.Toggle then
        ui.Toggle()
    end
end

---Open/toggle Yapper to the Analytics tab (combat-safe).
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
_G["Yapper_ToggleWindow"] = Bindings.ToggleWindow
_G["Yapper_ToggleCollapse"] = Bindings.ToggleCollapse
_G["Yapper_OpenChat"] = Bindings.OpenChat
_G["Yapper_OpenFriends"] = Bindings.OpenFriends
_G["Yapper_OpenAnalytics"] = Bindings.OpenAnalytics
_G["Yapper_JumpToNextUnread"] = Bindings.JumpToNextUnread
