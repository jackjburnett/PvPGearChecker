local addonName, ns = ...
local button

local function position(angle)
    local x = math.cos(angle) * (Minimap:GetWidth() / 2 + 4)
    local y = math.sin(angle) * (Minimap:GetHeight() / 2 + 4)
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function drag()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = Minimap:GetCenter()
    local angle = math.atan2(y / scale - cy, x / scale - cx)
    ns.GetDB().minimapAngle = angle
    position(angle)
end

local function stopDrag(self)
    self:SetScript("OnUpdate", nil)
end

local function createButton()
    button = CreateFrame("Button", "PvPGearCheckerMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Logo.tga", "CLAMP", "CLAMP")
    -- Center the three lines of lettering and leave the signature outside the button.
    icon:SetTexCoord(0, 1, -0.13, 0.83)
    local mask = button:CreateMaskTexture()
    mask:SetAllPoints(icon)
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    icon:AddMaskTexture(mask)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", function() ns.Check("manual") end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("PvP Gear Checker")
        GameTooltip_AddNormalLine(GameTooltip, "Click to check gear. Drag to move.")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", drag)
    end)
    button:SetScript("OnDragStop", stopDrag)
    button:SetScript("OnHide", stopDrag)
end

function ns.UpdateMinimap()
    if not ns.GetProfile().showMinimap then
        if button then button:Hide() end
        return
    end
    if not button then createButton() end
    position(ns.GetDB().minimapAngle or math.rad(210))
    button:Show()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
events:SetScript("OnEvent", ns.UpdateMinimap)
