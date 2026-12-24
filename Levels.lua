local _, ns = ...

-- The text after the number can vary with grammar, even within one locale.
local function prefix(format, fallback)
    return format and format:match("^([^%%]+)%%") or fallback
end

local minimum = prefix(PVP_ITEM_LEVEL_TOOLTIP, "Increases item level to a minimum of ")
local label = prefix(ITEM_UPGRADE_PVP_ITEM_LEVEL_STAT_FORMAT, "PvP Item Level ")
local midnight = LE_EXPANSION_MIDNIGHT or 11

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

function ns.Level(link, expansionID)
    local actual = C_Item.GetDetailedItemLevelInfo(link)
    if not actual or actual <= 0 then return nil end

    -- Use the full link so crafted and upgraded variants keep their bonuses.
    local tooltip = C_TooltipInfo.GetHyperlink(link)
    if not tooltip or not tooltip.lines or #tooltip.lines == 0 then return nil end
    for _, line in ipairs(tooltip.lines) do
        local text = line.leftText
        if (issecretvalue and issecretvalue(text)) or (text and text == RETRIEVING_ITEM_INFO) then return nil end
        local scaled = text and readLevel(text)
        if scaled then
            -- Old tooltips can retain pre-Midnight values after the item level squish.
            if expansionID and expansionID < midnight and scaled > actual * 2 then
                return actual, actual, false
            end
            return math.max(actual, scaled), actual, true
        end
    end
    return actual, actual, false
end
