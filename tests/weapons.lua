-- Run from the project root with Lua 5.1.
local db = {perSpec = false}
local ns = {GetDB = function() return db end}
local grip = true
local saved = C_SpellBook
C_SpellBook = {IsSpellKnown = function(id)
    assert(id == 46917)
    return grip
end}
assert(loadfile("Weapons.lua"))("PvPGearChecker", ns)

local held, shield = "INVTYPE_HOLDABLE", "INVTYPE_SHIELD"
local function filter(id, kind, slots)
    local loc = type(kind) == "string" and kind or "INVTYPE_WEAPON"
    return ns.FilterWeaponSlots(id, slots or {16, 17}, loc, kind)
end

-- Sample a legal main hand and off hand for every specialization.
-- A missing off-hand entry indicates a two-handed or ranged preset.
local presets = {
    [259]={15,15}, [260]={7,15}, [261]={15,15}, -- Rogue
    [250]={8}, [251]={7,7}, [252]={5}, -- Death knight
    [71]={1}, [72]={8,8}, [73]={4,shield}, -- Warrior
    [65]={4,shield}, [66]={7,shield}, [70]={5}, -- Paladin
    [253]={2}, [254]={18}, [255]={0,7}, -- Hunter
    [268]={10,13}, [269]={13,7}, [270]={4,held}, -- Monk
    [102]={10,held}, [103]={6}, [104]={10}, [105]={15,held}, -- Druid
    [262]={4,shield}, [263]={0,0}, [264]={15,held}, -- Shaman
    [577]={9,9}, [581]={9,7}, [1480]={15,9}, -- Demon hunter
    [256]={4,held}, [257]={10,held}, [258]={15,held}, -- Priest
    [62]={10,held}, [63]={7,held}, [64]={19,held}, -- Mage
    [265]={15,held}, [266]={7,held}, [267]={10,held}, -- Warlock
    [1467]={10,held}, [1468]={4,held}, [1473]={15,held}, -- Evoker
}
local count = 0
for id, sample in pairs(presets) do
    count = count + 1
    local settings = ns.WeaponSettings(id)
    assert(settings.auto == nil and settings.manual == false)
    for slot = 16, 17 do
        local group = assert(ns.WeaponGroup(id, slot))
        local choices = {}
        for _, kind in ipairs(ns.WeaponChoices(id, slot)) do choices[kind] = true end
        local kind = sample[slot - 15]
        if kind then
            assert(filter(id, kind, {slot}), "Missing sample weapon for spec " .. id)
        else
            assert(#group.choices == 0)
        end
        for key in pairs(ns.weaponNames) do
            local allowed = group.allowed[key] == true
            assert((filter(id, key, {slot}) ~= nil) == allowed)
            if allowed then assert(choices[key], "Default missing from manual menu") end
        end
    end
end
assert(count == 40)

local function expect(kind, first, second)
    local slots = filter(261, kind)
    if first then
        assert(slots and slots[1] == first and slots[2] == second)
    else
        assert(not slots)
    end
end
local subtlety = ns.WeaponSettings(261)
expect(15, 16, 17)
expect(7)
subtlety.manual = true
ns.SetWeaponSelection(261, 16, 0)
ns.SetWeaponSelection(261, 16, 7)
ns.SetWeaponSelection(261, 17, 13)
ns.SetWeaponSelection(261, 17, 15)
expect(0, 16)
expect(7, 16)
expect(13, 17)
expect(15, 17)
expect(4)
assert(not ns.WeaponSettings(259).manual and not ns.WeaponSelection(259, 16))
db.perSpec = true
assert(ns.WeaponSettings(261) == subtlety)
subtlety.manual = false
expect(15, 16, 17)
expect(13)
subtlety.manual = true
ns.SetWeaponSelection(261, 16, nil)
expect(13, 17)
expect(15, 16, 17)
expect(7)
-- The retired checkbox cannot bypass defaults, even on old profiles.
subtlety.auto = false
expect(7)
expect(13, 17)
subtlety.manual = false
expect(7)
expect(13)
expect(15, 16, 17)
subtlety.manual = true
expect(13, 17)

grip = false
assert(#filter(72, 7) == 2 and not filter(72, 8))
ns.WeaponSettings(72).manual = true
ns.SetWeaponSelection(72, 16, 7)
grip = true
assert(not ns.WeaponSelection(72, 16) and #filter(72, 8) == 2)
assert(#filter(0, 7) == 2 and filter(261, 7, {1})[1] == 1)
C_SpellBook = saved
print("PASS: 40 weapon presets, both hands, manual overrides, per-spec persistence and Titan's Grip")
