local addonName, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()
local content
local width = 620
-- The third column has shorter labels, leaving room for the other three.
local columns = {8, 160, 320, 452}
local checksTop = 26
local additionalTop = checksTop + 100
local specTop = additionalTop + 56
local priorityTop = specTop + 26
-- Weapon and ignored gear controls move together below the stat choices.
local gearTop = 64
local slotsTop = gearTop + 26
local slotHeight = math.ceil(#ns.slots / #columns) * 24

local function label(text, x, y, font, parent)
    local line = (parent or content):CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetText(text)
    return line
end

local function heading(text, y, parent)
    parent = parent or content
    local title = label(text, 12, y, "GameFontNormalLarge", parent)
    local rule = parent:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("LEFT", title, "RIGHT", 10, 0)
    rule:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(1, 0.82, 0, 0.24)
    return title
end

local function checkbox(text, x, y, callback, parent, font)
    local box = CreateFrame("CheckButton", nil, parent or content, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, -y)
    if font then box.Text:SetFontObject(font) end
    box.Text:SetText(text)
    box:SetHitRectInsets(0, -box.Text:GetStringWidth(), 0, 0)
    box:SetScript("OnClick", function(self)
        callback(self:GetChecked())
        ns.Changed()
    end)
    return box
end

local function sectionToggle(text, top, callback, parent)
    return checkbox(text, 8, top - 6, callback, parent, GameFontNormal)
end

local function tooltip(box, hint)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.Text:GetText())
        GameTooltip_AddNormalLine(GameTooltip, hint)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function grid(options, field, y, parent, offsets)
    offsets = offsets or columns
    local boxes = {}
    for i, option in ipairs(options) do
        local key, text, hint = option[1], option[2], option[3]
        local x = offsets[(i - 1) % #offsets + 1]
        local top = y + math.floor((i - 1) / #offsets) * 24
        boxes[key] = checkbox(text, x, top, function(enabled)
            ns.GetProfile()[field][key] = enabled
        end, parent, GameFontNormalSmall)
        if hint then tooltip(boxes[key], hint) end
    end
    return boxes
end

local function dropdown(x, y, menuWidth, parent)
    local menu = CreateFrame("DropdownButton", nil, parent or content, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y)
    menu:SetWidth(menuWidth)
    return menu
end

function ns.IgnoreItem(id)
    ns.GetProfile().ignoredItems[id] = true
    if panel:IsShown() then panel:RefreshIgnoredItems() end
end

local function createIgnoredRow(parent, index)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 12, -74 - (index - 1) * 34)
    row:SetSize(600, 32)
    row.icon = CreateFrame("ItemButton", nil, row)
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(row.itemID)
    end)
    row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", 38, 0)
    row.name:SetWidth(330)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.idText = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.idText:SetPoint("RIGHT", -150, 0)
    local remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    remove:SetPoint("RIGHT")
    remove:SetSize(132, 24)
    remove:SetText("Remove")
    remove:SetScript("OnClick", function()
        ns.GetProfile().ignoredItems[row.itemID] = nil
        ns.Changed()
        panel:RefreshIgnoredItems()
    end)
    return row
end

