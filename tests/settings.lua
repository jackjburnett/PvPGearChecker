-- Run with Lua 5.1 from the project root. Exercise the real settings panel
-- and its callbacks, including visibility inherited from section frames.
local function noop() end
local panel, input, spec = nil, nil, 1
local widgets, options, ui = {}, {}, {}
GameFontNormal = "GameFontNormal"
GameFontNormalSmall = "GameFontNormalSmall"
function CreateFrame(kind, _, parent)
    local w = setmetatable({kind = kind, parent = parent, shown = true}, {__index = ui})
    widgets[#widgets + 1] = w
    if kind == "CheckButton" then w.Text = w end
    if kind == "ScrollFrame" then w.ScrollBar = w end
    if kind == "EditBox" then input = w end
    return w
end
for name in ("RegisterEvent RegisterUnitEvent UnregisterEvent SetHideIfUnscrollable SetScrollChild " ..
    "SetHitRectInsets SetJustifyH SetWordWrap SetAutoFocus ClearFocus SetItem " ..
    "SetDefaultText SetColorTexture SetAtlas SetVertexColor SetTexture"):gmatch("%w+") do
    ui[name] = noop
end
function ui:CreateFontString() return CreateFrame("FontString", nil, self) end
ui.CreateTexture = ui.CreateFontString
function ui:SetText(text) self.text = text end
function ui:SetFontObject(font) self.font = font end
function ui:GetText() return self.text end
function ui:GetStringWidth() return #(self.text or "") * (self.font == GameFontNormalSmall and 6 or 7) end
function ui:SetSize(w, h) self.width, self.height = w, h end
function ui:SetWidth(w) self.width = w end
function ui:SetHeight(h) self.height = h end
function ui:GetWidth() return self.width or 620 end
function ui:GetHeight() return self.height or 14 end
function ui:SetChecked(value) self.checked = value end
function ui:SetEnabled(value) self.enabled = value end
function ui:SetSelectionText(fn) self.selectionText = fn end
function ui:GetChecked() return self.checked end
function ui:SetScript(key, fn) self[key] = fn end
function ui:SetShown(shown) self.shown = shown end
function ui:IsShown() return self.shown end
function ui:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function ui:Hide() self.shown = false if self.OnHide then self:OnHide() end end
function ui:Show() self.shown = true if self.OnShow then self:OnShow() end end
function ui:ClearAllPoints() self.anchor = nil end
function ui:SetPoint(point, relative, anchor, x, y)
    if type(relative) == "number" then relative, anchor, x, y = self.parent, point, relative, anchor end
    if not self.anchor or point == self.anchor then
        self.anchor, self.relative, self.to = point, relative or self.parent, anchor or point
        self.x, self.y = x or 0, y or 0
    end
end
-- Resolve offsets through nested frames rather than pinning tests to pixels.
local function position(w, horizontal)
    if not w.anchor then return 0 end
    local parent, to = w.relative, w.to
    local offset = horizontal and w.x or -w.y
    if horizontal and to:find("RIGHT") then offset = offset + (parent.width or parent:GetStringWidth()) end
    if not horizontal and to:find("BOTTOM") then offset = offset + parent:GetHeight() end
    return position(parent, horizontal) + offset
end
function ui:SetupMenu(fn) self.menu = fn end
function ui:GenerateMenu()
    self.choices, self.selected = {}, nil
    self.menu(self, {CreateCheckbox = function(_, title, _, choose, value)
        self.choices[title] = function() choose(value) end
    end, CreateRadio = function(_, title, selected, choose, value)
        if selected(value) then self.selected = title end
        self.choices[title] = function() choose(value) end
        options[title] = self.choices[title]
    end})
end
local function find(text, kind)
    for _, w in ipairs(widgets) do
        if w.text == text and (not kind or w.kind == kind) and w:IsVisible() then return w end
    end
end
local function visible(text, kind)
    local control = find(text, kind)
    assert(control, "Missing control: " .. text)
    return control
end
local function tick(name, value)
    local box = visible(name, "CheckButton")
    box:SetChecked(value)
    box:OnClick()
end

Settings = {
    RegisterCanvasLayoutCategory = function(frame) panel = frame return {} end,
    RegisterAddOnCategory = noop,
}
C_AddOns = {
    GetAddOnMetadata = function(name, key)
        assert(name == "PvPGearChecker" and key == "Version")
        return "9.8.7"
    end,
}
Enum = {BankType = {Character = 0}}
SlashCmdList, hooksecurefunc = {}, noop
C_SpecializationInfo = {
    GetSpecialization = function() return spec end,
    GetSpecializationInfo = function(i)
        if i == 3 then return 71, "Arms" end
        if i == 4 then return 254, "Marksmanship" end
        return 61 + i, i == 1 and "Arcane" or "Fire"
    end,
}
GameTooltip = {
    SetOwner = function(self, owner) self.owner = owner end,
    SetText = ui.SetText, Show = ui.Show, Hide = ui.Hide,
}
function GameTooltip_AddNormalLine(tip, text) tip.hint = text end
local function hover(name)
    local box = visible(name, "CheckButton")
    GameTooltip.hint = nil
    box:OnEnter()
    assert(GameTooltip.shown and GameTooltip.owner == box and GameTooltip.text == name and GameTooltip.hint)
    box:OnLeave()
    assert(not GameTooltip.shown)
    return GameTooltip.hint
end
C_Item = {DoesItemExistByID = function() return false end}
NORMAL_FONT_COLOR = {WrapTextInColorCode = function(_, text) return text end}
local ns = {Changed = noop, UpdateMinimap = noop, CloseSkinPicker = noop}
local skinOpens = 0
function ns.OpenSkinPicker() skinOpens = skinOpens + 1 end
for _, name in ipairs({"Core", "Weapons", "Environments", "Settings"}) do
    assert(loadfile(name .. ".lua"))("PvPGearChecker", ns)
end

panel:Show()
local title, byline, minimap = visible("PvP Gear Checker"), visible("by Karvel"), visible("Show Minimap Button")
local version = visible("· v9.8.7", "FontString")
assert(position(title, true) < position(byline, true) and position(version) == position(byline))
assert(position(byline, true) + byline:GetStringWidth() < position(version, true))
assert(position(version, true) + version:GetStringWidth() < position(minimap, true) - minimap:GetWidth())
assert(not find("Per spec"))
local statToggle, slotToggle = "Use Stat Priority", "Ignore Specific Slots"
local last = -1
for _, name in ipairs({"Pop-up Options", "Checks", "Check for PvP upgrades in:", "Additional Checks",
    "Arcane Settings", statToggle, "Weapon Types", "Ignored Gear",
    slotToggle, "Ignored Items"}) do
    local top = position(visible(name))
    assert(top > last, "Incorrect section order at " .. name)
    last = top
end

-- Each activity row has a non-clickable heading and aligned checkboxes.
-- Additional Checks uses the full width independently of the activity grid.
local function checkRow(row, left, right, expected)
    local top = position(visible(row[1], "CheckButton"))
    for j, name in ipairs(row) do
        local box = visible(name, "CheckButton")
        local x = position(box, true)
        left[j] = left[j] or x
        assert(position(box) == top and x == left[j], "Misaligned checkbox: " .. name)
        assert(box:GetChecked() == (expected == nil or expected[j]), "Unexpected state: " .. name)
        assert(x >= right + 8, "Crowded checkbox: " .. name)
        right = x + box:GetWidth() + box:GetStringWidth()
        assert(right <= box.parent:GetWidth() - 8, "Overflowing label: " .. name)
    end
    return top
end
local left, previousBottom = {}, position(visible("Check for PvP upgrades in:")) + 14
for _, row in ipairs({
    {"Arenas", {"2v2s", "3v3s", "Solo", "Skirmish"}},
    {"Battlegrounds", {"BGs", "Epic BGs", "Rated", "Blitz"}},
    {"Other", {"Brawls", "Duels", "PvP Loot"}},
}) do
    local heading = visible(row[1], "FontString")
    assert(not find(row[1], "CheckButton"))
    local top = checkRow(row[2], left, position(heading, true) + heading:GetStringWidth())
    assert(top >= previousBottom and math.abs(position(heading) - top) < 12)
    previousBottom = top + 24
end
local extra = checkRow({"Missing Enchants", "Missing Gems", "Missing Sockets", "Catalyst Conversions"}, {}, 0)
local heading = position(visible("Additional Checks"))
assert(previousBottom <= heading and heading < extra)

-- Renaming and reordering the grid must not remap existing preferences.
for name, key in pairs({
    ["2v2s"] = "arena2", ["3v3s"] = "arena3", Solo = "shuffle", Skirmish = "skirmish",
    BGs = "battleground", ["Epic BGs"] = "epicBG", Rated = "ratedBG", Blitz = "blitz",
    Brawls = "brawl", Duels = "duel",
}) do
    tick(name, false)
    assert(ns.GetProfile().environments[key] == false, "Wrong setting for " .. name)
    panel:OnRefresh()
    assert(not visible(name):GetChecked())
    tick(name, true)
    assert(ns.GetProfile().environments[key] == true)
end
tick("PvP Loot", false)
panel:OnRefresh()
assert(not ns.GetProfile().newLoot and not visible("PvP Loot"):GetChecked() and visible("Blitz"):GetChecked())
tick("PvP Loot", true)
assert(hover("Solo"):find("Solo Shuffle"))
assert(hover("Rated"):find("Rated Battlegrounds"))
assert(hover("Blitz"):find("Battleground Blitz"))
assert(hover("PvP Loot"):lower():find("purchases"))
assert(hover("Missing Gems"):find("empty sockets"))
assert(hover("Missing Sockets"):find("socket added"))
assert(hover(statToggle):find("optional third"))

local settingsButton = "Show Settings Button"
local popups = {"Pop-up Options", "Skin", "Show Ignore Button", settingsButton}
for _, name in ipairs(popups) do visible(name) end
assert(not find("Chat Options") and not find("Compact Chat Messages"))
local best = "Show Best Upgrades Only"
local skin = visible("Skin", "Button")
local mode = skin.relative
assert(mode.kind == "DropdownButton" and mode.choices.Chat and mode.choices["Pop-up"])
assert(position(skin) == position(mode) and position(skin, true) >= position(mode, true) + mode:GetWidth() + 4)
assert(position(skin, true) + skin:GetWidth() <= skin.parent:GetWidth())
assert(position(skin) + skin:GetHeight() < position(visible("Pop-up Options")))
skin:OnClick()
assert(skinOpens == 1)
local optionColumns = {position(visible("Missing Enchants"), true)}
local popupRow = {best, "Show Ignore Button", settingsButton}
local optionTop = checkRow(popupRow, optionColumns, 0, {true, false, true})
assert(ns.GetProfile().showSettingsButton and visible(settingsButton):GetChecked())
assert(hover(settingsButton):lower():find("settings"))
tick(settingsButton, nil)
panel:OnRefresh()
assert(ns.GetProfile().showSettingsButton == false and not visible(settingsButton):GetChecked())
tick(settingsButton, true)
panel:OnRefresh()
assert(ns.GetProfile().showSettingsButton and visible(settingsButton):GetChecked())
tick(best, false)
local checksTop = position(visible("Checks"))
options.Chat()
assert(ns.GetProfile().mode == "chat" and position(visible("Checks")) == checksTop)
assert(position(visible("Chat Options")) < position(visible(best)) and position(visible(best)) < checksTop)
for _, name in ipairs(popups) do assert(not find(name), name .. " still visible in chat mode") end
assert(checkRow({best, "Compact Chat Messages"}, optionColumns, 0, {false, false}) == optionTop)
tick(best, true)
tick("Compact Chat Messages", true)
assert(ns.GetProfile().simplifyOutputs)
options["Pop-up"]()
for _, name in ipairs(popups) do visible(name) end
assert(checkRow(popupRow, optionColumns, 0, {true, false, true}) == optionTop)
visible("Skin"):OnClick()
assert(skinOpens == 2)
assert(not find("Chat Options") and not find("Compact Chat Messages") and visible(best):GetChecked())
options.Chat()
panel:OnRefresh()
assert(visible("Compact Chat Messages"):GetChecked() and ns.GetProfile().onlyBest)
tick(best, false)
options["Pop-up"]()
assert(not visible(best):GetChecked() and position(visible("Checks")) == checksTop)

-- The toggles themselves use the subsection font. Hidden stat choices
-- occupy no space and cannot change through a stale dropdown callback.
assert(not find("Stat Priority") and not find("Ignored slots") and not find("Use stat priority"))
for _, name in ipairs({statToggle, slotToggle}) do
    assert(visible(name, "CheckButton").font == GameFontNormal)
end
local weapons, manual = visible("Weapon Types"), visible("Custom Weapon Types")
local closedTop = position(weapons)
assert(not find("First") and not find("Prioritise Tier Bonuses"))
tick(statToggle, true)
assert(position(weapons) > closedTop)
for _, name in ipairs({"First", "Second", "Third"}) do
    assert(position(visible(name)) > position(visible(statToggle)) and position(visible(name)) < position(weapons))
end
assert(not find("Choose all three priorities to activate the filter. Third can be None."))
local first, second, third = visible("First").relative, visible("Second").relative, visible("Third").relative
assert(not first.choices.None and not second.choices.None and third.selected == "None")
first.choices.Haste()
second.choices.Versatility()
assert(first.selected == "Haste" and second.selected == "Versatility" and third.selected == "None")
tick("Prioritise Tier Bonuses", false)
options.Mastery()
local staleHaste = options.Haste
tick(statToggle, false)
staleHaste()
assert(position(weapons) == closedTop and not find("Third") and ns.StatSettings().priority[3] == "mastery")
tick(statToggle, true)
assert(not visible("Prioritise Tier Bonuses"):GetChecked() and ns.StatSettings().priority[3] == "mastery")
assert(not find("Use spec defaults") and not manual:GetChecked())
assert(position(manual, true) > position(weapons, true) and math.abs(position(manual) - position(weapons)) < 12)
local hands = {}
for _, w in ipairs(widgets) do
    if w.selectionText then hands[#hands + 1] = w end
end
local main, off = hands[1], hands[2]
visible("Main Hand", "FontString")
visible("Off Hand", "FontString")
assert(not main.enabled and not off.enabled and main.selectionText() == "Auto (Caster)")
tick("Custom Weapon Types", true)
assert(main.enabled and off.enabled)
assert(not find("Manual choices replace the spec default for that hand. Clear them to restore the default."))
main.choices.Daggers()
assert(main.selectionText() == "Daggers" and off.selectionText() == "Auto (Held off-hand)")
tick("Custom Weapon Types", false)
assert(not main.enabled and not off.enabled and main.selectionText() == "Auto (Caster)")
tick("Custom Weapon Types", true)
assert(main.selectionText() == "Daggers")
tick("Show Minimap Button", true)
tick("Show Ignore Button", true)

-- Only the slot grid collapses. The ignored-item editor follows directly
-- underneath it, and the saved slot choices survive a disabled toggle.
local toggle = visible(slotToggle)
local collapsed = position(visible("Ignored Items"))
assert(not toggle:GetChecked() and collapsed - position(toggle) < 48)
for _, slot in ipairs(ns.slots) do assert(not find(slot[2], "CheckButton")) end
tick(slotToggle, true)
local expanded = position(visible("Ignored Items"))
assert(expanded > collapsed)
for _, slot in ipairs(ns.slots) do
    local box = visible(slot[2], "CheckButton")
    assert(position(box) > position(toggle) and position(box) + box:GetHeight() <= expanded)
end
tick("Head", true)
tick(slotToggle, false)
panel:Hide()
panel:Show()
assert(not toggle:GetChecked() and not find("Head") and position(visible("Ignored Items")) == collapsed)
input:SetText("271503")
visible("Ignore"):OnClick()
assert(ns.GetProfile().ignoredItems[271503] and not find("Head"))
tick(slotToggle, true)
assert(visible("Head"):GetChecked() and position(visible("Ignored Items")) == expanded)
visible("Remove")
tick("2v2s", false)
local staleChoice = options.Haste
options.Mastery()
assert(ns.StatSettings().priority[3] == "mastery")
spec = 2
panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
visible("Fire Settings")
visible("Weapon Types")
assert(not find("Arcane Settings") and not main.enabled and main.selectionText() == "Auto (Caster)")
assert(not visible(statToggle):GetChecked() and not find("First") and not find("Prioritise Tier Bonuses"))
assert(position(weapons) == closedTop and ns.StatSettings().tierIgnoresPriority)
assert(not visible("Custom Weapon Types"):GetChecked())
assert(visible("Show Minimap Button"):GetChecked() and visible("Show Ignore Button"):GetChecked())
assert(visible(settingsButton):GetChecked())
tick(settingsButton, false)
assert(visible("Head"):GetChecked() and not visible("2v2s"):GetChecked())
staleChoice()
assert(ns.StatSettings().priority[3] == "none" and ns.StatSettings(62).priority[3] == "mastery")
spec = 1
panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
assert(not ns.GetProfile().showSettingsButton and not visible(settingsButton):GetChecked())
assert(visible(statToggle):GetChecked() and not visible("Prioritise Tier Bonuses"):GetChecked())
assert(visible("Custom Weapon Types"):GetChecked() and main.enabled and main.selectionText() == "Daggers")
assert(ns.GetProfile().ignoredItems[271503])
visible("Remove"):OnClick()
assert(not ns.GetProfile().ignoredItems[271503] and not find("Remove"))
-- An unused off hand has a neutral label. Custom filters still support
-- choosing a shield, and a real two-handed main hand retains its label.
spec = 3
panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
assert(main.selectionText() == "Auto (Two-handed)" and off.selectionText() == "Not Applicable")
tick("Custom Weapon Types", true)
off.choices.Shields()
assert(off.selectionText() == "Shields")
off.choices["Not Applicable"]()
assert(off.selectionText() == "Not Applicable")
spec = 4
panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
assert(main.selectionText() == "Auto (Ranged)" and off.selectionText() == "Not Applicable")
spec = 0
panel:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
visible("Specialization Settings")
visible("Weapon Types")
assert(not manual.enabled and not main.enabled and not off.enabled and not visible(statToggle).enabled)
assert(not find("Arcane Settings"))
spec = 1

-- Legacy false entries are not ignored slots. Existing shared priorities
-- seed a separate table for each spec.
local shared = {mode = "chat", priority = {"crit", "haste", "none"}, usePriority = true, tierIgnoresPriority = false,
    environments = {}, ignoredItems = {}, ignoredSlots = {[1] = false, [5] = false}}
PvPGearCheckerDB = {perSpec = false, profiles = {character = shared}}
assert(ns.GetProfile() == shared)
panel:OnRefresh()
assert(not toggle:GetChecked() and not find("Head"))
ns.StatSettings().priority[1] = "mastery"
spec = 2
assert(ns.StatSettings().priority[1] == "crit" and shared.priority[1] == "crit")
assert(ns.StatSettings().usePriority and not ns.StatSettings().tierIgnoresPriority)

-- Wait for the active spec on login, then keep its general preferences
-- across every spec change. Existing priorities and weapon choices survive.
local arcane = {mode = "popup", priority = {"versatility"}, onlyBest = true}
local fire = {mode = "chat", priority = {"haste"}, onlyBest = false, ignoredItems = {[42] = true},
    environments = {}, ignoredSlots = {[1] = false, [5] = true}}
PvPGearCheckerDB = {perSpec = true, profiles = {character = shared, [62] = arcane, [63] = fire},
    weaponTypes = {[62] = {manual = true}}}
spec = 0
ns.GetProfile()
spec = 2
assert(ns.GetProfile() == fire and ns.StatSettings().priority[1] == "haste" and ns.StatSettings().priority[3] == "none")
assert(fire.showSettingsButton == true)
panel:OnRefresh()
assert(toggle:GetChecked() and visible("Chest"):GetChecked() and not visible("Head"):GetChecked())
spec = 1
assert(ns.GetProfile() == fire and not ns.GetProfile().onlyBest and ns.GetProfile().ignoredItems[42])
assert(ns.StatSettings().priority[1] == "versatility" and ns.WeaponSettings(62).manual)
print("Settings layout, mode changes, spec refresh and ignored items passed.")
