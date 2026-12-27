---@type string, AzerotchiNS
local _, ns = ...

---@type AzerotchiEnvironmentModule
---@diagnostic disable-next-line: missing-fields
local Environment = {}
ns.Environment = Environment

local Safe = POBCore.Safe

-- Extensible WoW holiday calendar (supports year-wrap ranges like Dec 15 - Jan 2).
---@type AzerotchiHolidayDef[]
Environment.HOLIDAYS = {
    {
        id = "winter_veil",
        name = "Feast of Winter Veil",
        startMonth = 12,
        startDay = 15,
        endMonth = 1,
        endDay = 2,
        reactionId = "holiday_winter_veil",
        previewReactionId = "holiday_winter_veil_preview",
        cosmeticId = "winter_hat",
        hatOverlay = "holiday_winter_hat",
        snackOverlay = "holiday_gingerbread",
        soundCue = "winter_veil",
    },
    {
        id = "brewfest",
        name = "Brewfest",
        startMonth = 9,
        startDay = 20,
        endMonth = 10,
        endDay = 6,
        reactionId = "holiday_brewfest",
        previewReactionId = "holiday_brewfest",
        cosmeticId = "brewfest_alpine_hat",
        snackOverlay = "holiday_pretzel",
        soundCue = "celebrate",
    },
    {
        id = "hallows_end",
        name = "Hallow's End",
        startMonth = 10,
        startDay = 18,
        endMonth = 11,
        endDay = 1,
        reactionId = "holiday_hallows_end",
        previewReactionId = "holiday_hallows_end",
        cosmeticId = "pumpkin_hat",
        snackOverlay = "holiday_candy_corn",
        soundCue = "celebrate",
    },
    {
        id = "lunar_festival",
        name = "Lunar Festival",
        startMonth = 1,
        startDay = 20,
        endMonth = 2,
        endDay = 18,
        reactionId = "holiday_lunar_firework",
        previewReactionId = "holiday_lunar_firework",
        cosmeticId = "lunar_jade_medallion",
        fireworkOverlay = "holiday_firework",
        soundCue = "celebrate",
    },
}

local HOLIDAY_BY_ID = {}
for i = 1, #Environment.HOLIDAYS do
    HOLIDAY_BY_ID[Environment.HOLIDAYS[i].id] = Environment.HOLIDAYS[i]
end

---@param holidayId? AzerotchiHolidayId
---@return AzerotchiHolidayDef?
function Environment.GetHolidayDef(holidayId)
    if type(holidayId) ~= "string" then
        return nil
    end
    return HOLIDAY_BY_ID[holidayId]
end

---Reads the current calendar month and day via C_DateAndTime.GetCurrentCalendarTime (with date("*t") fallback).
---@return integer? month
---@return integer? monthDay
function Environment.GetCurrentDate()
    if type(C_DateAndTime) == "table" and type(C_DateAndTime.GetCurrentCalendarTime) == "function" then
        local ok, cal = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and not Safe.IsSecret(cal) and type(cal) == "table" then
            local m = cal.month
            local d = cal.monthDay
            if not Safe.IsSecret(m) and not Safe.IsSecret(d) and type(m) == "number" and type(d) == "number" then
                return m, d
            end
        end
    end
    if type(date) == "function" then
        local ok, dt = pcall(date, "*t")
        if ok and type(dt) == "table" and type(dt.month) == "number" and type(dt.day) == "number" then
            return dt.month, dt.day
        end
    end
    return nil, nil
end

---@param month integer
---@param day integer
---@param def AzerotchiHolidayDef
---@return boolean
local function isDateInHoliday(month, day, def)
    local cur = month * 100 + day
    local startVal = def.startMonth * 100 + def.startDay
    local endVal = def.endMonth * 100 + def.endDay
    if startVal <= endVal then
        return cur >= startVal and cur <= endVal
    end
    return cur >= startVal or cur <= endVal
end

---Returns the currently active WoW holiday ID (respecting holidayMode setting and optional test date override).
---@param dateOverride? { month: integer, monthDay: integer }
---@param modeOverride? AzerotchiHolidayMode
---@return AzerotchiHolidayId?
function Environment.GetActiveHoliday(dateOverride, modeOverride)
    local mode = modeOverride
    if mode == nil and ns.Store and ns.Store.GetSettings then
        mode = ns.Store.GetSettings().holidayMode or "auto"
    end
    if mode == "off" then
        return nil
    end
    if type(mode) == "string" and mode ~= "auto" and HOLIDAY_BY_ID[mode] then
        return mode --[[@as AzerotchiHolidayId]]
    end
    local m, d
    if type(dateOverride) == "table" then
        m, d = dateOverride.month, dateOverride.monthDay
    else
        local getDate = (ns.Assets and ns.Assets.GetCurrentDate) or Environment.GetCurrentDate
        m, d = getDate()
    end
    if type(m) ~= "number" or type(d) ~= "number" then
        return nil
    end
    for i = 1, #Environment.HOLIDAYS do
        if isDateInHoliday(m, d, Environment.HOLIDAYS[i]) then
            return Environment.HOLIDAYS[i].id
        end
    end
    return nil
