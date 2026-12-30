local _, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()
local content
local slotsTop = 251
local weaponsTop = slotsTop + 28 + math.ceil(#ns.slots / 4) * 24
local priorityTop = weaponsTop + 108
local ignoredTop = priorityTop + 117

local function label(text, x, y, font)
    local line = content:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetText(text)
    return line
end

local function checkbox(text, x, y, callback)
    local box = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", x, -y)
    box.Text:SetText(text)
    box:SetHitRectInsets(0, -box.Text:GetStringWidth(), 0, 0)
    box:SetScript("OnClick", function(self)
        callback(self:GetChecked())
        ns.Changed()
    end)
    return box
end

local function tooltip(box, title, hint)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip_AddNormalLine(GameTooltip, hint)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function grid(options, field, y, columns, spacing)
    local boxes = {}
    for i, option in ipairs(options) do
        local key, text = option[1], option[2]
        local x = 8 + ((i - 1) % columns) * spacing
        local top = y + math.floor((i - 1) / columns) * 24
        boxes[key] = checkbox(text, x, top, function(enabled)
            ns.GetProfile()[field][key] = enabled
        end)
    end
    return boxes
end

local function dropdown(x, y, width)
    local menu = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y)
    menu:SetWidth(width)
    return menu
end

function ns.IgnoreItem(id)
    ns.GetProfile().ignoredItems[id] = true
    if panel:IsShown() then panel:RefreshIgnoredItems() end
end

local function createIgnoredRow(index)
    local row = CreateFrame("Frame", nil, content)
    row:SetPoint("TOPLEFT", 12, -ignoredTop - 74 - (index - 1) * 34)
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
    remove:SetText("Stop ignoring")
    remove:SetScript("OnClick", function()
        ns.GetProfile().ignoredItems[row.itemID] = nil
        ns.Changed()
        panel:RefreshIgnoredItems()
    end)
    return row
end

