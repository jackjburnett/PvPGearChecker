local _, ns = ...
local popup, timer, environment, levels, scan
local onlyLoot, followUp, batch
local changes = CreateFrame("Frame")
local pageSize = 5
local fullPrefix = NORMAL_FONT_COLOR:WrapTextInColorCode("PvP Gear Checker") .. "  "
local shortPrefix = NORMAL_FONT_COLOR:WrapTextInColorCode("PvGC:") .. " "
local labels = {}
for _, entry in ipairs(ns.slots) do labels[entry[1]] = entry[2] end

local function piece(item)
    return (item.bank and "(Bank) " or "") .. item.link
end

local function simpleMessage(item)
    local links = piece(item)
    if item.missing then return links .. " " .. item.missing end
    if item.partner then links = links .. " + " .. piece(item.partner) end
    -- The scanner already compares both hands as one average. Set and
    -- compatibility recommendations can be worthwhile even at a lower level.
    local gain = item.level - item.old
    if gain > 0 then links = links .. " +" .. gain .. " PvP ilvl" end
    if item.forSet then return links .. " (Gladiator's Distinction)" end
    if item.fixes and item.fixes > 0 then return links .. " (Replaces incompatible weapon)" end
    return links
end

local function catalystHint(balance)
    if balance.charges == 0 then
        return "Use Crystallized Venomblight Manaflux first, then convert this item at the Catalyst."
    end
    return "Convert this item to Season 2 tier at the Catalyst. You have " .. balance.charges
        .. (balance.charges == 1 and " charge." or " charges.")
end

local function detail(item, chat)
    if item.missing then
        local text = labels[item.slot] .. "   " .. item.missing
        if item.catalyst then
            text = text .. " (" .. item.catalyst.tierCount .. "/4)"
            if chat then text = text .. "   " .. catalystHint(item.catalyst) end
        end
        return text
    end
    local name = (item.both or item.partner) and "Both hands" or labels[item.slot]
    local old = item.old > 0 and item.old or "Empty"
    if item.fixes and item.fixes > 0 then
        return name .. "   " .. NORMAL_FONT_COLOR:WrapTextInColorCode("Incompatible weapon")
    end
    if item.forSet then
        return name .. "   " .. old .. " > " .. item.level .. "   " ..
            NORMAL_FONT_COLOR:WrapTextInColorCode("Gladiator's Distinction")
    end
    return name .. "   " .. old .. "  >  " .. GREEN_FONT_COLOR:WrapTextInColorCode(tostring(item.level))
end

local function clearCheck()
    if timer then timer:Cancel() end
    timer, environment, levels, onlyLoot, followUp = nil, nil, nil, nil, nil
    changes:UnregisterAllEvents()
    batch = nil
    if popup then popup.items, popup.plan = nil, nil end
end

function ns.Dismiss()
    clearCheck()
    if popup then popup:Hide() end
end

ns.Changed = ns.Dismiss

local function inPlace(item)
    local info = C_Container.GetContainerItemInfo(item.bag, item.index)
    if not info or info.isLocked or info.hyperlink ~= item.link then return false end
    return not item.guid or item.guid == C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(item.bag, item.index))
end

-- false is an empty slot, nil means the item identity is still loading.
local function equippedGUID(slot)
    if not GetInventoryItemID("player", slot) then return false end
    return C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(slot))
end

local function firstEquipped()
    if not followUp then return false end
    local guid = equippedGUID(followUp.slot)
    if guid == nil then return nil end
    if guid ~= followUp.first then return false end
    if not followUp.nextSlot then return true end
    local other = equippedGUID(followUp.nextSlot)
    if other == nil then return nil end
    return other == followUp.expected
end