end

-- Outdoor backdrops that receive Day/Night sky lighting & live weather (#322, #328).
-- Indoor/fixed-mood scenes (inn, dungeon, underwater, camp, spooky, volcanic) stay neutral.
---@type table<AzerotchiBackdropId, boolean>
Environment.OUTDOOR_BACKDROPS = {
    forest = true,
    snow = true,
    desert = true,
    jungle = true,
    coastal = true,
    zephras = true,
    sky = true,
    ocean = true,
    graveyard = true,
}

-- Outdoor biomes that display soft drifting fireflies at night (#322).
---@type table<AzerotchiBackdropId, boolean>
Environment.FIREFLY_BACKDROPS = {
    forest = true,
    jungle = true,
    coastal = true,
    zephras = true,
}

Environment.DIEL_TRANSITION_SECONDS = 60

---@type boolean?
local dielIsDay = nil
---@type { toDay: boolean, startedAt: number, duration: number }?
local dielTransition = nil

local function getMonoClock(nowOverride)
    if type(nowOverride) == "number" then
        return nowOverride
    end
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then
            return t
        end
    end
    return 0
end

---@param backdropId? AzerotchiBackdropId
---@return boolean
function Environment.IsOutdoorBackdrop(backdropId)
    return backdropId ~= nil and Environment.OUTDOOR_BACKDROPS[backdropId] == true
end

---Reads WoW: Forever's live in-world diel cycle (`C_DateAndTime.IsDayTime()`) safely.
---@return boolean?
function Environment.GetDielIsDayTime()
    if C_DateAndTime and type(C_DateAndTime.IsDayTime) == "function" then
        local ok, isDay = pcall(C_DateAndTime.IsDayTime)
        if ok and not Safe.IsSecret(isDay) and type(isDay) == "boolean" then
            return isDay
        end
    end
    return nil
end

---Records an in-world `DIEL_CYCLE_CHANGED` flip and starts a smooth Dawn/Sunset transition.
---@param isDayTime any
---@param nowOverride? number
function Environment.OnDielCycleChanged(isDayTime, nowOverride)
    if Safe.IsSecret(isDayTime) or type(isDayTime) ~= "boolean" then
        return
    end
    if dielIsDay ~= nil and dielIsDay ~= isDayTime then
        dielTransition = {
            toDay = isDayTime,
            startedAt = getMonoClock(nowOverride),
            duration = Environment.DIEL_TRANSITION_SECONDS,
        }
    end
    dielIsDay = isDayTime
end

function Environment.ResetDielStateForTest()
    dielIsDay = nil
    dielTransition = nil
end

---Reads the server game clock safely (GetGameTime with date fallback).
---@return integer hour
---@return integer minute
function Environment.GetGameClock()
    if type(GetGameTime) == "function" then
        local ok, h, m = pcall(GetGameTime)
        if ok and not Safe.IsSecret(h) and not Safe.IsSecret(m) and type(h) == "number" and type(m) == "number" then
            return math.floor(h) % 24, math.floor(m) % 60
        end
    end
    if type(date) == "function" then
        local ok, t = pcall(date, "*t")
        if ok and type(t) == "table" and type(t.hour) == "number" and type(t.min) == "number" then
            return math.floor(t.hour) % 24, math.floor(t.min) % 60
        end
    end
    return 12, 0
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

---@param u number 0..1 progress through dawn (Night -> Dawn -> Day)
---@return AzerotchiDayNightState
local function evalDawnTransition(u)
    if u < 0.5 then
        local k = u / 0.5
        return {
            phase = "dawn",
            r = lerp(0.46, 1.0, k),
            g = lerp(0.54, 0.86, k),
            b = lerp(0.78, 0.78, k),
            starAlpha = lerp(1.0, 0.2, k),
            fireflyAlpha = lerp(0.8, 0.0, k),
        }
    else
        local k = (u - 0.5) / 0.5
        return {
            phase = "dawn",
            r = 1.0,
            g = lerp(0.86, 1.0, k),
            b = lerp(0.78, 1.0, k),
            starAlpha = lerp(0.2, 0.0, k),
            fireflyAlpha = 0,
        }
    end
end

---@param u number 0..1 progress through sunset (Day -> Sunset -> Night)
---@return AzerotchiDayNightState
local function evalSunsetTransition(u)
    if u < 0.5 then
        local k = u / 0.5
        return {
            phase = "sunset",
            r = 1.0,
            g = lerp(1.0, 0.76, k),
            b = lerp(1.0, 0.58, k),
            starAlpha = lerp(0.0, 0.25, k),
            fireflyAlpha = lerp(0.0, 0.45, k),
        }
    else
        local k = (u - 0.5) / 0.5
        return {
            phase = "sunset",
            r = lerp(1.0, 0.46, k),
            g = lerp(0.76, 0.54, k),
            b = lerp(0.58, 0.78, k),
            starAlpha = lerp(0.25, 1.0, k),
            fireflyAlpha = lerp(0.45, 1.0, k),
        }
    end
end

local DAY_DN = { phase = "day", r = 1.0, g = 1.0, b = 1.0, starAlpha = 0, fireflyAlpha = 0 }
local NIGHT_DN = { phase = "night", r = 0.46, g = 0.54, b = 0.78, starAlpha = 1.0, fireflyAlpha = 1.0 }
local CLEAR_WX = { kind = "clear", intensity = 0, tintR = 1.0, tintG = 1.0, tintB = 1.0 }

---Computes smooth outdoor sky tinting and night star/firefly opacity (#322).
---@param hourOverride? number
---@param minuteOverride? number
---@param nowOverride? number
---@return AzerotchiDayNightState
function Environment.GetDayNightState(hourOverride, minuteOverride, nowOverride)
    if type(hourOverride) ~= "number" then
        local liveIsDay = Environment.GetDielIsDayTime()
        if liveIsDay ~= nil then
            if dielIsDay == nil then
                dielIsDay = liveIsDay
            elseif liveIsDay ~= dielIsDay then
                Environment.OnDielCycleChanged(liveIsDay, nowOverride)
            end
        end
        if dielIsDay ~= nil then
            if dielTransition then
                local now = getMonoClock(nowOverride)
                local elapsed = math.max(0, now - dielTransition.startedAt)
                local dur = dielTransition.duration > 0 and dielTransition.duration or Environment.DIEL_TRANSITION_SECONDS
                if elapsed < dur then
                    local u = elapsed / dur
                    if dielTransition.toDay then
                        return evalDawnTransition(u)
                    else
                        return evalSunsetTransition(u)
                    end
                else
                    dielTransition = nil
                end
            end
            if dielIsDay then
                return DAY_DN
            else
                return NIGHT_DN
            end
        end
    end

    local h, m
    if type(hourOverride) == "number" then
        h = hourOverride
        m = type(minuteOverride) == "number" and minuteOverride or 0
    else
        h, m = Environment.GetGameClock()
    end
    local tHours = (h + (m / 60)) % 24

    if tHours >= 7.5 and tHours < 17.5 then
        return DAY_DN
    elseif tHours >= 5.0 and tHours < 7.5 then
        return evalDawnTransition((tHours - 5.0) / 2.5)
    elseif tHours >= 17.5 and tHours < 20.0 then
        return evalSunsetTransition((tHours - 17.5) / 2.5)
    else
        return NIGHT_DN
    end
end

-- Live in-world weather support (C_Weather.GetCurrentWeather + WEATHER_CHANGED) (#328)

local cachedWeatherEnumRef = nil
---@type table<number, string>
local weatherEnumByValue = {}

---@param rawType any
---@return AzerotchiWeatherKind
function Environment.NormalizeWeatherType(rawType)
    if Safe.IsSecret(rawType) or rawType == nil then
        return "clear"
    end
    if type(rawType) == "number" and type(Enum) == "table" and type(Enum.WeatherType) == "table" then
        if cachedWeatherEnumRef ~= Enum.WeatherType then
            cachedWeatherEnumRef = Enum.WeatherType
            weatherEnumByValue = {}
            for name, val in pairs(Enum.WeatherType) do
                if type(val) == "number" and type(name) == "string" then
                    weatherEnumByValue[val] = name
                end
            end
        end
        if weatherEnumByValue[rawType] then
            rawType = weatherEnumByValue[rawType]
        end
    end
    if type(rawType) == "number" then
        if rawType == 1 then
            return "rain"
        elseif rawType == 2 then
            return "snow"
        elseif rawType == 3 then
            return "sandstorm"
        end
        return "clear"
    end
    if type(rawType) == "string" then
        local lower = string.lower(rawType)
        if string.find(lower, "sand", 1, true) or string.find(lower, "dust", 1, true) or string.find(lower, "ash", 1, true) then
            return "sandstorm"
        elseif string.find(lower, "snow", 1, true) or string.find(lower, "blizzard", 1, true) or string.find(lower, "frost", 1, true) or string.find(lower, "flurr", 1, true) then
            return "snow"
        elseif string.find(lower, "rain", 1, true) or string.find(lower, "drizzle", 1, true) or string.find(lower, "storm", 1, true) or string.find(lower, "thunder", 1, true) then
            return "rain"
        end
    end
    return "clear"
end

---@param kind AzerotchiWeatherKind
---@param intensity number
---@return number r, number g, number b
local function weatherSkyTint(kind, intensity)
    local k = math.max(0, math.min(1, intensity))
    if kind == "rain" then
        return lerp(1.0, 0.84, k), lerp(1.0, 0.88, k), lerp(1.0, 0.96, k)
    elseif kind == "snow" then
        return lerp(1.0, 0.92, k), lerp(1.0, 0.95, k), 1.0
    elseif kind == "sandstorm" then
        return 1.0, lerp(1.0, 0.86, k), lerp(1.0, 0.68, k)
    end
    return 1.0, 1.0, 1.0
end

---Reads live in-world weather safely via `C_Weather.GetCurrentWeather()` (#328).
---@param overrideState? { type?: any, kind?: AzerotchiWeatherKind, intensity?: number }
---@return AzerotchiWeatherState
function Environment.GetWeatherState(overrideState)
    local rawType = nil
    local rawIntensity = nil
    if type(overrideState) == "table" then
        rawType = overrideState.kind or overrideState.type
        rawIntensity = overrideState.intensity
    elseif C_Weather and type(C_Weather.GetCurrentWeather) == "function" then
        local ok, info = pcall(C_Weather.GetCurrentWeather)
        if ok and not Safe.IsSecret(info) and type(info) == "table" then
            rawType = info.type
            rawIntensity = info.intensity
        end
    end

    local kind = Environment.NormalizeWeatherType(rawType)
    if kind == "clear" then
        return CLEAR_WX
    end

    local intensity = 0.6
    if not Safe.IsSecret(rawIntensity) and type(rawIntensity) == "number" then
        intensity = math.max(0, math.min(1, rawIntensity))
    end
    if intensity <= 0.01 then
        return CLEAR_WX
    end

    local tr, tg, tb = weatherSkyTint(kind, intensity)
    return {
        kind = kind,
        intensity = intensity,
        tintR = tr,
        tintG = tg,
        tintB = tb,
    }
end

---Computes the combined outdoor sky tint (Day/Night + Weather) for a backdrop, respecting user settings.
---Returns `r, g, b, dayNightState, weatherState, isOutdoor`.
---@param backdropId? AzerotchiBackdropId
---@return number r
---@return number g
---@return number b
---@return AzerotchiDayNightState dn
---@return AzerotchiWeatherState wx
---@return boolean isOutdoor
function Environment.GetBackdropAtmosphere(backdropId)
    if not Environment.IsOutdoorBackdrop(backdropId) then
        return 1.0, 1.0, 1.0, DAY_DN, CLEAR_WX, false
    end
    local settings = ns.Store and ns.Store.GetSettings and ns.Store.GetSettings() or nil
    local dayNightOn = (not settings) or (settings.dayNightEnabled ~= false)
    local weatherOn = (not settings) or (settings.weatherEnabled ~= false)
    local dn = dayNightOn and Environment.GetDayNightState() or DAY_DN
    local wx = weatherOn and Environment.GetWeatherState() or CLEAR_WX
    return dn.r * wx.tintR, dn.g * wx.tintG, dn.b * wx.tintB, dn, wx, true
end

-- Keep thin aliases on ns.Assets so existing callers and tests remain seamless
if ns.Assets then
    ns.Assets.HOLIDAYS = Environment.HOLIDAYS
    ns.Assets.GetHolidayDef = Environment.GetHolidayDef
    ns.Assets.GetCurrentDate = Environment.GetCurrentDate
    ns.Assets.GetActiveHoliday = Environment.GetActiveHoliday
    ns.Assets.OUTDOOR_BACKDROPS = Environment.OUTDOOR_BACKDROPS
    ns.Assets.FIREFLY_BACKDROPS = Environment.FIREFLY_BACKDROPS
    ns.Assets.DIEL_TRANSITION_SECONDS = Environment.DIEL_TRANSITION_SECONDS
    ns.Assets.IsOutdoorBackdrop = Environment.IsOutdoorBackdrop
    ns.Assets.GetDielIsDayTime = Environment.GetDielIsDayTime
    ns.Assets.OnDielCycleChanged = Environment.OnDielCycleChanged
    ns.Assets.ResetDielStateForTest = Environment.ResetDielStateForTest
    ns.Assets.GetGameClock = Environment.GetGameClock
    ns.Assets.GetDayNightState = Environment.GetDayNightState
    ns.Assets.NormalizeWeatherType = Environment.NormalizeWeatherType
    ns.Assets.GetWeatherState = Environment.GetWeatherState
end
