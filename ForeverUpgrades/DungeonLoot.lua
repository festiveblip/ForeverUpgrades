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
    local key = name:lower()
    return aliases[key] or key
end

-- Wing ranges: ForeverDB Helper/Dungeons.lua. IDs route sources that only name the parent.
local wings = {
    ["dire maul"] = {
        { "East", "54-60", { 11490, 13280, 14327, 14354, 11492, 16097, 14349 } },
        { "West", "56-60", { 11489, 11488, 11487, 11496, 11486, 14506, 11467 } },
        { "North", "56-60", { 14326, 14322, 14321, 14323, 14325, 14324, 11501, "Gordok Tribute" } },
    },
    stratholme = {
        { "Live (Main Gate)", "58-60", { 10558, 10808, 11032, 10997, 10811, 10813, 10812, 11120, 11058, 10516,
            16101, "Sothos and Jarien's Heirlooms" } },
        { "Undead (Service Entrance)", "58-60", { 10436, 10437, 10438, 10435, 10439, 10440, 11121, 10809 } },
    },
    ["blackrock spire"] = {
        { "Lower", "55-60", { 9196, 9236, 9237, 10596, 10584, 9736, 10220, 10268, 9568 } },
        { "Upper", "59-60", { 9816, 10429, 10430, 10363, 16042, 16080 } },
    },
    ["scarlet monastery"] = {
        { "Graveyard", "30-38", { 3983, 4543 } },
        { "Library", "33-41", { 3974, 6487 } },
        { "Armory", "36-44", { 3975 } },
        { "Cathedral", "38-46", { 4542, 3977 } },
    },
}

-- Confirmed parent trash with a wing-specific NPC in ForeverDB Helper/Dungeons.lua.
local wingTrashIDs = {
    ["dire maul"] = {
        East = { 252891, 262890, 12803, 14926, 18332 },
        West = { 5759, 7910, 12808, 14677, 18333, 282712 },
        North = { 251452, 249428 },
    },
    stratholme = {
        ["Live (Main Gate)"] = { 16723, 8294, 10216, 10221, 10228, 14504 },
        ["Undead (Service Entrance)"] = {
            16710, 16671, 16685, 16697, 16714, 17682, 19275, 22393, 5758, 7910, 8251, 8270, 8300, 8317,
            10113, 10119, 10182, 10232, 10277, 10280, 10369, 10372, 11978, 12026, 12046, 12713,
        },
    },
    ["blackrock spire"] = {
        Lower = { 14513, 251451, 13070, 16685, 16736 },
        Upper = { 2246, 252939, 12607, 14510, 17683, 18335, 23197 },
    },
    ["scarlet monastery"] = {
        Graveyard = { 1206, 4633 },
        Library = { 3037, 3042, 3185, 4057, 4614 },
        Armory = { 5756, 10331, 10333, 4040, 4043, 4059, 4077, 4729 },
        Cathedral = { 7753, 8226, 10329, 262889, 863, 1990, 4054, 4067, 4074, 4718, 4725, 4727, 4732 },
    },
}

local namedTrashSources = {
    ["Stratholme: Live (Main Gate)"] = { ["Grand Crusader Dathrohan"] = { 13353, 14512, 12103, 13348, 12662, 13520 } },
    ["Blackrock Spire: Lower"] = {
        ["Spirestone Butcher"] = { 12608, 13286 }, ["Spirestone Battle Lord"] = { 13284 },
        ["Bannok Grimaxe"] = { 12621, 12634, 12637, 12838 }, ["Crystal Fang"] = { 13184, 13185, 13218 },
        ["Ghok Bashguud"] = { 13198, 13203, 13204 }, ["Spirestone Lord Magus"] = { 13261, 13282, 13283 },
    },
    ["Blackrock Spire: Upper"] = {
        ["Jed Runewatcher"] = { 12604, 12605, 12930 }, ["Goraluk Anvilcrack"] = { 12834, 12837, 13502, 18048 },
        ["Solakar Flamewreath"] = { 12589, 12603, 16695 },
    },
    ["Scarlet Monastery: Graveyard"] = {
        Ironspine = { 7688 }, ["Fallen Champion"] = { 7689, 7691 }, ["Azshir the Sleepless"] = { 7708, 7709 },
    },
}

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

