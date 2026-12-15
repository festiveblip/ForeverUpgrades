local ns, scripts, registered = {}, {}, {}
local timers, worn, bags = {}, {}, { [0] = {}, [6] = {} }
local playerBank, overlay

CreateFrame = function()
    return {
        RegisterEvent = function(_, event) registered[event] = true end,
        SetScript = function(_, event, callback) scripts[event] = callback end,
    }
end
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
Enum = { BagIndex = { Backpack = 0, CharacterBankTab_1 = 6 }, BankType = { Character = 0 } }
C_Bank = {
    CanViewBank = function() return playerBank end,
    FetchPurchasedBankTabIDs = function() return { 6 } end,
}
C_Container = {
    GetContainerNumSlots = function() return 2 end,
    GetContainerItemInfo = function(bag, slot)
        local id = bags[bag][slot]
        return id and { itemID = id, hyperlink = "item:" .. id, isBound = false }
    end,
}
C_Item = {
    GetItemInfoInstant = function(id)
        return nil, nil, nil, id == 900004 and "INVTYPE_CHEST" or "INVTYPE_HEAD", nil, 4, 2
    end,
    GetItemInfo = function() return "Hat", nil, nil, nil, 1 end,
    GetItemUniqueness = function() return 0, 0 end,
    GetItemStats = function(link)
        local power = tonumber(link:match(":(%d+)$"))
        if power == 900004 then return { ITEM_MOD_SPELL_POWER_SHORT = 10 } end
        return { ITEM_MOD_AGILITY_SHORT = power, ITEM_MOD_INTELLECT_SHORT = power }
    end,
}
C_PlayerInfo = { CanUseItem = function() return true end }
GetInventoryItemLink = function(_, slot) return worn[slot] and "item:" .. worn[slot] end
UnitClass = function() return "Druid", "DRUID" end
UnitLevel = function() return 60 end
UnitFactionGroup = function() return "Horde" end
TSM_API = {
    ToItemString = function(link) return link end,
    GetCustomPriceValue = function(source) return source == "DBMarket" and 105 or 100 end,
}
EUI_Bags = { RegisterItemOverlayIcon = function(_, callback) overlay = callback end }
hooksecurefunc = function(object, method, callback)
    local original = object[method]
    object[method] = function(self)
        original(self)
        callback(self)
    end
end
local tipUpdate
TooltipDataProcessor = { AddTooltipPostCall = function(_, callback) tipUpdate = callback end }
Enum.TooltipDataType = { Item = 0 }
GameTooltip = { HookScript = function() end }
ItemRefTooltip = GameTooltip
SlashCmdList = {}

local function event(name, ...)
    assert(registered[name], name)
    scripts.OnEvent(nil, name, ...)
    local batch = timers
    timers = {}
    for _, callback in ipairs(batch) do callback() end
end

