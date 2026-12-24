local _, ns = ...

local main, off, either = { 16 }, { 17 }, { 16, 17 }
ns.locations = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPONMAINHAND = main, INVTYPE_WEAPON = main,
    INVTYPE_2HWEAPON = main, INVTYPE_RANGED = main, INVTYPE_RANGEDRIGHT = main,
    INVTYPE_SHIELD = off, INVTYPE_HOLDABLE = off, INVTYPE_WEAPONOFFHAND = off,
}

-- Only these eight slots count toward the class armor bonus. Cloaks often
-- report Cloth even when intended for a plate wearer.
local armorSlots = {
    [1] = true, [3] = true, [5] = true, [6] = true,
    [7] = true, [8] = true, [9] = true, [10] = true,
}
local armor = Enum.ItemArmorSubclass
local classArmor = {
    MAGE = armor.Cloth, PRIEST = armor.Cloth, WARLOCK = armor.Cloth,
    DEMONHUNTER = armor.Leather, DRUID = armor.Leather, MONK = armor.Leather, ROGUE = armor.Leather,
    EVOKER = armor.Mail, HUNTER = armor.Mail, SHAMAN = armor.Mail,
    DEATHKNIGHT = armor.Plate, PALADIN = armor.Plate, WARRIOR = armor.Plate,
}

local ratings = {
    crit = "ITEM_MOD_CRIT_RATING_SHORT", haste = "ITEM_MOD_HASTE_RATING_SHORT",
    mastery = "ITEM_MOD_MASTERY_RATING_SHORT", versatility = "ITEM_MOD_VERSATILITY",
}

-- Keep items without secondary ratings (e.g. on-use trinkets) eligible.
local function statRank(link, profile)
    local p = profile.priority
    if not profile.usePriority or not (p[1] and p[2] and p[3]) then return 0 end
    local stats = C_Item.GetItemStats(link)
    if not stats then return nil end
    local count = 0
    for _, key in pairs(ratings) do
        if (stats[key] or 0) > 0 then count = count + 1 end
    end
    if count == 0 then return 0 end
    if (stats[ratings[p[1]]] or 0) <= 0 then return -1 end
    if (stats[ratings[p[2]]] or 0) > 0 then return 2 end
    if count == 1 or (stats[ratings[p[3]]] or 0) > 0 then return 1 end
    return -1
end

local function weaponSlots(loc, subclass)
    if loc == "INVTYPE_WEAPON" and CanDualWield() then return either end
    if loc == "INVTYPE_WEAPONOFFHAND" and not CanDualWield() then return nil end
    if loc == "INVTYPE_2HWEAPON" then
        if C_SpellBook.IsSpellKnown(46917) then return either end -- Titan's Grip
        return main, true
    end
    -- Wands are one-handed, unlike bows, guns and crossbows.
    if loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then
        return main, subclass ~= 19
    end
    return ns.locations[loc]
end

local function gear(link, levels)
    local name, _, _, _, required, _, _, _, loc, _, _, classID, subclass, _, expansion = C_Item.GetItemInfo(link)
    if not name then return end
    local info = levels[link]
    if not info then
        local level, actual, pvp = ns.Level(link, expansion)
        if not level then return end
        info = { level = level, actual = actual, pvp = pvp }
        levels[link] = info
    end
    local slots, both = weaponSlots(loc, subclass)
    local unique, _, limit, category = C_Item.GetItemUniquenessByID(link)
    if category == 0 then category = nil end
    return {
        link = link, level = info.level, actual = info.actual, slots = slots, both = both,
        weapon = classID == Enum.ItemClass.Weapon, midnightPvP = info.pvp and expansion == (LE_EXPANSION_MIDNIGHT or 11),
        required = required, unique = category or (unique and link:match("item:%d+")),
        limit = math.max(1, limit or 1),
    }
end

-- Midnight permanent enchants, including leg armor and spellthread. Only
-- actual weapons qualify in the hand slots (no shields or held items).
local enchantSlots = { [1] = true, [3] = true, [5] = true, [8] = true, [11] = true, [12] = true }
local socketSlots = { [1] = true, [6] = true, [9] = true }

