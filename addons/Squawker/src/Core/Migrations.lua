---@type string, SquawkerNS
local _, ns = ...

local Util = ns.Util
local Store = ns.Store

---@param map? table<string, any>
local function normalizeChannelKeyMap(map)
    if type(map) ~= "table" then
        return
    end
    local toRewrite = {}
    for name, val in pairs(map) do
        if type(name) == "string" then
            local norm = Util.NormalizeChannelName(name, name)
            if norm ~= name then
                toRewrite[name] = { norm = norm, val = val }
            end
        end
    end
    for oldName, entry in pairs(toRewrite) do
        map[oldName] = nil
        if entry.val then
            map[entry.norm] = entry.val
        end
    end
end

function Store.NormalizeStoredChannels()
    local db = Store.GetDB()
    if not db or type(db.channels) ~= "table" then
        return
    end

    normalizeChannelKeyMap(db.config and db.config.mutedChannels)
    if db.config and db.config.chatWindow then
        normalizeChannelKeyMap(db.config.chatWindow.mutedChannels)
        normalizeChannelKeyMap(db.config.chatWindow.hiddenChannels)
        local lastTid = db.config.chatWindow.lastThreadId
        if type(lastTid) == "string" and lastTid:sub(1, 8) == "channel:" then
            local chName = lastTid:sub(9)
            local norm = Util.NormalizeChannelName(chName, chName)
            if norm ~= chName then
                db.config.chatWindow.lastThreadId = "channel:" .. norm
            end
        end
        if type(db.config.chatWindow.lastThreadIds) == "table" then
            for ownerKey, tid in pairs(db.config.chatWindow.lastThreadIds) do
                if type(tid) == "string" and tid:sub(1, 8) == "channel:" then
                    local chName = tid:sub(9)
                    local norm = Util.NormalizeChannelName(chName, chName)
                    if norm ~= chName then
                        db.config.chatWindow.lastThreadIds[ownerKey] = "channel:" .. norm
                    end
                end
            end
        end
    end

    local needsRemap = false
    for cid, name in ipairs(db.channels) do
        if type(name) == "string" then
            local norm = Util.NormalizeChannelName(name, name)
            if norm ~= name or db.channelToId[norm] ~= cid then
                needsRemap = true
                break
            end
        end
    end
    if not needsRemap then
        return
    end

    ---@type string[]
    local newChannels = {}
    ---@type table<string, integer>
    local newChannelToId = {}
    ---@type table<integer, integer>
    local idRemap = {}
    ---@type table<integer, string>
    local oldIdShard = {}

    for oldId, oldName in ipairs(db.channels) do
        local norm, _, shard
        if type(oldName) == "string" and oldName ~= "" then
            norm, _, shard = Util.ParseChannelInfo(oldName, oldName)
        else
            norm = "Channel"
        end
        local newId = newChannelToId[norm]
        if not newId then
            newId = #newChannels + 1
            newChannels[newId] = norm
            newChannelToId[norm] = newId
        end
        idRemap[oldId] = newId
        if shard then
            oldIdShard[oldId] = shard
        end
    end

    db.channels = newChannels
    db.channelToId = newChannelToId

    for _, p in pairs(db.players) do
        if type(p.channels) == "table" then
            local merged = {}
            for oldId, count in pairs(p.channels) do
                local mapped = idRemap[oldId] or oldId
                merged[mapped] = (merged[mapped] or 0) + (count or 0)
            end
            p.channels = merged
        end
        if type(p.daily) == "table" then
            for _, bucket in pairs(p.daily) do
                if type(bucket.channels) == "table" then
                    local merged = {}
                    for oldId, count in pairs(bucket.channels) do
                        local mapped = idRemap[oldId] or oldId
                        merged[mapped] = (merged[mapped] or 0) + (count or 0)
                    end
                    bucket.channels = merged
                end
            end
        end
        if type(p.messages) == "table" then
            for i = 1, #p.messages do
                local m = p.messages[i]
                if m.c then
                    if not m.sh and oldIdShard[m.c] then
                        m.sh = oldIdShard[m.c]
                    end
                    if idRemap[m.c] then
                        m.c = idRemap[m.c]
                    end
                end
            end
        end
    end
end