local function buildItemControls(parent, layout)
    label("Ignored Items", 12, 0, nil, parent)
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, 20, "GameFontHighlight", parent)

    local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -42)
    input:SetSize(230, 24)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and not issecretvalue(link) and type(link) == "string" and link:find("item:", 1, true) then
            input:SetText(link)
        end
    end)

    local add = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    add:SetPoint("LEFT", input, "RIGHT", 10, 0)
    add:SetSize(100, 24)
    add:SetText("Ignore")
    local status = label("", 370, 48, "GameFontHighlight", parent)
    local empty = label("No ignored items.", 12, 80, "GameFontDisable", parent)
    local rows = {}

    function panel:RefreshIgnoredItems()
        status:SetText("")
        local ids = {}
        for id in pairs(ns.GetProfile().ignoredItems) do
            ids[#ids + 1] = id
        end
        table.sort(ids)
        empty:SetShown(#ids == 0)
        for i, id in ipairs(ids) do
            local row = rows[i] or createIgnoredRow(parent, i)
            rows[i] = row
            row.itemID = id
            row.idText:SetText("ID " .. id)
            row.name:SetText("Item " .. id)
            row.icon:SetItem(id)
            if C_Item.DoesItemExistByID(id) then
                local item = Item:CreateFromItemID(id)
                item:ContinueOnItemLoad(function()
                    -- A removal or profile change can reuse a row before the data arrives.
                    if row.itemID == id then
                        row.name:SetText(item:GetItemLink() or item:GetItemName() or ("Item " .. id))
                    end
                end)
            end
            row:Show()
        end
        for i = #ids + 1, #rows do
            rows[i].itemID = nil
            rows[i]:Hide()
        end
        parent:SetHeight(84 + math.max(1, #ids) * 34)
        layout()
    end

    local function refresh()
        input:SetText("")
        input:ClearFocus()
        panel:RefreshIgnoredItems()
    end

    local function ignore()
        local text = input:GetText()
        local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
        if not id or id < 1 or id > 2147483647 then
            status:SetText(RED_FONT_COLOR:WrapTextInColorCode("Enter an item ID or item link."))
            return
        end
        ns.IgnoreItem(id)
        ns.Changed()
        input:SetText("")
        input:ClearFocus()
        status:SetText("Ignoring item " .. id .. ".")
    end
    add:SetScript("OnClick", ignore)
    input:SetScript("OnEnterPressed", ignore)
    return refresh
end

local function buildWeaponControls(parent)
    label("Weapon Types", 12, 0, nil, parent)
    label("Main Hand", 12, 28, "GameFontHighlight", parent)
    label("Off Hand", 320, 28, "GameFontHighlight", parent)

    local function fallback(specID, slot)
        local group = ns.WeaponGroup(specID, slot)
        if not group then return "Any eligible type" end
        if #group.choices == 0 then return group.title end
        return "Auto (" .. group.title .. ")"
    end

    local function handMenu(slot, x)
        local menu = dropdown(x, 21, 208, parent)
        menu:SetSelectionText(function()
            local specID = ns.GetActiveSpec()
            local selected = specID > 0 and ns.WeaponSettings(specID).manual and ns.WeaponSelection(specID, slot)
            if not selected then return fallback(specID, slot) end
            local count, last = 0, nil
            for kind in pairs(selected) do count, last = count + 1, kind end
            return count == 1 and ns.weaponNames[last] or (count .. " types selected")
        end)
        menu:SetupMenu(function(_, root)
            local specID = ns.GetActiveSpec()
            local choices = ns.WeaponChoices(specID, slot)
            if not choices or not ns.WeaponSettings(specID).manual then return end
            local function choose(kind)
                if specID ~= ns.GetActiveSpec() or not ns.WeaponSettings(specID).manual then return end
                ns.SetWeaponSelection(specID, slot, kind)
                ns.Changed()
                menu:GenerateMenu()
            end
            root:CreateRadio(fallback(specID, slot), function()
                return not ns.WeaponSelection(specID, slot)
            end, function() choose(nil) end)
            local function checked(kind)
                local selected = ns.WeaponSelection(specID, slot)
                return selected and selected[kind] or false
            end
            for _, kind in ipairs(choices) do
                root:CreateCheckbox(ns.weaponNames[kind], checked, choose, kind)
            end
        end)
        return function(specID, enabled)
            local choices = ns.WeaponChoices(specID, slot)
            menu:SetEnabled(enabled and choices ~= nil and #choices > 0)
            menu:SetDefaultText(fallback(specID, slot))
            menu:GenerateMenu()
        end
    end
    local refreshMain = handMenu(16, 93)
    local refreshOff = handMenu(17, 400)
    local manual = checkbox("Custom Weapon Types", 316, -6, function(checked)
        local specID = ns.GetActiveSpec()
        if not ns.WeaponGroup(specID, 16) then return end
        ns.WeaponSettings(specID).manual = checked
        refreshMain(specID, checked)
        refreshOff(specID, checked)
    end, parent)
    return function()
        local specID = ns.GetActiveSpec()
        local supported = ns.WeaponGroup(specID, 16) ~= nil
        local enabled = supported and ns.WeaponSettings(specID).manual
        manual:SetEnabled(supported)
        manual:SetChecked(enabled)
        refreshMain(specID, enabled)
        refreshOff(specID, enabled)
    end
end

local function buildPriorities(controls, layout)
    local choices = {
        { "crit", "Critical Strike" }, { "haste", "Haste" }, { "mastery", "Mastery" },
        { "versatility", "Versatility" }, { "none", "None" },
    }
    local menus = {}
    local function refresh()
        local specID = ns.GetActiveSpec()
        local active = specID > 0 and ns.StatSettings(specID).usePriority == true
        controls:SetShown(active)
        if not active then return end
        for _, menu in ipairs(menus) do
            menu:GenerateMenu()
        end
    end
    local enabled = sectionToggle("Use Stat Priority", priorityTop, function(checked)
        ns.StatSettings().usePriority = checked
        refresh()
        layout()
    end)
    tooltip(enabled,
        "Choose two stats to activate the filter. Gear with secondary stats must have your first choice. "
        .. "If it has more than one, it also needs your second or optional third choice. Your second choice wins ties.")
    local tier = checkbox("Prioritise Tier Bonuses", 316, 0, function(checked)
        ns.StatSettings().tierIgnoresPriority = checked
    end, controls)
    tooltip(tier,
        "Show upgrades that add a piece toward your current-season 2-piece or 4-piece set bonus even if their secondary stats don't match your priorities.")
    for index, captionText in ipairs({ "First", "Second", "Third" }) do
        local menu = dropdown(60 + (index - 1) * 202, 27, 146, controls)
        local caption = controls:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("RIGHT", menu, "LEFT", -6, 0)
        caption:SetText(captionText)
        menus[index] = menu
        menu:SetDefaultText("Choose a stat")
        menu:SetupMenu(function(_, root)
            local specID = ns.GetActiveSpec()
            local priority = ns.StatSettings(specID).priority
            local function selected(key)
                return priority[index] == key
            end
            local function choose(key)
                if specID ~= ns.GetActiveSpec() or not controls:IsShown() then return end
                -- Swap priorities when possible. Only the third allows None.
                for i = 1, 3 do
                    if priority[i] == key then
                        priority[i] = priority[index] ~= "none" and priority[index] or nil
                    end
                end
                priority[index] = key
                ns.Changed()
                refresh()
            end
            for _, choice in ipairs(choices) do
                if choice[1] ~= "none" or index == 3 then
                    root:CreateRadio(choice[2], selected, choose, choice[1])
                end
            end
        end)
    end
    return function()
        local specID = ns.GetActiveSpec()
        local settings = ns.StatSettings(specID)
        enabled:SetEnabled(specID > 0)
        enabled:SetChecked(settings.usePriority == true)
        tier:SetChecked(settings.tierIgnoresPriority)
        refresh()
    end
end

local function buildPanel()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -28, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetWidth(width)
    scroll:SetScrollChild(canvas)

    local title = label("PvP Gear Checker", 12, 10, "GameFontNormalLarge", canvas)
    local author = canvas:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    author:SetPoint("LEFT", title, "RIGHT", 8, -1)
    author:SetText("by Karvel")
    local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
    if version and version ~= "" then
        local versionText = canvas:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        versionText:SetPoint("LEFT", author, "RIGHT", 5, 0)
        versionText:SetText("· v" .. version)
    end
    local minimap = checkbox("Show Minimap Button", 0, 6, function(checked)
        ns.GetProfile().showMinimap = checked
        ns.UpdateMinimap()
    end, canvas)
    minimap:ClearAllPoints()
    minimap:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -14 - minimap.Text:GetStringWidth(), -6)

    label("Show upgrades in", 12, 46, "GameFontHighlight", canvas)
    local mode = dropdown(139, 39, 136, canvas)
    local skin = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    skin:SetPoint("LEFT", mode, "RIGHT", 10, 0)
    skin:SetSize(80, 24)
    skin:SetText("Skin")
    skin:SetScript("OnClick", ns.OpenSkinPicker)

    -- Both alert modes use the same best-upgrade checkbox.
    local headerHeight, optionsHeight = 76, 64
    local options = CreateFrame("Frame", nil, canvas)
    options:SetPoint("TOPLEFT", 0, -headerHeight)
    options:SetSize(width, optionsHeight)
    local optionsTitle = heading("Pop-up Options", 0, options)
    local onlyBest = checkbox("Show Best Upgrades Only", 8, 25, function(checked)
        ns.GetProfile().onlyBest = checked
    end, options, GameFontNormalSmall)
    tooltip(onlyBest,
        "Show the best upgrade for each slot in pop-up and chat alerts. Additional checks stay visible.")
    local showIgnore = checkbox("Show Ignore Button", 216, 25, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end, options, GameFontNormalSmall)
    local showSettings = checkbox("Show Settings Button", 424, 25, function(checked)
        ns.GetProfile().showSettingsButton = checked or false
    end, options, GameFontNormalSmall)
    tooltip(showSettings, "Add a cog beside the close button on gear alerts. Click it to open these settings.")
    local simplify = checkbox("Compact Chat Messages", 216, 25, function(checked)
        ns.GetProfile().simplifyOutputs = checked
    end, options, GameFontNormalSmall)
    local function showOptions(value)
        local chat = value == "chat"
        optionsTitle:SetText(chat and "Chat Options" or "Pop-up Options")
        skin:SetShown(not chat)
        showIgnore:SetShown(not chat)
        showSettings:SetShown(not chat)
        simplify:SetShown(chat)
    end
    mode:SetupMenu(function(_, root)
        local function selected(value)
            return ns.GetProfile().mode == value
        end
        local function choose(value)
            ns.GetProfile().mode = value
            showOptions(value)
            ns.Changed()
        end
        root:CreateRadio("Pop-up", selected, choose, "popup")
        root:CreateRadio("Chat", selected, choose, "chat")
    end)

    content = CreateFrame("Frame", nil, canvas)
    content:SetPoint("TOPLEFT", 0, -headerHeight - optionsHeight)
    content:SetWidth(width)
    local statControls = CreateFrame("Frame", nil, content)
    statControls:SetPoint("TOPLEFT", 0, -priorityTop + 6)
    statControls:SetSize(width, 56)
    local lower = CreateFrame("Frame", nil, content)
    lower:SetWidth(width)
    local slotGrid = CreateFrame("Frame", nil, lower)
    slotGrid:SetPoint("TOPLEFT", 0, -slotsTop - 21)
    slotGrid:SetSize(width, slotHeight)
    local itemList = CreateFrame("Frame", nil, lower)
    itemList:SetWidth(width)
    local function layout()
        local weaponsTop = priorityTop + (statControls:IsShown() and 64 or 32)
        lower:SetPoint("TOPLEFT", 0, -weaponsTop)
        local showSlots = ns.GetProfile().ignoreSpecificSlots
        slotGrid:SetShown(showSlots)
        local itemsTop = slotsTop + 30 + (showSlots and slotHeight or 0)
        itemList:SetPoint("TOPLEFT", 0, -itemsTop)
        lower:SetHeight(itemsTop + itemList:GetHeight())
        content:SetHeight(weaponsTop + lower:GetHeight())
        canvas:SetHeight(headerHeight + optionsHeight + content:GetHeight())
    end

    heading("Checks", 0)
    label("Check for PvP upgrades in:", 12, checksTop)
    local activityTop = checksTop + 19
    local activityColumns = {140, 260, 380, 500}
    for row, name in ipairs({"Arenas", "Battlegrounds", "Other"}) do
        label(name, 12, activityTop + (row - 1) * 24 + 6, "GameFontHighlight")
    end
    local environments = grid(ns.environments, "environments", activityTop, content, activityColumns)
    local loot = checkbox("PvP Loot", activityColumns[3], activityTop + 2 * 24, function(checked)
        ns.GetProfile().newLoot = checked
    end, content, GameFontNormalSmall)
    label("Additional Checks", 12, additionalTop)
    local checks = grid({
        { "enchants", "Missing Enchants" }, { "gems", "Missing Gems" },
        { "sockets", "Missing Sockets" }, { "tier", "Catalyst Conversions" },
    }, "checks", additionalTop + 19)
    tooltip(loot,
        "Check purchases, rewards and drops for PvP upgrades. Alerts wait until combat ends.")
    tooltip(checks.gems,
        "Find empty sockets on equipped gear, including rings and necklaces. Fill each empty socket with a gem.")
    tooltip(checks.sockets,
        "Find equipped head, waist and wrist items that can have a socket added. The alert names the item needed to add the socket.")
    tooltip(checks.tier,
        "Flag equipped Epic items you can convert to Season 2 tier when you have a Catalyst charge or crystallized token and fewer than four pieces equipped.")

    local specTitle = heading("Specialization Settings", specTop)
    local refreshPriorities = buildPriorities(statControls, layout)
    local refreshWeapons = buildWeaponControls(lower)
    heading("Ignored Gear", gearTop, lower)
    local ignoreSlots = sectionToggle("Ignore Specific Slots", slotsTop, function(checked)
        ns.GetProfile().ignoreSpecificSlots = checked or false
        layout()
    end, lower)
    tooltip(ignoreSlots,
        "Skip the selected slots during gear checks. Turn this off to check all slots and keep your selections.")
    local slots = grid(ns.slots, "ignoredSlots", 0, slotGrid)
    local refreshItems = buildItemControls(itemList, layout)

    function panel:OnRefresh()
        local profile = ns.GetProfile()
        local spec = C_SpecializationInfo.GetSpecialization()
        local name = spec and spec > 0 and select(2, C_SpecializationInfo.GetSpecializationInfo(spec))
        specTitle:SetText(name and (name .. " Settings") or "Specialization Settings")
        ignoreSlots:SetChecked(profile.ignoreSpecificSlots)
        minimap:SetChecked(profile.showMinimap == true)
        showIgnore:SetChecked(profile.showIgnoreButton == true)
        showSettings:SetChecked(profile.showSettingsButton == true)
        simplify:SetChecked(profile.simplifyOutputs == true)
        onlyBest:SetChecked(profile.onlyBest)
        loot:SetChecked(profile.newLoot)
        showOptions(profile.mode)
        mode:GenerateMenu()
        for key, box in pairs(environments) do
            box:SetChecked(profile.environments[key] ~= false)
        end
        for key, box in pairs(checks) do
            box:SetChecked(profile.checks[key] == true)
        end
        for slot, box in pairs(slots) do
            box:SetChecked(profile.ignoredSlots[slot])
        end
        refreshPriorities()
        refreshWeapons()
        refreshItems()
    end
end

panel:SetScript("OnShow", function(self)
    if not self.OnRefresh then
        buildPanel()
    end
    self:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    self:OnRefresh()
end)
panel:SetScript("OnEvent", function(self)
    self:OnRefresh()
end)
panel:SetScript("OnHide", function(self)
    self:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
end)

local category = Settings.RegisterCanvasLayoutCategory(panel, "PvP Gear Checker")
Settings.RegisterAddOnCategory(category)

function ns.OpenSettings()
    return Settings.OpenToCategory(category:GetID())
end

SLASH_PVPGEARCHECKER1 = "/pvgc"
SlashCmdList.PVPGEARCHECKER = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)%s*$")
    if command == "" or command == "check" then return ns.Check("manual") end
    if command == "options" then return ns.OpenSettings() end
    if command == "skin" then return ns.OpenSkinPicker() end
    print("Use /pvgc to check gear, /pvgc options for settings or /pvgc skin to choose a skin.")
end
