local _, ns = ...

ns.slots = {
    { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulders" }, { 15, "Back" },
    { 5, "Chest" }, { 9, "Wrists" }, { 10, "Hands" }, { 6, "Waist" },
    { 7, "Legs" }, { 8, "Feet" }, { 11, "Ring 1" }, { 12, "Ring 2" },
    { 13, "Trinket 1" }, { 14, "Trinket 2" }, { 16, "Main hand" }, { 17, "Off hand" },
}

function ns.GetDB()
    if not PvPGearCheckerDB then
        PvPGearCheckerDB = { perSpec = false, profiles = {}, bank = {} }
    end
    return PvPGearCheckerDB
end

function ns.GetActiveSpec()
    local index = C_SpecializationInfo.GetSpecialization()
    if not index or index <= 0 then return 0 end
    local id, _, _, _, _, primaryStat = C_SpecializationInfo.GetSpecializationInfo(index)
    return id or 0, primaryStat
end

function ns.GetProfile()
    local db = ns.GetDB()
    local key = db.perSpec and ns.GetActiveSpec() or "character"
    if not db.profiles[key] then
        db.profiles[key] = {
            mode = "popup", environments = {}, ignoredItems = {}, ignoredSlots = {},
            usePriority = false, priority = {},
        }
    end
    -- Fill missing defaults without overriding a player's opt-outs.
    local profile = db.profiles[key]
    if profile.newLoot == nil then profile.newLoot = true end
    if profile.onlyBest == nil then profile.onlyBest = true end
    if profile.tierIgnoresPriority == nil then profile.tierIgnoresPriority = true end
    local checks = profile.checks or {}
    if checks.tier == nil then checks.tier = true end
    if checks.enchants == nil then checks.enchants = true end
    if checks.gems == nil then checks.gems = true end
    if checks.sockets == nil then checks.sockets = true end
    profile.checks = checks
    return profile
end

-- Bank contents are unavailable in a match. Store only gear links, with their
-- bonuses intact. A full tab replacement also records withdrawals.
local bank = CreateFrame("Frame")
local character = Enum.BankType.Character
local function snapshot()
    if not C_Bank.CanViewBank(character) then return end
    local tabs = C_Bank.FetchPurchasedBankTabIDs(character)
    local saved = ns.GetDB().bank
    for _, bag in ipairs(tabs) do
        local size = C_Container.GetContainerNumSlots(bag)
        if size > 0 then
            local links = {}
            for slot = 1, size do
                local id = C_Container.GetContainerItemID(bag, slot)
                if id then
                    local loc = select(4, C_Item.GetItemInfoInstant(id))
                    if ns.locations[loc] then
                        links[#links + 1] = C_Container.GetContainerItemLink(bag, slot)
                    end
                end
            end
            saved[bag] = links
        end
    end
end

bank:RegisterEvent("BANKFRAME_OPENED")
bank:RegisterEvent("BANKFRAME_CLOSED")
bank:SetScript("OnEvent", function(self, event)
    if event == "BANKFRAME_CLOSED" then
        self:UnregisterEvent("BAG_UPDATE_DELAYED")
        self:UnregisterEvent("PLAYERBANKSLOTS_CHANGED")
        self:UnregisterEvent("BANK_TABS_CHANGED")
        return
    elseif event == "BANKFRAME_OPENED" then
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
        self:RegisterEvent("BANK_TABS_CHANGED")
    end
    snapshot()
end)