local function button(height)
    local host = { icons = {}, GetWidth = function() return 32 end, GetHeight = function() return height or 32 end }
    function host:CreateTexture()
        local icon = {}
        self.icons[#self.icons + 1] = icon
        icon.ClearAllPoints, icon.SetColorTexture = function() end, function() end
        icon.SetSize = function(object, size) object.size = size end
        icon.SetTexture = function(object, path) object.name = path:match("[^\\]+$") end
        icon.SetPoint = function(object, point, _, _, x) object.point, object.x = point, x end
        icon.SetShown = function(object, show) object.shown = show end
        return icon
    end
    return { _textOverlay = host }, host.icons
end

local function shown(icons)
    local names = {}
    for _, icon in ipairs(icons) do
        if icon.shown and icon.name then names[#names + 1] = icon.name end
    end
    return table.concat(names, ",")
end

local druidIcons = "Spell_Nature_StarFall,Ability_Druid_CatForm,Ability_Racial_BearForm"
local coin = "INV_Misc_Coin_01"
local stockButton, stockIcons = button()
stockButton.GetWidth = stockButton._textOverlay.GetWidth
stockButton.GetHeight = stockButton._textOverlay.GetHeight
stockButton.CreateTexture = function(self, ...) return self._textOverlay:CreateTexture(...) end
stockButton.GetBagID = function() return 0 end
stockButton.GetID = function() return 1 end
ContainerFrameCombinedBags = {
    EnumerateValidItems = function() return ipairs({ stockButton }) end,
    IsShown = function() return true end,
    UpdateItems = function() end,
}

local files = {
    "Data/Gear.lua", "Data/GearSources.lua", "Data/HelperGear.lua", "Rules.lua", "Scoring.lua", "Addon.lua",
}
for _, file in ipairs(files) do assert(loadfile("ForeverUpgrades/" .. file))("ForeverUpgrades", ns) end

worn[1], bags[0][1], bags[6][1], bags[0][2] = 900001, 900002, 900003, 900004
event("ADDON_LOADED", "ForeverUpgrades")
event("PLAYER_LOGIN")
local bagButton, bagIcons = button()
overlay(bagButton, { bag = 0, slot = 1, info = C_Container.GetContainerItemInfo(0, 1) })
assert(shown(bagIcons) == druidIcons .. "," .. coin, "bag winner and vendor marker")
assert(bagIcons[1].point == "BOTTOM" and bagIcons[3].point == "BOTTOM" and bagIcons[5].point == "BOTTOM"
    and bagIcons[1].x < bagIcons[3].x and bagIcons[3].x < bagIcons[5].x and bagIcons[7].point == "TOPRIGHT",
    "Ellesmere winner avoids the item level and leaves the vendor marker visible")
ContainerFrameCombinedBags:UpdateItems()
assert(shown(stockIcons) == coin .. "," .. druidIcons, "stock bag post-hook paints the same winner")
assert(stockIcons[1].point == "TOPRIGHT" and stockIcons[2].point == "BOTTOM", "stock markers stay separated")

playerBank = true
event("BANKFRAME_OPENED")
assert(shown(bagIcons) == coin and not bagIcons[1].shown, "bank item outranks bag")
local bankButton, bankIcons = button(20)
overlay(bankButton, { bag = 6, slot = 1, info = C_Container.GetContainerItemInfo(6, 1) })
assert(shown(bankIcons) == druidIcons .. "," .. coin, "bank winner")
assert(bankIcons[1].size + bankIcons[7].size + 2 <= 20, "coin fits above the badges on a short icon")

local lines = {}
GameTooltip.GetOwner = function() return bankButton end
GameTooltip.GetItem = function() return "Hat", "item:900003" end
GameTooltip.AddLine = function(_, line) lines[#lines + 1] = line end
tipUpdate(GameTooltip)
tipUpdate(GameTooltip)
assert(#lines == 2 and lines[1]:match("Vendor value"))
assert(lines[2] == "Best owned: Balance, Feral Cat, Feral Bear")

playerBank = false
event("BANKFRAME_CLOSED")
assert(ForeverUpgradesDB.bank[6][1] == "item:900003" and not bagIcons[1].shown)
overlay(bankButton, { bag = 0, slot = 2, info = C_Container.GetContainerItemInfo(0, 2) })
assert(shown(bankIcons) == "Spell_Nature_StarFall," .. coin and bankIcons[1].x == 0
    and not bankIcons[3].shown and not bankIcons[5].shown, "reused button shows only the Balance badge")
overlay(bankButton, { bag = 6, slot = 1 })
assert(shown(bankIcons) == "" and not bankIcons[1].shown, "empty reused bank button")
TSM_API = nil
event("BAG_UPDATE_DELAYED")
assert(shown(bagIcons) == "", "no TSM hides vendor marker")
print("Mock runtime: Ellesmere/stock bags, bank cache, tooltip, recycling and missing TSM passed")
