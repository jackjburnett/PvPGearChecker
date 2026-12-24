local _, ns = ...

local panel = CreateFrame("Frame")
panel:Hide()

local function label(text, x, y, font)
    local line = panel:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetText(text)
    return line
end

local function checkbox(text, x, y, callback)
    local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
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
    local menu = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    menu:SetPoint("TOPLEFT", x, -y)
    menu:SetWidth(width)
    return menu
end

function ns.IgnoreItem(id)
    ns.GetProfile().ignoredItems[id] = true
    if panel:IsShown() then panel:UpdateIgnoredCount() end
end

local function buildItemControls()
    label("Ignored items", 12, 492)
    local showIgnore = checkbox("Enable ignore button", 126, 486, function(checked)
        ns.GetProfile().showIgnoreButton = checked
    end)
    label("Enter an item ID or focus the field and Shift-click an item. All copies share the same ID.",
        12, 512, "GameFontHighlight")

    local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    input:SetAutoFocus(false)
    input:SetPoint("TOPLEFT", 18, -534)
    input:SetSize(230, 24)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
        if input:HasFocus() and not issecretvalue(link) and type(link) == "string" and link:find("item:", 1, true) then
            input:SetText(link)
        end
    end)

    local add = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    add:SetPoint("LEFT", input, "RIGHT", 10, 0)
    add:SetSize(100, 24)
    add:SetText("Ignore")
    local remove = dropdown(378, 533, 224)
    local status = label("", 12, 568, "GameFontHighlight")

    function panel:UpdateIgnoredCount()
        local count = 0
        for _ in pairs(ns.GetProfile().ignoredItems) do
            count = count + 1
        end
        remove:SetEnabled(count > 0)
        remove:OverrideText("Remove from list (" .. count .. ")")
    end

    local function refresh()
        input:SetText("")
        input:ClearFocus()
        status:SetText("")
        showIgnore:SetChecked(ns.GetProfile().showIgnoreButton == true)
        panel:UpdateIgnoredCount()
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
        refresh()
        status:SetText("Ignoring " .. (C_Item.GetItemNameByID(id) or ("item " .. id)) .. ".")
    end
    add:SetScript("OnClick", ignore)
    input:SetScript("OnEnterPressed", ignore)
    remove:SetupMenu(function(_, root)
        root:SetScrollMode(240)
        local ids = {}
        for id in pairs(ns.GetProfile().ignoredItems) do
            ids[#ids + 1] = id
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local text = (C_Item.GetItemNameByID(id) or "Item") .. " (" .. id .. ")"
            root:CreateButton(text, function()
                ns.GetProfile().ignoredItems[id] = nil
                ns.Changed()
                refresh()
                status:SetText("Removed " .. text .. ".")
            end)
        end
    end)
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
        local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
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
    label("PvP Gear Checker", 12, 10, "GameFontNormalLarge")
    local minimap = checkbox("Minimap button", 178, 6, function(checked)
        ns.GetProfile().showMinimap = checked
        ns.UpdateMinimap()
    end)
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
    local separate = checkbox("Separate settings per specialization", 317, 6, function(checked)
        ns.GetDB().perSpec = checked
        ns.UpdateMinimap()
        panel:OnRefresh()
    end)
    local active = label("", 322, 46, "GameFontHighlight")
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
    if (message or ""):lower():match("^%s*check%s*$") then
        return ns.Check("manual")
    end
    Settings.OpenToCategory(category:GetID())
end
