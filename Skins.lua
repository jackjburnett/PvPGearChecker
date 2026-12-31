local addonName, ns = ...
local default = "blizzard"
local ellesmere

-- EllesmereUI only supplies its skin API when the user permits this addon.
if EllesmereUI and type(EllesmereUI.RegisterSkin) == "function" then
    pcall(EllesmereUI.RegisterSkin, addonName, function(api) ellesmere = api end)
end

local function provider(key)
    if key == "ellesmere" and ellesmere and ellesmere.IsEnabled() then
        return "ellesmere", ellesmere
    elseif key == "elvui" and ElvUI and ElvUI[1] then
        local skins = ElvUI[1]:GetModule("Skins", true)
        if skins and skins.HandleFrame and skins.HandleButton then return "elvui", skins end
    elseif Details and key:sub(1, 8) == "details:" then
        local skin = Details.skins and Details.skins[key:sub(9)]
        if skin and type(skin.instance_cprops) == "table" then
            return "details", skin.instance_cprops
        end
    elseif key == "details" and Details and Details.GetInstance then
        local window = Details:GetInstance(1)
        if window and window.row_info then return "details", window end
    end
end

local function resolve(key)
    if type(key) ~= "string" or key == default then return default end
    if key == "dialog" then return key end
    local ok, kind, data = pcall(provider, key)
    if ok and kind then return kind, data end
    return default
end

local function choices()
    local list = { {default, "Blizzard"}, {"dialog", "Blizzard Dialog"} }
    local function add(key, title)
        if resolve(key) ~= default then list[#list + 1] = {key, title} end
    end
    add("ellesmere", "EllesmereUI")
    add("elvui", "ElvUI")
    add("details", "Details! - Current window")
    if type(Details) == "table" and type(Details.skins) == "table" then
        local names = {}
        for name in pairs(Details.skins) do
            if type(name) == "string" then names[#names + 1] = name end
        end
        table.sort(names)
        for _, name in ipairs(names) do add("details:" .. name, "Details! - " .. name) end
    end
    return list
end

local function nativeSkin(frame, kind, api)
    local function button(b)
        if not b then return end
        if kind == "elvui" then
            api:HandleButton(b, true)
        else
            api.Button(b)
            api.StateButtonLabel(b)
        end
    end
    if kind == "elvui" then
        api:HandleFrame(frame, true)
    else
        api.Shell(frame)
        api.CloseButton(frame.CloseButton)
        api.Font(frame.TitleText)
    end
    for _, row in ipairs(frame.rows) do
        button(row.action)
        button(row.finish)
        button(row.ignore)
        button(row.ignoreSecond)
        if kind == "ellesmere" then
            api.Font(row.name)
            if row.second then api.Font(row.second.text) end
            api.Font(row.detail)
        end
    end
    button(frame.equipAll)
    button(frame.prev)
    button(frame.next)
end

local white = "Interface\\Buttons\\WHITE8X8"
local function simpleFrame(parent, name, kind)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame.TitleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.TitleText:SetPoint("TOP", 0, -8)
    frame.CloseButton = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.CloseButton:SetPoint("TOPRIGHT", -1, -1)
    if kind == "dialog" then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 24,
            insets = {left = 5, right = 5, top = 5, bottom = 5},
        })
    else
        frame:SetBackdrop({bgFile = white, edgeFile = white, edgeSize = 1})
        frame.bar = frame:CreateTexture(nil, "ARTWORK")
        frame.bar:SetPoint("TOPLEFT", 1, -1)
        frame.bar:SetPoint("TOPRIGHT", -1, -1)
        frame.bar:SetHeight(26)
    end
    return frame
end

-- Details! skins describe meter windows. Read their media and colors without
-- changing the player's meters or trying to apply their window layout.
local function detailsSkin(frame, cfg)
    local rows = cfg.row_info or {}
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local function fetch(kind, key)
        if media and key then return media:Fetch(kind, key, true) end
    end
    local font = fetch("font", rows.font_face) or rows.font_face_file or STANDARD_TEXT_FONT
    local bar = fetch("statusbar", rows.texture) or rows.texture_file or white
    local bg = fetch("statusbar", rows.texture_background) or rows.texture_background_file or white
    local tint = rows.fixed_texture_background_color or {}
    local color = cfg.color or {}
    frame:SetBackdropColor(cfg.bg_r or 0, cfg.bg_g or 0, cfg.bg_b or 0, math.max(0.85, cfg.bg_alpha or 0))
    frame:SetBackdropBorderColor(color[1] or 1, color[2] or 1, color[3] or 1, 0.65)
    frame.bar:SetTexture(bar)
    frame.bar:SetVertexColor((color[1] or 1) * 0.35, (color[2] or 1) * 0.35, (color[3] or 1) * 0.35)
    for _, row in ipairs(frame.rows) do
        if not row.fill then
            row.fill = row:CreateTexture(nil, "BACKGROUND")
            row.fill:SetAllPoints()
        end
        row.fill:SetTexture(bg)
        row.fill:SetVertexColor(tint[1] or 0.2, tint[2] or 0.2, tint[3] or 0.2, tint[4] or 0.5)
        if not row.name:SetFont(font, 14) then row.name:SetFontObject(GameFontHighlight) end
        if row.second and not row.second.text:SetFont(font, 14) then row.second.text:SetFontObject(GameFontHighlight) end
        if not row.detail:SetFont(font, 12) then row.detail:SetFontObject(GameFontHighlightSmall) end
    end
