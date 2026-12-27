local _, ns = ...

-- The text after the number can vary with grammar, even within one locale.
local function prefix(format, fallback)
    return format and format:match("^([^%%]+)%%") or fallback
end

local minimum = prefix(PVP_ITEM_LEVEL_TOOLTIP, "Increases item level to a minimum of ")
local label = prefix(ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT, "PvP Item Level ")
local midnight = LE_EXPANSION_MIDNIGHT or 11

-- Midnight Season 2. Scaling and socket eligibility are independent bonuses.
local scaling = {
    [13658] = { level = 344, kind = "conquest" },
    [13657] = { level = 331, kind = "honor" },
    [13659] = { level = 331, kind = "bloodyToken" },
}

-- These ranges contain only Season 2 vendor armor. Provenance can help
-- identify a socket consumable, but never establishes an item's PvP level.
local function vendorSource(id)
    if not id then return end
    if id >= 270613 and id <= 270820 then return "conquest" end
    if id >= 270468 and id <= 270531 then return "honor" end
    if id >= 270351 and id <= 270382 then return "bloodyToken" end
end

local function readLink(link, info)
    local payload = link:match("item:([^|]+)")
    if not payload then return end
    -- Keep empty fields. Field 13 counts only the primary bonus IDs.
    local fields = { strsplit(":", payload) }
    local count = fields[13] == "" and 0 or tonumber(fields[13])
    if not count or count < 0 or count > #fields - 13 then return end
    local pvpSocket, pveSocket
    for i = 14, 13 + count do
        local id = tonumber(fields[i])
        local bonus = scaling[id]
        if bonus and (not info.scaling or bonus.level > info.scaling.level) then
            info.scaling = bonus
        elseif id == 13554 then
            pvpSocket = true
        elseif id == 13696 then
            pveSocket = true
        elseif id == 13576 or id == 13695 then
            info.socketApplied = true
        end
    end

    -- After the bonus list come a count and that many modifier pairs.
    -- Neither modifier values nor subsequent gem bonuses are item bonuses.
    local offset = 14 + count
    local modifiers = tonumber(fields[offset]) or 0
    if modifiers > 0 and offset + 2 * modifiers <= #fields then
        for i = offset + 1, offset + 2 * modifiers, 2 do
            if tonumber(fields[i]) == 64 then
                info.originalID = tonumber(fields[i + 1])
            end
        end
    end
    info.source = vendorSource(info.originalID or tonumber(fields[1]))
    if info.socketApplied or (pvpSocket and pveSocket) then return end
    if pveSocket then
        info.socketItem = 275707
    elseif pvpSocket or info.source then
        info.socketItem = 276187
    end
end

local function readLevel(text)
    if text:find("|", 1, true) then
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    end
    local _, last = text:find(minimum, 1, true)
    if not last then
        _, last = text:find(label, 1, true)
    end
    if last then
        return tonumber(text:match("^%s*(%d+)", last + 1))
    end
end

-- Read all lines, including sockets below the PvP level. A nil socket flag
-- means the tooltip is still unavailable, not that there are no sockets.
local function readTooltip(link, info)
    local tooltip = C_TooltipInfo.GetHyperlink(link)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then return nil end
    local scaled, socket = nil, false
    local kinds = Enum.TooltipDataLineType
    for _, line in ipairs(tooltip.lines) do
        local text = line.leftText
        if issecretvalue and (issecretvalue(text) or issecretvalue(line.type)) then return nil end
        if text and text == RETRIEVING_ITEM_INFO then return nil end
        if (kinds and line.type and (line.type == kinds.GemSocket or line.type == kinds.GemSocketEnchantment))
            or (text and (text == (EMPTY_SOCKET_PRISMATIC or "Prismatic Socket") or text == "Empty Socket")) then
            socket = true
        end
        if not scaled and text then scaled = readLevel(text) end
    end
    info.tooltipSocket = socket
    return scaled
end

function ns.Level(link, expansionID, info)
    local actual = C_Item.GetDetailedItemLevelInfo(link)
    if not actual or actual <= 0 then return nil end
    info = info or {}
    readLink(link, info)
    if info.scaling then return info.scaling.level, actual, true end

    -- Retain explicit tooltip scaling for crafted, tier and older equipment.
    local scaled = readTooltip(link, info)
    if info.tooltipSocket == nil then return nil end
    -- Old tooltips can retain pre-Midnight values after the item level squish.
    if not scaled or (expansionID and expansionID < midnight and scaled > actual * 2) then
        return actual, actual, false
    end
    return scaled, actual, true
end

function ns.HasTooltipSocket(link, info)
    if info.tooltipSocket == nil then readTooltip(link, info) end
    return info.tooltipSocket
end
