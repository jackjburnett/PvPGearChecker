local _, ns = ...

ns.environments = {
    { "arena2", "2v2s", "Rated 2v2 Arena" },
    { "arena3", "3v3s", "Rated 3v3 Arena" },
    { "shuffle", "Solo", "Solo Shuffle" },
    { "skirmish", "Skirmish", "Arena Skirmishes" },
    { "battleground", "BGs", "Regular Battlegrounds" },
    { "epicBG", "Epic BGs", "Epic Battlegrounds" },
    { "ratedBG", "Rated", "Rated Battlegrounds" },
    { "blitz", "Blitz", "Battleground Blitz" },
    { "brawl", "Brawls" },
    { "duel", "Duels" },
}

-- Use instance IDs so that a partially filled epic still counts as an epic.
local epics = {
    [30] = true,   -- Alterac Valley
    [628] = true,  -- Isle of Conquest
    [1191] = true, -- Ashran
    [2118] = true, -- Wintergrasp
}

local function arenaSize()
    for i = 1, GetMaxBattlefieldID() do
        local status, _, size = GetBattlefieldStatus(i)
        if status == "active" and (size == 2 or size == 3) then
            return size
        end
    end
    return GetNumGroupMembers()
end

local function environment()
    local _, kind, _, _, _, _, _, map = GetInstanceInfo()
    if kind ~= "arena" and kind ~= "pvp" then return end
    if C_PvP.IsInBrawl() then return "brawl" end
    if C_PvP.IsRatedSoloShuffle() then return "shuffle" end
    if C_PvP.IsRatedSoloRBG() then return "blitz" end
    if kind == "arena" then
        if not C_PvP.IsRatedArena() then return "skirmish" end
        local size = arenaSize()
        if size == 2 then return "arena2" end
        if size == 3 then return "arena3" end
        return
    end
    if C_PvP.IsRatedBattleground() then return "ratedBG" end
    return epics[map] and "epicBG" or "battleground"
end

local active, pending, lastSpec, specTimer
local function finish()
    if pending then pending:Cancel() end
    if specTimer then specTimer:Cancel() end
    if active then ns.Dismiss() end
    active, pending, specTimer = nil, nil, nil
end

local function enterMatch(retry)
    pending = nil
    if active or C_PvP.IsMatchComplete() then return end
    active = environment()
    if active then
        ns.Check(active)
    elseif not retry then
        -- A rated arena can load before its team size is available.
        pending = C_Timer.NewTimer(1, function() enterMatch(true) end)
    end
end

-- A challenge gives both players a chance to equip before the duel locks gear.
local countdown = DUEL_COUNTDOWN and string.format(DUEL_COUNTDOWN, 3)
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
events:RegisterEvent("PLAYER_JOINED_PVP_MATCH")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PVP_MATCH_COMPLETE")
events:RegisterEvent("DUEL_REQUESTED")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("DUEL_FINISHED")
events:SetScript("OnEvent", function(_, event, message)
    if event == "PLAYER_ENTERING_WORLD" then
        lastSpec = ns.GetActiveSpec()
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        local spec = ns.GetActiveSpec()
        if not lastSpec or spec == 0 or spec == lastSpec then return end
        local previous = lastSpec
        lastSpec = spec
        if previous == 0 then return end
        -- Allow a linked equipment set to finish swapping before checking.
        if specTimer then specTimer:Cancel() end
        specTimer = C_Timer.NewTimer(0.5, function()
            specTimer = nil
            if pending or (active and ns.GetProfile().environments[active] == false) then return end
            ns.Check("weapons")
        end)
        return
    elseif event == "PLAYER_LEAVING_WORLD" then
        lastSpec = nil
    end
    if event == "PLAYER_LEAVING_WORLD" or event == "PVP_MATCH_COMPLETE" then
        finish()
    elseif event == "DUEL_FINISHED" then
        if active == "duel" then finish() end
    elseif event == "DUEL_REQUESTED" or event == "CHAT_MSG_SYSTEM" then
        if active or (event == "CHAT_MSG_SYSTEM" and issecretvalue and issecretvalue(message)) then return end
        if event == "DUEL_REQUESTED" or message == ERR_DUEL_REQUESTED or message == countdown then
            active = "duel"
            ns.Check(active)
        end
    elseif not active and not pending then
        local _, kind = IsInInstance()
        if kind == "arena" or kind == "pvp" then
            -- Coalesce entry events and allow the active queue and spec to update.
            pending = C_Timer.NewTimer(0.5, function() enterMatch(false) end)
        end
    end
end)
