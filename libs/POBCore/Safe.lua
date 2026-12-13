-- Shared P-OB secret-value guards and safe API call helpers.
-- Uses a LibStub-style version guard so the newest embedded copy wins when
-- multiple P-OB addons are installed side-by-side.

local SAFE_VERSION = 1

---@type POBCoreLib
local lib = _G["POBCore"]
if type(lib) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    lib = {}
    _G["POBCore"] = lib
end
if (lib._safeVersion or 0) >= SAFE_VERSION then
    return
end
lib._safeVersion = SAFE_VERSION

local Safe = lib.Safe
if type(Safe) ~= "table" then
    ---@diagnostic disable-next-line: missing-fields
    Safe = {}
    lib.Safe = Safe
end

--- Returns true if `value` is a 12.0+ secret value.
---@param value any
---@return boolean
function Safe.IsSecret(value)
    local fn = _G.issecretvalue
    return type(fn) == "function" and fn(value) == true
end

--- Returns true if any argument is a 12.0+ secret value.
---@param ... any
---@return boolean
function Safe.HasAnySecret(...)
    local fn = _G.hasanysecretvalues
    if type(fn) == "function" then
        return fn(...) == true
    end
    local count = select("#", ...)
    for i = 1, count do
        if Safe.IsSecret(select(i, ...)) then
            return true
        end
    end
    return false
end

---@param ok boolean
---@param ... any
---@return boolean, any ...
local function finishTryCall(ok, ...)
    if not ok or Safe.HasAnySecret(...) then
        return false
    end
    return true, ...
end

--- Safely calls `fn(...)` if it is a function.
--- Returns `false` if `fn` is not callable, throws an error, or returns any secret value.
--- Otherwise returns `true` followed by all return values (preserving embedded nils).
---@param fn any
---@param ... any
---@return boolean ok, any ...
function Safe.TryCall(fn, ...)
    if type(fn) ~= "function" then
        return false
    end
    return finishTryCall(pcall(fn, ...))
end

--- Safely calls `obj[methodName](obj, ...)` if `obj` is a table/userdata with a callable method.
--- Returns `false` if `obj` or the method is missing, throws an error, or returns any secret value.
---@param obj any
---@param methodName string
---@param ... any
---@return boolean ok, any ...
function Safe.TryMethod(obj, methodName, ...)
    local objType = type(obj)
    if objType ~= "table" and objType ~= "userdata" then
        return false
    end
    local fn = obj[methodName]
    if type(fn) ~= "function" then
        return false
    end
    return finishTryCall(pcall(fn, obj, ...))
end

--- Calls `fn(...)` via TryCall and returns its first result if it is a non-empty string, else nil.
---@param fn any
---@param ... any
---@return string?
function Safe.TryString(fn, ...)
    local ok, val = Safe.TryCall(fn, ...)
    if ok and type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

--- Calls `fn(...)` via TryCall and returns its first result if it is a number, else nil.
---@param fn any
---@param ... any
---@return number?
function Safe.TryNumber(fn, ...)
    local ok, val = Safe.TryCall(fn, ...)
    if ok and type(val) == "number" then
        return val
    end
    return nil
end

--- Calls `fn(...)` via TryCall and returns its first result if it is a boolean, else nil.
---@param fn any
---@param ... any
---@return boolean?
function Safe.TryBool(fn, ...)
    local ok, val = Safe.TryCall(fn, ...)
    if ok and type(val) == "boolean" then
        return val
    end
    return nil
end
