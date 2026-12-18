local addonName, ns = ...
local Rules, Scoring = ns.Rules, ns.Scoring
local frame = CreateFrame("Frame")
local db, bankOpen, queued, ready, ellesmere
local marks, marksByLink, itemMeta, priceCache, itemRequests = {}, {}, {}, {}, {}
local cosmetics = {}
local ownedBySlot, prospects, scoringMode = {}, {}
local scoringAPI, scoringLines
local weaponVerdict, ownedVerdict, equippedVerdict
local buttons = setmetatable({}, { __mode = "k" })
local tooltipOwners = setmetatable({}, { __mode = "kv" })
local stock = setmetatable({}, { __mode = "k" })
local markedTips = setmetatable({}, { __mode = "k" })
local paperDoll, ellesmereItemLevelHook, flyoutHook
local specIcons = Scoring.icons

local groups = {
    INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder",
    INVTYPE_CLOAK = "back", INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest",
    INVTYPE_WRIST = "wrist", INVTYPE_HAND = "gloves", INVTYPE_WAIST = "waist",
    INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger",
    INVTYPE_TRINKET = "trinket", INVTYPE_RELIC = "relic", INVTYPE_WEAPON = "hands",
    INVTYPE_WEAPONMAINHAND = "hands", INVTYPE_WEAPONOFFHAND = "hands",
    INVTYPE_HOLDABLE = "hands", INVTYPE_2HWEAPON = "hands",
}

local equippedGroups = {
    "head", "neck", "shoulder", false, "chest", "waist", "legs", "feet", "wrist",
    "gloves", "finger", "finger", "trinket", "trinket", "back", "hands", "hands", "relic",
}
local equippedSlots = {
    "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "Back", "MainHand", "SecondaryHand", "Ranged", "Tabard",
}

local bagNames = { "Backpack", "Bag_1", "Bag_2", "Bag_3", "Bag_4", "ReagentBag", "Keyring" }
local function slotKey(bag, slot)
    return bag .. ":" .. slot
end

local function readable(value)
    return not canaccessvalue or canaccessvalue(value)
end

local function itemString(link)
    if readable(link) and type(link) == "string" then return link:match("item:[%-:%d]+") end
end

local function itemID(link)
    local value = itemString(link)
    return value and tonumber(value:match("^item:(%d+)"))
end

