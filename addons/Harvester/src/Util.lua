local _, ns = ...
---@type string, HarvesterNS

local Util = {}
ns.Util = Util

local Safe = POBCore.Safe

local PI = math.pi
local TWO_PI = math.pi * 2

-- Fallback zone size in yards when C_Map.GetMapWorldSize returns 0 (e.g. indoor/custom maps).
local DEFAULT_MAP_WIDTH_YARDS = 2500
local DEFAULT_MAP_HEIGHT_YARDS = 1667

function Util.IsSecret(v)
    return Safe.IsSecret(v)
end

function Util.SafeStr(v, fallback)
    if Util.IsSecret(v) or v == nil then
        return fallback or ""
    end
    return tostring(v)
end

function Util.SafeNum(v, fallback)
    if Util.IsSecret(v) or v == nil then
        return fallback or 0
    end
    local n = tonumber(v)
    if n == nil then
        return fallback or 0
    end
    return n
end

function Util.Trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

---Normalize an angle in radians into (-pi, pi].
function Util.NormalizeAngle(radians)
    local a = radians % TWO_PI
    if a > PI then
        a = a - TWO_PI
    elseif a <= -PI then
        a = a + TWO_PI
    end
    return a
end

function Util.GetMapSizeYards(mapID)
    if mapID then
        local ok, w, h = Safe.TryCall(C_Map and C_Map.GetMapWorldSize, mapID)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            return w, h
        end
    end
    return DEFAULT_MAP_WIDTH_YARDS, DEFAULT_MAP_HEIGHT_YARDS
end

function Util.YardsBetween(mapID, x1, y1, x2, y2)
    local w, h = Util.GetMapSizeYards(mapID)
    local dx = (x2 - x1) * w
    local dy = (y2 - y1) * h
    return math.sqrt(dx * dx + dy * dy)
end

---Compass bearing from (px, py) to (tx, ty) in WoW map coordinates (x East, y South),
---using WoW's GetPlayerFacing() convention: 0 = North, +pi/2 = West, pi = South, -pi/2 = East.
---When mapID is provided, scales dx/dy by map world width/height in yards for accurate aspect-ratio bearing.
function Util.BearingToTarget(px, py, tx, ty, mapID)
    local dx = tx - px -- positive = East
    local dy = py - ty -- positive = North (map y grows South)
    if mapID then
        local w, h = Util.GetMapSizeYards(mapID)
        dx = dx * w
        dy = dy * h
    end
    return math.atan2(-dx, dy)
end

local COMPASS_DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

---8-point compass direction ("N", "NE", ..., "NW") from (px, py) to (tx, ty).
function Util.CompassDirection(px, py, tx, ty, mapID)
    local bearing = Util.BearingToTarget(px, py, tx, ty, mapID)
    local cw = (-bearing) % TWO_PI
    local idx = (math.floor((cw / (PI / 4)) + 0.5) % 8) + 1
    return COMPASS_DIRS[idx]
end

---Relative angle in (-pi, pi] from player's current facing to target.
---0 = straight ahead, +pi/2 = left, -pi/2 = right, pi = directly behind.
---Matches WoW Texture:SetRotation(radians) (positive = counter-clockwise).
function Util.RelativeAngle(px, py, tx, ty, facing, mapID)
    local bearing = Util.BearingToTarget(px, py, tx, ty, mapID)
    return Util.NormalizeAngle(bearing - (facing or 0))
end

function Util.FormatCoords(x, y)
    return string.format("%.1f, %.1f", (x or 0) * 100, (y or 0) * 100)
end

function Util.FormatYards(yards)
    if not yards or yards < 0 then
        return "0 yd"
    end
    if yards >= 1000 then
        return string.format("%.1f km", yards / 1000)
    end
    return string.format("%d yd", math.floor(yards + 0.5))
end

function Util.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff4cd964[Harvester]|r " .. tostring(msg))
    end
end