local function equipItem(item)
    if not item or item.missing or item.bank or item.needsBank or timer then return end
    if InCombatLockdown() or GetCursorInfo() then
        UIErrorsFrame:AddMessage("Leave combat and clear your cursor before equipping.", RED_FONT_COLOR:GetRGB())
        return
    end
    -- Never equip a replacement that has moved into the displayed bag slot.
    if not inPlace(item) or (item.partner and not inPlace(item.partner)) then
        UIErrorsFrame:AddMessage("Item moved or locked. Check your bags.", RED_FONT_COLOR:GetRGB())
        return
    end
    if item.finalStep and not firstEquipped() then return false end
    if item.oldGUID ~= nil and equippedGUID(item.slot) ~= item.oldGUID then return false end
    local partner = item.partner
    if partner and (not item.guid or not partner.guid
        or equippedGUID(partner.slot) ~= partner.oldGUID) then return false end
    -- Crafted pieces with different stats can share the same name and ID.
    C_Container.PickupContainerItem(item.bag, item.index)
    if CursorHasItem() then
        local second = partner and partner.guid or item.setPartner
        followUp = second and {
            first = item.guid, second = second, slot = item.slot,
            nextSlot = partner and partner.slot, expected = partner and partner.oldGUID,
        }
        EquipCursorItem(item.slot)
        ClearCursor()
        return true
    end
end

local function equip(row)
    if not batch and equipItem(row.item) == false then scan(0) end
end

local function stopBatch(message)
    batch = nil
    changes:UnregisterEvent("PLAYER_REGEN_DISABLED")
    if message then UIErrorsFrame:AddMessage(message, RED_FONT_COLOR:GetRGB()) end
end

local function equipAll()
    if batch or timer or not popup.plan or #popup.plan < 2 then return end
    if InCombatLockdown() or GetCursorInfo() then
        UIErrorsFrame:AddMessage("Leave combat and clear your cursor before equipping.", RED_FONT_COLOR:GetRGB())
        return
    end
    -- Freeze the click's choices. Later scans may relocate an item, but a
    -- new drop or another copy with the same link must never replace it.
    batch = {plan = popup.plan, index = 1}
    changes:RegisterEvent("PLAYER_REGEN_DISABLED")
    scan(0)
end