local function itemKey(link)
    local key = itemString(link)
    if not key then return end
    local fields = {}
    for field in (key:sub(6) .. ":"):gmatch("([^:]*):") do
        fields[#fields + 1] = tonumber(field) or 0
    end
    -- Unique ID, link level, and viewer spec do not identify the gear variant.
    for i = 8, math.min(10, #fields) do fields[i] = 0 end
    while fields[#fields] == 0 do fields[#fields] = nil end
    return "item:" .. table.concat(fields, ":")
end

local function hasSuffix(key)
    local suffix = key:match("^item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-]?%d+)")
    return (tonumber(suffix) or 0) ~= 0
end

local function escapePattern(value)
    return value:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

local spellPatterns = {}
for _, kind in ipairs({ "SPELL_DAMAGE", "SPELL_POWER" }) do
    local stat = "ITEM_MOD_" .. (kind == "SPELL_DAMAGE" and "SPELL_DAMAGE_DONE" or kind)
    local label = _G[stat .. "_SHORT"]
    if label then spellPatterns[#spellPatterns + 1] = "^%+(%d+)%s+" .. escapePattern(label) .. "$" end
    for _, format in pairs({ _G[stat], _G["TOOLTIP_ITEM_STAT_" .. kind .. "_INCREASE"] }) do
        local template = format:gsub("%%1%$d", "\001"):gsub("%%[ds]", "\001")
        spellPatterns[#spellPatterns + 1] = "^" .. escapePattern(template):gsub("\001", "(%%d+)") .. "$"
    end
end

local function tooltipSpellDamage(link)
    local api = _G.C_TooltipInfo
    local data = api and api.GetHyperlink and api.GetHyperlink(link)
    if not data then return end
    local util = _G.TooltipUtil
    if util and util.SurfaceArgs then util.SurfaceArgs(data) end
    if not data.lines or #data.lines == 0 then return end
    local total = 0
    for _, line in ipairs(data.lines) do
        if readable(line.leftText) and type(line.leftText) == "string" then
            local text = line.leftText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            for _, pattern in ipairs(spellPatterns) do
                local amount = tonumber(text:match(pattern))
                if amount then
                    total = total + amount
                    break
                end
            end
        end
    end
    return total
end

local function requestItem(id)
    if id and itemRequests[id] == nil then
        itemRequests[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
end

local function isCosmetic(id)
    if not id then return false end
    if cosmetics[id] == nil then
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
        if class ~= nil then cosmetics[id] = class == 4 and subclass == 5 end
    end
    return cosmetics[id]
end

local function describe(link)
    local id = itemID(link)
    if not id or isCosmetic(id) then return end
    local cached = itemMeta[link]
    if cached ~= nil then return cached or nil end
    itemMeta[link] = false
    local _, _, _, loc, _, class, subclass = C_Item.GetItemInfoInstant(id)
    if not loc then
        requestItem(id)
        return
    end
    local group = groups[loc]
    if not group then return end
    local name, _, _, _, level = C_Item.GetItemInfo(link)
    if not name then
        requestItem(id)
        return
    end
    local extra = ns.gearItems[id]
    local limit, max = C_Item.GetItemUniqueness(id)
    local hand
    if group == "hands" then
        if loc == "INVTYPE_2HWEAPON" then hand = "two"
        elseif loc == "INVTYPE_HOLDABLE" or loc == "INVTYPE_WEAPONOFFHAND" then hand = "off"
        else hand = "main" end
    end
    local key = itemString(link)
    local baseLink = "item:" .. id
    local suffix = hasSuffix(key)
    local baseName = not suffix and key ~= baseLink and C_Item.GetItemInfo(id)
    local variant = suffix or baseName and baseName ~= (link:match("|h%[(.-)%]|h") or name)
    local live, base, tooltipSpellDelta, missingSuffix
    if variant or not ns.gear[id] then
        local statLink = key:gsub("^(item:%d+):%-?%d+", "%1:0", 1)
        live = C_Item.GetItemStats(statLink)
        if variant then
            if ns.gear[id] then base = C_Item.GetItemStats(baseLink) end
            if Scoring.liveSpellDamage(live) == Scoring.liveSpellDamage(base) then
                local variantSpell = tooltipSpellDamage(statLink)
                local baseSpell = not ns.gear[id] and 0 or tooltipSpellDamage(baseLink)
                if variantSpell and baseSpell and variantSpell ~= baseSpell then
                    tooltipSpellDelta = variantSpell - baseSpell
                end
            end
            if ns.gear[id] and (not live or not base) then
                missingSuffix = suffix and not tooltipSpellDelta
                live, base = nil, nil
            end
        end
    end
    cached = {
        id = id, slot = group, hand = hand, level = level, class = class, subclass = subclass,
        unique = extra and extra[4] == 1,
        limit = limit and limit ~= 0 and limit or extra and extra[5] ~= 0 and extra[5] or nil,
        limitMax = max, live = live, base = base, tooltipSpellDelta = tooltipSpellDelta, missingSuffix = missingSuffix,
    }
    itemMeta[link] = cached
    return cached
end

local function include(items, link, key, equipped, knownSlot, knownID)
    if isCosmetic(itemID(link) or knownID) then return end
    local meta = describe(link)
    if not meta then
        local id = itemID(link) or knownID
        if id then
            local group = knownSlot or groups[select(4, C_Item.GetItemInfoInstant(id))]
            if group then
                items[#items + 1] = { id = id, key = key, slot = group, link = link, unresolved = true }
            end
        end
        return
    end
    if not equipped then
        local extra, side = ns.gearItems[meta.id], UnitFactionGroup("player")
        if extra and (extra[2] == "a" and side ~= "Alliance" or extra[2] == "h" and side ~= "Horde") then return end
        local playerLevel = UnitLevel("player")
        if meta.level > playerLevel or not C_PlayerInfo.CanUseItem(meta.id) then return end
        local prof = ns.prof.DRUID
        local level
        if meta.class == 2 then level = prof.weapon[meta.subclass] or math.huge end
        if meta.class == 4 and meta.subclass >= 1 and meta.subclass <= 6 then
            level = prof.armor[meta.subclass] or math.huge
        end
        if level and level > playerLevel then return end
    end
    items[#items + 1] = setmetatable({ link = link, key = key, equipped = equipped }, { __index = meta })
end

local function score(item, spec)
    if item.unresolved then return end
    return Scoring.score(item, spec, scoringMode)
end

local weaponHands = {
    INVTYPE_2HWEAPON = "two", INVTYPE_WEAPON = "main",
    INVTYPE_WEAPONMAINHAND = "main", INVTYPE_HOLDABLE = "off",
}

local function weaponHand(link)
    local id = itemID(link)
    return id and weaponHands[select(4, C_Item.GetItemInfoInstant(id))]
end

local function flbItem(link, slot, knownID)
    local id = itemID(link) or knownID
    if not id then return end
    if not slot then
        local loc = select(4, C_Item.GetItemInfoInstant(id))
        if not loc then
            requestItem(id)
            return nil, true
        end
        slot = groups[loc]
    end
    if not slot or slot == "hands" then return end
    local extra = ns.gearItems[id]
    local limit, max
    if C_Item.GetItemUniqueness then limit, max = C_Item.GetItemUniqueness(id) end
    if not link then requestItem(id) end
    return {
        id = id, link = link, slot = slot,
        unique = extra and extra[4] == 1 or C_Item.GetItemUniquenessByID and C_Item.GetItemUniquenessByID(id),
        limit = limit and limit ~= 0 and limit or extra and extra[5] ~= 0 and extra[5] or nil,
        limitMax = max,
    }
end

local function flbVerdict(link, spec, carried)
    if isCosmetic(itemID(link)) then return false end
    local hand = weaponVerdict and weaponHand(link)
    if hand then return weaponVerdict(spec, link, hand, carried) end
    if not carried then
        if ownedVerdict then
            local item, loading = flbItem(link)
            if item then return ownedVerdict(spec, item) end
            return false, nil, loading
        end
        return false
    end
    local badge, gain, loading = Scoring.flbVerdict(scoringAPI, scoringLines[spec], link, carried)
    local id = loading and itemID(link)
    if id then requestItem(id) end
    return badge, gain, loading
end

local function flbSpecs(link, carried)
    if not itemID(link) then return end
    local specs = {}
    for _, spec in ipairs(Scoring.specs) do
        if flbVerdict(link, spec, carried) then specs[#specs + 1] = spec end
    end
    if #specs > 0 then return specs end
end

local function prospectiveSpecs(link)
    local key = itemString(link)
    if not key or not scoringMode then return end
    if prospects[key] ~= nil then return prospects[key] or nil end
    if scoringAPI then
        prospects[key] = flbSpecs(link, false) or false
        return prospects[key] or nil
    end
    local candidates = {}
    include(candidates, link, "candidate", false)
    local candidate = candidates[1]
    if candidate and not candidate.unresolved then
        local pool = ownedBySlot[candidate.slot] or {}
        pool[#pool + 1] = candidate
        prospects[key] = Rules.select(pool, Scoring.specs, score).candidate or false
        pool[#pool] = nil
    else
        prospects[key] = false
    end
    return prospects[key] or nil
end

local function boundFlag(value)
    if readable(value) and type(value) == "boolean" then return value end
end

local function bagRecord(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not readable(info) or not info or not readable(info.itemID) then return end
    local link = readable(info.hyperlink) and info.hyperlink
    if not link then link = C_Container.GetContainerItemLink(bag, slot) end
    if itemID(link) then
        local bound = boundFlag(info.isBound)
        if bound ~= nil then return link, bound, nil, "C_Container.GetContainerItemInfo.isBound" end
        if C_Item.IsBound and _G.ItemLocation and _G.ItemLocation.CreateFromBagAndSlot then
            local ok, value = pcall(C_Item.IsBound, _G.ItemLocation:CreateFromBagAndSlot(bag, slot))
            if ok then bound = boundFlag(value) end
            return link, bound, nil, "container isBound unavailable → C_Item.IsBound"
        end
        return link, nil, nil, "container isBound and C_Item.IsBound unavailable"
    end
    return nil, nil, info.itemID
end

local function scanBank()
    local purchased, viewed = {}, {}
    for _, kind in ipairs({ "Character", "Account" }) do
        local bankType = Enum.BankType[kind]
        if bankType and C_Bank.CanViewBank(bankType) then
            local tabs = C_Bank.FetchPurchasedBankTabIDs(bankType)
            if tabs and #tabs > 0 then
                viewed[kind] = true
                for _, bag in ipairs(tabs) do purchased[bag] = true end
            end
        end
    end
    for kind in pairs(viewed) do
        for i = 1, 9 do
            local id = Enum.BagIndex[kind .. "BankTab_" .. i]
            if id and not purchased[id] then db.bank[id] = nil end
        end
    end
    for bag in pairs(purchased) do
        local slots = C_Container.GetContainerNumSlots(bag)
        if slots and slots > 0 then
            local tab, complete = {}, true
            for slot = 1, slots do
                local link, _, unresolved = bagRecord(bag, slot)
                tab[slot] = link
                if unresolved then complete = false end
            end
            if complete then db.bank[bag] = tab end
        end
    end
end

local valueIcons = {
    vendor = "Interface\\Icons\\INV_Misc_Coin_01",
    disenchant = "Interface\\Icons\\INV_Enchant_Disenchant",
}

local function disenchantable(link)
    local id = itemID(link)
    if not id or isCosmetic(id) then return false end
    local _, _, _, loc, _, class = C_Item.GetItemInfoInstant(id)
    if loc == nil then
        requestItem(id)
        return false
    end
    if (class ~= 2 and class ~= 4) or loc == "" or loc == "INVTYPE_NON_EQUIP"
        or loc == "INVTYPE_BODY" or loc == "INVTYPE_TABARD" then return false end
    local quality = select(3, C_Item.GetItemInfo(link))
    if quality == nil then requestItem(id) end
    return quality and quality >= 2 and quality < 5
end

local function valueMarker(state, specs)
    local link, bound = state.link, state.bound
    local key = itemString(link)
    if not key then return end
    local api = TSM_API
    if not api or not api.ToItemString or not api.GetCustomPriceValue then return end
    local prices = priceCache[key]
    if not prices then
        local ok, item = pcall(api.ToItemString, link)
        if not ok or not item then return end
        local function price(source)
            local success, value = pcall(api.GetCustomPriceValue, source, item)
            if success then return value end
        end
        prices = { market = price("DBMarket"), vendor = price("VendorSell") }
        if disenchantable(link) then prices.destroy = price("Destroy") end
        priceCache[key] = prices
    end
    if state.prospective and bound ~= true and Enum.ItemBind then
        local bindType = select(14, C_Item.GetItemInfo(link))
        if bindType ~= nil and bindType == Enum.ItemBind.OnAcquire then bound = true end
    end
    if not specs and Rules.disenchantValue(prices.destroy, prices.market, prices.vendor, bound) then
        return "disenchant", prices, bound
    end
    if bound == false and Rules.vendorValue(prices.market, prices.vendor) then return "vendor" end
end

local function anchor(icon, host, point, x, y)
    icon:ClearAllPoints()
    icon:SetPoint(point, host, point, x, y)
end

local function paintSpecs(state, specs, point, y)
    local badges = state.badges
    if not specs and not badges then return end
    if not badges then
        badges = {}
        state.badges = badges
    end
    local count = specs and #specs or 0
    if count > 0 then
        local size = math.min(10, math.floor((state.host:GetWidth() - count - 1) / count))
        if size < 3 then size = 5 end
        for i, spec in ipairs(specs) do
            local badge = badges[i]
            if not badge then
                local border = state.host:CreateTexture(nil, "OVERLAY", nil, 6)
                local icon = state.host:CreateTexture(nil, "OVERLAY", nil, 7)
                border:SetColorTexture(0.04, 0.04, 0.04, 1)
                icon:SetPoint("TOPLEFT", border, "TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
                badge = { border = border, icon = icon }
                badges[i] = badge
            end
            badge.border:SetSize(size, size)
            anchor(badge.border, state.host, point, (i - (count + 1) / 2) * (size + 1), y)
            badge.icon:SetTexture(specIcons[spec])
        end
    end
    for i, badge in ipairs(badges) do
        badge.border:SetShown(i <= count)
        badge.icon:SetShown(i <= count)
    end
end

local function specsForState(state)
    if state.prospective then return prospectiveSpecs(state.link) end
    local selected = marks[state.key]
    return selected and itemKey(selected.link) == itemKey(state.link) and selected.specs
end

local function expirationMarker(state)
    if state.bound == false and itemString(state.link) then return ns.TSMExpiration(state.link) end
end

local function paint(state)
    local specs = ready and db.enabled and specsForState(state)
    local value = ready and db.enabled and valueMarker(state, specs)
    local expired = ready and db.enabled and expirationMarker(state)
    local itemLevel = state.equipped and _G.EllesmereUIDB
    local top = state.equipped and not (itemLevel and itemLevel.charSheetItemLevelPos == "icontop")
    paintSpecs(state, specs, top and "TOP" or "BOTTOM", top and -1 or 1)
    if value and not state.valueIcon then
        state.valueIcon = state.host:CreateTexture(nil, "OVERLAY", nil, 7)
    end
    local height = state.host:GetHeight()
    local room = height > 0 and height - (specs and 12 or 2) or 27
    local size = math.max(1, math.min(13, value and expired and math.floor((room - 1) / 2) or room))
    if value then
        local bottom = state.equipped and not top
        anchor(state.valueIcon, state.host, bottom and "BOTTOMRIGHT" or "TOPRIGHT", -1, bottom and 1 or -1)
        state.valueIcon:SetTexture(valueIcons[value])
        state.valueIcon:SetSize(size, size)
    end
    if state.valueIcon then state.valueIcon:SetShown(not not value) end
    if expired then
        if not state.expireIcon then
            state.expireIcon = state.host:CreateTexture(nil, "OVERLAY", nil, 7)
            state.expireIcon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
        end
        anchor(state.expireIcon, state.host, "TOPRIGHT", -1, value and -2 - size or -1)
        state.expireIcon:SetSize(size, size)
    end
    if state.expireIcon then state.expireIcon:SetShown(not not expired) end
end

function ns.PaintAcquisition(button, link, bound, owner, icon)
    if not button then return end
    local state = buttons[button]
    if not state then
        if not itemString(link) then return end
        local host = button
        if icon then
            host = CreateFrame("Frame", nil, button)
            host:SetAllPoints(icon)
            host:SetFrameLevel(button:GetFrameLevel() + 1)
        end
        state = { host = host, prospective = true }
        buttons[button] = state
    end
    if owner then tooltipOwners[owner] = button end
    state.link, state.bound = link, bound
    paint(state)
end

local function render(button, host, bag, slot, link, bound, isStock, boundSource)
    if not host then return end
    local state = buttons[button]
    if not state then
        state = { host = host }
        buttons[button] = state
    end
    state.key = bag and slot and slotKey(bag, slot)
    state.link, state.bound = link, bound
    state.bag, state.slot, state.stock = bag, slot, isStock
    state.boundSource = boundSource
    paint(state)
end

local function euiPaint(button, data)
    local info, link = data.info, data.itemLink
    local bound, source = nil, "EllesmereUI info.isBound unavailable"
    if readable(info) and type(info) == "table" then
        bound = boundFlag(info.isBound)
        if bound ~= nil then source = "EllesmereUI info.isBound" end
        if not itemString(link) then link = info.hyperlink end
    end
    if bound == nil and itemString(link) and data.bag and data.slot and data.slot > 0 then
        local live, liveBound, _, liveSource = bagRecord(data.bag, data.slot)
        if itemKey(live) == itemKey(link) then
            bound, source = liveBound, source .. " → " .. (liveSource or "container lookup unavailable")
        end
    end
    render(button, button._textOverlay, data.bag, data.slot, link, bound, false, source)
end

local function stockPaint(container)
    for _, button in container:EnumerateValidItems() do
        local bag, slot = button:GetBagID(), button:GetID()
        local link, bound, _, source = bagRecord(bag, slot)
        render(button, button, bag, slot, link, bound, true, source)
    end
end

local function flyoutItem(location)
    if not readable(location) or type(location) ~= "number" or location < 0
        or location >= (_G.EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION or math.huge) then return end
    local unpackLocation = _G.EquipmentManager_UnpackLocation
    local player, bank, bags, slot, bag
    if _G.EquipmentManager_GetLocationData then
        local data = _G.EquipmentManager_GetLocationData(location)
        player, bank, bags, slot, bag = data.isPlayer, data.isBank, data.isBags, data.slot, data.bag
    elseif unpackLocation then
        local voidStorage
        player, bank, bags, voidStorage, slot, bag = unpackLocation(location)
        if voidStorage then return end
    else
        return
    end
    if type(slot) ~= "number" or slot < 1 then return end
    if bags and type(bag) == "number" then
        local link, bound = bagRecord(bag, slot)
        return link, bound, slotKey(bag, slot)
    elseif player and not bank and not bags then
        return GetInventoryItemLink("player", slot), true, "worn:" .. slot
    end
end

local function paintFlyout()
    local flyout = _G.EquipmentFlyoutFrame
    if not flyout then return end
    local personal = false
    if flyout:IsShown() and flyout.button then
        for _, name in ipairs(equippedSlots) do
            if flyout.button == _G["Character" .. name .. "Slot"] then personal = true; break end
        end
    end
    for _, button in ipairs(flyout.buttons or {}) do
        local link, bound, key
        if personal and button:IsShown() then link, bound, key = flyoutItem(button.location) end
        local state = buttons[button]
        if (state and state.flyout) or (not state and itemString(link)) then
            if not state then
                state = { host = button, flyout = true }
                buttons[button] = state
            end
            state.link, state.bound, state.key = link, bound, key
            paint(state)
        end
    end
end

local function installSurfaces(schedule)
    ns.HookAcquisitionSurfaces()
    if not ellesmere and EUI_Bags and EUI_Bags.RegisterItemOverlayIcon then
        ellesmere = true
        EUI_Bags.RegisterItemOverlayIcon(addonName, euiPaint)
    end
    local function hook(container)
        if not container or stock[container] or not container.UpdateItems or not container.EnumerateValidItems then
            return
        end
        stock[container] = true
        hooksecurefunc(container, "UpdateItems", stockPaint)
        if container:IsShown() then stockPaint(container) end
    end
    local containers = ContainerFrameContainer and ContainerFrameContainer.ContainerFrames
    for _, container in ipairs(containers or {}) do hook(container) end
    hook(ContainerFrameCombinedBags)
    local doll = _G.PaperDollFrame
    if doll and paperDoll ~= doll then
        paperDoll = doll
        doll:HookScript("OnShow", schedule)
    end
    local eui = _G.EllesmereUI
    if not ellesmereItemLevelHook and eui and type(eui._refreshItemLevelVisibility) == "function" then
        ellesmereItemLevelHook = true
        hooksecurefunc(eui, "_refreshItemLevelVisibility", schedule)
    end
    local flyout = _G.EquipmentFlyoutFrame
    if flyout and not flyoutHook and _G.EquipmentFlyout_UpdateItems then
        flyoutHook = true
        hooksecurefunc("EquipmentFlyout_UpdateItems", paintFlyout)
        flyout:HookScript("OnShow", paintFlyout)
        flyout:HookScript("OnHide", paintFlyout)
    end
end

local function paintEquipment()
    if not paperDoll or not paperDoll:IsVisible() then return end
    for slot, name in ipairs(equippedSlots) do
        local button = _G["Character" .. name .. "Slot"]
        if button then
            local state = buttons[button]
            local link = GetInventoryItemLink("player", slot)
            if state or itemString(link) then
                if not state then
                    state = { host = button, key = "worn:" .. slot, equipped = true, bound = true }
                    buttons[button] = state
                end
                state.link = link
                paint(state)
            end
        end
    end
end

local function markOwned(key, link, specs, equipped)
    if not specs then return end
    marks[key] = { link = link, specs = specs }
    if equipped then return end
    local variant = itemKey(link)
    local byLink = marksByLink[variant] or {}
    for _, spec in ipairs(specs) do byLink[spec] = true end
    marksByLink[variant] = byLink
end

local function refresh()
    if not ready then return end
    itemMeta, priceCache, marks, marksByLink = {}, {}, {}, {}
    cosmetics = {}
    ownedBySlot, prospects, scoringMode = {}, {}, nil
    scoringLines = Scoring.tooltipLines(scoringAPI)
    if bankOpen then scanBank() end
    weaponVerdict, ownedVerdict, equippedVerdict = nil, nil, nil
    local function collectWeapons(weapons, link)
        local hand = weaponHand(link)
        if hand then weapons[#weapons + 1] = { link = link, hand = hand } end
    end
    local druid = select(2, UnitClass("player")) == "DRUID"
    local flbScores = druid and scoringAPI and type(scoringAPI.ScoreItem) == "function"
    local weapons, flbGear, carried, worn = {}, {}, {}, {}
    local function collectFLB(link, group, id, key, equipped, bank)
        if isCosmetic(itemID(link) or id) then return end
        if flbScores then collectWeapons(weapons, link) end
        local item = flbItem(link, group, id)
        if item then
            item.key, item.equipped, item.bank = key, equipped, bank
            local pool = flbGear[item.slot] or {}
            flbGear[item.slot] = pool
            pool[#pool + 1] = item
        end
        return item
    end
    if druid and (db.enabled or flbScores) then
        local items = {}
        local function owned(bag, slot, link, _, id, bank)
            local key = slotKey(bag, slot)
            if scoringAPI then
                if flbScores then collectFLB(link, nil, id, key, false, bank) end
                if db.enabled then carried[key] = link end
            else include(items, link, key, false) end
        end
        for slot, group in ipairs(equippedGroups) do
            if group then
                local link = GetInventoryItemLink("player", slot)
                local id
                if not itemID(link) then id = _G.GetInventoryItemID("player", slot) end
                if not readable(id) then id = nil end
                if not isCosmetic(itemID(link) or id) then
                    local key = "worn:" .. slot
                    if flbScores then
                        worn[key] = { link = link, item = collectFLB(link, group, id, key, true) }
                    elseif scoringAPI then
                        worn[key] = { link = link, item = flbItem(link, group, id) }
                    else
                        if id then requestItem(id) end
                        include(items, link, key, true, group, id)
                    end
                end
            end
        end
        for _, name in ipairs(bagNames) do
            local bag = Enum.BagIndex[name]
            if bag ~= nil then
                for slot = 1, C_Container.GetContainerNumSlots(bag) do
                    local link, bound, id = bagRecord(bag, slot)
                    owned(bag, slot, link, bound, id)
                end
            end
        end
        for bag, tab in pairs(db.bank) do
            for slot, link in pairs(tab) do owned(bag, slot, link, nil, nil, true) end
        end
        if flbScores then
            weaponVerdict = Scoring.weaponSetup(scoringAPI, scoringLines, weapons, itemID, requestItem)
            ownedVerdict = Scoring.ownedUpgrades(scoringAPI, scoringLines, flbGear, requestItem)
        end
        local carriedSpecs = {}
        for key, link in pairs(carried) do
            if carriedSpecs[link] == nil then carriedSpecs[link] = flbSpecs(link, true) or false end
            markOwned(key, link, carriedSpecs[link] or nil)
        end
        if scoringAPI and db.enabled then
            equippedVerdict = function(key, spec)
                local entry = worn[key]
                if not entry or not entry.link then return false end
                local item = entry.item
                local badge, gain, loading = Scoring.flbEquipped(scoringAPI, scoringLines[spec], entry.link,
                    key, item, item and flbGear[item.slot], requestItem)
                if loading then requestItem(itemID(entry.link)) end
                return badge, gain
            end
            for key, entry in pairs(worn) do
                local specs = {}
                for _, spec in ipairs(Scoring.specs) do
                    if equippedVerdict(key, spec) then specs[#specs + 1] = spec end
                end
                if #specs > 0 then markOwned(key, entry.link, specs, true) end
            end
        end
        table.sort(items, function(a, b) return a.key < b.key end)
        if db.enabled then
            scoringMode = Scoring.mode(UnitLevel("player"), ForeverBiSCharDB and ForeverBiSCharDB.gearWeights)
        end
        local winners = Rules.select(items, Scoring.specs, score, true)
        for _, item in ipairs(items) do
            local pool = ownedBySlot[item.slot] or {}
            ownedBySlot[item.slot] = pool
            pool[#pool + 1] = item
            markOwned(item.key, item.link, winners[item.key], item.equipped)
        end
    end
    for _, state in pairs(buttons) do
        if state.stock then
            local link, bound, _, source = bagRecord(state.bag, state.slot)
            state.link, state.bound, state.boundSource = link, bound, source
        end
        if not state.equipped and not state.flyout then paint(state) end
    end
    paintEquipment()
    paintFlyout()
    ns.Dungeons.refresh(scoringAPI, scoringLines, flbVerdict)
end

local function schedule()
    if queued or not ready then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        installSurfaces(schedule)
        refresh()
    end)
end

local function connectScoring()
    local api = _G.ForeverLevelingBiS_API
    if api and api ~= scoringAPI and (api.version or 1) >= 4 and type(api.GetGain) == "function"
        and type(api.UPGRADE_GAIN) == "number" then
        scoringAPI = api
        api.OnChanged(schedule)
    end
end

local function tooltipCleared(tooltip)
    markedTips[tooltip] = nil
end

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
    if not ready or not db.enabled or (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) then return end
    local _, link = tooltip:GetItem()
    local key = itemKey(link)
    if not key or markedTips[tooltip] == key then return end
    local owner = tooltip:GetOwner()
    local state = buttons[owner] or buttons[tooltipOwners[owner]]
    local specs
    if state and itemKey(state.link) == key then
        specs = specsForState(state)
        local value, prices, bound = valueMarker(state, specs)
        if value == "disenchant" then
            local coin = _G.GetCoinTextureString or function(amount) return amount .. "c" end
            local line = bound
                and ("Disenchant value: %s · Vendor: %s"):format(coin(prices.destroy), coin(prices.vendor))
                or ("Disenchant value: %s · AH market: %s · Vendor: %s"):format(
                    coin(prices.destroy), coin(prices.market), coin(prices.vendor))
            tooltip:AddLine(line, 1, 0.75, 0.35, true)
        elseif value == "vendor" then
            tooltip:AddLine("Vendor value: TSM market is within 10% above vendor sell or lower.", 1, 0.75, 0.35, true)
        end
        local count, limit = expirationMarker(state)
        if count then
            tooltip:AddLine(("TSM: expired %d/%d times — won't be posted"):format(count, limit), 1, 0.75, 0.35, true)
        end
    elseif not state and marksByLink[key] then
        specs = {}
        for _, spec in ipairs(Scoring.specs) do
            if marksByLink[key][spec] then specs[#specs + 1] = spec end
        end
    end
    if specs then
        local label = state and state.prospective and "Would be best owned: " or "Best owned: "
        if scoringAPI then label = state and state.prospective and "FLB upgrade: " or "FLB comparison: " end
        tooltip:AddLine(label .. table.concat(specs, ", "), 0.5, 1, 0.55, true)
    end
    markedTips[tooltip] = key
end)
GameTooltip:HookScript("OnTooltipCleared", tooltipCleared)
ItemRefTooltip:HookScript("OnTooltipCleared", tooltipCleared)

local function versionLabel()
    return addonName .. " " .. _G.C_AddOns.GetAddOnMetadata(addonName, "Version")
end

local function provider(spec, mode)
    local line = scoringLines and scoringLines[spec]
    if not scoringAPI then return "fallback (" .. mode .. ")" end
    return line and ("FLB line %d (%s)"):format(line.index, line.compare or "unknown") or "FLB line not configured"
end

local function debugItem(link)
    if not itemID(link) then
        print("Usage: /fup debug <item link>")
        return
    end
    print(versionLabel() .. " " .. link)
    local variant, found, unbound = itemKey(link), false, false
    for _, state in pairs(buttons) do
        if state.bag ~= nil and state.slot and itemKey(state.link) == variant then
            found = true
            unbound = unbound or state.bound == false
            print(("TSM: bag %d slot %d bound=%s (%s)"):format(
                state.bag, state.slot, tostring(state.bound), state.boundSource or "unknown"))
        end
    end
    if not found then print("TSM: no matching painted bag or bank button; open it to check binding.") end
    local expires = ns.TSMExpiration(link, function(line) print("TSM: " .. line) end)
    if expires and not unbound then print("TSM: no watch on bag/bank buttons without a known unbound item.") end
    if expires and ready and not db.enabled then print("TSM: no watch while ForeverUpgrades is disabled.") end

    if scoringMode and scoringAPI and not isCosmetic(itemID(link)) then
        local carried, equipped = false, nil
        for _, name in ipairs(bagNames) do
            local bag = Enum.BagIndex[name]
            if bag ~= nil then
                for slot = 1, C_Container.GetContainerNumSlots(bag) do
                    if itemKey(bagRecord(bag, slot)) == variant then carried = true end
                end
            end
        end
        for _, tab in pairs(db.bank) do
            for _, owned in pairs(tab) do
                if itemKey(owned) == variant then carried = true end
            end
        end
        if not carried then
            for slot in ipairs(equippedGroups) do
                if itemKey(GetInventoryItemLink("player", slot)) == variant then
                    equipped = "worn:" .. slot
                    break
                end
            end
        end
        for _, spec in ipairs(Scoring.specs) do
            local line = scoringLines[spec]
            local badge, gain
            if equipped and equippedVerdict then
                badge, gain = equippedVerdict(equipped, spec)
            else
                badge, gain = flbVerdict(link, spec, carried)
            end
            local value = line and scoringAPI.ScoreItem and scoringAPI.ScoreItem(link, false, line.index)
            local source = not carried and not equipped and line and ("FLB line %d (best owned)"):format(line.index)
                or provider(spec, scoringMode)
            print(("%s [%s]: score %s, gain %s | %s"):format(spec, source,
                value and ("%.2f"):format(value) or "unavailable", gain and ("%+.2f"):format(gain) or "unavailable",
                badge and "badge" or "no badge"))
        end
        return
    end
    local item = describe(link)
    if not scoringMode or not item then return end
    local pool = ownedBySlot[item.slot] or {}
    local key, owned = itemKey(link)
    for _, candidate in ipairs(pool) do
        if itemKey(candidate.link) == key then
            owned = candidate
            if not candidate.equipped then break end
        end
    end
    local query = owned or setmetatable({ link = link }, { __index = item })
    for _, spec in ipairs(Scoring.specs) do
        local value = score(query, spec)
        local a, b, missing, scores = Rules.best(pool, spec, score, owned)
        local function entry(candidate)
            return ("%s %.2f [%s]"):format(candidate.link, scores[candidate], candidate.key)
        end
        local versus = a and entry(a) or "empty slot"
        if b then versus = versus .. " + " .. entry(b) end
        if missing then versus = (missing.link or "item:" .. missing.id) .. " [score unavailable]" end
        local mark = owned and marks[owned.key] or nil
        local verdict = ""
        for _, marked in ipairs(mark and mark.specs or {}) do
            if marked == spec then verdict = " | best owned" end
        end
        print(("%s [%s]: %s vs %s%s"):format(spec, provider(spec, scoringMode),
            value and ("%.2f"):format(value) or "score unavailable", versus, verdict))
    end
end

SLASH_FOREVERUPGRADES1 = "/foreverupgrades"
SLASH_FOREVERUPGRADES2 = "/fup"
SlashCmdList.FOREVERUPGRADES = function(message)
    if not ready then return end
    local command, args = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "toggle" or command == "" then
        db.enabled = not db.enabled
        print(versionLabel() .. (db.enabled and " enabled." or " disabled."))
    elseif command == "refresh" then
        print(versionLabel() .. (bankOpen and " refreshing." or " refreshing with the last scanned bank."))
    elseif command == "status" then
        print(versionLabel() .. (db.enabled and " enabled." or " disabled."))
        local mode = scoringMode or Scoring.mode(UnitLevel("player"), ForeverBiSCharDB and ForeverBiSCharDB.gearWeights)
        local api = _G.ForeverLevelingBiS_API
        print(not api and "FLB: not loaded" or not scoringAPI and "FLB: unsupported API"
            or not next(scoringLines or {}) and "FLB: no configured Druid lines" or "FLB: configured")
        for _, spec in ipairs(Scoring.specs) do print(spec .. ": " .. provider(spec, mode)) end
        return
    elseif command == "debug" then
        debugItem(args)
        return
    elseif command == "dungeons" or command == "dg" then
        ns.Dungeons.toggle(args, scoringAPI, scoringLines, flbVerdict)
        return
    else
        print(versionLabel() .. " — /fup toggle | /fup refresh | /fup status | /fup debug <item link> | /fup dungeons")
        return
    end
    schedule()
end

for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "ITEM_DATA_LOAD_RESULT", "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED",
    "BAG_CONTAINER_UPDATE", "BANK_TABS_CHANGED", "SKILL_LINES_CHANGED",
    "EQUIPMENT_SETS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
}) do
    frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, arg, success)
    if event == "ADDON_LOADED" and arg == addonName then
        ForeverUpgradesDB = ForeverUpgradesDB or {}
        db = ForeverUpgradesDB
        db.bank = db.bank or {}
        if db.enabled == nil then db.enabled = true end
    elseif event == "PLAYER_LOGIN" then
        ready = true
        connectScoring()
    elseif event == "ADDON_LOADED" and arg == "ForeverLevelingBiS" then
        connectScoring()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if not arg or not itemRequests[arg] then return end
        itemRequests[arg] = false
        if not success then return end
    end
    schedule()
end)
