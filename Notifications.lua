local _, ns = ...
local popup, timer, environment, levels, scan
local changes = CreateFrame("Frame")
local pageSize = 5
local prefix = NORMAL_FONT_COLOR:WrapTextInColorCode("PvP Gear Checker") .. "  "
local labels = {}
for _, entry in ipairs(ns.slots) do labels[entry[1]] = entry[2] end

local socketNames = {
    [276187] = "Venomous Jeweler's Setting",
    [275707] = "Miasmic Jewelbinder",
}

local function detail(item, chat)
    if item.missing then
        local text = labels[item.slot] .. "   " .. item.missing
        if item.socketItem then
            local name, link = C_Item.GetItemInfo(item.socketItem)
            local consumable = (chat and link) or name or socketNames[item.socketItem]
            text = text .. (chat and "   " or "\n") .. "Use " .. consumable
        end
        return text
    end
    local name = item.both and "Both hands" or labels[item.slot]
    local old = item.old > 0 and item.old or "Empty"
    if item.forSet then
        return name .. "   " .. old .. " > " .. item.level .. "   " ..
            NORMAL_FONT_COLOR:WrapTextInColorCode("Gladiator's Distinction")
    end
    return name .. "   " .. old .. "  >  " .. GREEN_FONT_COLOR:WrapTextInColorCode(tostring(item.level))
end

local function clearCheck()
    if timer then timer:Cancel() end
    timer, environment, levels = nil, nil, nil
    changes:UnregisterAllEvents()
    if popup then popup.items = nil end
end

function ns.Dismiss()
    clearCheck()
    if popup then popup:Hide() end
end

ns.Changed = ns.Dismiss

local function equip(row)
    local item = row.item
    if item.missing or item.bank or timer then return end
    if InCombatLockdown() or GetCursorInfo() then
        UIErrorsFrame:AddMessage("Leave combat and clear your cursor before equipping.", RED_FONT_COLOR:GetRGB())
        return
    end
    -- Never equip a replacement that has moved into the displayed bag slot.
    local info = C_Container.GetContainerItemInfo(item.bag, item.index)
    if not info or info.hyperlink ~= item.link or info.isLocked then
        UIErrorsFrame:AddMessage("Item moved or locked. Check your bags.", RED_FONT_COLOR:GetRGB())
        return
    end
    -- Crafted pieces with different stats can share the same name and ID.
    C_Container.PickupContainerItem(item.bag, item.index)
    if CursorHasItem() then
        EquipCursorItem(item.slot)
        ClearCursor()
    end
end

local function ignore(row)
    if not row.item or not ns.GetProfile().showIgnoreButton then return end
    local id = C_Item.GetItemInfoInstant(row.item.link)
    if not id then return end
    GameTooltip:Hide()
    ns.IgnoreItem(id)
    -- Recalculate paired trinkets and clamp the page after removing all copies.
    if timer then timer:Cancel() end
    scan(0)
end

