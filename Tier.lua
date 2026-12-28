local _, ns = ...

-- Midnight Season 2. A crystallized token grants one charge when used.
ns.catalystCurrency = 3465
local crystallizedManaflux = 274707
local tierSlots = { [1] = true, [3] = true, [5] = true, [7] = true, [10] = true }
local seasonTracks = { [295] = true, [308] = true, [321] = true, [334] = true }

local function currentTier(id)
    return id and id >= 2055 and id <= 2067
end

-- Count all equipped pieces, including ignored slots. A completed set or
-- incomplete item data suppresses both reminders and stat exceptions.
local function tierCountBelowFour(worn, setID)
    local counts, tierCount = {}, 0
    for slot in pairs(tierSlots) do
        local item = worn[slot]
        if item and not item.link then return end
        local id = item and item.setID
        if currentTier(id) then
            if setID and id ~= setID then return end
            counts[id] = (counts[id] or 0) + 1
            if counts[id] >= 4 then return end
            tierCount = math.max(tierCount, counts[id])
        end
    end
    return tierCount
end

function ns.AdvancesTier(item, slot, worn)
    if not tierSlots[slot] or not item.link or not currentTier(item.setID) then return false end
    if worn[slot] and currentTier(worn[slot].setID) then return false end
    return tierCountBelowFour(worn, item.setID) ~= nil
end

function ns.CatalystBalance(worn)
    local tierCount = tierCountBelowFour(worn)
    if not tierCount then return end
    local info = C_CurrencyInfo.GetCurrencyInfo(ns.catalystCurrency)
    local charges = info and info.quantity or 0
    local tokens = C_Item.GetItemCount(crystallizedManaflux, false, false, false, false) or 0
    if charges + tokens > 0 then
        return { charges = charges, tokens = tokens, tierCount = tierCount }
    end
end

function ns.CanConvertTier(item, slot, balance)
    if not balance or not tierSlots[slot] or not item.link or not item.epic then return false end
    local id = item.setID
    if currentTier(id) or (id and id >= 1978 and id <= 1990) then return false end
    if item.info and item.info.originalID then return false end
    local quality = C_TradeSkillUI and C_TradeSkillUI.GetItemCraftedQualityByItemInfo
    if quality and (quality(item.link) or 0) > 0 then return false end

    local location = ItemLocation:CreateFromEquipmentSlot(slot)
    local ok, valid = pcall(C_Item.IsItemConvertibleAndValidForPlayer, location)
    local interaction = C_ItemInteraction
    if interaction and interaction.GetItemConversionCurrencyCost then
        local found, cost = pcall(interaction.GetItemConversionCurrencyCost, location)
        -- A reported free or legacy conversion must not enter the fallback.
        if found and cost then
            return not (ok and valid == false) and cost.currencyID == ns.catalystCurrency
                and cost.amount and cost.amount > 0 and cost.amount <= balance.charges + balance.tokens
        end
    end

    -- Away from the Catalyst the interaction APIs can lack conversion data.
    -- Never override a rejection at the station, or infer eligibility from
    -- PvP scaling, which can also be present on crafted or varnished gear.
    local frame = interaction and interaction.GetItemInteractionInfo and interaction.GetItemInteractionInfo()
    if frame and frame.interactionType == Enum.UIItemInteractionType.ItemConversion and (not ok or not valid) then
        return false
    end
    if item.info and item.info.source then return true end
    local track = C_Item.GetItemUpgradeInfo and C_Item.GetItemUpgradeInfo(item.link)
    return track and seasonTracks[track.maxItemLevel] == true or false
end
