local _, ns = ...

local main, off, either = { 16 }, { 17 }, { 16, 17 }
local trinkets = { 13, 14 }
local GLADIATORS_DISTINCTION = 1458
ns.locations = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = trinkets,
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

-- Primary stat indices returned by GetSpecializationInfo.
local primaryStats = {
    [1] = "ITEM_MOD_STRENGTH_SHORT",
    [2] = "ITEM_MOD_AGILITY_SHORT",
    [4] = "ITEM_MOD_INTELLECT_SHORT",
}

local ratings = {
    crit = "ITEM_MOD_CRIT_RATING_SHORT", haste = "ITEM_MOD_HASTE_RATING_SHORT",
    mastery = "ITEM_MOD_MASTERY_RATING_SHORT", versatility = "ITEM_MOD_VERSATILITY",
}

local function countStats(stats, keys)
    local count = 0
    for _, key in pairs(keys) do
        if (stats[key] or 0) > 0 then count = count + 1 end
    end
    return count
end

local function statRank(link, profile, primary)
    local p = profile.priority
    local usePriority = profile.usePriority and p[1] and p[2] and p[3]
    if not primary and not usePriority then return 0 end
    local stats = C_Item.GetItemStats(link)
    if not stats then return nil end

    -- Reject a mismatched fixed primary, leaving adaptive and statless weapons alone.
    if primary and (stats[primary] or 0) <= 0 and countStats(stats, primaryStats) == 1 then return -1 end

    -- Keep items without secondary ratings (e.g. on-use trinkets) eligible.
    if not usePriority then return 0 end
    local count = countStats(stats, ratings)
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

-- The individual craft and the base item can report different categories.
-- Keep both so an embellishment never masks another unique-equipped limit.
local function equipLimits(link)
    local unique, _, limit, category = C_Item.GetItemUniquenessByID(link)
    local group, maximum = C_Item.GetItemUniqueness(link)
    if not category or category <= 0 then category = nil end
    if not group or group <= 0 or not maximum or maximum <= 0 then group = nil end
    if not category and not group and not unique then return end
    local limits = {}
    if category then limits[category] = math.max(1, limit or 1) end
    if group then limits[group] = maximum end
    if unique and not category then limits[link:match("item:%d+")] = 1 end
    return limits
end

local function gear(link, levels)
    local name, _, quality, _, required, _, _, _, loc, _, _, classID, subclass, _, expansion, setID = C_Item.GetItemInfo(link)
    if not name then return end
    local info = levels[link]
    if not info then
        info = {}
        info.level, info.actual, info.pvp = ns.Level(link, expansion, info)
        if not info.level then return end
        levels[link] = info
    end
    local slots, both = weaponSlots(loc, subclass)
    return {
        link = link, level = info.level, actual = info.actual, slots = slots, both = both,
        setID = setID, epic = quality == Enum.ItemQuality.Epic,
        distinction = slots == trinkets and setID == GLADIATORS_DISTINCTION,
        weapon = classID == Enum.ItemClass.Weapon, info = info,
        required = required, limits = equipLimits(link),
    }
end

-- Midnight permanent enchants, including leg armor and spellthread. Only
-- actual weapons qualify in the hand slots (no shields or held items).
local enchantSlots = { [1] = true, [3] = true, [5] = true, [8] = true, [11] = true, [12] = true }
local socketSlots = { [1] = true, [6] = true, [9] = true }
local socketNames = {
    [276187] = "Venomous Jeweler's Setting",
    [275707] = "Miasmic Jewelbinder",
}

local function checkSockets(item, slot, checks)
    local link, info = item.link, item.info
    local setting = checks.sockets and socketSlots[slot] and info.socketItem
    if not checks.gems and not setting then return 0 end

    -- An added socket can already be included in the total.
    local total = C_Item.GetItemNumSockets(link)
    local added = C_Item.GetItemNumAddedSockets(link)
    if not total or not added then return nil end
    local sockets = math.max(total, added, info.socketApplied and 1 or 0)
    if sockets == 0 and setting then
        -- A gem or socket tooltip line also rules out another setting,
        -- even when only the socket checkbox is enabled.
        if (C_Item.GetItemGemID(link, 1) or 0) > 0 then return 0 end
        local present = ns.HasTooltipSocket(link, info)
        if present == nil then return nil end
        if not present then return 0, setting end
        -- A tooltip line alone doesn't establish that a gem is missing.
        return 0
    end

    local empty = 0
    if checks.gems then
        for i = 1, sockets do
            if (C_Item.GetItemGemID(link, i) or 0) == 0 then empty = empty + 1 end
        end
    end
    return empty
end

