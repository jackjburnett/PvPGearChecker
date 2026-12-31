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

local function statRank(link, priorities, primary)
    local p = priorities.priority
    local usePriority = priorities.usePriority and p[1] and p[2] and p[3]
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

local function gear(link, levels, specID, equippedSlot)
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
    local mismatch
    if equippedSlot == 16 or equippedSlot == 17 then
        local hand = equippedSlot == 16 and main or off
        mismatch = not ns.FilterWeaponSlots(specID, hand, loc, subclass)
    end
    return {
        link = link, level = info.level, actual = info.actual, slots = slots, both = both,
        mismatch = mismatch,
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

local function chooseSlot(item, worn, ignored)
    if not item.slots then return end
    for _, slot in ipairs(item.slots) do
        local current = worn[slot] and worn[slot].level or 0
        if not ignored[slot] and improves(item, worn[slot]) and (not item.old or current < item.old)
            and allowed(item, slot, worn) then
            item.slot, item.old = slot, current
        end
    end
end

-- Score the resulting two hands, including any weapon we keep. Fixing a
-- filtered-out hand takes precedence over raising an already compatible one.
local function betterHands(row, other)
    if not other then return true end
    if row.fixes ~= other.fixes then return row.fixes > other.fixes end
    if row.total ~= other.total then return row.total > other.total end
    if row.needsBank ~= other.needsBank then return not row.needsBank end
    if (not row.partner) ~= (not other.partner) then return not row.partner end
    if row.mainLevel ~= other.mainLevel then return row.mainLevel > other.mainLevel end
    return row.rank > other.rank
end

local function weaponPiece(item, slot, current)
    return {
        slot = slot, link = item.link, guid = item.guid, bank = item.bank,
        bag = item.bag, index = item.index, both = item.both, limits = item.limits,
        oldGUID = current and current.guid or false,
    }
end

local function recommendHands(results, hands, worn, profile, onlyLoot, followUp, weaponsOnly)
    local ignored = ns.ActiveIgnoredSlots(profile)
    local mh, oh = worn[16], worn[17]
    if (mh and not mh.link) or (oh and not oh.link) then return end
    local twoHanded = mh and mh.both
    local left = mh and mh.level or 0
    local right = twoHanded and left or (oh and oh.level or 0)
    local best, inBags
    local function consider(first, slot, second)
        local other = slot == 16 and 17 or 16
        local current, retained = worn[slot], worn[other]
        local both = first.both or second ~= nil
        if ignored[slot] or (both and (second or retained) and ignored[other]) then return end
        local fixes = (current and current.mismatch and 1 or 0)
            + (both and retained and retained.mismatch and 1 or 0)
        local finish = followUp and followUp.nextSlot == slot and followUp.second == first.guid and not both
        -- New loot may arrive while a spec warning is already on screen.
        if (onlyLoot or weaponsOnly) and not (first.fresh or (second and second.fresh)
            or (weaponsOnly and fixes > 0) or finish) then return end
        local old = current and current.level or 0
        local level = first.level
        if first.both and not (mh and oh) then
            -- A lone one-hander is not a complete pair with a level-zero item.
            old = mh and left or right
            if fixes == 0 and not improves(first, mh or oh) then return end
        elseif both then
            old = (left + right) / 2
            if second then level = (level + second.level) / 2 end
        end
        if fixes == 0 and (level <= old or old >= 344) then return end
        if not allowed(first, slot, worn) then return end
        if second and not allowed(second, other, worn, first, slot) then return end
        local row = weaponPiece(first, slot, current)
        row.old, row.level, row.fixes = old, level, fixes
        row.total = both and 2 * level or level + (retained and retained.level or 0)
        row.mainLevel = slot == 16 and first.level or (second and second.level or left)
        row.rank = first.rank + (second and second.rank or 0)
        row.needsBank = first.bank or (second and second.bank) or false
        if second then row.partner = weaponPiece(second, other, retained) end
        if finish then
            row.finalStep = true
            results[#results + 1] = row
            return true
        end
        if betterHands(row, best) then best = row end
        if not row.needsBank and betterHands(row, inBags) then inBags = row end
    end

    -- Keep a good weapon in place. When replacing a two-hander only the
    -- average matters, and a lone one-hander is never an upgrade.
    local function useful(item, current)
        return (current and current.mismatch) or improves(item, current)
    end
    for slot = 16, 17 do
        for _, item in ipairs(hands[slot]) do
            if item.both or (not twoHanded and useful(item, worn[slot])) then
                if consider(item, slot) then return end
            end
        end
    end
    if not ignored[16] and not ignored[17] then
        for _, a in ipairs(hands[16]) do
            if not a.both then
                local mainFirst = allowed(a, 16, worn)
                local improvesMain = useful(a, mh)
                for _, b in ipairs(hands[17]) do
                    if a ~= b and (not a.guid or a.guid ~= b.guid) then
                        -- A sidegrade is useful only if it removes a unique-equipped
                        -- conflict that would otherwise block the second upgrade.
                        if twoHanded or (mainFirst and useful(b, oh) and
                            (improvesMain or (a.level == left and not allowed(b, 17, worn)))) then
                            consider(a, 16, b)
                        elseif not mainFirst and improvesMain and (useful(b, oh) or b.level == right) then
                            consider(b, 17, a)
                        end
                    end
                end
            end
        end
    end
    if best then results[#results + 1] = best end
    if not profile.onlyBest and inBags and inBags ~= best then results[#results + 1] = inBags end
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
                    first.setMate, second.setSecond = second, true
                    recommend(first, needed[1])
                    recommend(second, needed[2])
                    return true
                end
            end
        end
    end
    return false
end

-- Both the display filter and Equip Best use the same slot and equipment
-- limits. Bank entries have no GUID, so track each saved copy separately.
local function selectUpgrades(items, worn, ignored, eligible, selectItem)
    local used, projected = {}, {}
    for slot, item in pairs(worn) do projected[slot] = item end
    local function ready(item)
        return not used[item.guid or item] and (not eligible or eligible(item))
    end
    local function add(item, slot, pairedWeapon)
        selectItem(item, slot, pairedWeapon)
        used[item.guid or item], used[slot], projected[slot] = true, true, item
        if item.both then used[17], projected[17] = true, nil end
    end
    for _, item in ipairs(items) do
        if item.missing then break end
        if not item.setSecond and ready(item) then
            local slot = item.slot
            local second = item.partner or item.setMate
            -- Two rings or trinkets can initially target the same weaker slot.
            if used[slot] and item.slots and item.slots[2] and not item.forSet then
                local other = item.slots[1] == slot and item.slots[2] or item.slots[1]
                if not ignored[other] and improves(item, projected[other]) then slot = other end
            end
            if not used[slot] and not (item.both and used[17]) and allowed(item, slot, projected)
                and (not item.tierException or ns.AdvancesTier(item, slot, projected))
                and (not second or (not used[second.slot] and (not item.guid or second.guid ~= item.guid) and ready(second)
                    and allowed(second, second.slot, projected, item, slot))) then
                add(item, slot)
                if second then add(second, second.slot, item.partner ~= nil) end
            end
        end
    end
end

local function bestUpgrades(items, worn, ignored)
    local best = {}
    selectUpgrades(items, worn, ignored, nil, function(item, slot, pairedWeapon)
        -- Both weapons share one row. Set trinkets keep their individual rows.
        if pairedWeapon then return end
        if item.slot ~= slot then
            item.slot, item.old = slot, worn[slot] and worn[slot].level or 0
        end
        best[#best + 1] = item
    end)
    return best
end

function ns.EquipPlan(items, worn, ignored, available)
    local plan = {}
    local function inBags(item)
        return item.guid and not item.bank and not item.needsBank and available(item)
    end
    selectUpgrades(items, worn, ignored, inBags, function(item, slot)
        plan[#plan + 1] = {item = item, slot = slot, oldLink = worn[slot] and worn[slot].link}
    end)
    return plan
end

local function hasReplacement(results, slot)
    for _, row in ipairs(results) do
        if row.slot == slot or row.both or (row.partner and row.partner.slot == slot) then return true end
    end
    return false
end

function ns.Scan(profile, levels, onlyLoot, followUp, weaponsOnly)
    levels = levels or {}
    local ignored = ns.ActiveIgnoredSlots(profile)
    local specID, primaryStat = ns.GetActiveSpec()
    local worn, results, pending = {}, {}, false
    for _, slot in ipairs(ns.slots) do
        local n = slot[1]
        local link = GetInventoryItemLink("player", n)
        if link then worn[n] = gear(link, levels, specID, n) end
        if worn[n] and (n == 16 or n == 17) then
            if ignored[n] or profile.ignoredItems[GetInventoryItemID("player", n)] then
                worn[n].mismatch = false
            end
            worn[n].guid = C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(n))
            if not worn[n].guid then pending = true end
        end
        if not worn[n] and (link or GetInventoryItemID("player", n)) then
            -- An unresolved item is never an empty slot.
            pending = true
            worn[n] = { level = math.huge, both = n == 16 }
        end
    end

    if weaponsOnly and not onlyLoot and not followUp and not (worn[16] and worn[16].mismatch)
        and not (worn[17] and worn[17].mismatch) then return results, pending, worn end
    local playerLevel = UnitLevel("player")
    local _, class, classID = UnitClass("player")
    local primary = primaryStats[primaryStat]
    local priorities = ns.StatSettings(specID)
    local options, alternatives = {}, {}
    local hands = {[16] = {}, [17] = {}}
    local activeSet = worn[13] and worn[13].distinction and worn[14] and worn[14].distinction
    local function consider(link, bag, slot)
        if not link then pending = true return end
        local id, _, _, loc, _, _, subclass = C_Item.GetItemInfoInstant(link)
        local slots = ns.locations[loc]
        if not slots or profile.ignoredItems[id] then return end
        if armorSlots[slots[1]] and subclass ~= classArmor[class] then return end
        local hand = slots == main or slots == off
        if weaponsOnly and not onlyLoot and not hand then return end
        local guid = bag and C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
        if bag and not guid and (onlyLoot or hand) then pending = true return end
        local fresh = onlyLoot and guid and (onlyLoot[guid] or (followUp and guid == followUp.second))
        -- Older items can contribute to a new weapon or trinket combination.
        if onlyLoot and not fresh and slots ~= trinkets and not hand then return end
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
        elseif slots == trinkets then
            if (worn[13] and not worn[13].link) or (worn[14] and not worn[14].link) then return end
            if activeSet and not item.distinction then return end
        else
            if onlyLoot and not fresh then return end
            chooseSlot(item, worn, ignored)
            if not item.slot then return end
        end
        -- Retry rather than suggest an unchecked weapon while spec data loads.
        if item.weapon and specID > 0 and not primary then pending = true return end
        item.rank = statRank(link, priorities, item.weapon and primary)
        if not item.rank then pending = true return end
        if item.rank < 0 and item.slot and priorities.tierIgnoresPriority and ns.AdvancesTier(item, item.slot, worn) then
            item.rank, item.tierException = 0, true
        end
        item.bag, item.index, item.bank = bag, slot, bag == nil
        item.guid, item.fresh = guid, fresh
        if slots == trinkets then
            if item.distinction and not activeSet then options[#options + 1] = item end
            if not onlyLoot or fresh then alternatives[#alternatives + 1] = item end
        elseif hand and item.rank >= 0 then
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
    recommendHands(results, hands, worn, profile, onlyLoot, followUp, weaponsOnly)
    if #options == 0 or not completeSet(options, worn, ignored, results, onlyLoot) then
        for _, item in ipairs(alternatives) do
            chooseSlot(item, worn, ignored)
            if item.slot and item.rank >= 0 then results[#results + 1] = item end
        end
    end
    table.sort(results, compare)
    if profile.onlyBest and #results > 1 then
        results = bestUpgrades(results, worn, ignored)
    end
    if onlyLoot and not weaponsOnly then return results, pending, worn end
    -- Keep one reminder per equipped item, even if an incompatible weapon
    -- has no legal replacement and is also missing an enchant.
    local checks = profile.checks
    local balance = not weaponsOnly and checks.tier and playerLevel >= 90 and ns.CatalystBalance(worn)
    local enhancements = not weaponsOnly and (checks.enchants or checks.gems or checks.sockets or balance)
    for _, slot in ipairs(ns.slots) do
        local n = slot[1]
        local item = worn[n]
        if item and item.link and (enhancements or item.mismatch) and not ignored[n]
            and not profile.ignoredItems[GetInventoryItemID("player", n)] then
            local missing, setting, retry, catalyst
            if enhancements then
                missing, setting, retry, catalyst = missingUpgrades(item, n, checks, playerLevel, balance)
                if retry then pending = true end
            end
            if item.mismatch and not hasReplacement(results, n) then
                missing = "Incompatible weapon" .. (missing and (". " .. missing) or "")
            end
            if missing then
                results[#results + 1] = { link = item.link, slot = n, missing = missing,
                    socketItem = setting, catalyst = catalyst }
            end
        end
    end
    return results, pending, worn
end
