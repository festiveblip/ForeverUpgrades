local ns = {}
for _, file in ipairs({ "Data/Gear.lua", "Data/GearSources.lua", "Data/HelperGear.lua", "Rules.lua", "Scoring.lua" }) do
    assert(loadfile("ForeverUpgrades/" .. file))("ForeverUpgrades", ns)
end

local function gear(key, slot, value, extra)
    local item = extra or {}
    item.id, item.key, item.slot, item.value = item.id or key, key, slot, value
    return item
end

local function selectGear(items)
    return ns.Rules.select(items, { "Balance" }, function(item) return item.value end)
end

local marks = selectGear({
    gear("equipped", "head", 20, { equipped = true }), gear("tie", "head", 20),
    gear("bank", "finger", 32, { id = 1, unique = true }), gear("duplicate", "finger", 32, { id = 1 }),
    gear("distinct", "finger", 16),
    gear("limited", "trinket", 30, { limit = 3 }), gear("sameLimit", "trinket", 24, { limit = 3 }),
    gear("other", "trinket", 16),
    gear("two", "hands", 40, { hand = "two" }),
    gear("main", "hands", 26, { hand = "main" }),
    gear("off", "hands", 17, { hand = "off" }),
})
assert(not marks.equipped and not marks.tie)
assert(marks.bank and marks.distinct and not marks.duplicate)
assert(marks.limited and marks.other and not marks.sameLimit)
assert(marks.main and marks.off and not marks.two)
marks = selectGear({
    gear("two", "hands", 40, { hand = "two" }),
    gear("main", "hands", 26, { hand = "main" }),
    gear("off", "hands", 13, { hand = "off" }),
})
assert(marks.two and not marks.off and not marks.main)
marks = selectGear({ gear("zero", "head", 0) })
assert(not marks.zero)
assert(ns.Rules.vendorValue(110, 100) and ns.Rules.vendorValue(65, 100))
assert(not ns.Rules.vendorValue(111, 100) and not ns.Rules.vendorValue(nil, 100))
assert(not ns.Rules.vendorValue(0, 100) and not ns.Rules.vendorValue(1, 0))

local scoring = ns.Scoring
assert(scoring.mode(59) == "lvl" and scoring.mode(60) == "pve" and scoring.mode(60, "pvp") == "pvp")
local notListed = { id = 25 }
assert(type(scoring.score(notListed, "Feral Bear", "lvl")) == "number")
local live = { id = -1, live = { ITEM_MOD_AGILITY_SHORT = 4, ITEM_MOD_STRENGTH_SHORT = 5 } }
assert(scoring.score(live, "Feral Cat", "pve") == 21)
assert(scoring.score(live, "Feral Bear", "pve") < 7)
assert(scoring.score(live, "Balance", "pve") == 0)
local suffix = { id = 25, live = { ITEM_MOD_AGILITY_SHORT = 4 }, base = {} }
assert(scoring.score(suffix, "Feral Cat", "pve") - scoring.score(notListed, "Feral Cat", "pve") == 10)
print("Rules and scoring: all assertions passed")

assert(loadfile("ForeverUpgrades/DungeonLoot.lua"))("ForeverUpgrades", ns)
local catalog = ns.DungeonLoot.catalog({
    { name = "Test Dungeon", kind = "dungeon", bosses = {
        { name = "First Boss", loot = "1:10:f;1:2:f;2:10:f;3:10:f;4:10:f;5:10:f;9:10:c" },
        { name = "Second Boss", loot = "1:10:f" },
    }, trash = "7:10:f" },
    { name = "Test Raid", kind = "raid", bosses = {} },
}, "\n6|Example\n", function(id)
    if id == 6 then return { { type = "drop", zoneId = 1, zone = "Test Raid", npc = "Raid Boss" } } end
end)
assert(#catalog == 2 and catalog[2].groups[1].ids[1] == 6)
local checked = {}
local gainsByItem = { ["1"] = { 0.05, 0, 12 }, ["2"] = { -1, 0, 0.01 }, ["3"] = { 8 }, ["7"] = { 3 } }
local api = { UPGRADE_GAIN = 0.05, GetGain = function(link, index, opts)
    assert(opts.carried == false)
    checked[link] = (checked[link] or 0) + 1
    local gains = gainsByItem[link]
    return gains and gains[index], link == "3"
end }
local function resolve(id)
    assert(id ~= 9)
    if id == 5 then return nil, true end
    return { name = tostring(id), link = tostring(id) }
end
local groups, count, loading = ns.DungeonLoot.upgrades(catalog[1], resolve, function(link, spec, carried)
    local indexes = { Balance = 1, ["Feral Cat"] = 2, ["Feral Bear"] = 3 }
    return scoring.flbVerdict(api, { index = indexes[spec], compare = "bank" }, link, carried)
end)
assert(#groups == 3 and count == 2 and loading)
assert(groups[1].name == "First Boss" and #groups[1].items == 1)
assert(groups[2].name == "Instance trash" and groups[2].items[1].link == "7")
assert(groups[3].name == "Second Boss" and groups[3].items[1] == groups[1].items[1])
assert(groups[1].items[1].gains[1] == 0.05 and not groups[1].items[1].gains[2]
    and groups[1].items[1].gains[3] == 12)
assert(checked["1"] == 3 and not checked["5"])
print("Dungeon loot: confirmed sources, boss groups, pending data and prospective FLB verdicts passed")