local function tooltip(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(row.item.link)
    if row.item.bank then
        GameTooltip_AddNormalLine(GameTooltip, "Last seen in your character bank. Withdraw to equip.")
        GameTooltip:Show()
    end
end

local function draw(page)
    local items = popup.items
    local pages = math.ceil(#items / pageSize)
    page = math.min(page, pages)
    popup.page = page
    local start = (page - 1) * pageSize
    local hasChecks = items[#items].missing ~= nil
    local showIgnore = ns.GetProfile().showIgnoreButton == true
    local extra = showIgnore and 82 or 0
    popup:SetWidth(430 + extra)
    popup.upgrades:Hide()
    popup.checks:Hide()
    local top = 32
    popup.prev:SetShown(pages > 1)
    popup.next:SetShown(pages > 1)
    popup.prev:SetEnabled(page > 1)
    popup.next:SetEnabled(page < pages)
    popup.number:SetText(pages > 1 and (page .. " / " .. pages) or "")
    for i, row in ipairs(popup.rows) do
        local item = items[start + i]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            -- Repeat the current section heading when a list spans pages.
            if hasChecks then
                local header = item.missing and popup.checks or popup.upgrades
                if not header:IsShown() then
                    header:SetPoint("TOPLEFT", 16, -top)
                    header:Show()
                    top = top + 22
                end
            end
            row:SetPoint("TOPLEFT", 12, -top)
            local height = item.socketItem and 62 or 46
            row:SetSize(406 + extra, height)
            top = top + height + 2
            row.icon:SetItem(item.link)
            row.name:SetWidth(item.missing and 350 or 268)
            row.name:SetText(item.link)
            row.detail:SetText(detail(item))
            row.ignore:SetShown(showIgnore)
            row.action:SetShown(not item.missing)
            row.action:SetText(item.bank and "Bank" or "Equip")
            row.action:SetEnabled(not item.bank and not item.missing)
            if GameTooltip:IsOwned(row) then tooltip(row) end
        end
    end
    popup:SetHeight(top + 10 + (pages > 1 and 32 or 0))
    popup:Show()
end

function ns.CreateGearRow(frame)
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(406, 46)
    row.icon = CreateFrame("ItemButton", nil, row)
    row.icon:EnableMouse(false)
    row.icon:SetPoint("LEFT", 5, 0)
    row.icon:SetSize(36, 36)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 49, -7)
    row.name:SetWidth(268)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("LEFT")
    row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.detail:SetPoint("BOTTOMLEFT", 49, 7)
    row.action = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.action:SetSize(76, 24)
    row.action:SetPoint("LEFT", 326, 0)
    return row
end

local function createPopup(frame)
    frame:SetSize(430, 90)
    frame.TitleText:SetText("PvP Gear Checker")
    frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.upgrades = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.upgrades:SetText("PvP gear upgrades")
    frame.checks = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.checks:SetText("PvP enchants and gems")
    table.insert(UISpecialFrames, frame:GetName())
    frame:SetScript("OnHide", function(self)
        -- Escape hides the frame directly. Cancel pending refreshes as well.
        if self == popup and environment and not self:IsShown() then clearCheck() end
    end)
    frame.CloseButton:SetScript("OnClick", ns.Dismiss)
    frame.rows = {}
    for i = 1, pageSize do
        local row = ns.CreateGearRow(frame)
        frame.rows[i] = row
        row.action:SetScript("OnClick", function() equip(row) end)
        row.action:SetScript("OnEnter", function() tooltip(row) end)
        row.action:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.ignore = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.ignore:SetSize(76, 24)
        row.ignore:SetPoint("LEFT", row.action, "RIGHT", 6, 0)
        row.ignore:SetText("Ignore")
        row.ignore:SetScript("OnClick", function() ignore(row) end)
        row.ignore:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Ignore all copies of this item")
            GameTooltip_AddNormalLine(GameTooltip, "To undo, open /pvgc options and find Ignored items.")
            GameTooltip:Show()
        end)
        row.ignore:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", equip)
        row:SetScript("OnEnter", tooltip)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function button(text, offset, step)
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(88, 23)
        b:SetPoint("BOTTOM", offset, 9)
        b:SetText(text)
        b:SetScript("OnClick", function() draw(frame.page + step) end)
        return b
    end
    frame.prev = button("Previous", -86, -1)
    frame.next = button("Next", 86, 1)
    frame.number = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.number:SetPoint("BOTTOM", 0, 14)
end

local windows = {}
local function showPopup(items, page)
    local previous = popup
    popup = ns.SkinWindow(windows, ns.GetProfile().skin, UIParent, "PvPGearCheckerPopup", createPopup)
    if previous and previous ~= popup then
        popup:ClearAllPoints()
        popup:SetPoint(previous:GetPoint())
        previous.items = nil
        previous:Hide()
    end
    popup.items = items
    draw(page)
end

function ns.RefreshPopupSkin()
    if popup and popup.items then showPopup(popup.items, popup.page) end
end

scan = function(attempt)
    timer = nil
    local profile = ns.GetProfile()
    if environment ~= "manual" and profile.environments[environment] == false then return ns.Dismiss() end
    local items, pending = ns.Scan(profile, levels)
    if pending and attempt < 4 then
        -- Item and tooltip data may arrive after the loading screen.
        timer = C_Timer.NewTimer(0.15 * 2 ^ attempt, function() scan(attempt + 1) end)
        return
    end
    if environment == "manual" and not (popup and popup.items) then
        if pending then
            print(prefix .. "Some items couldn't be checked. Try /pvgc again shortly.")
        elseif #items == 0 then
            local checks = profile.checks
            if checks.enchants or checks.gems or checks.sockets then
                print(prefix .. "No PvP upgrades or missing enhancements found.")
            else
                print(prefix .. "No PvP item level upgrades found.")
            end
        end
    end
    if #items == 0 then return ns.Dismiss() end
    if profile.mode == "chat" then
        for _, item in ipairs(items) do
            local source = item.missing and "Equipped" or (item.bank and "Bank" or "Bags")
            print(prefix .. item.link .. "  " .. detail(item, true) .. "  (" .. source .. ")")
        end
        return ns.Dismiss()
    end
    changes:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    changes:RegisterEvent("BAG_UPDATE_DELAYED")
    if items[#items].missing then changes:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end
    showPopup(items, popup and popup.items and popup.page or 1)
end

function ns.Check(key)
    ns.Dismiss()
    environment = key
    changes:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    changes:RegisterEvent("PLAYER_LEAVING_WORLD")
    -- Reuse successful tooltip reads only during this notification.
    levels = {}
    scan(0)
end

changes:SetScript("OnEvent", function(_, event)
    if not environment then return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_LEAVING_WORLD" then
        ns.Dismiss()
    elseif popup and popup:IsShown() and not timer then
        timer = C_Timer.NewTimer(0.1, function() scan(0) end)
    end
end)