local function addConfirmed(instance, name, loot, itemIDs, routes)
    for entry in (loot or ""):gmatch("[^;]+") do
        local id, source = entry:match("^(%d+):[^:]*:([^:]*)")
        id = tonumber(id)
        if id then
            itemIDs[id] = true
            if source == "f" then
                local route = routes and routes[id]
                if route then setSource(route.entry, route.name, id) else setSource(instance, name, id) end
            end
        end
    end
end

function DungeonLoot.catalog(data, itemText, getSources)
    local instances, byName, itemIDs = {}, {}, {}
    local split, shared = {}, {}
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
    local function entryFor(name, kind, npc, boss)
        local part = split[instanceKey(name)]
        if not part then return addInstance(name, kind) end
        if part.bosses[npc] or part.bosses[boss] then return part.bosses[npc] or part.bosses[boss] end
        if not part.shared then
            part.shared = addInstance(part.name .. ": Shared loot", kind, part.levels)
            shared[part.shared] = part.wingTrash
        end
        return part.shared
    end
    for _, instance in ipairs(data) do
        local key = instanceKey(instance.name)
        local parts = wings[key]
        if parts then
            local part = { name = instance.name, levels = instance.lv, bosses = {}, wingTrash = {}, routes = {} }
            split[key] = part
            for _, wing in ipairs(parts) do
                local name = instance.name .. ": " .. wing[1]
                local entry = addInstance(name, instance.kind, wing[2])
                entry.wingTrash = part.wingTrash
                for _, boss in ipairs(wing[3]) do part.bosses[boss] = entry end
                for _, id in ipairs(wingTrashIDs[key][wing[1]] or {}) do
                    part.routes[id] = { entry = entry, name = "Instance trash" }
                end
                for boss, ids in pairs(namedTrashSources[name] or {}) do
                    part.bosses[boss] = entry
                    for _, id in ipairs(ids) do
                        part.routes[id] = { entry = entry, name = boss }
                    end
                end
            end
        else
            addInstance(instance.name, instance.kind, instance.lv)
        end
        for _, boss in ipairs(instance.bosses) do
            local entry = entryFor(instance.name, instance.kind, boss.npc, boss.name)
            local part = split[key]
            if part and entry ~= part.shared then part.bosses[boss.name] = entry end
            addConfirmed(entry, boss.name, boss.loot, itemIDs)
        end
        if instance.trash then
            local part = split[key]
            addConfirmed(entryFor(instance.name, instance.kind), "Instance trash", instance.trash, itemIDs,
                part and part.routes)
        end
    end
    if getSources then
        for code in ("\n" .. itemText):gmatch("\n([%w]+)|") do
            local id = tonumber(code, 36)
            if id then itemIDs[id] = true end
        end
        for itemID in pairs(itemIDs) do
            for _, source in ipairs(getSources(itemID) or {}) do
                if source.type == "drop" and source.zoneId and source.zone and source.npc then
                    local kind = source.raid and "raid" or "dungeon"
                    local boss = source.npc == "Trash" and "Instance trash" or source.npc
                    local part = split[instanceKey(source.zone)]
                    local route = boss == "Instance trash" and part and part.routes[itemID]
                    local entry = route and route.entry or entryFor(source.zone, kind, source.npcId, source.npc)
                    boss = route and route.name or boss
                    if entry.wingTrash and boss == "Instance trash" then entry.wingTrash[itemID] = true end
                    setSource(entry, boss, itemID)
                end
            end
        end
    end
    for i = #instances, 1, -1 do
        local instance = instances[i]
        local wingTrash = shared[instance]
        local trash = wingTrash and instance.byBoss["instance trash"]
        if trash then
            for j = #trash.ids, 1, -1 do
                if wingTrash[trash.ids[j]] then table.remove(trash.ids, j) end
            end
            if #trash.ids == 0 then
                for j, group in ipairs(instance.groups) do
                    if group == trash then table.remove(instance.groups, j) break end
                end
            end
        end
        if wingTrash and #instance.groups == 0 then table.remove(instances, i) end
        table.sort(instance.groups, function(a, b) return a.name < b.name end)
    end
    table.sort(instances, function(a, b)
        if a.kind ~= b.kind then return a.kind == "dungeon" end
        if a.min ~= b.min then return a.min < b.min end
        if a.max ~= b.max then return a.max < b.max end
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
