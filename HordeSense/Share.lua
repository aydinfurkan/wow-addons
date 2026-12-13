local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local HealthPct, MyNames, NearbyList, RemoteList, Safe, Usable, remote = ns.HealthPct, ns.MyNames, ns.NearbyList, ns.RemoteList, ns.Safe, ns.Usable, ns.remote
local First, HasSurname = ns.First, ns.HasSurname

----------------------------------------------------------------------
-- Group spotting
-- Addons may read *your own* map position. So every HordeSense user sends
-- "I see these Horde players, and I'm standing here" to their party/raid,
-- and everyone else in the group shows a marker at that spot.
----------------------------------------------------------------------
local PREFIX = "HordeSense"
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

local function MyPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not Usable(map) then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not Usable(x) or not Usable(y) then return end
    return map, x, y
end

-- Sightings go to my party/raid only (not the guild): one copy per
-- update, which lets updates go out every second within the game's
-- addon message limit.
local function Send(msg)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send or not IsInGroup then return end
    -- a battleground group is an "instance" group: it takes INSTANCE_CHAT,
    -- not PARTY/RAID (clients without the categories have one group)
    local HOME, INST = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    local home
    if HOME then home = IsInGroup(HOME) else home = IsInGroup() end
    if home then
        local raid = IsInRaid and (HOME and IsInRaid(HOME) or (not HOME and IsInRaid()))
        pcall(send, PREFIX, msg, raid and "RAID" or "PARTY")
    end
    if INST and IsInGroup(INST) then pcall(send, PREFIX, msg, "INSTANCE_CHAT") end
end