local function buildItemControls()
    label("Ignored items", 12, ignoredTop)
    local showIgnore = checkbox("Enable ignore button", 126, ignoredTop - 6, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end)
    local onlyBest = checkbox("Only show best upgrades", 316, ignoredTop - 6, function(checked)
        ns.GetProfile().onlyBest = checked
    end)
    tooltip(onlyBest, "Only show best upgrades",
        "Show the best upgrade for each slot from your bags and character bank. Additional checks stay visible.")
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, ignoredTop + 20, "GameFontHighlight")

    local input = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -ignoredTop - 42)
    input:SetSize(230, 24)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and not issecretvalue(link) and type(link) == "string" and link:find("item:", 1, true) then
            input:SetText(link)
        end
    end)

    local add = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    add:SetPoint("LEFT", input, "RIGHT", 10, 0)
    add:SetSize(100, 24)
    add:SetText("Ignore")
    local status = label("", 370, ignoredTop + 48, "GameFontHighlight")
    local empty = label("No ignored items.", 12, ignoredTop + 80, "GameFontDisable")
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
            local row = rows[i] or createIgnoredRow(i)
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
        content:SetHeight(ignoredTop + 84 + math.max(1, #ids) * 34)
    end

    local function refresh()
        local profile = ns.GetProfile()
        input:SetText("")
        input:ClearFocus()
        showIgnore:SetChecked(profile.showIgnoreButton == true)
        onlyBest:SetChecked(profile.onlyBest)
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

local function buildWeaponControls()
    local heading = label("Weapon types", 12, weaponsTop)
    local hint = label("", 12, weaponsTop + 81, "GameFontHighlightSmall")
    local function toggle(title, key, x)
        return checkbox(title, x, weaponsTop + 19, function(checked)
            local specID = ns.GetActiveSpec()
            if specID == 0 then return end
            ns.WeaponSettings(specID)[key] = checked
            panel:OnRefresh()
        end)
    end
    local automatic = toggle("Use spec defaults", "auto", 8)
    local manual = toggle("Manual filter", "manual", 316)
    label("Main hand", 12, weaponsTop + 54, "GameFontHighlight")
    label("Off hand", 320, weaponsTop + 54, "GameFontHighlight")

    local function fallback(specID, slot)
        local group = ns.WeaponGroup(specID, slot)
        if not group or not ns.WeaponSettings(specID).auto then return "Any eligible type" end
        if #group.choices == 0 then return "Two-handed" end
        return "Auto (" .. group.title .. ")"
    end

    local function handMenu(slot, x)
        local menu = dropdown(x, weaponsTop + 47, 208)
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
    return function(name)
        local specID = ns.GetActiveSpec()
        local supported = ns.WeaponGroup(specID, 16) ~= nil
        local settings = supported and ns.WeaponSettings(specID)
        heading:SetText(name and ("Weapon types for " .. name) or "Weapon types")
        automatic:SetEnabled(supported)
        manual:SetEnabled(supported)
        automatic:SetChecked(supported and settings.auto)
        manual:SetChecked(supported and settings.manual)
        refreshMain(specID, supported and settings.manual)
        refreshOff(specID, supported and settings.manual)
        if not supported then
            hint:SetText("Choose a specialization to set weapon filters.")
        elseif settings.manual and settings.auto then
            hint:SetText("Manual choices replace the spec default for that hand. Clear them to restore the default.")
        elseif settings.manual then
            hint:SetText("Choose one or more types per hand. Leave a hand empty to allow any eligible type.")
        elseif settings.auto then
            hint:SetText("Using your spec's weapon types. Enable Manual filter to change either hand.")
        else
            hint:SetText("All weapons eligible for your character and specialization are considered.")
        end
    end
end

local function buildPriorities()
    label("Stat Priority", 12, priorityTop)
    local choices = {
        { "crit", "Critical Strike" }, { "haste", "Haste" }, { "mastery", "Mastery" },
        { "versatility", "Versatility" }, { "none", "None" },
    }
    local menus = {}
    local hint = label("", 12, priorityTop + 78, "GameFontHighlight")
    hint:SetJustifyH("LEFT")
    local function refresh()
        local profile = ns.GetProfile()
        for _, menu in ipairs(menus) do
            menu:SetEnabled(profile.usePriority)
            menu:GenerateMenu()
        end
        local priority = profile.priority
        if profile.usePriority and not (priority[1] and priority[2] and priority[3]) then
            hint:SetText(NORMAL_FONT_COLOR:WrapTextInColorCode(
                "Choose all three priorities to activate the filter. Third can be None."))
        else
            hint:SetText("Gear with secondary stats needs your first pick. With two or more, it also needs your\n"
                .. "second or third pick. Second wins ties. Gear without secondary stats passes this filter.")
        end
    end
    local enabled = checkbox("Use stat priority", 8, priorityTop + 19, function(checked)
        ns.GetProfile().usePriority = checked
        refresh()
    end)
    local tier = checkbox("Tier ignores stat priority", 316, priorityTop + 19, function(checked)
        ns.GetProfile().tierIgnoresPriority = checked
    end)
    tooltip(tier, "Tier ignores stat priority",
        "Show upgrades that add a piece toward your current-season 2-piece or 4-piece set bonus even if their secondary stats don't match your priorities.")
    for index, title in ipairs({ "First", "Second", "Third" }) do
        local menu = dropdown(62 + (index - 1) * 212, priorityTop + 45, 146)
        local caption = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        caption:SetPoint("RIGHT", menu, "LEFT", -6, 0)
        caption:SetText(title)
        menus[index] = menu
        menu:SetDefaultText("Choose a stat")
        menu:SetupMenu(function(_, root)
            local priority = ns.GetProfile().priority
            local function selected(key)
                return priority[index] == key
            end
            local function choose(key)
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
        local profile = ns.GetProfile()
        enabled:SetChecked(profile.usePriority)
        tier:SetChecked(profile.tierIgnoresPriority)
        refresh()
    end
end

local function buildPanel()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -28, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(620, ignoredTop + 118)
    scroll:SetScrollChild(content)

    label("PvP Gear Checker", 12, 10, "GameFontNormalLarge")
    local minimap = checkbox("Minimap button", 178, 6, function(checked)
        ns.GetProfile().showMinimap = checked
        ns.UpdateMinimap()
    end)
    local skin = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    skin:SetPoint("TOPLEFT", 317, -6)
    skin:SetSize(110, 24)
    skin:SetText("Skin")
    skin:SetScript("OnClick", ns.OpenSkinPicker)
    label("Show upgrades in", 12, 46, "GameFontHighlight")
    local mode = dropdown(139, 39, 136)
    mode:SetupMenu(function(_, root)
        local function selected(value)
            return ns.GetProfile().mode == value
        end
        local function choose(value)
            ns.GetProfile().mode = value
            ns.Changed()
        end
        root:CreateRadio("Pop-up", selected, choose, "popup")
        root:CreateRadio("Chat", selected, choose, "chat")
    end)
    local active = label("", 322, 46, "GameFontHighlight")
    local separate = checkbox("Per spec", 502, 39, function(checked)
        ns.CloseSkinPicker()
        ns.GetDB().perSpec = checked
        ns.UpdateMinimap()
        panel:OnRefresh()
    end)
    label("Check for upgrades", 12, 75)
    local environments = grid(ns.environments, "environments", 94, 3, 212)
    local loot = checkbox("New PvP loot", 220, 166, function(checked)
        ns.GetProfile().newLoot = checked
    end)
    label("Additional Checks", 12, 199)
    local checks = grid({
        { "enchants", "Enchants" }, { "gems", "Gems" }, { "sockets", "Jeweller's sockets" },
        { "tier", "Missing tier" },
    }, "checks", 218, 4, 159)
    tooltip(loot, "New PvP loot",
        "Check purchases, rewards and drops for PvP upgrades. Alerts wait until combat ends.")
    tooltip(checks.tier, "Missing tier",
        "Flag equipped Epic items you can convert to Season 2 tier when you have a Catalyst charge or crystallized token and fewer than four pieces equipped.")
    label("Ignored slots", 12, slotsTop)
    local slots = grid(ns.slots, "ignoredSlots", slotsTop + 19, 4, 159)
    local refreshWeapons = buildWeaponControls()
    local refreshPriorities = buildPriorities()
    local refreshItems = buildItemControls()

    function panel:OnRefresh()
        local perSpec = ns.GetDB().perSpec
        local profile = ns.GetProfile()
        local spec = C_SpecializationInfo.GetSpecialization()
        local name = spec and spec > 0 and select(2, C_SpecializationInfo.GetSpecializationInfo(spec))
        active:SetText("Editing " .. (perSpec and name or "all specializations"))
        separate:SetChecked(perSpec)
        minimap:SetChecked(profile.showMinimap == true)
        loot:SetChecked(profile.newLoot)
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
        refreshWeapons(name)
        refreshPriorities()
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

SLASH_PVPGEARCHECKER1 = "/pvgc"
SlashCmdList.PVPGEARCHECKER = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)%s*$")
    if command == "" or command == "check" then return ns.Check("manual") end
    if command == "options" then return Settings.OpenToCategory(category:GetID()) end
    if command == "skin" then return ns.OpenSkinPicker() end
    print("Use /pvgc to check gear, /pvgc options for settings or /pvgc skin to choose a skin.")
end
