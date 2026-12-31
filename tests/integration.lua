-- Run with Lua 5.1 from the project root. Simulate the WoW client while
-- loading the actual TOC, including the scanner, alert UI and event handlers.
local ns, frames, timers = {}, {}, {}
local function noop() end
local widget = {}
function CreateFrame(_, name, _, template)
    local f = setmetatable({nameID = name, events = {}, shown = true}, {__index = widget})
    frames[#frames+1] = f
    if name then _G[name] = f end
    if template == "BasicFrameTemplateWithInset" then
        f.TitleText, f.CloseButton = CreateFrame(), CreateFrame()
    end
    return f
end
for key in ("SetWidth SetSize SetHeight GetPoint SetItem SetWordWrap SetJustifyH SetAllPoints " ..
    "EnableMouse RegisterForDrag SetFrameStrata SetClampedToScreen SetMovable StartMoving StopMovingOrSizing " ..
    "SetBackdrop ClearAllPoints Raise SetDefaultText GenerateMenu SetupMenu SetItemButtonTexture HookScript"):gmatch("%w+") do
    widget[key] = noop
end
function widget:RegisterEvent(event) self.events[event] = true end
widget.RegisterUnitEvent = widget.RegisterEvent
function widget:UnregisterEvent(event) self.events[event] = nil end
function widget:UnregisterAllEvents() self.events = {} end
function widget:SetScript(name, fn) self[name] = fn end
function widget:SetPoint(point, relative, anchor)
    self.point, self.relative, self.anchor = point, relative, anchor
end
function widget:SetNormalAtlas(name) self.normalAtlas = name end
function widget:SetPushedAtlas(name) self.pushedAtlas = name end
function widget:SetDisabledAtlas(name) self.disabledAtlas = name end
function widget:SetText(s) self.text = s end
function widget:GetStringHeight() return 12 end
function widget:SetEnabled(value) self.enabled = value end
function widget:SetShown(value) self.shown = value end
function widget:IsShown() return self.shown end
function widget:Show() self.shown = true if self.OnShow then self:OnShow() end end
function widget:Hide() self.shown = false if self.OnHide then self:OnHide() end end
function widget:GetName() return self.nameID end
function widget:CreateFontString() return CreateFrame() end
local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] then f:OnEvent(event, ...) end
    end
