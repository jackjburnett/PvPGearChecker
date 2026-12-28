-- Run from the project root with Lua 5.1.
local profile, checks, timers = {newLoot = true}, {}, {}
local bankOpen, combat, hidden = false, false, "initial"
local bags = {
    [-1] = {"equipped"}, [0] = {"initial", "old"}, [1] = {}, [2] = {},
    [6] = {"character"}, [12] = {"warband"},
}
local frame = {events = {}}
function CreateFrame() return frame end
function frame:RegisterEvent(event) self.events[event] = true end
function frame:SetScript(_, fn) self.handler = fn end
local function fire(event, arg)
    assert(frame.events[event])
    frame:handler(event, arg)
end
local function update(bag)
    if bag then fire("BAG_UPDATE", bag) end
    fire("BAG_UPDATE_DELAYED")
end
function InCombatLockdown() return combat end
C_Timer = {NewTimer = function(_, callback)
    local t = {run = callback, Cancel = function(self) self.cancelled = true end}
    timers[#timers + 1] = t
    return t
end}
local function expect(guids)
    local due = timers
    timers = {}
    for _, t in ipairs(due) do if not t.cancelled then t.run() end end
    assert(#checks == (guids and 1 or 0) and checks[1] == guids,
        "Expected " .. tostring(guids) .. ", got " .. tostring(checks[1]))
    checks = {}
end

NUM_BAG_SLOTS = 2
Enum = {BankType = {Character = 0, Account = 2}}
C_Bank = {
    CanViewBank = function() return bankOpen end,
    AreAnyBankTypesViewable = function() return bankOpen end,
    FetchPurchasedBankTabIDs = function(kind) return {kind == 0 and 6 or 12} end,
}
function GetInventoryItemID(_, slot) return bags[-1][slot] and 100 end
ItemLocation = {
    CreateFromEquipmentSlot = function(_, slot) return {-1, slot} end,
    CreateFromBagAndSlot = function(_, bag, slot) return {bag, slot} end,
}
-- All equipment has the same item ID. Only the GUID distinguishes copies.
C_Container = {
    GetContainerNumSlots = function() return 10 end,
    GetContainerItemID = function(bag, slot)
        local guid = bags[bag][slot]
        return guid and (guid == "cloth" and 101 or 100)
    end,
}
C_Item = {
    GetItemGUID = function(loc)
        local guid = bags[loc[1]][loc[2]]
        if guid ~= hidden then return guid end
    end,
    GetItemInfoInstant = function(id) return id, nil, nil, id == 100 and "INVTYPE_HEAD" or "" end,
}
local ns = {slots = {{1}}, locations = {INVTYPE_HEAD = {1}}, GetProfile = function() return profile end}
function ns.Check(reason, loot)
    assert(reason == "loot" and profile.newLoot and not combat)
    local guids = {}
    for guid in pairs(loot) do guids[#guids + 1] = guid end
    table.sort(guids)
    checks[#checks + 1] = table.concat(guids, ",")
end
assert(loadfile("Loot.lua"))("PvPGearChecker", ns)

-- Login, delayed data, sorting, swapping and non-equipment drops stay silent.
fire("PLAYER_ENTERING_WORLD")
hidden = nil
expect()
bags[1][1], bags[0][2] = bags[0][2], nil
fire("BAG_UPDATE", 0)
update(1)
expect()
bags[-1][1], bags[1][1] = bags[1][1], bags[-1][1]
fire("PLAYER_EQUIPMENT_CHANGED", 1)
bags[0][2] = "cloth"
update()
expect()

bags[0][3] = "purchase"
update(0)
bags[1][2] = "drop"
update(1)
expect("drop,purchase")
hidden, bags[0][4] = "late", "late"
update(0)
expect()
hidden = nil
expect("late")

-- Withdrawals on either side of BANKFRAME_CLOSED, including Warband gear.
bankOpen = true
fire("BANKFRAME_OPENED")
bags[0][5], bags[6][1] = bags[6][1], nil
update(0)
bankOpen = false
fire("BANKFRAME_CLOSED")
bags[0][6], bags[12][1] = bags[12][1], nil
update(0)
expect()
fire("GUILDBANKFRAME_OPENED")
bags[2][1] = "guild"
fire("GUILDBANKFRAME_CLOSED")
update(2)
expect()

profile.newLoot, bags[2][2] = false, "disabled"
update(2)
profile.newLoot = true
update()
expect()
bags[2][3] = "disabledDuringDelay"
update(2)
profile.newLoot = false
expect()

-- Combat can start before or after the bag update. Coalesce both cases.
profile.newLoot, bags[1][3] = true, "before"
update(1)
combat = true
expect()
bags[1][4] = "during"
update(1)
expect()
combat = false
fire("PLAYER_REGEN_ENABLED")
expect("before,during")
bags[1][5] = "match"
update(1)
fire("PLAYER_LEAVING_WORLD")
bags[1][6] = "reward"
expect()
fire("PLAYER_ENTERING_WORLD")
expect("match,reward")
fire("PLAYER_ENTERING_WORLD")
expect()
print("Loot tests passed")
