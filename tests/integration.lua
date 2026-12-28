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
for key in ("SetWidth SetSize SetHeight SetPoint GetPoint SetItem SetWordWrap SetJustifyH SetAllPoints " ..
    "EnableMouse RegisterForDrag SetFrameStrata SetClampedToScreen SetMovable StartMoving StopMovingOrSizing " ..
    "SetBackdrop ClearAllPoints Raise SetDefaultText GenerateMenu SetupMenu SetItemButtonTexture HookScript"):gmatch("%w+") do
    widget[key] = noop
end
function widget:RegisterEvent(event) self.events[event] = true end
widget.RegisterUnitEvent = widget.RegisterEvent
function widget:UnregisterEvent(event) self.events[event] = nil end
function widget:UnregisterAllEvents() self.events = {} end
function widget:SetScript(name, fn) self[name] = fn end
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
GameTooltip = {IsOwned = noop, Hide = noop}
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
C_SpellBook = {IsSpellKnown = function() return false end}
function UnitLevel() return 90 end
function UnitClass() return "Mage", "MAGE", 8 end
function CanDualWield() return spec == 261 end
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
assert(profile.newLoot and profile.checks.tier and profile.checks.sockets)
profile.newLoot, profile.checks.tier = false, false
assert(not ns.GetProfile().newLoot and not ns.GetProfile().checks.tier)
profile.newLoot = true
profile.checks = {enchants = false, gems = false, sockets = false, tier = false}
local function scan(n, fresh)
    local rows, pending = ns.Scan(profile, {}, fresh)
    assert(not pending and #rows == n, "expected " .. n .. " got " .. #rows)
    return unpack(rows)
end

-- Complete weapon combinations, including a lower-level partner, with the
-- same data going through all filters and PvP scaling code as in game.
local old = item(1, staff, {13657}, {base = 364})
local main = item(2, wand, {13658}, {base = 280})
local off = item(3, held, {13659})
local top = item(4, staff, {13658})
worn[16], bag[1] = old, main
scan(0)
bag[2] = off
local pair = scan(1)
assert(pair.partner.link == off.link and pair.old == 331 and pair.level == 337.5)
scan(0, {unrelated = true})
scan(1, {[main.guid] = true})
scan(1, {[off.guid] = true})
profile.ignoredItems[off.id] = true
scan(0)
profile.ignoredItems[off.id], profile.ignoredSlots[17] = nil, true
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

-- Both settings and slash-command entry points should survive this update.
local slash = SlashCmdList.PVPGEARCHECKER
slash("options")
assert(opened == 19)
slash("skin")
assert(PvPGearCheckerSkinPicker:IsShown())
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
profile.skin = "dialog"
ns.RefreshPopupSkin()
assert(not popup:IsShown() and PvPGearCheckerPopup_dialog:IsShown())
profile.skin = "elvui"
ns.RefreshPopupSkin()
assert(popup:IsShown() and not PvPGearCheckerPopup_dialog:IsShown())
profile.skin = nil
popup:Hide()
assert(not popup.items)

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
profile.mode = "chat"
local lines, say = {}, print
print = function(s) lines[#lines+1] = s end
slash("check")
print = say
assert(#lines == 2 and lines[2]:find(waist.missing, 1, true) and not lines[2]:find("Use Miasmic"))
profile.mode = "popup"
profile.checks.enchants, tokens = true, 1
assert(scan(2).missing == "Missing enchant, socket (Venomous Jeweler's Setting) and tier")
profile.checks.enchants, tokens = false, 0

-- Keep set protection, converted pieces, ordinary ilvl exclusion and gems.
local a = item(9, "INVTYPE_TRINKET", {13657}, {set = 1458})
local b = item(10, "INVTYPE_TRINKET", {13657}, {set = 1458})
worn, bag = {[13] = a, [14] = b}, {item(11, "INVTYPE_TRINKET", {13658})}
scan(0)
worn[14], bag = nil, {b}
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
print("PvP scan, loot, equip, chat and popup integration passed.")
