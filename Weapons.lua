local _, ns = ...

-- Weapon subclass IDs from Enum.ItemWeaponSubclass. Shields and held
-- off-hands are armor, so use their inventory types as separate keys.
local axe, greataxe, bow, gun, mace, maul = 0, 1, 2, 3, 4, 5
local polearm, sword, greatsword, glaive, staff = 6, 7, 8, 9, 10
local fist, dagger, crossbow, wand = 13, 15, 18, 19
local shield, held = "INVTYPE_SHIELD", "INVTYPE_HOLDABLE"
ns.weaponNames = {
    [axe] = "1H axes", [greataxe] = "2H axes", [mace] = "1H maces", [maul] = "2H maces",
    [sword] = "1H swords", [greatsword] = "2H swords", [glaive] = "Warglaives",
    [polearm] = "Polearms", [staff] = "Staves", [dagger] = "Daggers", [fist] = "Fist weapons",
    [bow] = "Bows", [gun] = "Guns", [crossbow] = "Crossbows", [wand] = "Wands",
    [shield] = "Shields", [held] = "Held off-hands",
}

-- The game still checks proficiency and spec eligibility. These preferences
-- narrow that list for each hand, including weapons allowed but ill-suited
-- to the spec's attacks. A manual selection replaces the automatic list.
local function group(title, choices)
    local allowed = {}
    for _, kind in ipairs(choices) do allowed[kind] = true end
    return {title = title, choices = choices, allowed = allowed}
end

local none = group("Two-handed", {})
local daggers = group("Daggers", {dagger})
local rogueOff = {dagger, sword, axe, mace, fist}
local oneHand = group("One-handed", {sword, axe, mace})
local heavy = group("Two-handed", {greatsword, greataxe, maul, polearm})
local tank = {oneHand, group("Shields", {shield})}
local ranged = {group("Ranged", {bow, gun, crossbow}), none}
local hunter = {axe, sword, dagger}
local monk = {fist, sword, axe, mace}
local martial = {group("Melee", {fist, sword, axe, mace, staff, polearm}), group("One-handed", monk)}
local druid = {group("Two-handed", {staff, polearm, maul}), none}
local shaman = {group("Caster", {mace, dagger, fist, axe, staff, maul, greataxe}), group("Off-hand", {shield, held})}
local enhance = group("One-handed", {axe, mace, fist})
local demon = group("One-handed", {glaive, sword, axe, fist})
local devourer = group("One-handed", {glaive, sword, axe, fist, dagger})
local frill = group("Held off-hand", {held})
local cloth = {group("Caster", {staff, dagger, sword, wand}), frill}
local priest = {group("Caster", {staff, dagger, mace, wand}), frill}
local druidCaster = {group("Caster", {staff, dagger, mace, fist, maul, polearm}), frill}
local evoker = {group("Caster", {staff, dagger, mace, sword, axe, fist, maul, greatsword, greataxe}), frill}

-- Manual menus list the weapon types used by the class for that hand.
-- This lets players override a spec preset without listing every weapon in WoW.
local rules, menus = {}, {}
local function registerClass(specs)
    local options = {{}, {}}
    local seen = {{}, {}}
    for specID, hands in pairs(specs) do
        rules[specID], menus[specID] = hands, options
        for i, hand in ipairs(hands) do
            for _, kind in ipairs(hand.choices) do
                if not seen[i][kind] then
                    seen[i][kind] = true
                    table.insert(options[i], kind)
                end
            end
        end
    end
    for _, list in ipairs(options) do
        table.sort(list, function(a, b) return ns.weaponNames[a] < ns.weaponNames[b] end)
    end
end