end
C_Timer = {NewTimer = function(_, fn)
    local t = {run = fn, Cancel = function(self) self.cancelled = true end}
    timers[#timers+1] = t
    return t
end}
local function flush()
    local rounds = 0
    while #timers > 0 do
        local t = table.remove(timers, 1)
        if not t.cancelled then t.run() end
        rounds = rounds + 1
        assert(rounds < 50)
    end
end

local opened, errors = nil, 0
Settings = {
    RegisterCanvasLayoutCategory = function() return {GetID = function() return 19 end} end,
    RegisterAddOnCategory = noop, OpenToCategory = function(id) opened = id end,
}
UIParent, SettingsPanel, SlashCmdList, UISpecialFrames = CreateFrame(), CreateFrame(), {}, {}
SettingsPanel:Hide()
NORMAL_FONT_COLOR = {WrapTextInColorCode = function(_, text) return text end}
GREEN_FONT_COLOR, RED_FONT_COLOR = NORMAL_FONT_COLOR, {GetRGB = noop}
UIErrorsFrame = {AddMessage = function() errors = errors + 1 end}
GameTooltip = {IsOwned = noop, SetOwner = noop, SetText = widget.SetText, Show = widget.Show, Hide = widget.Hide}
function GameTooltip_AddNormalLine(tip, text) tip.hint = text end
function tContains(list, value) for _, v in ipairs(list) do if v == value then return true end end end
function strsplit(_, value)
    local parts = {}
    for field in (value .. ":"):gmatch("([^:]*):") do parts[#parts+1] = field end
    return unpack(parts)
end

local spec, primary, currency, tokens = 62, 4, 0, 0
local gear, worn, bag, cursor, combat = {}, {}, {}, nil, false
local staff, wand, held = "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_HOLDABLE"
local function item(id, loc, bonuses, data)
    local t = data or {}
    local fields = {id, 0, "", "", "", "", "", "", 90, spec, "", "", #bonuses}
    for _, b in ipairs(bonuses) do fields[#fields+1] = b end
    t.link = "|Hitem:" .. table.concat(fields, ":") .. (t.mods or ":0") .. "|h[Gear " .. id .. "]|h"
    t.id, t.loc, t.guid = id, loc, t.guid or "g" .. id
    t.kind = t.kind or (loc == staff and 10 or loc == wand and 19 or 1)
    t.class = (loc == staff or loc == wand or loc == "INVTYPE_WEAPON") and 2 or 4
    gear[id], gear[t.link] = t, t
    return t
end
Enum = {ItemQuality = {Epic = 4}, ItemClass = {Weapon = 2}, BankType = {Character = 0},
    ItemArmorSubclass = {Cloth = 1}, TooltipDataLineType = {GemSocket = 3, GemSocketEnchantment = 30}}
NUM_BAG_SLOTS = 0
C_SpecializationInfo = {GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return spec, "Mage", nil, nil, nil, primary end}
C_SpellBook = {IsSpellKnown = function(id) return spec == 72 and id == 46917 end}
function UnitLevel() return 90 end
function UnitClass()
    if spec == 261 then return "Rogue", "ROGUE", 4 end
    if spec == 72 then return "Warrior", "WARRIOR", 1 end
    return "Mage", "MAGE", 8
end
function CanDualWield() return spec == 261 or spec == 72 end
function InCombatLockdown() return combat end
function GetInventoryItemID(_, slot) return worn[slot] and worn[slot].id end
function GetInventoryItemLink(_, slot) return worn[slot] and worn[slot].link end
function IsInInstance() return false, "none" end
function GetCursorInfo() return cursor end
function CursorHasItem() return cursor ~= nil end
function ClearCursor() cursor = nil end
function EquipCursorItem(slot)
    bag[cursor], worn[slot] = worn[slot], bag[cursor]
    fire("PLAYER_EQUIPMENT_CHANGED", slot)
end
ItemLocation = {CreateFromBagAndSlot = function(_, _, slot) return bag[slot] end,
    CreateFromEquipmentSlot = function(_, slot) return worn[slot] end}
C_Bank = {AreAnyBankTypesViewable = function() return false end}
C_Container = {
    GetContainerNumSlots = function() return 16 end,
    GetContainerItemID = function(_, i) return bag[i] and bag[i].id end,
    GetContainerItemLink = function(_, i) return bag[i].link end,
    GetContainerItemInfo = function(_, i) return bag[i] and {hyperlink = bag[i].link, isLocked = bag[i].locked} end,
    PickupContainerItem = function(_, i) cursor = i end,
}
C_Item = {
    GetItemInfoInstant = function(key)
        local t = assert(gear[key])
        return t.id, nil, nil, t.loc, nil, t.class, t.kind
    end,
    GetItemInfo = function(link)
        if link == 275707 or link == 276187 then return nil end
        local t = assert(gear[link])
        if t.loading then return end
        return "Gear", link, t.quality or 4, 0, 90, nil, nil, 1, t.loc, nil, nil, t.class, t.kind, nil, 11, t.set
    end,
    GetItemGUID = function(t) return t.guid end,
    GetDetailedItemLevelInfo = function(l) return gear[l].base or 300 end,
    GetItemStats = function(l) return gear[l].stats or {} end,
    GetItemUniqueness = function(l) return gear[l].group, 1 end,
    GetItemUniquenessByID = function(l) return false, nil, 2, gear[l].embellished end,
    IsEquippableItem = function() return true end,
    DoesItemContainSpec = function(l) return not gear[l].blocked end,
    GetItemNumSockets = function(l) return gear[l].sockets or 0 end,
    GetItemNumAddedSockets = function() return 0 end,
    GetItemGemID = noop, GetItemCount = function() return tokens end,
    IsItemConvertibleAndValidForPlayer = function(loc) return loc.convertible end,
}
C_CurrencyInfo = {GetCurrencyInfo = function() return {quantity = currency} end}
C_ItemInteraction = {GetItemConversionCurrencyCost = function() return {currencyID = 3465, amount = 1} end}
C_TooltipInfo = {GetHyperlink = function(link)
    return {lines = {{leftText = gear[link].tooltip or "Item Level 344"}}}
end}
for file in io.lines("PvPGearChecker.toc") do
    local path = file:match("^(%w+%.lua)")
    if path then assert(loadfile(path))("PvPGearChecker", ns) end
end
local profile = ns.GetProfile()
local priorities = ns.StatSettings()
assert(not priorities.priority[1] and not priorities.priority[2] and priorities.priority[3] == "none")
assert(profile.newLoot and profile.checks.tier and profile.checks.sockets)
assert(profile.onlyBest and not profile.simplifyOutputs)
profile.onlyBest = false
assert(ns.GetProfile().onlyBest == false)
spec = 63
assert(ns.GetProfile() == profile and not ns.GetProfile().onlyBest)
assert(ns.StatSettings() ~= priorities)
spec = 62
profile.onlyBest = true
profile.newLoot, profile.checks.tier = false, false
assert(not ns.GetProfile().newLoot and not ns.GetProfile().checks.tier)
profile.newLoot = true
profile.checks = {enchants = false, gems = false, sockets = false, tier = false}
local function scan(n, fresh)
    local rows, pending = ns.Scan(profile, {}, fresh)
    assert(not pending and #rows == n, "expected " .. n .. " got " .. #rows)
    return unpack(rows)
end
local slash = SlashCmdList.PVPGEARCHECKER
local function chat(simple)
    local lines, say, mode, previous = {}, print, profile.mode, profile.simplifyOutputs
    profile.mode = "chat"
    if simple ~= nil then profile.simplifyOutputs = simple end
    print = function(s) lines[#lines+1] = s end
    slash("check")
    print, profile.mode, profile.simplifyOutputs = say, mode, previous
    return lines
end

-- Complete weapon combinations, including a lower-level partner, with the
-- same data going through all filters and PvP scaling code as in game.
local old = item(1, staff, {13657}, {base = 364})
local main = item(2, wand, {13658}, {base = 280})
local off = item(3, held, {13659})
local top = item(4, staff, {13658})
worn[16], bag[1] = old, main
scan(0)
assert(chat(true)[1] == "PvGC: No PvP item level upgrades found.")
assert(chat(false)[1] == "PvP Gear Checker  No PvP item level upgrades found.")
bag[2] = off
local pair = scan(1)
assert(pair.partner.link == off.link and pair.old == 331 and pair.level == 337.5)
local pairChat = chat(true)
assert(#pairChat == 1 and pairChat[1] == "PvGC: " .. main.link .. " + " .. off.link .. " +6.5 PvP ilvl")
scan(0, {unrelated = true})
scan(1, {[main.guid] = true})
scan(1, {[off.guid] = true})
profile.ignoredItems[off.id] = true
scan(0)
assert(profile.ignoreSpecificSlots == false)
profile.ignoredSlots[17] = true
scan(0) -- Individual item ignores still apply while slot filtering is off.
profile.ignoredItems[off.id] = nil
assert(scan(1).partner.link == off.link)
profile.ignoreSpecificSlots = true
scan(0)
profile.ignoredSlots[17] = nil
main.group, off.group = 111, 111
scan(0)
main.group, off.group = nil, nil
main.embellished, off.embellished = 20, 20
worn[5] = item(5, "INVTYPE_CHEST", {}, {embellished = 20})
scan(0)
worn[5], main.embellished, off.embellished = nil, nil, nil
main.stats = {ITEM_MOD_AGILITY_SHORT = 90}
scan(0)
main.stats, main.blocked = nil, true
scan(0)
main.blocked = nil
ns.GetDB().bank, bag[2] = {{off.link}}, nil
assert(scan(1).needsBank)
assert(chat(true)[1]:find("(Bank) " .. off.link, 1, true))
ns.GetDB().bank = {}
worn[16], worn[17], bag = main, off, {top}
local upgrade = scan(1)
assert(upgrade.both and upgrade.old == 337.5 and upgrade.level == 344)
profile.ignoredSlots[17] = true
scan(0)
profile.ignoredSlots[17] = nil
bag = {old}
scan(0)
worn[16], worn[17], bag = top, nil, {main, off}
scan(0)
worn[16], bag = main, {old}
scan(0) -- A lone 344 main hand is not a 172 pair.

-- Both settings and slash-command entry points should survive this update.
slash("options")
assert(opened == 19)
slash("skin")
assert(PvPGearCheckerSkinPicker:IsShown())
assert(PvPGearCheckerSkinPicker.preview.rows[1].detail.text:match("331%s*>%s*344$"))
ns.CloseSkinPicker()
worn[16], bag = old, {off}
fire("PLAYER_ENTERING_WORLD")
flush()
assert(not PvPGearCheckerPopup)
combat = true
bag[2] = main
fire("BAG_UPDATE_DELAYED")
flush()
assert(not PvPGearCheckerPopup)
combat = false
fire("PLAYER_REGEN_ENABLED")
flush()
local popup = PvPGearCheckerPopup
local row = popup.rows[1]
assert(profile.showSettingsButton and popup.settingsButton:IsShown() and not row.ignore:IsShown())
assert(popup:IsShown() and row.action.text == "Equip 1/2" and not row.finish.enabled)
off.locked = true
row.action:OnClick()
assert(errors == 1 and worn[16] == old)
off.locked = false
row.action:OnClick()
assert(worn[16] == main and not worn[17])
bag[3], bag[1] = bag[1], nil
fire("BAG_UPDATE_DELAYED")
local firstGUID = main.guid
main.guid = nil
table.remove(timers, 1).run()
assert(#timers > 0 and not row.finish.enabled)
main.guid = firstGUID
flush()
assert(row.item.index == 3 and row.finish.enabled and row.finish.text == "Equip 2/2")
local partnerGUID = off.guid
off.guid = "different-copy"
row.finish:OnClick()
assert(errors == 2 and not worn[17])
off.guid = partnerGUID
row.finish:OnClick()
flush()
assert(worn[17] == off and not popup:IsShown())

-- A pending data retry must not open a new popup in combat.
worn, bag = {[16] = old}, {top}
top.loading = true
ns.Check("loot", {[top.guid] = true})
top.loading, combat = false, true
flush()
assert(not popup:IsShown())
combat = false
fire("PLAYER_REGEN_ENABLED")
flush()
assert(popup:IsShown() and row.item.link == top.link)
-- Each skin has its own close button. The cog must follow the active one,
-- including a cached Blizzard frame when a provider is unavailable.
profile.skin = "dialog"
ns.RefreshPopupSkin()
assert(not popup:IsShown() and PvPGearCheckerPopup_dialog:IsShown())
assert(PvPGearCheckerPopup_dialog.settingsButton.relative == PvPGearCheckerPopup_dialog.CloseButton)
profile.skin = "elvui"
ns.RefreshPopupSkin()
assert(popup:IsShown() and not PvPGearCheckerPopup_dialog:IsShown())
profile.skin = nil
do
    local cog = popup.settingsButton
    assert(cog:IsShown() and cog.enabled and cog.relative == popup.CloseButton)
    assert(cog.point == "RIGHT" and cog.anchor == "LEFT")
    local normal = cog.normalAtlas
    cog:OnEnter()
    assert(GameTooltip.shown and GameTooltip.hint == "/pvgc options" and cog.normalAtlas ~= normal)
    cog:OnLeave()
    assert(not GameTooltip.shown and cog.normalAtlas == normal)
    opened = nil
    cog:OnClick()
    assert(opened == 19 and not popup:IsShown() and not popup.items and worn[16] == old)
    profile.showSettingsButton = false
    slash("")
    assert(popup:IsShown() and popup.settingsButton == cog and not cog:IsShown())
end
popup:Hide()
assert(not popup.items)

-- A lower-level dagger can fix the equipped main hand after changing spec.
-- A manual override must not manufacture a downgrade.
do
    spec, primary = 261, 2
    local function dagger(id, bonus, guid)
        return item(id, "INVTYPE_WEAPON", {bonus}, {kind = 15, guid = guid})
    end
    local sword = item(101, "INVTYPE_WEAPON", {13658}, {kind = 7})
    local low, other = dagger(102, 13657), dagger(103, 13659)
    local high = dagger(104, 13658)
    worn, bag = {[16] = sword, [17] = high}, {low}
    -- A real change of spec checks only incompatible weapons, after combat.
    -- A repeated talent update on the same spec does not open a new popup.
    combat = true
    fire("PLAYER_SPECIALIZATION_CHANGED", "player")
    flush()
    assert(not popup:IsShown())
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    flush()
    assert(popup:IsShown() and #popup.items == 1 and row.item.link == low.link)
    ns.Dismiss()
    fire("PLAYER_SPECIALIZATION_CHANGED", "player")
    flush()
    assert(not popup:IsShown())
    slash("check")
    assert(popup:IsShown() and row.item.slot == 16 and row.item.link == low.link)
    assert(row.detail.text:find("Incompatible weapon", 1, true) and row.action.enabled)
    ns.Dismiss()
    local fix = chat(true)[1]
    assert(fix:find(low.link, 1, true) and fix:lower():find("incompatible weapon", 1, true) and not fix:find("+", 1, true))
    scan(0, {unrelated = true})
    local settings = ns.WeaponSettings(spec)
    settings.auto = false -- Saved before 1.2.0. Defaults always apply now.
    assert(scan(1).link == low.link)
    settings.manual = true
    ns.SetWeaponSelection(spec, 16, 7)
    ns.SetWeaponSelection(spec, 16, 15)
    scan(0)
    settings.manual = false
    profile.ignoredSlots[16] = true
    scan(0)
    profile.ignoredSlots[16] = nil
    profile.ignoredItems[low.id] = true
    local warning = scan(1)
    assert(warning.link == sword.link and warning.missing == "Incompatible weapon")
    profile.checks.enchants = true
    assert(scan(2).missing == "Incompatible weapon. Missing enchant")
    profile.checks.enchants = false
    profile.ignoredItems[low.id] = nil
    profile.ignoredItems[sword.id] = true
    scan(0)
    profile.ignoredItems[sword.id] = nil
    ns.GetDB().bank, bag = {{low.link}}, {}
    assert(scan(1).bank)
    ns.GetDB().bank = {}

    -- A single upgrade replaces only the weaker hand. Two copies can share
    -- the exact item link, but a pair must use two different physical items.
    local twin = dagger(104, 13658, "other-copy")
    worn, bag = {[16] = high, [17] = other}, {twin}
    local single = scan(1)
    assert(single.slot == 17 and single.guid == twin.guid and not single.partner)
    worn[16], bag[2] = low, high
    local pair = scan(1)
    assert(pair.link == pair.partner.link and pair.guid ~= pair.partner.guid)
    scan(0, {unrelated = true})
    assert(scan(1, {[twin.guid] = true}).partner)
    profile.ignoredSlots[17] = true
    single = scan(1)
    assert(single.slot == 16 and not single.partner)
    profile.ignoredSlots[17] = nil
    profile.ignoredItems[high.id] = true
    scan(0)
    profile.ignoredItems[high.id] = nil
    twin.group = 110
    assert(not scan(1).partner)
    twin.group = nil

    -- The occupied off hand must still be the original one at the second
    -- click, even if an intervening equipment change used an identical link.
    ns.Check("loot", {[pair.guid] = true})
    assert(row.action.text == "Equip 1/2" and not row.finish.enabled)
    pair = row.item
    row.action:OnClick()
    flush()
    assert(worn[16].guid == pair.guid and worn[17] == other)
    assert(row.finish.enabled and row.finish.text == "Equip 2/2" and row.item.guid == pair.partner.guid)
    local changed = dagger(103, 13659, "swapped-off-hand")
    worn[17] = changed
    row.finish:OnClick()
    flush()
    assert(worn[17] == changed)
    ns.Dismiss()
    worn, bag = {[16] = low, [17] = other}, {twin, high}
    slash("")
    row.action:OnClick()
    flush()
    assert(row.finish.enabled and worn[17] == other)
    row.finish:OnClick()
    flush()
    assert(worn[16].link == high.link and worn[17].link == high.link)
    assert(worn[16].guid ~= worn[17].guid and not popup:IsShown())

    -- Unrelated loot must not cancel an in-progress spec correction.
    worn, bag = {[16] = sword, [17] = other}, {high, twin}
    ns.Check("weapons")
    assert(row.item.partner and row.detail.text:find("Incompatible weapon", 1, true))
    row.action:OnClick()
    flush()
    assert(row.finish.enabled)
    ns.Check("loot", {unrelated = true})
    assert(row.finish.enabled and popup:IsShown())
    row.finish:OnClick()
    flush()
    assert(not popup:IsShown() and worn[17].link == high.link)

    -- Only the off-hand swap can remove the unique-equipped conflict.
    local first = item(109, "INVTYPE_WEAPONMAINHAND", {13658}, {kind = 15, group = 155})
    local second = item(110, "INVTYPE_WEAPONOFFHAND", {13658}, {kind = 15})
    local restricted = item(111, "INVTYPE_WEAPON", {13658}, {kind = 15, group = 155})
    worn, bag = {[16] = low, [17] = restricted}, {first, second}
    restricted.group = nil
    assert(not scan(1).partner) -- No pointless sidegrade when both pieces are legal.
    restricted.group = 155
    local message = chat()[1]
    assert(message:find("1. Off Hand", 1, true) and message:find("2. Main Hand", 1, true))
    slash("")
    assert(row.item.slot == 17 and row.item.partner.slot == 16)
    row.action:OnClick()
    flush()
    assert(worn[17] == second and row.finish.enabled and row.item.slot == 16)
    row.finish:OnClick()
    flush()
    assert(worn[16] == first and not popup:IsShown())

    -- Titan's Grip makes two-handed weapons eligible for this same flow.
    spec, primary = 72, 1
    local function heavy(id, bonus) return item(id, staff, {bonus}, {kind = 8}) end
    worn = {[16] = heavy(105, 13657), [17] = heavy(106, 13657)}
    bag = {heavy(107, 13658), heavy(108, 13658)}
    assert(scan(1).partner)
    spec, primary = 62, 4
end

-- A tier exception only relaxes the secondary-stat filter for PvP upgrades
-- that add a piece. It works without charges and with Missing tier disabled.
do
    local helm = item(201, "INVTYPE_HEAD", {13658}, {set = 2055, stats = {ITEM_MOD_MASTERY_RATING_SHORT = 45}})
    local current = item(202, "INVTYPE_HEAD", {13657})
    worn, bag = {[1] = current}, {helm}
    priorities.usePriority, priorities.priority = true, {"haste", "crit", "none"}
    assert(priorities.tierIgnoresPriority and not profile.checks.tier)
    assert(scan(1).link == helm.link)
    assert(chat(true)[1] == "PvGC: " .. helm.link .. " +13 PvP ilvl")
    assert(chat()[1]:find("331  >  344", 1, true))
    priorities.tierIgnoresPriority = false
    scan(0)
    assert(not ns.StatSettings().tierIgnoresPriority)
    spec = 63
    scan(1)
    spec = 62
    scan(0)
    priorities.tierIgnoresPriority = true
    profile.ignoredSlots[1] = true
    scan(0)
    profile.ignoredSlots[1] = nil
    current.set = helm.set
    scan(0)
    current.set = nil
    helm.set = 1978
    scan(0)
    helm.set = 2055
    worn[1] = item(203, "INVTYPE_HEAD", {13658})
    scan(0)
    worn[1] = current
    worn[3] = item(204, "INVTYPE_SHOULDER", {13658}, {set = 2055})
    assert(scan(1, {[helm.guid] = true}).link == helm.link)
    worn[5] = item(205, "INVTYPE_CHEST", {13658}, {set = 2055})
    scan(1)
    ns.GetDB().bank, bag = {{helm.link}}, {}
    worn[7] = item(206, "INVTYPE_LEGS", {13658}, {set = 2055})
    assert(scan(1).bank)
    worn[10] = item(207, "INVTYPE_HAND", {13658}, {set = 2055})
    scan(0)
    ns.GetDB().bank, priorities.usePriority, priorities.priority = {}, false, {}
end

-- A new item must contribute to the upgrade. Never surface older unrelated
-- upgrades or equipped reminders just because another item arrived.
local helm = item(6, "INVTYPE_HEAD", {13658, 13554}, {convertible = true})
local belt = item(7, "INVTYPE_WAIST", {13658, 13696})
worn, bag = {[1] = helm, [6] = belt}, {main, item(8, "INVTYPE_FEET", {}, {base = 390})}
profile.checks.tier, profile.checks.sockets = true, true
tokens = 1
scan(0, {[bag[2].guid] = true})
assert(scan(1, {[main.guid] = true}).slot == 16)
bag = {}
profile.ignoredSlots[1] = true
assert(scan(1).slot == 6)
profile.ignoreSpecificSlots = false
scan(2)
profile.ignoreSpecificSlots = true
assert(scan(1).slot == 6)
profile.ignoredSlots[1] = nil
local head, waist = scan(2)
assert(head.catalyst and head.catalyst.tierCount == 0 and not waist.catalyst)
assert(head.missing == "Missing socket (Venomous Jeweler's Setting) and tier")
assert(waist.missing == "Missing socket (Miasmic Jewelbinder)")
slash("")
assert(popup.rows[1].detail.text:find(head.missing, 1, true))
assert(not popup.rows[1].action.shown)
tokens = 0
fire("CURRENCY_DISPLAY_UPDATE", 3465)
flush()
assert(not popup.rows[1].item.catalyst)
ns.Dismiss()
local lines = chat()
assert(#lines == 2 and lines[2]:find(waist.missing, 1, true) and not lines[2]:find("Use Miasmic"))
local simple = chat(true)
assert(#simple == 2 and simple[2] == "PvGC: " .. waist.link .. " " .. waist.missing)
profile.checks.enchants, tokens = true, 1
assert(scan(2).missing == "Missing enchant, socket (Venomous Jeweler's Setting) and tier")
assert(chat(true)[1]:find("Missing enchant, socket (Venomous Jeweler's Setting) and tier", 1, true))
profile.checks.enchants, tokens = false, 0

-- Keep set protection, converted pieces, ordinary ilvl exclusion and gems.
local a = item(9, "INVTYPE_TRINKET", {13657}, {set = 1458})
local b = item(10, "INVTYPE_TRINKET", {13657}, {set = 1458})
worn, bag = {[13] = a, [14] = b}, {item(11, "INVTYPE_TRINKET", {13658})}
scan(0)
worn[14], bag = bag[1], {b}
local setLine = chat(true)[1]
assert(setLine:find(b.link, 1, true) and setLine:find("Gladiator's Distinction", 1, true)
    and not setLine:find("+", 1, true))
worn[14] = nil
assert(scan(1).forSet)
worn, bag = {}, {a, b}
ns.Check("loot", {[a.guid] = true})
assert(#popup.items == 2 and row.item.link == a.link)
row.action:OnClick()
flush()
assert(#popup.items == 1 and row.item.link == b.link and row.item.forSet)
ns.Dismiss()
worn, bag = {}, {item(271503, "INVTYPE_FEET", {13658}, {mods = ":2:64:270727:29:13696"})}
local boots = scan(1)
assert(boots.level == 344 and boots.info.originalID == 270727 and boots.info.source == "conquest")
assert(boots.info.socketItem == 276187)
profile.checks.gems = true
worn, bag = {[11] = item(12, "INVTYPE_FINGER", {13658}, {sockets = 2})}, {}
assert(scan(1).missing == "Missing 2 gems")

-- Equip Best counts wearable pieces across pages, not rows. Alternatives
-- for the same slot, bank gear and equipped reminders are not extra swaps.
do
    local function expectAll(n)
        assert(popup:IsShown() and popup.equipAll:IsShown())
        assert(popup.equipAll.text == "Equip Best (" .. n .. ")", popup.equipAll.text)
    end
    local lesser = item(301, "INVTYPE_HEAD", {13657})
    local head = item(302, "INVTYPE_HEAD", {13658})
    local shoulder = item(303, "INVTYPE_SHOULDER", {13658})
    local chest = item(304, "INVTYPE_CHEST", {13658})
    local feet = item(305, "INVTYPE_FEET", {13658})
    local gloves = item(306, "INVTYPE_HAND", {13658})
    local back = item(307, "INVTYPE_CLOAK", {13658})
    ns.GetDB().bank = {{belt.link}}
    bag = {lesser, head}
    slash("")
    assert(#popup.items == 3 and not popup.equipAll:IsShown())
    assert(popup.items[1].guid == head.guid and popup.items[2].bank and popup.items[3].missing)
    profile.onlyBest = false
    slash("")
    assert(#popup.items == 4 and not popup.equipAll:IsShown())
    profile.showSettingsButton = true
    bag = {lesser, head, shoulder, chest, feet, gloves, back}
    slash("")
    expectAll(6)
    local function recordTop(self, anchor, x, y) self.top = y end
    popup.rows[3].SetPoint, popup.equipAll.SetPoint, popup.checks.SetPoint = recordTop, recordTop, recordTop
    popup.next:OnClick()
    assert(popup.page == 2 and popup.checks:IsShown())
    assert(popup.rows[3].top > popup.equipAll.top and popup.equipAll.top > popup.checks.top)
    expectAll(6)
    assert(popup.settingsButton:IsShown() and popup.settingsButton.enabled)
    popup.equipAll:OnClick()
    assert(not popup.settingsButton.enabled)
    opened = nil
    popup.settingsButton:OnClick()
    assert(not opened and popup:IsShown())
    flush()
    assert(worn[1] == head and bag[1] == lesser and worn[3] == shoulder and worn[5] == chest)
    assert(worn[8] == feet and worn[10] == gloves and worn[15] == back and not worn[6])
    assert(popup:IsShown() and #popup.items == 2 and not popup.equipAll:IsShown())
    assert(popup.items[1].bank and popup.items[2].missing == "Missing 2 gems")
    assert(popup.settingsButton.enabled)
    profile.showSettingsButton = false
    ns.Dismiss()
    ns.GetDB().bank = {}
    profile.onlyBest = true

    -- A better bank item stays visible. The batch must not silently equip
    -- a hidden alternative, even if that piece is available in the bags.
    ns.GetDB().bank = {{head.link}}
    worn, bag = {}, {lesser, shoulder, chest}
    slash("")
    assert(#popup.items == 3 and popup.items[1].bank and popup.items[1].link == head.link)
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(not worn[1] and worn[3] == shoulder and worn[5] == chest)
    assert(#popup.items == 1 and popup.items[1].bank)
    ns.Dismiss()
    bag = {head}
    assert(scan(1).guid == head.guid) -- prefer the bag copy on an exact tie
    ns.GetDB().bank = {}

    -- Stat rank breaks level ties. Ignoring the winner promotes the next
    -- eligible candidate and chat uses the same filtered list.
    local runner = item(320, "INVTYPE_HEAD", {13658}, {
        stats = {ITEM_MOD_HASTE_RATING_SHORT = 40, ITEM_MOD_MASTERY_RATING_SHORT = 25}})
    head.stats = {ITEM_MOD_HASTE_RATING_SHORT = 40, ITEM_MOD_CRIT_RATING_SHORT = 25}
    -- Two saved priorities activate the filter without opening Settings.
    priorities.usePriority, priorities.priority = true, {"haste", "crit"}
    worn, bag = {}, {runner}
    scan(0)
    assert(priorities.priority[3] == "none")
    priorities.priority[3] = "mastery"
    assert(scan(1).link == runner.link and priorities.priority[3] == "mastery")
    bag = {runner, head}
    local output = chat()
    assert(#output == 1 and output[1]:find(head.link, 1, true))
    local concise = chat(true)
    assert(#concise == 1 and concise[1]:find(head.link, 1, true))
    profile.showIgnoreButton = true
    slash("")
    assert(#popup.items == 1 and row.item.link == head.link)
    row.ignore:OnClick()
    assert(#popup.items == 1 and row.item.link == runner.link)
    profile.showIgnoreButton, profile.ignoredItems[head.id] = false, nil
    priorities.usePriority, priorities.priority, head.stats = false, {}, nil
    ns.Dismiss()

    -- A two-hander and a main/off-hand pair are competing loadouts.
    ns.GetDB().bank, worn, bag = {{top.link}}, {[16] = old}, {main, off}
    assert(scan(1).link == top.link)
    profile.onlyBest = false
    local better, alternative = scan(2)
    assert(better.bank and alternative.partner and not alternative.needsBank)
    profile.onlyBest, ns.GetDB().bank = true, {}

    -- A single paired recommendation can supply both pieces. Complete
    -- the exact pair after confirming the first swap, including in loot mode.
    spec, primary = 261, 2
    local function blade(id, bonus)
        return item(id, "INVTYPE_WEAPON", {bonus}, {kind = 15})
    end
    local left, right = blade(308, 13658), blade(309, 13658)
    worn, bag = {[16] = blade(310, 13657), [17] = blade(311, 13657)}, {left, right}
    ns.Check("loot", {[left.guid] = true})
    assert(#popup.items == 1 and row.item.partner)
    local plan = row.item
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(worn[plan.slot].guid == plan.guid and worn[plan.partner.slot].guid == plan.partner.guid)
    assert(not popup:IsShown())
    spec, primary = 62, 4

    -- Only the two trinkets that complete Gladiator's Distinction belong
    -- to this loot alert. Leave the unrelated, higher-level trinket in bags.
    local unrelated = item(312, "INVTYPE_TRINKET", {13658})
    worn, bag = {}, {a, b, unrelated}
    ns.Check("loot", {[a.guid] = true})
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(worn[13] == a and worn[14] == b and bag[3] == unrelated and not popup:IsShown())

    -- Do not start a two-trinket set when its other half is in the bank.
    ns.GetDB().bank = {{b.link}}
    worn, bag = {}, {a, head}
    slash("")
    assert(not popup.equipAll:IsShown())
    bag[3] = shoulder
    slash("")
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(worn[1] == head and worn[3] == shoulder and not worn[13] and not worn[14])
    ns.Dismiss()
    ns.GetDB().bank = {}

    -- Shared unique-equipped limits apply across slots, including armor.
    head.group, shoulder.group = 123, 123
    worn, bag = {}, {head, shoulder}
    slash("")
    assert(#popup.items == 1 and not popup.equipAll:IsShown())
    head.group, shoulder.group = nil, nil
    local ring1 = item(313, "INVTYPE_FINGER", {13658})
    local ring2 = item(314, "INVTYPE_FINGER", {13658})
    bag = {ring1, ring2}
    profile.ignoredSlots[12] = true
    slash("")
    assert(#popup.items == 1 and not popup.equipAll:IsShown())
    profile.ignoreSpecificSlots = false
    slash("")
    assert(#popup.items == 2 and popup.items[1].slot == 11 and popup.items[2].slot == 12)
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(worn[11] == ring1 and worn[12] == ring2 and not popup:IsShown())
    assert(profile.ignoredSlots[12])
    profile.ignoredSlots[12], profile.ignoreSpecificSlots = nil, true
    worn, bag = {}, {}
    ns.GetDB().bank = {{ring1.link, ring2.link, ring1.link}}
    local firstRing, secondRing = scan(2)
    assert(firstRing.bank and secondRing.bank and firstRing.slot ~= secondRing.slot)
    ns.GetDB().bank = {}

    -- Only the fourth tier piece can still bypass stat priority.
    local function tier(id, loc)
        return item(id, loc, {13658}, {set = 2055, stats = {ITEM_MOD_MASTERY_RATING_SHORT = 50}})
    end
    priorities.usePriority, priorities.priority = true, {"haste", "crit", "none"}
    worn = {[5] = tier(315, "INVTYPE_CHEST"), [7] = tier(316, "INVTYPE_LEGS"), [10] = tier(317, "INVTYPE_HAND")}
    bag = {tier(318, "INVTYPE_HEAD"), tier(319, "INVTYPE_SHOULDER"), back}
    slash("")
    expectAll(2)
    popup.equipAll:OnClick()
    flush()
    assert(worn[1] and not worn[3] and worn[15] == back)
    priorities.usePriority, priorities.priority = false, {}

    -- Interrupt after one actual swap. Combat ending or unlocking a piece
    -- must never resume a cancelled batch.
    local function begin()
        worn, bag = {}, {head, shoulder, chest}
        slash("")
        expectAll(3)
    end
    local function interrupt(stop)
        begin()
        local swap = EquipCursorItem
        function EquipCursorItem(slot)
            swap(slot)
            EquipCursorItem = swap
            stop()
        end
        popup.equipAll:OnClick()
        flush()
        assert(EquipCursorItem == swap and worn[1] == head and not worn[3] and not worn[5])
        if combat then
            combat = false
            fire("PLAYER_REGEN_ENABLED")
        end
        shoulder.locked = nil
        flush()
        assert(not worn[3] and not worn[5] and not cursor)
        ns.Dismiss()
    end
    interrupt(function() combat = true fire("PLAYER_REGEN_DISABLED") end)
    interrupt(function() popup:Hide() end)
    interrupt(function() shoulder.locked = true end)
    interrupt(function() bag[2] = {link = shoulder.link, id = shoulder.id, guid = "other-shoulder"} end)
    interrupt(function() fire("PLAYER_LEAVING_WORLD") end)

    -- A bag event alone does not confirm an equip. Wait for the expected
    -- item, then re-locate the remaining pieces if the bags were sorted.
    begin()
    local original, target, calls = EquipCursorItem, nil, 0
    function EquipCursorItem(slot)
        calls, target = calls + 1, slot
        fire("BAG_UPDATE_DELAYED")
    end
    popup.equipAll:OnClick()
    popup.equipAll:OnClick()
    table.remove(timers, 1).run()
    assert(calls == 1 and target == 1 and not next(worn))
    EquipCursorItem = original
    worn[1], bag[1], bag[2], bag[3] = head, nil, chest, shoulder
    fire("PLAYER_EQUIPMENT_CHANGED", 1)
    flush()
    assert(worn[3] == shoulder and worn[5] == chest and not popup:IsShown())

    -- Equipment requests can be rejected without an event. A timeout must
    -- neither repeat the pickup nor let other swaps through.
    begin()
    calls = 0
    function EquipCursorItem() calls = calls + 1 end
    popup.equipAll:OnClick()
    flush()
    EquipCursorItem = original
    assert(calls == 1 and not next(worn) and not cursor and popup.equipAll.enabled)
    ns.Dismiss()
    begin()
    cursor = 9
    popup.equipAll:OnClick()
    flush()
    assert(cursor == 9 and not next(worn))
    cursor = nil
    ns.Dismiss()
end
print("PvP scan, loot, equip, chat and popup integration passed.")