local function missingUpgrades(item, slot, checks, playerLevel)
    local link = item.link
    local missing = {}
    if checks.enchants then
        local eligible = (enchantSlots[slot] or item.weapon) and item.actual >= 120
            or (slot == 7 and playerLevel >= 81)
        -- The enchant field in the link excludes temporary weapon buffs.
        if eligible and (tonumber(link:match("item:%d+:(%d*)")) or 0) == 0 then
            missing[#missing + 1] = "enchant"
        end
    end
    local canAdd = checks.sockets and socketSlots[slot] and item.midnightPvP and playerLevel >= 90
    if checks.gems or canAdd then
        local sockets = C_Item.GetItemNumSockets(link)
        if canAdd and sockets == 0 then
            missing[#missing + 1] = "Jeweller's socket"
        elseif checks.gems then
            local empty = 0
            for i = 1, sockets do
                if (C_Item.GetItemGemID(link, i) or 0) == 0 then empty = empty + 1 end
            end
            if empty > 0 then missing[#missing + 1] = empty == 1 and "gem" or (empty .. " gems") end
        end
    end
    if #missing > 0 then return "Missing " .. table.concat(missing, " and ") end
end

local function allowed(item, target, worn)
    if target == 17 and worn[16] and worn[16].both then return false end
    if not item.unique then return true end
    local count = 0
    for slot, other in pairs(worn) do
        if slot ~= target and not (item.both and slot == 17) and other.unique == item.unique then
            count = count + 1
        end
    end
    return count < item.limit
end

-- A ring, trinket or dual-wield weapon gets one destination: the weakest
-- legal slot. A two-hander must improve on both items it would displace.
local function chooseSlot(item, worn, ignored)
    if not item.slots then return end
    if item.both and worn[17] and ignored[17] then return end
    for _, slot in ipairs(item.slots) do
        local current = worn[slot] and worn[slot].level or 0
        if item.both and worn[17] then current = math.max(current, worn[17].level) end
        if not ignored[slot] and item.level > current and (not item.old or current < item.old)
            and allowed(item, slot, worn) then
            item.slot, item.old = slot, current
        end
    end
end

local function compare(a, b)
    if a.slot ~= b.slot then return a.slot < b.slot end
    if a.level ~= b.level then return a.level > b.level end
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.bank ~= b.bank then return b.bank end
    return a.link < b.link
end

function ns.Scan(profile, levels)
    levels = levels or {}
    local worn, results, pending = {}, {}, false
    for _, slot in ipairs(ns.slots) do
        local n = slot[1]
        local link = GetInventoryItemLink("player", n)
        if link then worn[n] = gear(link, levels) end
        if not worn[n] and (link or GetInventoryItemID("player", n)) then
            -- An unresolved item is never an empty slot.
            pending = true
            worn[n] = { level = math.huge, both = n == 16 }
        end
    end

    local playerLevel = UnitLevel("player")
    local _, class, classID = UnitClass("player")
    local specID = ns.GetSpecID()
    local function consider(link, bag, slot)
        if not link then pending = true return end
        local id, _, _, loc, _, _, subclass = C_Item.GetItemInfoInstant(link)
        local slots = ns.locations[loc]
        if not slots or profile.ignoredItems[id] then return end
        if armorSlots[slots[1]] and subclass ~= classArmor[class] then return end
        local item = gear(link, levels)
        if not item then pending = true return end
        if item.required > playerLevel or not C_Item.IsEquippableItem(link) then return end
        -- Check both hands (including shields and held items) against the
        -- active specialization, independently of loot spec and profile scope.
        if (slots == main or slots == off) and specID > 0
            and not C_Item.DoesItemContainSpec(link, classID, specID) then return end
        chooseSlot(item, worn, profile.ignoredSlots)
        if not item.slot then return end
        item.rank = statRank(link, profile)
        if not item.rank then pending = true return end
        if item.rank < 0 then return end
        item.bag, item.index, item.bank = bag, slot, bag == nil
        results[#results + 1] = item
    end

    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and ns.locations[select(4, C_Item.GetItemInfoInstant(id))] then
                consider(C_Container.GetContainerItemLink(bag, slot), bag, slot)
            end
        end
    end
    for _, links in pairs(ns.GetDB().bank) do
        for _, link in ipairs(links) do consider(link) end
    end
    table.sort(results, compare)
    -- Append equipped items after sorting so all reminders stay together.
    local checks = profile.checks
    if checks.enchants or checks.gems or checks.sockets then
        for _, slot in ipairs(ns.slots) do
            local n = slot[1]
            local item = worn[n]
            if item and item.link and not profile.ignoredSlots[n]
                and not profile.ignoredItems[GetInventoryItemID("player", n)] then
                local missing = missingUpgrades(item, n, checks, playerLevel)
                if missing then
                    results[#results + 1] = { link = item.link, slot = n, missing = missing }
                end
            end
        end
    end
    return results, pending
end