registerClass({ -- Rogue
    [259] = {daggers, daggers}, [261] = {daggers, daggers},
    [260] = {group("Non-dagger", {sword, axe, mace, fist}), group("One-handed", rogueOff)},
})
registerClass({ -- Death knight
    [250] = {heavy, none}, [252] = {heavy, none},
    [251] = {group("Melee", {sword, axe, mace, greatsword, greataxe, maul, polearm}), oneHand},
})
registerClass({[71] = {heavy, none}, [72] = {heavy, heavy}, [73] = tank}) -- Warrior
registerClass({[65] = tank, [66] = tank, [70] = {heavy, none}}) -- Paladin
registerClass({ -- Hunter
    [253] = ranged, [254] = ranged,
    [255] = {group("Melee", {axe, sword, dagger, polearm, staff, greataxe, greatsword}), group("One-handed", hunter)},
})
registerClass({ -- Monk
    [268] = martial, [269] = martial,
    [270] = {group("Caster", {staff, polearm, fist, sword, axe, mace}), frill},
})
registerClass({[102] = druidCaster, [103] = druid, [104] = druid, [105] = druidCaster})
registerClass({[262] = shaman, [263] = {enhance, enhance}, [264] = shaman})
registerClass({[577] = {demon, demon}, [581] = {demon, demon}, [1480] = {devourer, devourer}})
registerClass({[256] = priest, [257] = priest, [258] = priest})
registerClass({[62] = cloth, [63] = cloth, [64] = cloth})
registerClass({[265] = cloth, [266] = cloth, [267] = cloth})
registerClass({[1467] = evoker, [1468] = evoker, [1473] = evoker})

function ns.WeaponGroup(specID, slot)
    -- Fury characters without Titan's Grip still need usable levelling weapons.
    if specID == 72 and not C_SpellBook.IsSpellKnown(46917) then return oneHand end
    local hands = rules[specID]
    return hands and hands[slot - 15]
end

function ns.WeaponChoices(specID, slot)
    -- Titan's Grip only changes the available hands for Fury.
    if specID == 72 then return ns.WeaponGroup(specID, slot).choices end
    if slot == 17 and (specID == 71 or specID == 73) then return tank[2].choices end
    local hands = menus[specID]
    return hands and hands[slot - 15]
end

-- Keep the toggles and selections per spec even when other settings are shared.
function ns.WeaponSettings(specID)
    local db = ns.GetDB()
    db.weaponTypes = db.weaponTypes or {}
    local spec = db.weaponTypes[specID]
    if not spec then
        spec = {}
        db.weaponTypes[specID] = spec
    end
    if spec.auto == nil then spec.auto = true end
    if spec.manual == nil then spec.manual = false end
    return spec
end

function ns.WeaponSelection(specID, slot)
    local selected = ns.WeaponSettings(specID)[slot]
    if not selected then return end
    -- Fury can outgrow one-handed choices when learning Titan's Grip.
    for _, kind in ipairs(ns.WeaponChoices(specID, slot) or {}) do
        if selected[kind] then return selected end
    end
end

function ns.SetWeaponSelection(specID, slot, kind)
    local spec = ns.WeaponSettings(specID)
    if not kind then
        spec[slot] = nil
    else
        local selected = ns.WeaponSelection(specID, slot) or {}
        selected[kind] = not selected[kind] or nil
        spec[slot] = next(selected) and selected or nil
    end
end

local main, off = {16}, {17}
local function allows(specID, spec, slot, kind)
    local selected = spec.manual and ns.WeaponSelection(specID, slot)
    if selected then return selected[kind] end
    return not spec.auto or ns.WeaponGroup(specID, slot).allowed[kind]
end

function ns.FilterWeaponSlots(specID, slots, loc, subclass)
    if not slots or (slots[1] ~= 16 and slots[1] ~= 17) or not rules[specID] then return slots end
    local spec = ns.WeaponSettings(specID)
    if not spec.auto and not spec.manual then return slots end
    local kind = (loc == shield or loc == held) and loc or subclass
    if not slots[2] then return allows(specID, spec, slots[1], kind) and slots or nil end
    local mh, oh = allows(specID, spec, 16, kind), allows(specID, spec, 17, kind)
    if mh and oh then return slots end
    if mh then return main end
    if oh then return off end
end
