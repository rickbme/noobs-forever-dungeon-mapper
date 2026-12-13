-- Boss pin placer: lets players put (or move) a boss's pin on the map and share the result, so the
-- bosses nobody has mapped yet can be filled in by the people who have killed them.
-- Turn it on in Options ("Help map the bosses"). Then click a boss in the list and click the map.
-- Placed pins are kept in NoobsForeverDungeonMapperDB.bossPlaces and win over the built-in data; "Share my boss
-- pins" shows them as text to copy and send to the mapmakers (they go into Data/BossPlaces.lua).
local ADDON, ns = ...

local function Round(v) return math.floor(math.min(1, math.max(0, v)) * 10000 + 0.5) / 10000 end

-- Remember a boss's built-in pin the first time we change it, so removing ours can restore it.
local function Remember(boss)
    if not boss.original then boss.original = { floor = boss.floor, x = boss.x, y = boss.y, fromGuild = boss.fromGuild } end
end

-- What to put back to undo a change, newest last.
local history = {}
local MAX_HISTORY = 40

local function Push(instanceID, boss)
    local t = ns.db.bossPlaces[instanceID]
    local prev = t and t[boss.name]
    history[#history + 1] = { id = instanceID, boss = boss, prev = prev and { prev[1], prev[2], prev[3] } or nil }
    while #history > MAX_HISTORY do table.remove(history, 1) end
end

local function Apply(instanceID, boss, floor, x, y)
    Remember(boss)
    x, y = Round(x), Round(y)
    ns.db.bossPlaces[instanceID] = ns.db.bossPlaces[instanceID] or {}
    ns.db.bossPlaces[instanceID][boss.name] = { floor, x, y }
    if ns.db.retract[instanceID] then ns.db.retract[instanceID][boss.name] = nil end -- a new pin replaces the withdrawal
    boss.floor, boss.x, boss.y, boss.fromGuild = floor, x, y, nil
    if ns.SyncPinChanged then ns.SyncPinChanged(instanceID, boss) end -- tell guildmates in the game
end

local function Remove(instanceID, boss)
    local t = ns.db.bossPlaces[instanceID]
    -- a pin that had already been sent and is now taken away: the next Share withdraws it
    local sent = ns.db.sentPins[instanceID] and ns.db.sentPins[instanceID][boss.name]
    if sent and t and t[boss.name] then
        ns.db.retract[instanceID] = ns.db.retract[instanceID] or {}
        ns.db.retract[instanceID][boss.name] = true
    end
    if t then t[boss.name] = nil end
    if boss.original then
        boss.floor, boss.x, boss.y = boss.original.floor, boss.original.x, boss.original.y
        boss.fromGuild = boss.original.fromGuild
        boss.original = nil
    end
    if ns.SyncPinChanged then ns.SyncPinChanged(instanceID, boss) end -- tell guildmates in the game
end

function ns.SetBossPlace(instanceID, boss, floor, x, y)
    Push(instanceID, boss)
    Apply(instanceID, boss, floor, x, y)
end

function ns.HasBossPlace(instanceID, boss)
    local t = ns.db.bossPlaces[instanceID]
    return t ~= nil and t[boss.name] ~= nil
end

-- Removes the player's own pin for a boss (the built-in one, if there is one, comes back).
function ns.ClearBossPlace(instanceID, boss)
    if not ns.HasBossPlace(instanceID, boss) then return end
    Push(instanceID, boss)
    Remove(instanceID, boss)
end

function ns.CanUndoBossPlace() return #history > 0 end

-- Takes back the last change (a pin placed, moved or removed). Returns the boss it was for, or nil.
function ns.UndoBossPlace()
    local h = table.remove(history)
    if not h then return nil end
    if h.prev then Apply(h.id, h.boss, h.prev[1], h.prev[2], h.prev[3]) else Remove(h.id, h.boss) end
    return h.boss
end

-------------------------------------------------------------------------------
-- Pins shared by the guild: pasted in from a block of lines (Options > Import guild pins). They only fill
-- bosses that have no pin of their own or from the built-in data, and the player's own pins win over them.
-------------------------------------------------------------------------------

local function ApplyGuild(boss, p)
    if boss.original then
        if boss.original.x == nil or boss.original.fromGuild then
            boss.original = { floor = p[1], x = p[2], y = p[3], fromGuild = true }
        end
    elseif boss.x == nil or boss.fromGuild then
        boss.floor, boss.x, boss.y, boss.fromGuild = p[1], p[2], p[3], true
    end
end

local function ClearGuild(boss)
    if boss.original and boss.original.fromGuild then boss.original = {} end -- the player's own pin stays, nothing under it
    if boss.fromGuild then boss.floor, boss.x, boss.y, boss.fromGuild = nil, nil, nil, nil end
end

local function Median(t)
    table.sort(t)
    local n = #t
    if n % 2 == 1 then return t[(n + 1) / 2] end
    return (t[n / 2] + t[n / 2 + 1]) / 2
end

-- Guildmates' pins for one boss (shared in the game, one per player) -> the one to show, or nil when they disagree.
-- Same rule as tools/ingest_pins.py: the floor most chose, then the largest group within 0.10 of the map of one
-- another; if that group is a majority (or there is only one player) its median.
function ns.SyncConsensus(instanceID, bossName)
    local per = ns.db.syncPins[instanceID] and ns.db.syncPins[instanceID][bossName]
    if not per then return nil end
    local subs = {}
    for _, p in pairs(per) do subs[#subs + 1] = p end
    if #subs == 0 then return nil end
    local count = {}
    for _, p in ipairs(subs) do count[p[1]] = (count[p[1]] or 0) + 1 end
    local floor, best
    for f, n in pairs(count) do
        if not best or n > best or (n == best and f < floor) then floor, best = f, n end
    end
    local pts, group = {}, {}
    for _, p in ipairs(subs) do if p[1] == floor then pts[#pts + 1] = p end end
    for _, c in ipairs(pts) do
        local g = {}
        for _, q in ipairs(pts) do
            if math.sqrt((q[2] - c[2]) ^ 2 + (q[3] - c[3]) ^ 2) <= 0.10 then g[#g + 1] = q end
        end
        if #g > #group then group = g end
    end
    if #subs > 1 and not (#group * 2 > #subs) then return nil end
    local xs, ys = {}, {}
    for _, q in ipairs(group) do xs[#xs + 1], ys[#ys + 1] = q[2], q[3] end
    return { floor, Median(xs), Median(ys) }
end

-- What the guild layer shows for a boss: guildmates' pins shared in the game first, else an imported pin.
local function GuildValue(instanceID, bossName)
    local v = ns.SyncConsensus(instanceID, bossName)
    if v then return v end
    local p = ns.db.guildPins[instanceID] and ns.db.guildPins[instanceID][bossName]
    if p and p[1] and p[2] and p[3] then return p end
end

function ns.RefreshGuildPin(instanceID, boss)
    local v = GuildValue(instanceID, boss.name)
    if v then ApplyGuild(boss, v) else ClearGuild(boss) end
end

-- At login, and after an import or a guildmate's pin arrives: put the guild's pins on the bosses they fill.
function ns.ApplyGuildPins()
    for id, d in pairs(ns.Dungeons) do
        for _, b in ipairs(d.bosses) do
            if b.fromGuild or (b.original and b.original.fromGuild) or GuildValue(id, b.name) then
                ns.RefreshGuildPin(id, b)
            end
        end
    end
end

function ns.CountGuildPins()
    local n = 0
    for _, places in pairs(ns.db.guildPins) do for _ in pairs(places) do n = n + 1 end end
    return n
end

-- Forgets the imported pins (pins guildmates shared in the game stay).
function ns.ClearGuildPins()
    ns.db.guildPins = {}
    ns.ApplyGuildPins()
end

-- One pasted line -> { id, boss, floor, x, y }. Lines that aren't pin lines (a heading, chat around them) give
-- nil; a pin line that doesn't check out gives nil and the reason. Discord's quoting and `code ticks` are ignored.
local function ParseLine(line)
    line = line:gsub("^[%s>`]+", "")
    line = line:gsub("[%s`]+$", "")
    local rest = line:match("^NFDM|(.*)$")
    if not rest or rest:find("^REMOVE|") then return nil end -- not a pin line (or a player's withdrawal: nothing to import)
    local f = {}
    for part in (rest .. "|"):gmatch("([^|]*)|") do f[#f + 1] = part end
    if #f < 6 then return nil, "not a complete pin line: " .. line:sub(1, 40) end
    local id, floor, x, y = tonumber(f[1]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
    local d = id and ns.Dungeons[id]
    if not d then return nil, "unknown dungeon " .. tostring(f[1]) end
    if #d.floors == 0 then return nil, d.name .. " has no map yet" end
    local boss
    for _, b in ipairs(d.bosses) do if ns.Norm(b.name) == ns.Norm(f[3]) then boss = b end end
    if not boss then return nil, "no boss called " .. f[3] .. " in " .. d.name end
    if not (floor and floor >= 1 and floor <= #d.floors and floor == math.floor(floor)) then
        return nil, boss.name .. ": floor " .. tostring(f[4]) .. " isn't one of " .. d.name .. "'s"
    end
    if not (x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return nil, boss.name .. ": the position is off the map" end
    return { id = id, boss = boss, floor = floor, x = x, y = y }
end

-- Takes pasted text; stores and applies every good pin line. Returns how many were taken and the reasons for the
-- ones that weren't.
function ns.ImportGuildPins(text)
    local imported, skipped = 0, {}
    for line in ((text or "") .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
        local pin, why = ParseLine(line)
        if pin then
            ns.db.guildPins[pin.id] = ns.db.guildPins[pin.id] or {}
            ns.db.guildPins[pin.id][pin.boss.name] = { pin.floor, Round(pin.x), Round(pin.y) }
            imported = imported + 1
        elseif why then
            skipped[#skipped + 1] = why
        end
    end
    ns.ApplyGuildPins()
    return imported, skipped
end

-- At login: put the player's own placed pins back on the bosses (over the guild's).
function ns.ApplyBossPlaces()
    ns.ApplyGuildPins()
    for id, places in pairs(ns.db.bossPlaces) do
        local d = ns.Dungeons[id]
        if d then
            for _, b in ipairs(d.bosses) do
                local p = places[b.name]
                if p and p[1] and p[2] and p[3] then
                    Remember(b)
                    b.floor, b.x, b.y, b.fromGuild = p[1], p[2], p[3], nil
                end
            end
        end
    end
end

-- A random code, made once per install, that goes on each exported line. It isn't a name and says nothing about
-- the player; it only lets whoever merges the pins tell "the same player sent this again (maybe moved)" from "a
-- second player agrees", so a player's latest pin replaces their earlier one.
function ns.Contributor()
    if not ns.db.contributor then ns.db.contributor = ("%06x"):format(math.random(0, 0xFFFFFF)) end
    return ns.db.contributor
end

local function Signature(p) return ("%d|%.4f|%.4f"):format(p[1], p[2], p[3]) end

function ns.CountPlacedPins()
    local n = 0
    for _, places in pairs(ns.db.bossPlaces) do for _ in pairs(places) do n = n + 1 end end
    return n
end

-- The placed pins as lines of text, one per boss: NFDM|id|dungeon|boss|floor|x|y|contributor code.
-- Only the ones not yet marked as sent (new, or moved since), unless `all` is true.
function ns.ExportBossPlaces(all)
    local lines, code = {}, ns.Contributor()
    for _, id in ipairs(ns.DungeonOrder) do
        local places = ns.db.bossPlaces[id]
        if places then
            for _, b in ipairs(ns.Dungeons[id].bosses) do
                local p = places[b.name]
                local sent = ns.db.sentPins[id] and ns.db.sentPins[id][b.name]
                if p and (all or sent ~= Signature(p)) then
                    lines[#lines + 1] = ("NFDM|%d|%s|%s|%d|%.4f|%.4f|%s"):format(id, ns.Dungeons[id].name, b.name, p[1], p[2], p[3], code)
                end
            end
        end
    end
    -- pins the player sent earlier and has since removed: "NFDM|REMOVE|id|dungeon|boss|code" withdraws them
    for _, id in ipairs(ns.DungeonOrder) do
        local r = ns.db.retract[id]
        if r then
            for _, boss in ipairs(ns.Dungeons[id].bosses) do
                if r[boss.name] then
                    lines[#lines + 1] = ("NFDM|REMOVE|%d|%s|%s|%s"):format(id, ns.Dungeons[id].name, boss.name, code)
                end
            end
        end
    end
    return lines
end

function ns.CountRetractions()
    local n = 0
    for _, r in pairs(ns.db.retract) do for _ in pairs(r) do n = n + 1 end end
    return n
end

-- Remember that the player has sent all their current pins (and withdrawals), so the next Share only offers new
-- or moved ones.
function ns.MarkPinsSent()
    ns.db.retract = {}
    ns.db.sentPins = {}
    for id, places in pairs(ns.db.bossPlaces) do
        ns.db.sentPins[id] = {}
        for name, p in pairs(places) do ns.db.sentPins[id][name] = Signature(p) end
    end
end

-- Discord takes 2000 characters a message: split lines into pages that each fit (with the heading).
local HEADING = "# Noobs Forever Dungeon Mapper boss pins"
local PAGE_LIMIT = 1800
function ns.PinPages(lines)
    local pages, cur, len = {}, {}, #HEADING + 1
    for _, line in ipairs(lines) do
        if len + #line + 1 > PAGE_LIMIT and #cur > 0 then
            pages[#pages + 1] = cur
            cur, len = {}, #HEADING + 1
        end
        cur[#cur + 1] = line
        len = len + #line + 1
    end
    if #cur > 0 then pages[#pages + 1] = cur end
    return pages
end

-------------------------------------------------------------------------------
-- The "Share my boss pins" window
-------------------------------------------------------------------------------

local share

local function RefreshShare()
    local everyone = share.mode == "everyone"
    local lines = everyone and ns.ExportEveryone() or ns.ExportBossPlaces(share.showAll)
    local total = ns.CountPlacedPins()
    local pages = ns.PinPages(lines)
    share.page = math.max(1, math.min(share.page or 1, math.max(#pages, 1)))
    share.title:SetText(everyone and "Everyone's boss pins" or "Share my boss pins")
    share.help:SetShown(not everyone)
    share.toggle:SetShown(not everyone)
    share.sent:SetShown(not everyone)
    if everyone then
        local n, players = ns.CountSyncPins()
        share.box:SetText(#lines > 0 and (HEADING .. "\n" .. table.concat(ns.PinPages(lines)[share.page] or {}, "\n")) or "")
        local pages = ns.PinPages(lines)
        local text = ("%d pin(s): yours (%d) and %d from %d guildmate(s), shared in the game. Copy them into a text file for tools/ingest_pins.py, or paste them in #addon-data."):format(#lines, total, n, players)
        if #pages > 1 then text = text .. ("  Page %d of %d."):format(share.page, #pages) end
        share.status:SetText(text)
        share.prev:SetShown(#pages > 1)
        share.next:SetShown(#pages > 1)
        share.prev:SetEnabled(share.page > 1)
        share.next:SetEnabled(share.page < #pages)
        return
    end
    if #lines == 0 then
        share.box:SetText("")
        share.status:SetText(("No new pins to send: all %d of your pins are marked as sent."):format(total))
    else
        share.box:SetText(HEADING .. "\n" .. table.concat(pages[share.page], "\n"))
        local removals = ns.CountRetractions()
        local text = ("%d pin(s) %s"):format(#lines - removals, share.showAll and "shown" or "to send")
        if removals > 0 then text = text .. (", and %d removal(s) of pins you sent before"):format(removals) end
        text = text .. (" (%d in all)."):format(total)
        if #pages > 1 then text = text .. ("  Message %d of %d: paste each as its own message."):format(share.page, #pages) end
        share.status:SetText(text)
    end
    share.prev:SetShown(#pages > 1)
    share.next:SetShown(#pages > 1)
    share.prev:SetEnabled(share.page > 1)
    share.next:SetEnabled(share.page < #pages)
    share.toggle:SetText(share.showAll and "Show only new pins" or "Show all my pins")
    share.sent:SetEnabled(#lines > 0)
end

-- mode "everyone": every pin this player knows of, guildmates' included (/fd collect, for whoever merges pins)
function ns.ShowShareWindow(mode)
    if mode ~= "everyone" and ns.CountPlacedPins() == 0 and ns.CountRetractions() == 0 then
        ns.Print("You haven't placed any boss pins yet. Turn on \"Help map the bosses\" in the options first.")
        return
    end
    if not share then
        share = CreateFrame("Frame", "NoobsForeverDungeonMapperShare", UIParent, "BackdropTemplate")
        share:SetSize(460, 420)
        share:SetPoint("CENTER")
        share:SetFrameStrata("DIALOG")
        share:SetToplevel(true)
        share:EnableMouse(true)
        share:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
        tinsert(UISpecialFrames, "NoobsForeverDungeonMapperShare")
        local close = CreateFrame("Button", nil, share, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        local title = share:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -16)
        title:SetText("Share my boss pins")
        share.title = title
        local help = share:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        share.help = help
        help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        help:SetWidth(420)
        help:SetJustifyH("LEFT")
        help:SetText("1. Click in the box below.\n2. Press Ctrl+A to select everything, then Ctrl+C to copy.\n3. Open Discord, go to the #addon-data channel and press Ctrl+V to paste.\n4. Come back and press \"I've sent these\", so next time only new pins are offered.\n|cff9d9d9dNothing is sent automatically. Thank you for helping!|r")
        share.status = share:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        share.status:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -10)
        share.status:SetWidth(420)
        share.status:SetJustifyH("LEFT")
        share.box = CreateFrame("EditBox", nil, share)
        share.box:SetMultiLine(true)
        share.box:SetFontObject("ChatFontNormal")
        share.box:SetSize(420, 140)
        share.box:SetPoint("TOPLEFT", share.status, "BOTTOMLEFT", 0, -8)
        share.box:SetAutoFocus(false)
        share.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local function B(text, width) local b = CreateFrame("Button", nil, share, "UIPanelButtonTemplate"); b:SetSize(width, 24); b:SetText(text); return b end
        share.prev = B("< Previous", 90)
        share.prev:SetPoint("BOTTOMLEFT", 20, 52)
        share.prev:SetScript("OnClick", function() share.page = share.page - 1; RefreshShare() end)
        share.next = B("Next >", 90)
        share.next:SetPoint("LEFT", share.prev, "RIGHT", 6, 0)
        share.next:SetScript("OnClick", function() share.page = share.page + 1; RefreshShare() end)
        share.toggle = B("Show all my pins", 150)
        share.toggle:SetPoint("BOTTOMLEFT", 20, 18)
        share.toggle:SetScript("OnClick", function() share.showAll = not share.showAll; share.page = 1; RefreshShare() end)
        share.sent = B("I've sent these", 130)
        share.sent:SetPoint("LEFT", share.toggle, "RIGHT", 8, 0)
        share.sent:SetScript("OnClick", function()
            ns.MarkPinsSent()
            share.showAll = false
            share.page = 1
            RefreshShare()
        end)
        share.showAll, share.page = false, 1
    end
    share.page = 1
    share.mode = mode
    RefreshShare()
    share:Show()
end

-------------------------------------------------------------------------------
-- The "Import guild pins" window
-------------------------------------------------------------------------------

local importer

function ns.ShowImportWindow()
    if not importer then
        importer = CreateFrame("Frame", "NoobsForeverDungeonMapperImport", UIParent, "BackdropTemplate")
        importer:SetSize(480, 390)
        importer:SetPoint("CENTER")
        importer:SetFrameStrata("DIALOG")
        importer:SetToplevel(true)
        importer:EnableMouse(true)
        importer:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
        tinsert(UISpecialFrames, "NoobsForeverDungeonMapperImport")
        local close = CreateFrame("Button", nil, importer, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        local title = importer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -16)
        title:SetText("Import guild pins")
        local help = importer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        help:SetWidth(440)
        help:SetJustifyH("LEFT")
        help:SetText("1. Copy the guild's block of boss pins from the #addon-data channel in Discord.\n2. Click in the box below and press Ctrl+V to paste.\n3. Press Import. The pins fill bosses that have no pin yet; your own pins always win.")
        importer.box = CreateFrame("EditBox", nil, importer)
        importer.box:SetMultiLine(true)
        importer.box:SetFontObject("ChatFontNormal")
        importer.box:SetMaxLetters(60000)
        importer.box:SetSize(440, 170)
        importer.box:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -12)
        importer.box:SetAutoFocus(false)
        importer.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        importer.result = importer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        importer.result:SetPoint("BOTTOMLEFT", 20, 50)
        importer.result:SetWidth(440)
        importer.result:SetJustifyH("LEFT")
        local go = CreateFrame("Button", nil, importer, "UIPanelButtonTemplate")
        go:SetSize(120, 24)
        go:SetPoint("BOTTOMLEFT", 20, 18)
        go:SetText("Import")
        go:SetScript("OnClick", function()
            local n, skipped = ns.ImportGuildPins(importer.box:GetText())
            local text = ("Imported %d pin(s). The guild's pins now fill %d boss(es)."):format(n, ns.CountGuildPins())
            if #skipped > 0 then text = text .. ("\nSkipped %d line(s), for example: %s"):format(#skipped, skipped[1]) end
            importer.result:SetText(text)
            ns.Refresh()
        end)
        local clear = CreateFrame("Button", nil, importer, "UIPanelButtonTemplate")
        clear:SetSize(170, 24)
        clear:SetPoint("LEFT", go, "RIGHT", 10, 0)
        clear:SetText("Remove all imported pins")
        clear:SetScript("OnClick", function()
            ns.ClearGuildPins()
            importer.result:SetText("The guild's pins were removed. Your own pins are kept.")
            ns.Refresh()
        end)
        importer.go, importer.clear = go, clear
    end
    importer.result:SetText(("%d guild pin(s) are in use."):format(ns.CountGuildPins()))
    importer:Show()
end