end

-- Native skin handlers install permanent hooks. Keep separate frames for
-- each provider, and reuse a single frame across all Details! presets.
function ns.SkinWindow(cache, key, parent, name, setup)
    local kind, data = resolve(key)
    local frame = cache[kind]
    if frame == nil then
        local globalName = name and (kind == default and name or name .. "_" .. kind)
        if kind == "dialog" or kind == "details" then
            frame = simpleFrame(parent, globalName, kind)
        else
            frame = CreateFrame("Frame", globalName, parent, "BasicFrameTemplateWithInset")
        end
        frame:Hide()
        setup(frame)
        if kind == "ellesmere" or kind == "elvui" then
            if not pcall(nativeSkin, frame, kind, data) then frame = false end
        end
        cache[kind] = frame
    end
    if not frame or (kind == "details" and not pcall(detailsSkin, frame, data)) then
        return ns.SkinWindow(cache, default, parent, name, setup)
    end
    return frame, kind
end

local picker

local function createPreview(frame)
    frame:SetSize(430, 90)
    frame:SetPoint("TOP", 0, -78)
    frame.TitleText:SetText("Preview")
    local row = ns.CreateGearRow(frame)
    frame.rows = { row }
    row:SetPoint("TOPLEFT", 12, -32)
    row.icon:SetItemButtonTexture("Interface\\AddOns\\" .. addonName .. "\\Logo.tga")
    row.name:SetText("|cffa335ee[Gladiator's Medallion]|r")
    row.detail:SetText("Trinket 1   331  >  " .. GREEN_FONT_COLOR:WrapTextInColorCode("344"))
    row.action:SetText("Equip")
    row:EnableMouse(false)
    row.action:EnableMouse(false)
end

function ns.CloseSkinPicker()
    if picker then picker:Hide() end
end

local function buildPicker()
    picker = CreateFrame("Frame", "PvPGearCheckerSkinPicker", UIParent, "BasicFrameTemplateWithInset")
    picker:Hide()
    picker:SetSize(466, 244)
    picker:SetPoint("CENTER")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    picker:SetMovable(true)
    picker:RegisterForDrag("LeftButton")
    picker:SetScript("OnDragStart", picker.StartMoving)
    picker:SetScript("OnDragStop", picker.StopMovingOrSizing)
    picker.TitleText:SetText("PvP Gear Checker")
    picker.CloseButton:SetScript("OnClick", ns.CloseSkinPicker)

    -- Closing Settings can dismiss special frames in the same call.
    -- Restore Escape on the next frame, keeping the current preview intact.
    local name = picker:GetName()
    local function enableEscape()
        if not SettingsPanel:IsShown() and not tContains(UISpecialFrames, name) then
            table.insert(UISpecialFrames, name)
        end
    end
    SettingsPanel:HookScript("OnShow", function() tDeleteItem(UISpecialFrames, name) end)
    SettingsPanel:HookScript("OnHide", function()
        if picker:IsShown() then C_Timer.After(0, enableEscape) end
    end)
    picker:SetScript("OnShow", enableEscape)

    picker:SetScript("OnEvent", ns.CloseSkinPicker)
    picker:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        self:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    end)

    local label = picker:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 22, -47)
    label:SetText("Skin")
    local hint = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", 0, -180)
    local function button(title, x, click)
        local b = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
        b:SetSize(100, 24)
        b:SetPoint("BOTTOM", x, 13)
        b:SetText(title)
        b:SetScript("OnClick", click)
        return b
    end
    local apply = button("Apply", -54, function()
        if picker.key and picker.profile == ns.GetProfile() then
            picker.profile.skin = picker.key
            ns.RefreshPopupSkin()
        end
        ns.CloseSkinPicker()
    end)
    button("Cancel", 54, ns.CloseSkinPicker)

    local previews = {}
    local function preview(key)
        if picker.preview then picker.preview:Hide() end
        local frame, kind = ns.SkinWindow(previews, key, picker, nil, createPreview)
        picker.preview = frame
        frame.CloseButton:Hide()
        frame:Show()
        local available = kind ~= default or key == default
        picker.key = available and key or nil
        apply:SetEnabled(available)
        if not available then
            hint:SetText("Skin unavailable. Showing Blizzard until you choose another skin.")
        elseif kind == "details" then
            hint:SetText("Uses the colors, fonts and textures of this Details! skin.")
        else
            hint:SetText("Skins from supported addons appear here when available.")
        end
    end
    picker.Preview = preview
    local menu = CreateFrame("DropdownButton", nil, picker, "WowStyle1DropdownTemplate")
    picker.menu = menu
    menu:SetPoint("TOPRIGHT", -20, -40)
    menu:SetWidth(370)
    menu:SetDefaultText("Choose a skin")
    menu:SetupMenu(function(_, root)
        root:SetScrollMode(250)
        local function selected(key) return key == picker.key end
        for _, entry in ipairs(choices()) do
            root:CreateRadio(entry[2], selected, preview, entry[1])
        end
    end)
end

function ns.OpenSkinPicker()
    if not picker then buildPicker() end
    picker.profile = ns.GetProfile()
    picker.Preview(picker.profile.skin or default)
    picker.menu:GenerateMenu()
    picker:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    picker:Show()
    picker:Raise()
end
