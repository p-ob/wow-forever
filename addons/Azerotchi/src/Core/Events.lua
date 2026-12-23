---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiEventsModule
---@diagnostic disable-next-line: missing-fields
local Events = {}
ns.Events = Events

---@type table<string, function[]>
local listeners = {}

---Subscribes a handler to a semantic Azerotchi event (idempotent per event+handler).
---Returns an unsubscribe function.
---@param eventName AzerotchiEventName
---@param handler fun(...: any)
---@return fun() unsubscribe
function Events.On(eventName, handler)
    if type(eventName) ~= "string" or eventName == "" or type(handler) ~= "function" then
        return function() end
    end
    local list = listeners[eventName]
    if not list then
        list = {}
        listeners[eventName] = list
    end
    for i = 1, #list do
        if list[i] == handler then
            return function()
                Events.Off(eventName, handler)
            end
        end
    end
    list[#list + 1] = handler
    return function()
        Events.Off(eventName, handler)
    end
end

---Unsubscribes a handler from a semantic Azerotchi event.
---@param eventName AzerotchiEventName
---@param handler fun(...: any)
function Events.Off(eventName, handler)
    local list = listeners[eventName]
    if not list then
        return
    end
    for i = #list, 1, -1 do
        if list[i] == handler then
            table.remove(list, i)
        end
    end
    if #list == 0 then
        listeners[eventName] = nil
    end
end

---Emits an event to all current subscribers using a re-entrancy-safe snapshot.
---Each handler is isolated via pcall so a failing subscriber never blocks later
---subscribers or aborts the producer.
---@param eventName AzerotchiEventName
---@param ... any
function Events.Emit(eventName, ...)
    local list = listeners[eventName]
    if not list or #list == 0 then
        return
    end
    -- Fast-path for single subscriber: zero table allocation.
    if #list == 1 then
        local fn = list[1]
        local ok, err = pcall(fn, ...)
        if not ok then
            if type(geterrorhandler) == "function" then
                local eh = geterrorhandler()
                if type(eh) == "function" then
                    pcall(eh, err)
                end
            end
        end
        return
    end
    -- Snapshot listener list so subscribing/unsubscribing during emit never skips or double-fires.
    local snapshot = {}
    for i = 1, #list do
        snapshot[i] = list[i]
    end
    for i = 1, #snapshot do
        local ok, err = pcall(snapshot[i], ...)
        if not ok then
            if type(geterrorhandler) == "function" then
                local eh = geterrorhandler()
                if type(eh) == "function" then
                    pcall(eh, err)
                end
            end
        end
    end
end

---Clears all listeners for a specific event, or all events when omitted.
---@param eventName? AzerotchiEventName
function Events.Clear(eventName)
    if eventName then
        listeners[eventName] = nil
    else
        listeners = {}
    end
end

---Returns the current number of subscribers for an event.
---@param eventName AzerotchiEventName
---@return integer
function Events.Count(eventName)
    local list = listeners[eventName]
    return list and #list or 0
end