local lastSentNames, lastSentAt = "", 0
-- Message: 1;faction;map;x;y;names;stats;surnames
-- names is "A,B,C": first names; stats (added later, older clients ignore
-- it) is "level:health%:class" per name in the same order, e.g.
-- "60:85:W,58::", class as one letter (HS.CLASS_CODE), an empty
-- part when unknown, level -1 for "??" and health 0 for dead.
-- surnames (added in 2.6.0, older clients ignore it too) is the surname
-- per name in the same order, empty when unknown: "Skull,,Axe". First
-- names stay in names, so an older client sees what it always saw.
local function Broadcast()
    if not db then return end
    if not HS.On() or not db.share then
        -- off or paused: tell the group once that I see nobody, then stay quiet
        if lastSentNames ~= "" then Send("1;" .. db.faction .. ";clear") lastSentNames = "" end
        return
    end
    local players = {}
    for _, p in ipairs(NearbyList()) do
        -- never share the test players (Test alert) with the group
        if p.live and not p.fake then players[#players + 1] = p end
    end
    local now = GetTime()
    if #players == 0 then
        -- tell others once that the area is clear
        if lastSentNames ~= "" then Send("1;" .. db.faction .. ";clear") lastSentNames = "" end
        return
    end
    -- sorted, so the same players always give the same text and the
    -- "has it changed" check below doesn't fire on a reshuffle
    table.sort(players, function(a, b) return a.name < b.name end)
    local map, x, y = MyPosition()
    if not map then return end
    local head = ("1;%s;%d;%.4f;%.4f;"):format(db.faction, map, x, y)
    local names, stats, surs, size = {}, {}, {}, #head + 2
    local anySur = false
    for _, p in ipairs(players) do
        local first = First(p.name)
        local sur = HasSurname(p.name) and p.name:sub(#first + 1):match("^%s*(.-)%s*$") or ""
        -- a surname with a separator in it would break the message
        if sur:find("[;,]") then sur = "" end
        local lv = p.details and p.details.level
        local hp = p.dead and 0 or HealthPct(p.unit)
        local ct = p.details and p.details.classTag
        local st = ((Usable(lv) and lv) and tostring(lv) or "") .. ":" ..
            (hp and tostring(math.floor(hp * 100 + 0.5)) or "") .. ":" ..
            (ct and HS.CLASS_CODE[ct] or "")
        -- addon messages are capped at 255 bytes
        if size + #first + #st + #sur + 3 > 255 then break end
        size = size + #first + #st + #sur + 3
        names[#names + 1] = first
        stats[#stats + 1] = st
        surs[#surs + 1] = sur
        if sur ~= "" then anySur = true end
    end
    local body = table.concat(names, ",") .. ";" .. table.concat(stats, ",")
    if anySur then body = body .. ";" .. table.concat(surs, ",") end
    -- send when anything changes (at most every second), and every 3
    -- seconds while it holds
    if now - lastSentAt < 0.9 then return end
    if body == lastSentNames and now - lastSentAt < 3 then return end
    Send(head .. body)
    lastSentNames, lastSentAt = body, now
end
C_Timer.NewTicker(1, function() Safe("share", Broadcast) end)

-- "hi" every 30 seconds (and on login / group changes), so everyone can
-- see who in the group runs HordeSense (the graveyard's Visit list). Sent
-- even with sharing sightings off: it carries no sightings. Older clients
-- skip it.
HS.users = {}       -- sender -> last heard from
HS.USER_TTL = 75    -- seconds
function HS.SayHi()
    if not db or not db.enabled then return end
    HS.lastHi = GetTime()
    Send("1;" .. db.faction .. ";hi")
end
function HS.UserList()
    local list, now = {}, GetTime()
    for name, t in pairs(HS.users) do
        if now - t <= HS.USER_TTL then list[#list + 1] = name else HS.users[name] = nil end
    end
    table.sort(list)
    return list
end
C_Timer.NewTicker(30, function() Safe("hi", HS.SayHi) end)
HS.hiWatch = CreateFrame("Frame")
HS.hiWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
HS.hiWatch:RegisterEvent("GROUP_ROSTER_UPDATE")
HS.hiWatch:SetScript("OnEvent", function()
    -- several roster events come at once: one hi, a few seconds later
    if HS.hiPending then return end
    HS.hiPending = true
    C_Timer.After(3, function() HS.hiPending = false Safe("hi", HS.SayHi) end)
end)

local myName
function HS.OnAddonMessage(prefix, msg, channel, sender)
    if prefix ~= PREFIX or not db then return end
    -- leaderboard totals: guild, group and friends' whispers (Leaderboard.lua)
    if msg:find("^1;[^;]*;lbq?;") then
        if HS.LB then HS.LB.OnMessage(msg, channel, sender) end
        return
    end
    -- graveyard visits come as whispers too (Graveyard.lua)
    if msg:find("^1;[^;]*;gy") then
        if HS.GY and channel ~= "GUILD" and channel ~= "CHANNEL" then HS.GY.OnMessage(msg, channel, sender) end
        return
    end
    -- only from my group: guild copies (older versions) and whispers are
    -- ignored
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
    if not myName then
        local n = UnitName("player")
        myName = Usable(n) and n or nil
    end
    local short = sender and sender:match("^[^-]+") or sender
    if not short or short == myName or (ns.IsMe and ns.IsMe(short)) then return end
    -- a group member offering their blacklist ("Send my list")
    if msg:find("^1;[^;]*;bl;") then HS.OnBlacklistChunk(short, msg) return end
    -- the same message again (a heartbeat):
    -- just keep the sighting fresh
    local now = GetTime()
    local old = remote[short]
    if old and old.msg == msg then old.t = now HS.users[short] = now return end
    local ver, faction, map, x, y, names, stats, surs = strsplit(";", msg)
    if ver ~= "1" or faction ~= db.faction then return end
    -- anyone who sends us anything runs HordeSense: they go in the
    -- graveyard's Visit list, even with "show shared sightings" off
    local known = HS.users[short] and now - HS.users[short] <= HS.USER_TTL
    HS.users[short] = now
    if map == "hi" then
        -- a newcomer: say hi back (once in a while) so they see us too
        if not known and now - (HS.lastHi or 0) > 10 then C_Timer.After(1 + math.random() * 3, HS.SayHi) end
        return
    end
    if not db.showShared then return end
    if map == "clear" then remote[short] = nil return end
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not (map and x and y and names) then return end
    local list = { strsplit(",", names) }
    -- full names from senders that know them (2.6.0+); from an older one
    -- the first names stay, and match by first name
    if surs and surs ~= "" then
        local sur = { strsplit(",", surs) }
        for i, nm in ipairs(list) do
            local s = sur[i]
            if s and s ~= "" and not HasSurname(nm) then list[i] = nm .. " " .. s end
        end
    end
    -- level and health per name, from newer senders
    local info
    if stats and stats ~= "" then
        info = {}
        local parts = { strsplit(",", stats) }
        for i, nm in ipairs(list) do
            local lv, hp, cl = (parts[i] or ""):match("^(-?%d*):(%d*):?(%a*)$")
            lv, hp, cl = tonumber(lv), tonumber(hp), HS.CLASS_OF[cl or ""]
            if lv or hp or cl then info[nm] = { level = lv, hp = hp, classTag = cl } end
        end
    end
    -- "P": every shared sighting now comes from my party/raid
    remote[short] = { map = map, x = x, y = y, names = list, stats = info, t = GetTime(), msg = msg,
        src = "P" }
end

-- Markers on the minimap for shared sightings (placed the way Herbsense
-- places its herb pins: by map position, minimap zoom and rotation).
local RADIUS_OUT = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
local RADIUS_IN  = { [0] = 150, 120, 90, 60, 40, 25 }
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local mapYards = {}
local function MapYards(map)
    if mapYards[map] == nil then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, map)
        mapYards[map] = (ok and Usable(w) and Usable(h) and w > 0 and h > 0) and { w, h } or false
    end
    return mapYards[map] or nil
end

local markerLayer = CreateFrame("Frame", nil, Minimap)
markerLayer:SetAllPoints()
markerLayer:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
local markers = {}
local function Marker(i)
    local m = markers[i]
    if not m then
        m = CreateFrame("Frame", nil, markerLayer)
        m:SetSize(14, 14)
        local function Round(tex, inset, r, g, b)
            tex:SetPoint("TOPLEFT", inset, -inset)
            tex:SetPoint("BOTTOMRIGHT", -inset, inset)
            tex:SetColorTexture(r, g, b, 1)
            local mask = m:CreateMaskTexture()
            mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(tex)
            tex:AddMaskTexture(mask)
        end
        Round(m:CreateTexture(nil, "ARTWORK", nil, 1), 0, 0, 0, 0)
        Round(m:CreateTexture(nil, "ARTWORK", nil, 2), 2, 1, 0.45, 0.05)
        m:EnableMouse(true)
        m:SetScript("OnEnter", function(self)
            if not self.info then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            local labels = {}
            for i, nm in ipairs(self.info.names) do labels[i] = HS.SharedLabel(self.info, nm) end
            GameTooltip:AddLine(table.concat(labels, ", "), 1, 0.4, 0.2)
            GameTooltip:AddLine(("Seen by %s, %ds ago, within about 40 yards of here"):format(
                self.info.sender, GetTime() - self.info.t), 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        m:SetScript("OnLeave", function() GameTooltip:Hide() end)
        markers[i] = m
    end
    return m
end

local markersShown = 0
local function UpdateMarkers()
    local shown = 0
    -- nothing shared: no position or map lookups, just hide what's there
    if HS.On() and db.showShared and next(remote) and Minimap:IsVisible() then
        local map, px, py = MyPosition()
        local yd = map and MapYards(map)
        if yd then
            local zoom = Minimap:GetZoom() or 0
            local radius = ((IsIndoors and IsIndoors()) and RADIUS_IN or RADIUS_OUT)[zoom] or 233.33
            local half = (Minimap:GetWidth() or 140) / 2
            local rotate = GetCVar("rotateMinimap") == "1"
            local f = 0
            if rotate and GetPlayerFacing then
                local v = GetPlayerFacing()
                f = Usable(v) and v or 0
            end
            local cf, sf = math.cos(f), math.sin(f)
            local mine = MyNames()
            for _, r in ipairs(RemoteList()) do
                local unseen = false
                for _, n in ipairs(r.names) do if not mine:has(n) then unseen = true end end
                if r.map == map and unseen then
                    local east = (r.x - px) * yd[1]
                    local north = -(r.y - py) * yd[2]
                    local x, y = east, north
                    if rotate then x, y = east * cf + north * sf, -east * sf + north * cf end
                    local d = math.sqrt(x * x + y * y)
                    local edge = d > radius * 0.92
                    if edge then x, y = x / d * radius * 0.92, y / d * radius * 0.92 end
                    shown = shown + 1
                    local m = Marker(shown)
                    m.info = r
                    m:ClearAllPoints()
                    m:SetPoint("CENTER", Minimap, "CENTER", x / radius * half, y / radius * half)
                    m:SetAlpha(edge and 0.6 or 1)
                    m:Show()
                end
            end
        end
    end
    for i = shown + 1, markersShown do markers[i]:Hide() end
    markersShown = shown
end

local markerAcc = 0
markerLayer:SetScript("OnUpdate", function(_, elapsed)
    markerAcc = markerAcc + elapsed
    if markerAcc < 0.1 then return end
    markerAcc = 0
    -- off or paused with no markers up: nothing to do
    if markersShown == 0 and not HS.On() then return end
    Safe("shared markers", UpdateMarkers)
end)

-- shared with the files loaded after this one
ns.MapYards = MapYards
ns.MyPosition = MyPosition
ns.PREFIX = PREFIX
ns.Send = Send