local function missingUpgrades(item, slot, checks, playerLevel, balance)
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
    local empty, setting = checkSockets(item, slot, checks)
    if setting then
        local name = C_Item.GetItemInfo(setting) or socketNames[setting]
        missing[#missing + 1] = "socket (" .. name .. ")"
    elseif empty and empty > 0 then
        missing[#missing + 1] = empty == 1 and "gem" or (empty .. " gems")
    end
    local tier = balance and ns.CanConvertTier(item, slot, balance)
    if tier then missing[#missing + 1] = "tier" end
    if #missing > 2 then missing[1] = missing[1] .. ", " .. table.remove(missing, 2) end
    local message = #missing > 0 and ("Missing " .. table.concat(missing, " and ")) or nil
    return message, setting, empty == nil, tier and balance
end

-- Validate the second swap against the new first piece and the retained gear.
local function allowed(item, target, worn, partner, partnerSlot)
    if target == 17 and worn[16] and worn[16].both and partnerSlot ~= 16 then return false end
    if not item.limits then return true end
    for category, limit in pairs(item.limits) do
        local count = 0
        if partner and partner.limits and partner.limits[category] then
            count = 1
            limit = math.min(limit, partner.limits[category])
        end
        for slot, other in pairs(worn) do
            local replaced = slot == target or slot == partnerSlot or (item.both and slot == 17)
            if not replaced then
                if not other.link then return false end -- unresolved item may share the limit
                if other.limits and other.limits[category] then count = count + 1 end
            end
        end
        if count >= limit then return false end
    end
    return true
end

local function improves(item, current)
    if not current then return true end
    if current.level >= item.level then return false end
    if current.info and current.info.pvp then
        if current.level >= 344 then return false end
        if current.level == 331 and item.level < 344 then return false end
    end
    return true
end

-- A two-hander fills two slots. Compare it with the average of a complete
-- pair, even if one of the replaced pieces has a higher individual level.
local function chooseSlot(item, worn, ignored)
    if not item.slots then return end
    if item.both and worn[17] then
        if ignored[16] or ignored[17] or not worn[17].link then return end
        local old = worn[16] and (worn[16].level + worn[17].level) / 2 or worn[17].level
        if item.level > old and old < 344 and allowed(item, 16, worn) then
            item.slot, item.old = 16, old
        end
        return
    end
    for _, slot in ipairs(item.slots) do
        local current = worn[slot] and worn[slot].level or 0
        if not ignored[slot] and improves(item, worn[slot]) and (not item.old or current < item.old)
            and allowed(item, slot, worn) then
            item.slot, item.old = slot, current
        end
    end
end

-- Only needed when the equipped weapon occupies both hands. Neither
-- candidate has to beat it alone. Never offer half of an incomplete pair.
local function recommendHands(results, hands, worn, onlyLoot)
    local old = worn[16].level
    if old >= 344 then return end
    local best, inBags
    local function better(row, other)
        if not other or row.level ~= other.level then return not other or row.level > other.level end
        if row.needsBank ~= other.needsBank then return not row.needsBank end
        return row.rank > other.rank
    end
    for _, first in ipairs(hands[16]) do
        if allowed(first, 16, worn) then
            for _, second in ipairs(hands[17]) do
                local level = (first.level + second.level) / 2
                if level > old and first ~= second and (not onlyLoot or first.fresh or second.fresh)
                    and allowed(second, 17, worn, first, 16) then
                    local row = {
                        slot = 16, link = first.link, guid = first.guid, bag = first.bag, index = first.index,
                        bank = first.bank, needsBank = first.bank or second.bank, partner = second,
                        level = level, old = old, oldLink = worn[16].link, rank = first.rank + second.rank,
                    }
                    if better(row, best) then best = row end
                    if not row.needsBank and better(row, inBags) then inBags = row end
                end
            end
        end
    end
    if best then results[#results + 1] = best end
    if inBags and inBags ~= best then results[#results + 1] = inBags end
end

local function compare(a, b)
    if a.slot ~= b.slot then return a.slot < b.slot end
    if a.level ~= b.level then return a.level > b.level end
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.bank ~= b.bank then return b.bank end
    return a.link < b.link
end

-- Prefer an immediately usable pair. The two trinkets must be legal
-- together, even when both are lower level than the current gear.
local function completeSet(options, worn, ignored, results, onlyLoot)
    local needed = {}
    for _, slot in ipairs(trinkets) do
        if not worn[slot] or not worn[slot].distinction then
            if ignored[slot] then return false end
            needed[#needed + 1] = slot
        end
    end
    if #needed == 0 or #options < #needed then return false end
    table.sort(options, function(a, b)
        if a.bank ~= b.bank then return b.bank end
        return compare(a, b)
    end)
    local function recommend(item, slot)
        item.slot, item.old = slot, worn[slot] and worn[slot].level or 0
        item.forSet = true
        results[#results + 1] = item
    end
    for _, first in ipairs(options) do
        if (not onlyLoot or first.fresh) and allowed(first, needed[1], worn) then
            if #needed == 1 then
                recommend(first, needed[1])
                return true
            end
            for _, second in ipairs(options) do
                if first ~= second and allowed(second, needed[2], worn)
                    and allowed(second, needed[2], worn, first, needed[1]) then
                    -- A loot-only alert must retain the older half of the set
                    -- if the player equips the newly acquired trinket first.
                    if onlyLoot then first.setPartner = second.guid end
                    recommend(first, needed[1])
                    recommend(second, needed[2])
                    return true
                end
            end
        end
    end
    return false
end

function ns.Scan(profile, levels, onlyLoot, nextGUID)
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
    local specID, primaryStat = ns.GetActiveSpec()
    local primary = primaryStats[primaryStat]
    local options, alternatives = {}, {}
    local hands = worn[16] and worn[16].both and {[16] = {}, [17] = {}}
    local activeSet = worn[13] and worn[13].distinction and worn[14] and worn[14].distinction
    local function consider(link, bag, slot)
        if not link then pending = true return end
        local id, _, _, loc, _, _, subclass = C_Item.GetItemInfoInstant(link)
        local slots = ns.locations[loc]
        if not slots or profile.ignoredItems[id] then return end
        if armorSlots[slots[1]] and subclass ~= classArmor[class] then return end
        local hand = slots == main or slots == off
        local guid = bag and C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
        if bag and not guid and (onlyLoot or hand) then pending = true return end
        local fresh = onlyLoot and guid and (onlyLoot[guid] or guid == nextGUID)
        -- Older items can contribute to a new weapon or trinket combination.
        if onlyLoot and not fresh and slots ~= trinkets and not (hand and hands) then return end
        local item = gear(link, levels)
        if not item then pending = true return end
        -- An ordinary item level is a baseline for worn gear, not proof
        -- that a bag or bank item is a PvP upgrade.
        if not item.info.pvp and not item.distinction then return end
        if item.required > playerLevel or not C_Item.IsEquippableItem(link) then return end
        -- Check both hands (including shields and held items) against the
        -- active specialization, independently of loot spec and profile scope.
        if hand then
            if specID > 0 and not C_Item.DoesItemContainSpec(link, classID, specID) then return end
            item.slots = ns.FilterWeaponSlots(specID, item.slots, loc, subclass)
            if not item.slots then return end
        end
        local pair = hand and hands and not item.both
        if slots == trinkets then
            if (worn[13] and not worn[13].link) or (worn[14] and not worn[14].link) then return end
            if activeSet and not item.distinction then return end
        elseif pair then
            if profile.ignoredSlots[16] or profile.ignoredSlots[17] then return end
        else
            if onlyLoot and not fresh then return end
            chooseSlot(item, worn, profile.ignoredSlots)
            if not item.slot then return end
        end
        -- Retry rather than suggest an unchecked weapon while spec data loads.
        if item.weapon and specID > 0 and not primary then pending = true return end
        item.rank = statRank(link, profile, item.weapon and primary)
        if not item.rank then pending = true return end
        item.bag, item.index, item.bank = bag, slot, bag == nil
        item.guid, item.fresh = guid, fresh
        if slots == trinkets then
            if item.distinction and not activeSet then options[#options + 1] = item end
            if not onlyLoot or fresh then alternatives[#alternatives + 1] = item end
        elseif pair and item.rank >= 0 then
            for _, target in ipairs(item.slots) do
                table.insert(hands[target], item)
            end
        elseif item.rank >= 0 then
            results[#results + 1] = item
        end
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
    if hands then recommendHands(results, hands, worn, onlyLoot) end
    if #options == 0 or not completeSet(options, worn, profile.ignoredSlots, results, onlyLoot) then
        for _, item in ipairs(alternatives) do
            chooseSlot(item, worn, profile.ignoredSlots)
            if item.slot and item.rank >= 0 then results[#results + 1] = item end
        end
    end
    table.sort(results, compare)
    if onlyLoot then return results, pending end
    -- Append equipped items after sorting so all reminders stay together.
    local checks = profile.checks
    local balance = checks.tier and playerLevel >= 90 and ns.CatalystBalance(worn)
    if checks.enchants or checks.gems or checks.sockets or balance then
        for _, slot in ipairs(ns.slots) do
            local n = slot[1]
            local item = worn[n]
            if item and item.link and not profile.ignoredSlots[n]
                and not profile.ignoredItems[GetInventoryItemID("player", n)] then
                local missing, setting, retry, catalyst = missingUpgrades(item, n, checks, playerLevel, balance)
                if retry then pending = true end
                if missing then
                    results[#results + 1] = { link = item.link, slot = n, missing = missing,
                        socketItem = setting, catalyst = catalyst }
                end
            end
        end
    end
    return results, pending
end
