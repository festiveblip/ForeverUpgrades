local _, ns = ...
local Scoring = {}
ns.Scoring = Scoring

Scoring.specs = { "Balance", "Feral Cat", "Feral Bear" }

local profiles = { Balance = "11:1", ["Feral Bear"] = "11:2" }
local cat = { ["3"] = 2.50, ["4"] = 2.20, ["31"] = 4.03, ["32"] = 2.25, ["36"] = 0.96, ["38"] = 1 }

local statKeys = {
    ITEM_MOD_AGILITY_SHORT = 3, ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_INTELLECT_SHORT = 5,
    ITEM_MOD_SPIRIT_SHORT = 6, ITEM_MOD_STAMINA_SHORT = 7, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 12,
    ITEM_MOD_DODGE_RATING_SHORT = 13, ITEM_MOD_HIT_RATING_SHORT = 31, ITEM_MOD_CRIT_RATING_SHORT = 32,
    ITEM_MOD_HASTE_RATING_SHORT = 36, ITEM_MOD_EXPERTISE_RATING_SHORT = 37,
    ITEM_MOD_ATTACK_POWER_SHORT = 38, ITEM_MOD_FERAL_ATTACK_POWER_SHORT = 38,
    ITEM_MOD_HEALING_DONE_SHORT = 41, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 42, ITEM_MOD_MANA_REGENERATION_SHORT = 43,
    ITEM_MOD_SPELL_POWER_SHORT = 45, ITEM_MOD_EXTRA_ARMOR_SHORT = 50, ITEM_MOD_BONUS_ARMOR_SHORT = 50,
    ITEM_MOD_NATURE_DAMAGE_SHORT = 86, ITEM_MOD_ARCANE_DAMAGE_SHORT = 89,
    RESISTANCE0_NAME = "armor", ITEM_MOD_ARMOR_SHORT = "armor",
}

local indexed = {}
for _, profile in pairs(profiles) do
    for _, mode in ipairs({ "lvl", "pve", "pvp" }) do
        local key = profile .. ":" .. mode
        local index = {}
        for _, ladder in pairs(ns.gearLadder[key] or {}) do
            for i = 1, #ladder, 7 do
                local id = tonumber(ladder:sub(i, i + 3), 36)
                local score = tonumber(ladder:sub(i + 5, i + 6), 36)
                if not index[id] or score > index[id] then index[id] = score end
                local twin = ns.gearItems[id] and ns.gearItems[id][3]
                if twin and twin ~= 0 and (not index[twin] or score > index[twin]) then index[twin] = score end
            end
        end
        indexed[key] = index
    end
end

function Scoring.mode(level, savedMode)
    if savedMode == "lvl" or savedMode == "pve" or savedMode == "pvp" then return savedMode end
    return level < 60 and "lvl" or "pve"
end

local function weight(weights, stat)
    return weights[tostring(stat)] or 0
end

local function liveScore(stats, weights)
    local total = 0
    for name, value in pairs(stats or {}) do
        local stat = statKeys[name]
        if stat then total = total + value * weight(weights, stat) end
    end
    return total
end

local function itemStats(id, weights, melee)
    local row = ns.gear[id]
    if not row then return nil end
    local stats, armor = row:match("^[^;]*;[^;]*;[^;]*;[^;]*;([^;]*);[^;]*;([^;]*)")
    if not stats then return nil end
    local total, hasHit = (tonumber(armor) or 0) * (weights.armor or 0), false
    for stat, value in stats:gmatch("(%d+):(%-?%d+)") do
        total = total + tonumber(value) * weight(weights, stat)
        hasHit = hasHit or stat == "31"
    end
    for token in (ns.gfExtra[id] or ""):gmatch("%S+") do
        local kind = token:sub(1, 1)
        if kind == "h" and not hasHit then
            total = total + (tonumber(token:sub(2)) or 0) * weight(weights, 31)
        elseif kind == "s" then
            for stat, value in token:gmatch("(%d+):([%d.]+)") do
                total = total + tonumber(value) * weight(weights, stat)
            end
        elseif kind == "p" then
            local stat, value, uses = token:match("^p(%d+):([%d.]+):(%a+)$")
            if uses and uses:find(melee and "[mp]" or "s") then
                total = total + tonumber(value) * weight(weights, stat)
            end
        end
    end
    return total
end

function Scoring.score(item, spec, mode)
    local profile = profiles[spec]
    local weights = profile and ns.gearWeights[profile][mode] or cat
    local exact = itemStats(item.id, weights, spec ~= "Balance")
    if not exact then
        return item.live and liveScore(item.live, weights) or nil
    end
    local listed = profile and indexed[profile .. ":" .. mode][item.id]
    if listed and math.abs(listed - exact) > 0.51 then exact = listed end
    if item.live and item.base then
        exact = exact + liveScore(item.live, weights) - liveScore(item.base, weights)
    end
    return exact
end
