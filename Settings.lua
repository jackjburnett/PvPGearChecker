local _, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()
local content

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
    row:SetPoint("TOPLEFT", 12, -566 - (index - 1) * 34)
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
    label("Ignored items", 12, 492)
    local showIgnore = checkbox("Enable ignore button", 126, 486, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end)
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, 512, "GameFontHighlight")

    local input = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -534)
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
    local status = label("", 370, 540, "GameFontHighlight")
    local empty = label("No ignored items.", 12, 572, "GameFontDisable")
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
        content:SetHeight(576 + math.max(1, #ids) * 34)
    end

    local function refresh()
        input:SetText("")
        input:ClearFocus()
        showIgnore:SetChecked(ns.GetProfile().showIgnoreButton == true)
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

local function buildPriorities()
    label("Stat Priority", 12, 375)
    local choices = {
        { "crit", "Critical Strike" }, { "haste", "Haste" }, { "mastery", "Mastery" },
        { "versatility", "Versatility" }, { "none", "None" },
    }
    local menus = {}
    local hint = label("", 12, 453, "GameFontHighlight")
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
    local enabled = checkbox("Use stat priority", 8, 394, function(checked)
        ns.GetProfile().usePriority = checked
        refresh()
    end)
    for index, title in ipairs({ "First", "Second", "Third" }) do
        local menu = dropdown(62 + (index - 1) * 212, 420, 146)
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
        enabled:SetChecked(ns.GetProfile().usePriority)
        refresh()
    end
end

local function buildPanel()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -28, 0)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(620, 610)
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
    label("Additional Checks", 12, 199)
    local checks = grid({
        { "enchants", "Enchants" }, { "gems", "Gems" }, { "sockets", "Jeweller's sockets" },
    }, "checks", 218, 3, 212)
    label("Ignored slots", 12, 251)
    local slots = grid(ns.slots, "ignoredSlots", 270, 4, 159)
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
