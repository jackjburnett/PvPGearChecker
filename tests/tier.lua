-- Run from the project root with Lua 5.1.
local ns = {}
assert(loadfile("Tier.lua"))("PvPGearChecker", ns)

local charges, tokens, reads = 0, 0, 0
local currency, amount, valid = 3465, 1, true
local atCatalyst, cap, crafted, unavailable
ItemLocation = { CreateFromEquipmentSlot = function(_, slot) return { slot = slot } end }
Enum = { UIItemInteractionType = { ItemConversion = 1 } }
C_CurrencyInfo = { GetCurrencyInfo = function(id)
    assert(id == 3465)
    reads = reads + 1
    return { quantity = charges }
end }
C_Item = {
    GetItemCount = function(id, bank, uses, reagent, account)
        assert(id == 274707 and not bank and not uses and not reagent and not account)
        return tokens
    end,
    IsItemConvertibleAndValidForPlayer = function(loc)
        assert(loc.slot)
        if unavailable then error("No interaction data") end
        return valid
    end,
    GetItemUpgradeInfo = function(link)
        assert(link == "item:2")
        if cap then return { maxItemLevel = cap } end
    end,
}
C_ItemInteraction = {
    GetItemConversionCurrencyCost = function(loc)
        assert(loc.slot)
        if unavailable then error("No interaction data") end
        if currency then return { currencyID = currency, amount = amount } end
    end,
    GetItemInteractionInfo = function()
        if atCatalyst then return { interactionType = 1 } end
    end,
}
C_TradeSkillUI = { GetItemCraftedQualityByItemInfo = function() return crafted end }

local tier = { setID = 2067, link = "item:1", epic = true }
local old = { setID = 1978, link = "item:3", epic = true }
local piece = { link = "item:2", epic = true, info = {} }

-- Actual set upgrades don't need Catalyst charges. Count only current tier
-- and keep filtering replacements once they no longer advance a set bonus.
local equipped = { [9] = tier, [1] = old, [3] = piece }
for slot = 1, 17 do
    local eligible = slot == 1 or slot == 3 or slot == 5 or slot == 7 or slot == 10
    assert(ns.AdvancesTier(tier, slot, equipped) == eligible)
    assert(not ns.AdvancesTier(old, slot, equipped))
    assert(not ns.AdvancesTier(piece, slot, equipped))
end
for _, slot in ipairs({1, 3, 5, 7}) do
    assert(ns.AdvancesTier(tier, slot, equipped))
    equipped[slot] = tier
    assert(not ns.AdvancesTier(tier, slot, equipped))
end
assert(not ns.AdvancesTier(tier, 10, equipped))
equipped[7] = {}
assert(not ns.AdvancesTier(tier, 10, equipped))
equipped[7] = nil
assert(not ns.AdvancesTier({ setID = 2055, link = "item:4" }, 10, equipped))
assert(not ns.AdvancesTier({ setID = 2067 }, 10, equipped))
assert(ns.AdvancesTier(tier, 10, equipped))
assert(reads == 0)

local worn = { [1] = tier, [3] = tier, [5] = old, [9] = tier }
assert(not ns.CatalystBalance(worn))
tokens = 1
local balance = ns.CatalystBalance(worn)
assert(balance.tokens == 1 and balance.charges == 0 and balance.tierCount == 2)
for slot = 1, 17 do
    local eligible = slot == 1 or slot == 3 or slot == 5 or slot == 7 or slot == 10
    assert(ns.CanConvertTier(piece, slot, balance) == eligible)
    assert(not ns.CanConvertTier(tier, slot, balance))
    assert(not ns.CanConvertTier(old, slot, balance))
end
local function eligible() return ns.CanConvertTier(piece, 1, balance) end
assert(not ns.CanConvertTier(piece, 1, nil))
piece.epic = false
assert(not eligible())
piece.epic, piece.info.originalID = true, 270619
assert(not eligible())
piece.info.originalID = nil

-- Incomplete data must not accidentally lower the tier count.
tokens, charges, worn[5] = 0, 1, tier
balance = ns.CatalystBalance(worn)
assert(balance.charges == 1 and balance.tokens == 0 and balance.tierCount == 3)
worn[7] = {}
assert(not ns.CatalystBalance(worn))
worn[7], reads = tier, 0
assert(not ns.CatalystBalance(worn) and reads == 0)
worn[7] = { link = "item:4", setID = 2055 }
assert(ns.CatalystBalance(worn).tierCount == 3)

valid = false
assert(not eligible())
cap = 334
valid, currency = true, 999
assert(not eligible())
currency, amount = 0, 0
assert(not eligible())
currency, amount = 3465, 0
assert(not eligible())
amount = 2
assert(not eligible())
tokens = 1
assert(ns.CanConvertTier(piece, 1, ns.CatalystBalance(worn)))

-- Outside the Catalyst, require current-season evidence beyond PvP scaling.
amount, currency, valid, cap = 1, nil, nil, nil
piece.info.scaling = { kind = "conquest", level = 344 }
assert(not eligible())
for _, kind in ipairs({ "conquest", "bloodyToken", "honor" }) do
    piece.info.source = kind
    assert(eligible())
    atCatalyst = true
    assert(not eligible())
    atCatalyst = false
end
valid = false
assert(eligible())
atCatalyst = true
assert(not eligible())
atCatalyst, crafted = false, 5
assert(not eligible())
crafted = nil
piece.info.source, cap = nil, 282
assert(not eligible())
for _, level in ipairs({ 295, 308, 321, 334 }) do
    cap = level
    assert(eligible())
end
crafted = 5
assert(not eligible())
crafted, unavailable = nil, true
assert(eligible())
atCatalyst = true
assert(not eligible())
print("Equipped tier checks passed.")
