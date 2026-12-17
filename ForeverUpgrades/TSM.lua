local _, ns = ...

local function tableOrEmpty(value)
    return type(value) == "table" and value or {}
end

local function call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end

local function playerKeys()
    if not (_G.UnitName and Enum.GameRule and _G.C_GameRules and _G.C_GameRules.IsGameRuleActive) then return end
    local name, surname = _G.UnitName("player")
    local faction = UnitFactionGroup("player")
    if not name or not faction then return end
    if surname then
        name = name .. _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
    end
    local rule, active = Enum.GameRule, _G.C_GameRules.IsGameRuleActive
    local realm = active(rule.HardcoreRuleset) and "Hardcore"
    if not realm then
        local rp, pvp = active(rule.RPRuleset), active(rule.PvPRuleset)
        realm = rp and (pvp and "Roleplay PvP" or "Roleplay") or (pvp and "PvP" or "Normal")
    end
    local factionRealm = faction .. " - " .. realm
    return name .. " - " .. factionRealm, factionRealm
end

local function setting(operations, operation, key)
    local seen = {}
    while true do
        local target = operations[operation.relationships[key]]
        if type(target) ~= "table" then return operation[key] end
        if type(target.relationships) ~= "table" or seen[target] then return end
        seen[operation], operation = true, target
    end
end

function ns.TSMExpiration(link)
    local api, tsm = TSM_API, _G.TradeSkillMasterDB
    if not api or type(tsm) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then return end
    local item = call(api.ToItemString, link)
    if type(item) ~= "string" then return end
    local path = call(api.GetGroupPathByItem, item)
    local profile = path and call(api.GetActiveProfile)
    if type(profile) ~= "string" then return end

    local prefix = "p@" .. profile .. "@userData@"
    local group = tableOrEmpty(tableOrEmpty(tsm[prefix .. "groups"])[path])
    local names = tableOrEmpty(group.Auctioning)
    if not names[1] then return end
    local items = tableOrEmpty(tsm[prefix .. "items"])
    if items[item] ~= path then
        local base = item:match("^i:%d+")
        if not base then return end
        local bonuses = tonumber(item:match("^i:%d+:[^:]*:(%d+):"))
        local level = bonuses and bonuses > 0 and call(api.GetCustomPriceValue, "ItemLevel", item)
        local levelItem = level and base .. "::i" .. level
        item = levelItem and items[levelItem] == path and levelItem or base
        if items[item] ~= path then return end
    end
    local operationKey = tsm["g@ @coreOptions@globalOperations"] and "g@ @userData@sharedOperations"
        or prefix .. "operations"
    local settings = tsm[operationKey]
    local operations = tableOrEmpty(tableOrEmpty(settings).Auctioning)
    local count = call(api.GetCustomPriceValue, "NumExpires", item)
    if type(count) ~= "number" or count <= 0 then return end
    local characterKey, factionRealm = playerKeys()
    if not characterKey then return end
    local highest
    for _, name in ipairs(names) do
        local op = tableOrEmpty(operations[name])
        if type(op.relationships) ~= "table" then return end
        local ignored = tableOrEmpty(op.ignorePlayer)[characterKey] or tableOrEmpty(op.ignoreFactionrealm)[factionRealm]
        if not ignored then
            local cap = call(api.GetCustomPriceValue, setting(operations, op, "postCap"), item)
            if cap and cap > 0 and cap <= 50000 then
                local limit = call(api.GetCustomPriceValue, setting(operations, op, "maxExpires"), item)
                if limit and limit > 50000 then limit = nil end
                if not limit or limit <= 0 or count < limit then return end
                highest = math.max(highest or 0, limit)
            end
        end
    end
    if highest then return count, highest end
end