local function samePlan(plan)
    for i = batch.index, #batch.plan do
        local expected, actual = batch.plan[i], plan[i - batch.index + 1]
        if not actual or expected.slot ~= actual.slot or expected.oldLink ~= actual.oldLink
            or expected.item.oldGUID ~= actual.item.oldGUID
            or expected.item.guid ~= actual.item.guid or expected.item.link ~= actual.item.link then return false end
    end
    -- A new drop cannot turn the last approved single into half of a pair.
    local last = plan[#batch.plan - batch.index + 1].item
    if last.partner or last.setMate then return false end
    return true
end

local function ignore(item)
    if batch or not item or not ns.GetProfile().showIgnoreButton then return end
    local id = C_Item.GetItemInfoInstant(item.link)
    if not id then return end
    GameTooltip:Hide()
    ns.IgnoreItem(id)
    -- Recalculate paired trinkets and clamp the page after removing all copies.
    if timer then timer:Cancel() end
    scan(0)
end

local function tooltip(row, second)
    local plan = row.item
    local item = second and plan.partner or plan
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(item.link)
    if plan.catalyst then GameTooltip_AddNormalLine(GameTooltip, catalystHint(plan.catalyst)) end
    if item.bank then
        GameTooltip_AddNormalLine(GameTooltip, "Last seen in your character bank. Withdraw to equip.")
    elseif plan.needsBank then
        GameTooltip_AddNormalLine(GameTooltip, "Withdraw the other item before equipping this pair.")
    elseif plan.partner then
        GameTooltip_AddNormalLine(GameTooltip, "Equip the " .. labels[plan.slot]:lower() .. " first.")
    end
    if plan.fixes and plan.fixes > 0 then
        GameTooltip_AddNormalLine(GameTooltip, "Matches your weapon filters. PvP item level may be lower.")
    end
    GameTooltip:Show()
end

-- Create the cog only when requested, after the skin has placed its close button.
local function createSettingsButton(frame)
    local button = CreateFrame("Button", nil, frame)
    button:SetSize(24, 24)
    button:SetPoint("RIGHT", frame.CloseButton, "LEFT", -2, 0)
    button:SetNormalAtlas("common-dropdown-a-button-settings-shadowless")
    button:SetPushedAtlas("common-dropdown-a-button-settings-pressed-shadowless")
    button:SetDisabledAtlas("common-dropdown-a-button-settings-disabled-shadowless")
    button:SetScript("OnEnter", function(self)
        self:SetNormalAtlas("common-dropdown-a-button-settings-hover-shadowless")
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("PvP Gear Checker Settings")
        GameTooltip_AddNormalLine(GameTooltip, "/pvgc options")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self:SetNormalAtlas("common-dropdown-a-button-settings-shadowless")
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function()
        if batch then return end
        GameTooltip:Hide()
        ns.Dismiss()
        ns.OpenSettings()
    end)
    return button
end

local function draw(page)
    local items = popup.items
    local pages = math.ceil(#items / pageSize)
    page = math.min(page, pages)
    popup.page = page
    local start = (page - 1) * pageSize
    local hasChecks = items[#items].missing ~= nil
    local profile = ns.GetProfile()
    local showIgnore = profile.showIgnoreButton == true
    if profile.showSettingsButton and not popup.settingsButton then
        popup.settingsButton = createSettingsButton(popup)
    end
    if popup.settingsButton then
        popup.settingsButton:SetShown(profile.showSettingsButton == true)
        popup.settingsButton:SetEnabled(not batch)
    end
    local extra = showIgnore and 82 or 0
    popup:SetWidth(430 + extra)
    popup.upgrades:Hide()
    popup.checks:Hide()
    local top = 32
    local count = #popup.plan
    local showAll = batch ~= nil or count >= 2
    popup.equipAll:SetShown(showAll)
    if showAll then
        popup.equipAll:SetEnabled(not batch)
        popup.equipAll:SetText(batch and ("Equipping " .. batch.index .. "/" .. #batch.plan)
            or ("Equip Best (" .. count .. ")"))
    end
    local function placeAll()
        if not showAll then return end
        popup.equipAll:SetPoint("TOP", 0, -top - 3)
        top = top + 34
        showAll = false
    end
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
            if item.missing then placeAll() end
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
            local partner = item.partner
            row.detail:SetWidth(item.missing and 350 or 268)
            row.detail:SetText(detail(item))
            local height = partner and 72 or math.max(46, 32 + row.detail:GetStringHeight())
            row:SetSize(406 + extra, height)
            top = top + height + 2
            row.icon:SetItem(item.link)
            row.name:SetWidth(item.missing and 350 or 268)
            row.name:SetText(partner and "1. " .. piece(item) or item.link)
            row.second:SetShown(partner ~= nil)
            if partner then row.second.text:SetText("2. " .. piece(partner)) end
            row.ignore:SetShown(showIgnore)
            row.ignoreSecond:SetShown(showIgnore and partner ~= nil)
            row.ignore:SetEnabled(not batch)
            row.ignoreSecond:SetEnabled(not batch)
            row.action:SetPoint("LEFT", 326, partner and 14 or 0)
            row.action:SetShown(not item.missing and not item.finalStep)
            local bank = item.bank or item.needsBank
            row.action:SetText(bank and "Bank" or (partner and "Equip 1/2" or "Equip"))
            row.action:SetEnabled(not batch and not bank and not item.missing)
            row.finish:SetPoint("LEFT", 326, partner and -14 or 0)
            row.finish:SetShown(partner ~= nil or item.finalStep == true)
            row.finish:SetEnabled(not batch and item.finalStep == true)
            if GameTooltip:IsOwned(row) then tooltip(row, partner and row.second:IsMouseOver()) end
        end
    end
    placeAll()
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
    row.detail:SetJustifyH("LEFT")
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
    frame.upgrades:SetText("PvP Gear Upgrades")
    frame.checks = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.checks:SetText("Additional Checks")
    frame.equipAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.equipAll:SetSize(136, 24)
    frame.equipAll:SetScript("OnClick", equipAll)
    frame.equipAll:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Equip the best available upgrades from all pages")
        GameTooltip_AddNormalLine(GameTooltip, "Includes weapon and trinket recommendations, even if their PvP item level is lower. Close this window to stop.")
        GameTooltip:Show()
    end)
    frame.equipAll:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
        row.finish = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.finish:SetSize(76, 24)
        row.finish:SetText("Equip 2/2")
        row.finish:SetScript("OnClick", function()
            if row.item.finalStep then equip(row) end
        end)
        row.finish:SetScript("OnEnter", function() tooltip(row, true) end)
        row.finish:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.second = CreateFrame("Button", nil, row)
        row.second:SetSize(268, 22)
        row.second:SetPoint("TOPLEFT", 49, -25)
        row.second.text = row.second:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.second.text:SetAllPoints()
        row.second.text:SetJustifyH("LEFT")
        row.second.text:SetWordWrap(false)
        row.second:SetScript("OnEnter", function() tooltip(row, true) end)
        row.second:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local function ignoreButton(anchor, second)
            local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            button:SetSize(76, 24)
            button:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
            button:SetText("Ignore")
            button:SetScript("OnClick", function() ignore(second and row.item.partner or row.item) end)
            button:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("Ignore all copies of this item")
                GameTooltip_AddNormalLine(GameTooltip, "To undo, open /pvgc options and find Ignored items.")
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave", function() GameTooltip:Hide() end)
            return button
        end
        row.ignore = ignoreButton(row.action)
        row.ignoreSecond = ignoreButton(row.finish, true)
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
local function showPopup(items, page, plan)
    local previous = popup
    popup = ns.SkinWindow(windows, ns.GetProfile().skin, UIParent, "PvPGearCheckerPopup", createPopup)
    if previous and previous ~= popup then
        popup:ClearAllPoints()
        popup:SetPoint(previous:GetPoint())
        previous.items, previous.plan = nil, nil
        previous:Hide()
    end
    popup.items, popup.plan = items, plan
    draw(page)
end

function ns.RefreshPopupSkin()
    if popup and popup.items then showPopup(popup.items, popup.page, popup.plan) end
end

local function retryScan(attempt)
    timer = C_Timer.NewTimer(0.15 * 2 ^ attempt, function() scan(attempt + 1) end)
end

scan = function(attempt)
    timer = nil
    local profile = ns.GetProfile()
    if environment ~= "manual" and profile.environments[environment] == false then return ns.Dismiss() end
    if onlyLoot and not profile.newLoot then return ns.Dismiss() end
    local weaponsOnly = environment == "weapons"
    if (onlyLoot or weaponsOnly or (popup and popup.items)) and InCombatLockdown() then
        if batch then stopBatch() end
        changes:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if batch and batch.waiting then
        local step = batch.plan[batch.index]
        if equippedGUID(step.slot) == step.item.guid then
            batch.index = batch.index + 1
            batch.waiting = nil
            if batch.index > #batch.plan then stopBatch() end
        elseif attempt < 4 then
            -- Bag events can precede the actual equipment change. Never
            -- issue another pickup until this exact swap is confirmed.
            return retryScan(attempt)
        else
            stopBatch("Equip Best stopped. The last swap could not be confirmed.")
        end
    end
    -- The partner can be older than the new loot. Only include it once
    -- the exact first item is equipped and the second swap is still legal.
    local confirmed = firstEquipped()
    local items, pending, worn = ns.Scan(profile, levels, onlyLoot, confirmed and followUp, weaponsOnly)
    if (pending or confirmed == nil) and attempt < 4 then
        -- Item and tooltip data may arrive after the loading screen.
        return retryScan(attempt)
    end
    local compact = profile.mode == "chat" and profile.simplifyOutputs
    local prefix = compact and shortPrefix or fullPrefix
    if environment == "manual" and not (popup and popup.items) then
        if pending then
            print(prefix .. "Some items couldn't be checked. Try /pvgc again shortly.")
        elseif #items == 0 then
            local checks = profile.checks
            if checks.enchants or checks.gems or checks.sockets or checks.tier then
                print(prefix .. "No PvP upgrades or missing gear enhancements found.")
            else
                print(prefix .. "No PvP item level upgrades found.")
            end
        end
    end
    if #items == 0 then
        if batch then stopBatch("Equip Best stopped. The remaining items are no longer available.") end
        return ns.Dismiss()
    end
    if profile.mode == "chat" then
        for _, item in ipairs(items) do
            if compact then
                print(prefix .. simpleMessage(item))
            elseif item.partner then
                print(prefix .. "1. " .. labels[item.slot] .. " " .. piece(item) .. "   2. "
                    .. labels[item.partner.slot] .. " " .. piece(item.partner) .. "   " .. detail(item, true))
            else
                local source = item.missing and "Equipped" or (item.bank and "Bank" or "Bags")
                print(prefix .. item.link .. "  " .. detail(item, true) .. "  (" .. source .. ")")
            end
        end
        return ns.Dismiss()
    end
    if confirmed and followUp.nextSlot then
        for i, item in ipairs(items) do
            if item.finalStep then
                table.remove(items, i)
                table.insert(items, 1, item)
                if popup then popup.page = 1 end
                break
            end
        end
    end
    changes:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    changes:RegisterEvent("BAG_UPDATE_DELAYED")
    if profile.checks.tier and not onlyLoot then changes:RegisterEvent("CURRENCY_DISPLAY_UPDATE") end
    if items[#items].missing then changes:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end
    local plan = ns.EquipPlan(items, worn, ns.ActiveIgnoredSlots(profile), inPlace)
    if batch and (pending or (followUp and not confirmed) or not samePlan(plan) or GetCursorInfo()) then
        stopBatch("Equip Best stopped. Check your gear and bags.")
    end
    showPopup(items, popup and popup.items and popup.page or 1, plan)
    if batch then
        batch.waiting = true
        if not equipItem(plan[1].item) then
            stopBatch("Equip Best stopped. The next item could not be equipped.")
            draw(popup.page)
        elseif batch and not timer then
            -- Some unsuccessful pickups produce no equipment event.
            retryScan(0)
        end
    end
end

function ns.Check(key, newLoot)
    if key == "weapons" and environment then return end
    if newLoot and environment then
        -- Merge into a spec check without losing a partially equipped pair.
        -- A full popup already refreshes on bag changes.
        if environment == "weapons" and not onlyLoot then onlyLoot = {} end
        if onlyLoot then
            for guid in pairs(newLoot) do onlyLoot[guid] = true end
            if not timer then scan(0) end
        end
        return
    end
    ns.Dismiss()
    environment, onlyLoot = key, newLoot
    changes:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    changes:RegisterEvent("PLAYER_LEAVING_WORLD")
    -- Reuse successful tooltip reads only during this notification.
    levels = {}
    scan(0)
end

changes:SetScript("OnEvent", function(self, event, id)
    if not environment then return end
    if event == "CURRENCY_DISPLAY_UPDATE" and id and id ~= ns.catalystCurrency then return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "PLAYER_LEAVING_WORLD" then
        ns.Dismiss()
    elseif event == "PLAYER_REGEN_DISABLED" then
        stopBatch()
        popup.equipAll:Hide()
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        if not timer then scan(0) end
    elseif popup and popup:IsShown() and not timer then
        timer = C_Timer.NewTimer(0.1, function() scan(0) end)
    end
end)
