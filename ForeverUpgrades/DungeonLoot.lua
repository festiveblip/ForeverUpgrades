local _, ns = ...
local DungeonLoot = {}
ns.DungeonLoot = DungeonLoot

local aliases = {
    ["the deadmines"] = "deadmines",
    ["the stockade"] = "stormwind stockade",
    ["hall of thanes"] = "the hall of thanes",
    ["the temple of atal'hakkar"] = "sunken temple",
}

-- Forever Leveling BiS 1.18.1, Data/Tables.lua (ranges missing from ForeverDB's loot snapshot).
local extraLevels = {
    ["alcaz prison"] = "48-53", ["blackmaw hold"] = "55-60", ["hyjal summit"] = "60",
    ["krol'dok stronghold"] = "40-45", ["the barrow deeps"] = "60",
    ["the drowned city"] = "35-40", ["the shaper's terrace"] = "60",
}

local function instanceKey(name)
    local key = name:lower():gsub("^blackrock spire: .+", "blackrock spire")
        :gsub("^scarlet monastery: .+", "scarlet monastery")
    return aliases[key] or key
end

local function setSource(instance, name, id)
    local key = name:lower()
    local group = instance.byBoss[key]
    if not group then
        group = { name = name, ids = {}, seen = {} }
        instance.groups[#instance.groups + 1], instance.byBoss[key] = group, group
    end
    if not group.seen[id] then
        group.ids[#group.ids + 1], group.seen[id] = id, true
    end
end

local function addConfirmed(instance, name, loot, itemIDs)
    for entry in (loot or ""):gmatch("[^;]+") do
        local id, source = entry:match("^(%d+):[^:]*:([^:]*)")
        id = tonumber(id)
        if id then
            itemIDs[id] = true
            if source == "f" then setSource(instance, name, id) end
        end
    end
end

function DungeonLoot.catalog(data, itemText, getSources)
    local instances, byName, itemIDs = {}, {}, {}
    local function addInstance(name, kind, levels)
        local key = instanceKey(name)
        if not byName[key] then
            levels = levels or extraLevels[key]
            local min, max
            if levels then min, max = levels:match("^(%d+)%-?(%d*)$") end
            min, max = tonumber(min), tonumber(max)
            local instance = {
                name = name, kind = kind, groups = {}, byBoss = {},
                min = min or math.huge, max = max or min or math.huge,
                label = levels and (name .. " (" .. levels .. ")") or name,
            }
            instances[#instances + 1], byName[key] = instance, instance
        end
        return byName[key]
    end
    for _, instance in ipairs(data) do
        local entry = addInstance(instance.name, instance.kind, instance.lv)
        for _, boss in ipairs(instance.bosses) do addConfirmed(entry, boss.name, boss.loot, itemIDs) end
        addConfirmed(entry, "Instance trash", instance.trash, itemIDs)
    end
    if getSources then
        for code in ("\n" .. itemText):gmatch("\n([%w]+)|") do
            local id = tonumber(code, 36)
            if id then itemIDs[id] = true end
        end
        for itemID in pairs(itemIDs) do
            for _, source in ipairs(getSources(itemID) or {}) do
                if source.type == "drop" and source.zoneId and source.zone and source.npc then
                    local instance = addInstance(source.zone, source.raid and "raid" or "dungeon")
                    setSource(instance, source.npc, itemID)
                end
            end
        end
    end
    for _, instance in ipairs(instances) do
        table.sort(instance.groups, function(a, b) return a.name < b.name end)
    end
    table.sort(instances, function(a, b)
        if a.min ~= b.min then return a.min < b.min end
        if a.max ~= b.max then return a.max < b.max end
        if a.kind ~= b.kind then return a.kind == "dungeon" end
        return a.name < b.name
    end)
    return instances
end

function DungeonLoot.upgrades(instance, resolve, verdict)
    local groups, checked, count, loading = {}, {}, 0, false
    for _, source in ipairs(instance.groups) do
        local items = {}
        for _, id in ipairs(source.ids) do
            if checked[id] == nil then
                local item, pending = resolve(id)
                loading = loading or pending
                checked[id] = false
                if item then
                    local gains = {}
                    for i, spec in ipairs(ns.Scoring.specs) do
                        local badge, gain, waiting = verdict(item.link, spec, false)
                        if badge then gains[i] = gain end
                        loading = loading or waiting
                    end
                    if next(gains) then
                        item.gains = gains
                        checked[id] = item
                        count = count + 1
                    end
                end
            end
            if checked[id] then items[#items + 1] = checked[id] end
        end
        if #items > 0 then
            table.sort(items, function(a, b) return a.name < b.name end)
            groups[#groups + 1] = { name = source.name, items = items }
        end
    end
    return groups, count, not not loading
end
