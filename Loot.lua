local _, ns = ...

-- A GUID follows one physical item across bag slots, equipment changes and
-- loading screens. Keep this history only for the current login.
local seen, fresh, changed = {}, {}, {}
local active, ready, banking, timer
local retry, attempts = {}, 0

local function rememberEquipped(slot)
    if GetInventoryItemID("player", slot) then
        local guid = C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(slot))
        if guid then seen[guid], fresh[guid] = true, nil end
    end
end

local function readBag(bag, collect)
    local previous, waiting = retry[bag]
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
        local id = C_Container.GetContainerItemID(bag, slot)
        if id and ns.locations[select(4, C_Item.GetItemInfoInstant(id))] then
            local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
            local silent = not collect or (previous and previous[slot] == id)
            if not guid and bag <= NUM_BAG_SLOTS then
                -- Preserve the reason for this read while an item loads.
                -- A late login or withdrawal GUID still isn't new loot.
                waiting = waiting or {}
                waiting[slot] = silent and id or false
            elseif guid and not seen[guid] then
                seen[guid] = true
                if not silent then fresh[guid] = true end
            end
        end
    end
    retry[bag] = waiting
end

local function readBags(collect, all)
    for bag = 0, NUM_BAG_SLOTS do
        if all or changed[bag] then readBag(bag, collect) end
        changed[bag] = nil
    end
end

-- Remember bank gear before a withdrawal, even if the bank closes before
-- the server sends the corresponding bag update.
local function rememberBank(kind)
    if not kind or not C_Bank.CanViewBank(kind) then return end
    for _, tab in ipairs(C_Bank.FetchPurchasedBankTabIDs(kind)) do
        readBag(tab, false)
    end
end

local function flush()
    timer = nil
    if not active or InCombatLockdown() then return end
    local enabled = ns.GetProfile().newLoot
    if next(retry) and attempts < 3 then
        attempts = attempts + 1
        for bag in pairs(retry) do readBag(bag, enabled and not banking) end
        if next(retry) and attempts < 3 then
            timer = C_Timer.NewTimer(0.3, flush)
            return
        end
    end
    local loot = fresh
    fresh = {}
    if next(loot) and enabled then ns.Check("loot", loot) end
end

local function schedule()
    if (next(fresh) or next(retry)) and not timer and not InCombatLockdown() then
        attempts = 0
        timer = C_Timer.NewTimer(0.3, flush)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED",
    "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE", "BAG_UPDATE_DELAYED",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED",
}) do events:RegisterEvent(event) end

events:SetScript("OnEvent", function(_, event, arg)
    if event == "PLAYER_LEAVING_WORLD" then
        if timer then timer:Cancel() end
        active, banking, timer = false, false, nil
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        active = true
        for _, entry in ipairs(ns.slots) do rememberEquipped(entry[1]) end
        -- Seed silently at login. A match reward can arrive during zoning.
        readBags(ready and ns.GetProfile().newLoot, true)
        ready = true
    elseif not active then
        return
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        rememberEquipped(arg)
    elseif event == "BANKFRAME_OPENED" then
        banking = true
        rememberBank(Enum.BankType.Character)
        rememberBank(Enum.BankType.Account)
    elseif event == "GUILDBANKFRAME_OPENED" then
        banking = true
    elseif event == "BANKFRAME_CLOSED" or event == "GUILDBANKFRAME_CLOSED" then
        readBags(false, true)
        banking = false
    elseif event == "BAG_UPDATE" then
        if arg >= 0 and arg <= NUM_BAG_SLOTS then changed[arg] = true end
        return
    elseif event == "BAG_UPDATE_DELAYED" then
        -- Record identities immediately, before a bank can close or combat
        -- can defer the actual upgrade check. Batch only the notifications.
        local collect = not banking and not C_Bank.AreAnyBankTypesViewable() and ns.GetProfile().newLoot
        readBags(collect, not next(changed))
    end
    schedule()
end)
