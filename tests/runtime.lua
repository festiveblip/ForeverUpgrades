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
    GetItemInfoInstant = function() return nil, nil, nil, "INVTYPE_HEAD", nil, 4, 2 end,
    GetItemInfo = function() return "Hat", nil, nil, nil, 1 end,
    GetItemUniqueness = function() return 0, 0 end,
    GetItemStats = function(link)
        local power = tonumber(link:match(":(%d+)$"))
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

local function button()
    local host = { icons = {} }
    function host:CreateTexture()
        local icon = {}
        self.icons[#self.icons + 1] = icon
        icon.SetSize, icon.ClearAllPoints, icon.SetTexture = function() end, function() end, function() end
        icon.SetPoint = function(object, point) object.point = point end
        icon.SetShown = function(object, show) object.shown = show end
        return icon
    end
    return { _textOverlay = host }, host.icons
end

local stockButton, stockIcons = button()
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

worn[1], bags[0][1], bags[6][1] = 900001, 900002, 900003
event("ADDON_LOADED", "ForeverUpgrades")
event("PLAYER_LOGIN")
local bagButton, bagIcons = button()
overlay(bagButton, { bag = 0, slot = 1, info = C_Container.GetContainerItemInfo(0, 1) })
assert(#bagIcons == 2 and bagIcons[1].shown and bagIcons[2].shown, "bag winner and vendor marker")
assert(bagIcons[1].point == "TOPRIGHT" and bagIcons[2].point == "BOTTOMRIGHT",
    "Ellesmere winner avoids the item level and leaves the vendor marker visible")
ContainerFrameCombinedBags:UpdateItems()
assert(stockIcons[2].shown, "stock bag post-hook paints the same winner")
assert(stockIcons[2].point == "TOPLEFT" and stockIcons[1].point == "TOPRIGHT", "stock anchors are unchanged")

playerBank = true
event("BANKFRAME_OPENED")
assert(not bagIcons[1].shown and bagIcons[2].shown, "bank item outranks bag")
assert(bagIcons[2].point == "TOPRIGHT", "vendor marker returns to the top when the winner changes")
local bankButton, bankIcons = button()
overlay(bankButton, { bag = 6, slot = 1, info = C_Container.GetContainerItemInfo(6, 1) })
assert(#bankIcons == 2 and bankIcons[1].shown, "bank winner")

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
overlay(bankButton, { bag = 6, slot = 1 })
assert(not bankIcons[1].shown and not bankIcons[2].shown, "empty reused bank button")
TSM_API = nil
event("BAG_UPDATE_DELAYED")
assert(not bagIcons[2].shown, "no TSM hides vendor marker")
print("Mock runtime: Ellesmere/stock bags, bank cache, tooltip, recycling and missing TSM passed")
