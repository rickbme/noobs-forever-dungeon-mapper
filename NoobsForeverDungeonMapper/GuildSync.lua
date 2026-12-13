-- Noobs Forever Dungeon Mapper: share boss pins with the guild inside the game.
-- Players don't have to leave the game for the guild to get their pins: when someone places, moves or removes
-- a pin, the addon sends it as a hidden addon message on the GUILD channel, and every guildmate online with the
-- addon stores it. Each player only ever sends their OWN pins, tagged with their random contributor code (no
-- names); received pins are kept per code (`syncPins`) and the guild layer on the map shows what most of them
-- agree on (BossPlacer.lua's SyncConsensus). The player's own pins always win.
-- On login the addon says hello (its version) and asks guildmates online for their pins; they answer after a
-- random pause so the guild channel isn't flooded. A guildmate on a newer version shows a one-line notice.
-- Messages wait while the player is in combat, go out one a second, and are retried if the game refuses them.
-- Options: "Share my boss pins with my guild automatically" (on by default).
--
-- Messages (fields joined by ~, the boss name last since it may contain anything else):
--   V~version~code                       hello
--   Q~code                               please send me your pins
--   P~id~floor~x~y~code~boss             my pin for a boss
--   R~id~code~boss                       I took my pin for this boss away
local ADDON, ns = ...

local PREFIX = "NFDM"
local GAP = 1        -- seconds between messages (the game throttles addon messages)
local RETRY = 5      -- seconds before trying again after the game refused a message
local MAX_FAILS = 20 -- then give up on what is queued (it is sent again next login)
local ANSWER_EVERY = 60 -- answer each guildmate's "send me your pins" at most this often (seconds)

local queue, pumping, fails = {}, false, 0
local answered = {}  -- [code] = time we last sent our pins because they asked
local helloDone, toldNewer = false, false

local function Enabled() return ns.db and ns.db.guildShare ~= false end
local function InGuild() return IsInGuild and ns.Safe(IsInGuild()) and true or false end

function ns.AddonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(get, ADDON, "Version")
    return ok and v or "0"
end

-- "0.2.10-beta" -> 0, 2, 10 (the parts after the numbers don't count)
local function VersionParts(v)
    local a, b, c = tostring(v):match("^(%d+)%.?(%d*)%.?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end

function ns.IsNewerVersion(theirs, mine)
    local a1, b1, c1 = VersionParts(theirs)
    local a2, b2, c2 = VersionParts(mine)
    if a1 ~= a2 then return a1 > a2 end
    if b1 ~= b2 then return b1 > b2 end
    return c1 > c2
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

local function Send(text)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, "GUILD")
    if not ok then return false end
    if result == nil or result == true or result == 0 then return true end
    return Enum and Enum.SendAddonMessageResult and result == Enum.SendAddonMessageResult.Success or false
end

local Pump
local function Later(seconds)
    if C_Timer and C_Timer.After then C_Timer.After(seconds, Pump) else pumping = false end
end

-- Sends the next queued message, then waits GAP seconds for the one after. Without a timer (the offline tests)
-- it sends everything at once.
Pump = function()
    if #queue == 0 then pumping = false return end
    if not (Enabled() or queue[1]:find("^[VQ]~")) or not InGuild() then
        queue = {}
        pumping = false
        return
    end
    if InCombatLockdown() then pumping = false return end -- PLAYER_REGEN_ENABLED starts it again
    if Send(queue[1]) then
        table.remove(queue, 1)
        fails = 0
        if C_Timer and C_Timer.After then return Later(GAP) end
        return Pump()
    end
    fails = fails + 1
    if fails >= MAX_FAILS then
        queue, fails, pumping = {}, 0, false
        return
    end
    Later(RETRY)
end

local function Queue(text)
    for _, q in ipairs(queue) do if q == text then return end end
    queue[#queue + 1] = text
    if not pumping then
        pumping = true
        Pump()
    end
end

local function PinMessage(id, boss)
    local p = ns.db.bossPlaces[id] and ns.db.bossPlaces[id][boss.name]
    if p then
        return ("P~%d~%d~%.4f~%.4f~%s~%s"):format(id, p[1], p[2], p[3], ns.Contributor(), boss.name)
    end
    return ("R~%d~%s~%s"):format(id, ns.Contributor(), boss.name)
end

-- Called whenever the player's own pin for a boss is placed, moved, removed or undone.
function ns.SyncPinChanged(id, boss)
    if Enabled() and InGuild() then Queue(PinMessage(id, boss)) end
end

-- All of the player's own pins (when they log in, or a guildmate asks).
function ns.SyncSendAllMine()
    if not (Enabled() and InGuild()) then return end
    for _, id in ipairs(ns.DungeonOrder) do
        local places = ns.db.bossPlaces[id]
        if places then
            for _, b in ipairs(ns.Dungeons[id].bosses) do
                if places[b.name] then Queue(PinMessage(id, b)) end
            end
        end
    end
end

-- On login: say hello (our version) and ask guildmates online for their pins.
function ns.SyncHello()
    if not InGuild() then return end
    Queue(("V~%s~%s"):format(ns.AddonVersion(), ns.Contributor()))
    Queue(("Q~%s"):format(ns.Contributor()))
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------

local function FindBoss(id, name)
    local d = ns.Dungeons[id]
    if not (d and #d.floors > 0) then return nil end
    for _, b in ipairs(d.bosses) do
        if ns.Norm(b.name) == ns.Norm(name) then return d, b end
    end
end

local function Store(id, boss, code, floor, x, y)
    ns.db.syncPins[id] = ns.db.syncPins[id] or {}
    ns.db.syncPins[id][boss.name] = ns.db.syncPins[id][boss.name] or {}
    ns.db.syncPins[id][boss.name][code] = floor and { floor, x, y } or nil
    ns.RefreshGuildPin(id, boss)
    pcall(ns.Refresh)
end

function ns.SyncReceive(text)
    if type(text) ~= "string" then return end
    local kind = text:sub(1, 1)
    local f = {}
    for part in (text .. "~"):gmatch("([^~]*)~") do f[#f + 1] = part end
    local mine = ns.Contributor()
    if kind == "V" and #f >= 3 then
        if f[3] ~= mine and not toldNewer and ns.IsNewerVersion(f[2], ns.AddonVersion()) then
            toldNewer = true
            ns.Print(("A newer version (%s) is out: you have %s. Get it from the guild's #noobs-addons channel."):format(f[2], ns.AddonVersion()))
        end
    elseif kind == "Q" and #f >= 2 then
        local code = f[2]
        if code ~= mine and Enabled() and (not answered[code] or time() - answered[code] >= ANSWER_EVERY) then
            answered[code] = time()
            if C_Timer and C_Timer.After then
                C_Timer.After(math.random(2, 15), ns.SyncSendAllMine) -- not everyone at once
            else
                ns.SyncSendAllMine()
            end
        end
    elseif kind == "P" and #f >= 7 then
        local id, floor, x, y, code = tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5]), f[6]
        local name = table.concat(f, "~", 7)
        if not (id and floor and x and y and code:match("^%x%x%x%x%x%x$")) or code == mine then return end
        local d, boss = FindBoss(id, name)
        if not (boss and floor >= 1 and floor <= #d.floors and floor == math.floor(floor)
            and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return end
        Store(id, boss, code, floor, x, y)
    elseif kind == "R" and #f >= 4 then
        local id, code = tonumber(f[2]), f[3]
        local name = table.concat(f, "~", 4)
        if not (id and code:match("^%x%x%x%x%x%x$")) or code == mine then return end
        local _, boss = FindBoss(id, name)
        if boss then Store(id, boss, code, nil) end
    end
end

-- How many guildmates' pins this player has received (for the options and /fd collect).
function ns.CountSyncPins()
    local n, players = 0, {}
    for _, bosses in pairs(ns.db.syncPins) do
        for _, per in pairs(bosses) do
            for code in pairs(per) do
                n = n + 1
                players[code] = true
            end
        end
    end
    local p = 0
    for _ in pairs(players) do p = p + 1 end
    return n, p
end

-- Every pin this player knows of, as pin lines for the merge tool: their own plus every guildmate's, each with its
-- contributor code. For whoever collects the pins for a release (/fd collect).
function ns.ExportEveryone()
    local lines = {}
    for _, line in ipairs(ns.ExportBossPlaces(true)) do
        if not line:find("^NFDM|REMOVE|") then lines[#lines + 1] = line end
    end
    for _, id in ipairs(ns.DungeonOrder) do
        local bosses = ns.db.syncPins[id]
        if bosses then
            for _, b in ipairs(ns.Dungeons[id].bosses) do
                local per = bosses[b.name]
                if per then
                    local codes = {}
                    for code in pairs(per) do codes[#codes + 1] = code end
                    table.sort(codes)
                    for _, code in ipairs(codes) do
                        local p = per[code]
                        lines[#lines + 1] = ("NFDM|%d|%s|%s|%d|%.4f|%.4f|%s"):format(id, ns.Dungeons[id].name, b.name, p[1], p[2], p[3], code)
                    end
                end
            end
        end
    end
    return lines
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
        self:RegisterEvent("CHAT_MSG_ADDON")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, text, channel = ...
        if ns.Safe(prefix) == PREFIX and ns.Safe(channel) == "GUILD" then pcall(ns.SyncReceive, ns.Safe(text)) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not helloDone then
            helloDone = true
            -- give the guild roster a moment to load before saying hello and sending our pins
            if C_Timer and C_Timer.After then
                C_Timer.After(10, function() ns.SyncHello(); ns.SyncSendAllMine() end)
            else
                ns.SyncHello()
                ns.SyncSendAllMine()
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if #queue > 0 and not pumping then
            pumping = true
            Pump()
        end
    end
end)
