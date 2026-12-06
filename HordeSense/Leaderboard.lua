-- HordeSense leaderboard: the HordeSense users you know (your guild, your
-- friends list and the people you group with) ranked by the kills and
-- deaths their graveyards counted.
--
-- Addons have no server, so every HordeSense user sends its own totals in
-- one short addon message:
--   1;faction;lb;kills;assists;deaths;week;weekKills;weekDeaths;gyLevel;class
-- "lbq" is the same message plus "send me yours". It goes
--   * to the guild and the group when you log in, and when your totals
--     change (at most once a minute),
--   * as a whisper to each online friend when you log in, when a friend
--     comes online, and when you open the board.
-- Totals are kept per account in HordeSenseDB.lb (name -> entry), so the
-- board shows people who are offline too, with when they were last heard.
-- "This week" starts Monday 00:00 UTC, the same for everyone.

local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local Print, Safe, Usable = ns.Print, ns.Safe, ns.Usable

local LB = {}
HS.LB = LB
local PREFIX = "HordeSense"
local WEEK = 7 * 24 * 3600
local MONDAY = 4 * 24 * 3600        -- the first Monday 00:00 UTC after time() 0 (a Thursday)
local KEEP = 30 * 24 * 3600         -- forget anyone not heard from in 30 days
local GROUP_KEEP = 7 * 24 * 3600    -- people you only grouped with: 7 days
local MAX_ENTRIES = 300
local SEND_GAP = 60                 -- seconds between broadcasts of changed totals
local ANSWER_GAP = 30               -- seconds before the same player gets another answer
local REFRESH_GAP = 60              -- seconds between "send me yours" rounds
local FONT = "Fonts\\FRIZQT__.TTF"

local function Short(n) return n and n:match("^[^-]+") or n end
local function Key(n) n = Short(n) return n and n:lower() end
local function MyName()
    local n = UnitName("player")
    return Usable(n) and n or nil
end
function LB.WeekId(t) return math.floor(((t or time()) - MONDAY) / WEEK) end

----------------------------------------------------------------------
-- My totals
----------------------------------------------------------------------
-- kills here are kills you took part in (killing blows + assists), the
-- same number the graveyard shows
function LB.Mine()
    local GY = HS.GY
    local d = GY and GY.Data() or db
    local k, a, de = tonumber(d.gyKills) or 0, tonumber(d.gyAssists) or 0, tonumber(d.gyDeaths) or 0
    local kills = k + a
    local week = LB.WeekId()
    local w = db.lbWeek
    if type(w) ~= "table" or w.id ~= week then
        -- a new week: count from what I have now
        w = { id = week, k0 = kills, d0 = de }
        db.lbWeek = w
    end
    -- the graveyard can take kills away (an old bug's fix): never below 0
    if kills < w.k0 then w.k0 = kills end
    if de < w.d0 then w.d0 = de end
    local _, classTag = UnitClass("player")
    return {
        k = k, a = a, d = de, week = week, wk = kills - w.k0, wd = de - w.d0,
        gy = GY and GY.Level(GY.Total(k, a)) or 1, classTag = classTag,
    }
end

local function Payload(kind)
    local m = LB.Mine()
    local code = HS.CLASS_CODE and m.classTag and HS.CLASS_CODE[m.classTag] or ""
    return ("1;%s;%s;%d;%d;%d;%d;%d;%d;%d;%s"):format(db.faction, kind, m.k, m.a, m.d, m.week, m.wk, m.wd, m.gy, code),
        m
end

----------------------------------------------------------------------
-- Who I know: my guild and my friends list
----------------------------------------------------------------------
function LB.MyGuild()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    return ok and Usable(name) and name or nil
end

-- key -> true for everyone on my friends list; online ones in the second table
function LB.Friends()
    local all, online = {}, {}
    if C_FriendList and C_FriendList.GetNumFriends then
        local ok, num = pcall(C_FriendList.GetNumFriends)
        for i = 1, (ok and tonumber(num) or 0) do
            local okI, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
            if okI and info and Usable(info.name) and info.name then
                all[Key(info.name)] = true
                if info.connected then online[#online + 1] = info.name end
            end
        end
    end
    return all, online
end

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
local function Send(msg, channel, to)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if send then pcall(send, PREFIX, msg, channel, to) end
end

local function SendGroup(msg)
    if not IsInGroup then return end
    local HOME, INST = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    local home
    if HOME then home = IsInGroup(HOME) else home = IsInGroup() end
    if home then
        local raid = IsInRaid and (HOME and IsInRaid(HOME) or (not HOME and IsInRaid()))
        Send(msg, raid and "RAID" or "PARTY")
    end
    if INST and IsInGroup(INST) then Send(msg, "INSTANCE_CHAT") end
end

local function Sharing() return db and db.lbShare ~= false end

local lastSent, lastSentAt = nil, -1e9
local lastGuild, lastGroup = -1e9, -1e9
-- my totals to the guild and the group
function LB.Broadcast(kind)
    if not Sharing() then return end
    local msg = Payload(kind or "lb")
    local now = GetTime()
    if LB.MyGuild() then Send(msg, "GUILD") lastGuild = now end
    SendGroup(msg)
    lastGroup = now
    lastSent, lastSentAt = msg:gsub("^(1;[^;]*;)lbq;", "%1lb;"), now
end

-- "send me yours" to the guild, the group and every online friend
local lastRefresh = -1e9
function LB.Refresh(force)
    if not db then return end
    local now = GetTime()
    if not force and now - lastRefresh < REFRESH_GAP then return end
    lastRefresh = now
    if Sharing() then
        LB.Broadcast("lbq")
        local _, online = LB.Friends()
        local msg = Payload("lbq")
        for i, name in ipairs(online) do
            LB.asked[Key(name)] = now
            -- a few at a time, so a long friends list doesn't hit the game's limit
            C_Timer.After(0.2 * i, function() Send(msg, "WHISPER", name) end)
        end
    end
end
LB.asked = {}      -- key -> when I whispered them "send me yours"

-- totals changed since I last sent them: send again (at most once a minute)
function LB.Tick()
    if not db or not Sharing() then return end
    local msg = Payload("lb")
    if msg ~= lastSent and GetTime() - lastSentAt >= SEND_GAP then LB.Broadcast("lb") end
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local answered = {}
local function Answer(channel, sender)
    if not Sharing() then return end
    local now = GetTime()
    if channel == "WHISPER" then
        local key = Key(sender)
        if answered[key] and now - answered[key] < ANSWER_GAP then return end
        answered[key] = now
        Send(Payload("lb"), "WHISPER", sender)
    elseif channel == "GUILD" then
        -- everyone in the guild answers at once: spread it out
        if now - lastGuild < ANSWER_GAP then return end
        lastGuild = now
        C_Timer.After(1 + math.random() * 4, function()
            if LB.MyGuild() then Send(Payload("lb"), "GUILD") end
        end)
    else
        if now - lastGroup < ANSWER_GAP then return end
        lastGroup = now
        C_Timer.After(1 + math.random() * 2, function() SendGroup(Payload("lb")) end)
    end
end

local function Num(v)
    v = tonumber(v)
    if not v or v < 0 or v ~= math.floor(v) or v > 10000000 then return nil end
    return v
end

-- from Share.lua's addon message handler
function LB.OnMessage(msg, channel, sender)
    if not db then return end
    local ver, faction, kind, k, a, d, week, wk, wd, gy, code = strsplit(";", msg)
    if ver ~= "1" or faction ~= db.faction or (kind ~= "lb" and kind ~= "lbq") then return end
    local who = Short(sender)
    local me = MyName()
    if not who or who == "" or (me and Key(who) == Key(me)) then return end
    if kind == "lbq" then Answer(channel, sender) end
    k, a, d, week, wk, wd, gy = Num(k), Num(a), Num(d), Num(week), Num(wk), Num(wd), Num(gy)
    if not (k and a and d and week and wk and wd and gy) then return end
    local key = Key(who)
    local now = time()
    local guild, group, friend
    if channel == "GUILD" then
        guild = LB.MyGuild()
        if not guild then return end
    elseif channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then
        group = true
    elseif channel == "WHISPER" then
        -- whispers only from friends, or from someone I asked a moment ago
        local friends = LB.Friends()
        if not friends[key] and not (LB.asked[key] and GetTime() - LB.asked[key] < 120) then return end
        friend = true
    else
        return
    end
    db.lb = type(db.lb) == "table" and db.lb or {}
    local e = db.lb[who]
    if not e then
        -- the same player under another spelling: keep one entry
        for n, x in pairs(db.lb) do if Key(n) == key then e = x db.lb[n] = nil break end end
        e = e or {}
        db.lb[who] = e
    end
    e.k, e.a, e.d, e.week, e.wk, e.wd, e.gy = k, a, d, week, wk, wd, math.max(1, math.min(100, gy))
    local tag = HS.CLASS_OF and HS.CLASS_OF[code or ""]
    if tag then e.classTag = tag end
    e.t = now
    if guild then e.guild = guild end
    if group then e.group = now end
    if friend then e.friend = now end
    if LB.frame and LB.frame:IsShown() then LB.Update() end
end

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------
function LB.Prune()
    if type(db.lb) ~= "table" then db.lb = {} return end
    local now, list = time(), {}
    for n, e in pairs(db.lb) do
        if type(e) ~= "table" or now - (e.t or 0) > KEEP then db.lb[n] = nil else list[#list + 1] = n end
    end
    if #list > MAX_ENTRIES then
        table.sort(list, function(x, y) return (db.lb[x].t or 0) > (db.lb[y].t or 0) end)
        for i = MAX_ENTRIES + 1, #list do db.lb[list[i]] = nil end
    end
end

-- everyone on the board: my guild, my friends, people I grouped with this
-- week, and me. Each row: { name, kills, d, wk, wd, gy, classTag, t, me, why }
function LB.Rows()
    LB.Prune()
    local rows = {}
    local guild = LB.MyGuild()
    local friends = LB.Friends()
    local now, week = time(), LB.WeekId()
    for name, e in pairs(db.lb) do
        local why
        if guild and e.guild == guild then why = "Guild"
        elseif friends[Key(name)] then why = "Friend"
        elseif e.group and now - e.group <= GROUP_KEEP then why = "Grouped with you" end
        if why then
            local thisWeek = e.week == week
            rows[#rows + 1] = { name = name, kills = (e.k or 0) + (e.a or 0), k = e.k or 0, a = e.a or 0,
                d = e.d or 0, wk = thisWeek and e.wk or 0, wd = thisWeek and e.wd or 0, gy = e.gy or 1,
                classTag = e.classTag, t = e.t, why = why }
        end
    end
    local m = LB.Mine()
    rows[#rows + 1] = { name = MyName() or "You", kills = m.k + m.a, k = m.k, a = m.a, d = m.d, wk = m.wk,
        wd = m.wd, gy = m.gy, classTag = m.classTag, me = true }
    return rows
end

function LB.Ratio(r) return r.kills / math.max(1, r.d) end
local MIN_FIGHTS = 10     -- K/D tab: fewer kills + deaths than this go to the bottom

LB.SORTS = {
    { "Kills", function(x, y)
        if x.kills ~= y.kills then return x.kills > y.kills end
        if x.d ~= y.d then return x.d < y.d end
    end },
    { "K/D", function(x, y)
        local fx, fy = x.kills + x.d >= MIN_FIGHTS, y.kills + y.d >= MIN_FIGHTS
        if fx ~= fy then return fx end
        local rx, ry = LB.Ratio(x), LB.Ratio(y)
        if rx ~= ry then return rx > ry end
        if x.kills ~= y.kills then return x.kills > y.kills end
    end },
    { "This week", function(x, y)
        if x.wk ~= y.wk then return x.wk > y.wk end
        if x.wd ~= y.wd then return x.wd < y.wd end
    end },
    { "Graveyard", function(x, y)
        if x.gy ~= y.gy then return x.gy > y.gy end
        if x.kills ~= y.kills then return x.kills > y.kills end
    end },
}

function LB.Sorted(tab)
    local rows = LB.Rows()
    local cmp = LB.SORTS[tab or 1][2]
    table.sort(rows, function(x, y)
        local r = cmp(x, y)
        if r ~= nil then return r end
        return x.name < y.name
    end)
    return rows
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local PER_PAGE = 15
local ROW_H = 18
local W = 500
local PAD = 16                -- left and right margin of the table
local RANK_R = 36             -- right edge of the rank numbers
local NAME_X = 46             -- left edge of the names
local TABS_Y = -62
local HEAD_Y = -94            -- column headers
local ROWS_Y = HEAD_Y - 20    -- top of the first row
local FOOT = 36               -- the hint and "updated" line at the bottom
local PAGER = 22              -- the "< 1 / 3 >" line, only when there is more than one page
local COLS = {   -- header, right edge (x from the window's left)
    { "Kills", 280 }, { "Deaths", 338 }, { "K/D", 386 }, { "Week", 436 }, { "GY", W - PAD - 4 },
}
-- names stop short of the widest kills number ("12,345")
local NAME_W = COLS[1][2] - 50 - NAME_X
local GREY_HEAD = { 0.6, 0.56, 0.48 }
local TAB_OFF = { 0.54, 0.5, 0.44 }
local TAB_HOVER = { 0.85, 0.8, 0.7 }
local GOLD = { 1, 0.82, 0 }

local function Fmt(n)
    local s = tostring(math.floor(n))
    while true do
        local r, c = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        s = r
        if c == 0 then break end
    end
    return s
end
local function Ago(t)
    local s = math.max(0, time() - (t or 0))
    if s < 3600 then return math.max(1, math.floor(s / 60)) .. "m" end
    if s < 86400 then return math.floor(s / 3600) .. "h" end
    return math.floor(s / 86400) .. "d"
end
LB.Ago = Ago

-- the game's own font file, so names in other alphabets still show
local function FontFile()
    local ok, file = pcall(function() return GameFontNormal:GetFont() end)
    return ok and type(file) == "string" and file or FONT
end

local function Text(parent, size, r, g, b, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if not pcall(fs.SetFont, fs, FontFile(), size, "") then fs:SetFontObject(GameFontNormal) end
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) fs:SetShadowColor(0, 0, 0, 1) end
    fs:SetTextColor(r, g, b)
    if justify then fs:SetJustifyH(justify) end
    return fs
end
local function Color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

local tab, page = 1, 1
local f

-- size and place: Ctrl + mouse wheel resizes, like the graveyard. The
-- spot is kept as the window's top centre in UIParent units, so a resize
-- grows the window from where it is.
local function Scale()
    return math.max(0.7, math.min(1.6, tonumber(db.lbScale) or 1))
end
local function Place()
    local s = Scale()
    f:SetScale(s)
    f:ClearAllPoints()
    local p = db.lbPoint
    if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then
        f:SetPoint("TOP", UIParent, "BOTTOMLEFT", p[1] / s, p[2] / s)
    else
        f:SetPoint("TOP", UIParent, "CENTER", 0, 250 / s)
    end
end
local function SavePlace()
    local x, top, s = (f:GetCenter()), f:GetTop(), f:GetScale() or 1
    if x and top then db.lbPoint = { x * s, top * s } end
end
local function Resize(step)
    SavePlace()
    db.lbScale = math.floor((Scale() + step) * 20 + 0.5) / 20
    db.lbScale = Scale()
    Place()
end

local function PaintTabs()
    for i, b in ipairs(f.tabs) do
        Color(b.text, i == tab and GOLD or TAB_OFF)
        b.line:SetShown(i == tab)
    end
end

-- a word that turns white under the mouse
local function Arrow(label, onClick)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(24, 18)
    b.text = Text(b, 14, GOLD[1], GOLD[2], GOLD[3])
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnEnter", function() b.text:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function() Color(b.text, GOLD) end)
    b:SetScript("OnClick", onClick)
    return b
end

local function Build()
    f = CreateFrame("Frame", "HordeSenseLeaderboard", UIParent)
    LB.frame = f
    f:SetSize(W, -ROWS_Y + PER_PAGE * ROW_H + FOOT + 6)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)        -- comes in front of the graveyard when clicked
    f:SetClampedToScreen(true)
    if f.SetDontSavePosition then pcall(f.SetDontSavePosition, f, true) end
    Place()
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
        SavePlace()
        Place()
    end)
    -- mouse wheel: pages; Ctrl + wheel: size
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown and IsControlKeyDown() then Resize(delta * 0.1)
        else page = page - delta LB.Update() end
    end)
    -- keep "updated 2m ago" and the list fresh while it is open
    f:SetScript("OnUpdate", function(self, elapsed)
        self.tick = (self.tick or 0) + (elapsed or 0)
        if self.tick >= 30 then self.tick = 0 LB.Update() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "HordeSenseLeaderboard") end   -- Esc closes it
    local edge = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetAllPoints()
    edge:SetColorTexture(0.42, 0.35, 0.23, 1)
    local fill = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", -3, 3)
    fill:SetColorTexture(0.075, 0.058, 0.043, 0.97)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -1, -1)
    close:SetScript("OnClick", function() f:Hide() end)

    f.title = Text(f, 20, GOLD[1], GOLD[2], GOLD[3])
    f.title:SetPoint("TOP", 0, -14)
    f.title:SetText("Leaderboard")
    f.sub = Text(f, 12, 0.6, 0.56, 0.48)
    f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -5)
    f.sub:SetWidth(W - 80)
    f.sub:SetWordWrap(false)

    -- tabs: a word each, underlined when on; each as wide as its word, the
    -- row centred
    f.tabs = {}
    local GAP = 26
    local total = 0
    for i, s in ipairs(LB.SORTS) do
        local b = CreateFrame("Button", nil, f)
        b.text = Text(b, 14, TAB_OFF[1], TAB_OFF[2], TAB_OFF[3])
        b.text:SetPoint("CENTER", 0, 1)
        b.text:SetText(s[1])
        b.w = math.ceil(tonumber(b.text:GetStringWidth()) or 50) + GAP
        b:SetSize(b.w, 24)
        total = total + b.w
        b.line = b:CreateTexture(nil, "ARTWORK")
        b.line:SetHeight(2)
        b.line:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -3)
        b.line:SetPoint("TOPRIGHT", b.text, "BOTTOMRIGHT", 0, -3)
        b.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        b:SetScript("OnClick", function() tab, page = i, 1 LB.Update() end)
        b:SetScript("OnEnter", function() if i ~= tab then Color(b.text, TAB_HOVER) end end)
        b:SetScript("OnLeave", PaintTabs)
        f.tabs[i] = b
    end
    local x = -total / 2
    for _, b in ipairs(f.tabs) do
        b:SetPoint("TOPLEFT", f, "TOP", x, TABS_Y)
        x = x + b.w
    end

    -- column headers (each lined up with the right edge of its numbers) and
    -- the line under them
    f.heads = {}
    local h = Text(f, 11, GREY_HEAD[1], GREY_HEAD[2], GREY_HEAD[3], "RIGHT")
    h:SetPoint("TOPRIGHT", f, "TOPLEFT", RANK_R, HEAD_Y) h:SetText("#")
    h = Text(f, 11, GREY_HEAD[1], GREY_HEAD[2], GREY_HEAD[3], "LEFT")
    h:SetPoint("TOPLEFT", NAME_X, HEAD_Y) h:SetText("Player")
    for i, c in ipairs(COLS) do
        h = Text(f, 11, GREY_HEAD[1], GREY_HEAD[2], GREY_HEAD[3], "RIGHT")
        h:SetPoint("TOPRIGHT", f, "TOPLEFT", c[2], HEAD_Y)
        h:SetText(c[1])
        f.heads[i] = h
    end
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", PAD, HEAD_Y - 15)
    line:SetPoint("TOPRIGHT", -PAD, HEAD_Y - 15)
    line:SetColorTexture(0.23, 0.19, 0.13, 1)

    f.rows = {}
    for i = 1, PER_PAGE do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(W - PAD * 2, ROW_H)
        r:SetPoint("TOPLEFT", PAD, ROWS_Y - (i - 1) * ROW_H)
        -- a faint glow under the mouse, so the rows read as clickable
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 0.82, 0, 0.06)
        r.rank = Text(r, 13, GOLD[1], GOLD[2], GOLD[3], "RIGHT")
        r.rank:SetPoint("RIGHT", r, "LEFT", RANK_R - PAD, 0)
        r.name = Text(r, 13, 1, 1, 1, "LEFT")
        r.name:SetPoint("LEFT", NAME_X - PAD, 0)
        r.name:SetWidth(NAME_W)       -- a long name ends in "..." instead of running into Kills
        r.name:SetWordWrap(false)
        r.cols = {}
        for c, col in ipairs(COLS) do
            local fs = Text(r, 13, 1, 1, 1, "RIGHT")
            fs:SetPoint("RIGHT", r, "LEFT", col[2] - PAD, 0)
            r.cols[c] = fs
        end
        r:SetScript("OnClick", function(self)
            local row = self.row
            if not row or not HS.GY then return end
            f:Hide()   -- the graveyard opens in its place
            if row.me then HS.GY.visit = nil HS.GY.Open(true) HS.GY.Refresh() else HS.GY.Visit(row.name) end
        end)
        r:SetScript("OnEnter", function(self)
            local row = self.row
            if not row then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(row.name .. (row.me and " (you)" or ""), 1, 0.82, 0)
            if row.why then GameTooltip:AddLine(row.why, 0.8, 0.8, 0.8) end
            GameTooltip:AddDoubleLine("Killing blows", Fmt(row.k), 1, 1, 1, 0.33, 1, 0.33)
            GameTooltip:AddDoubleLine("Assists", Fmt(row.a), 1, 1, 1, 0.65, 0.9, 0.65)
            GameTooltip:AddDoubleLine("Deaths", Fmt(row.d), 1, 1, 1, 1, 0.33, 0.33)
            GameTooltip:AddDoubleLine("This week", ("%s / %s"):format(Fmt(row.wk), Fmt(row.wd)), 1, 1, 1, 0.9, 0.9, 0.9)
            if row.t then GameTooltip:AddDoubleLine("Last heard", Ago(row.t) .. " ago", 1, 1, 1, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine(row.me and "Click: open your graveyard" or "Click: visit their graveyard", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.rows[i] = r
    end
    f.empty = Text(f, 12, 0.6, 0.56, 0.48)
    f.empty:SetPoint("TOP", 0, ROWS_Y - ROW_H - 10)
    f.empty:SetWidth(W - 80)
    f.empty:SetText("No one else yet. Guild mates, friends and group members show up here once they run HordeSense 2.3.0 or later.")

    -- footer: the hint on the left, "updated" on the right, and the pages
    -- on their own line above, so nothing overlaps
    f.hint = Text(f, 11, 0.53, 0.53, 0.53, "LEFT")
    f.hint:SetPoint("BOTTOMLEFT", PAD, 13)
    f.hint:SetText("Click a name to visit their graveyard")
    f.updated = Text(f, 11, 0.53, 0.53, 0.53, "RIGHT")
    f.updated:SetPoint("BOTTOMRIGHT", -PAD, 13)
    f.pageText = Text(f, 11, 0.6, 0.56, 0.48)
    f.pageText:SetPoint("BOTTOM", 0, FOOT + 2)
    f.prev = Arrow("<", function() page = page - 1 LB.Update() end)
    f.prev:SetPoint("RIGHT", f.pageText, "LEFT", -4, 0)
    f.next = Arrow(">", function() page = page + 1 LB.Update() end)
    f.next:SetPoint("LEFT", f.pageText, "RIGHT", 4, 0)
    f:Hide()
end

local MEDAL = { { 1, 0.84, 0 }, { 0.75, 0.75, 0.75 }, { 0.8, 0.5, 0.2 } }
-- which column each tab sorts by: its header turns gold
local SORT_COL = { 1, 3, 4, 5 }

function LB.Update()
    if not f or not db then return end
    local rows = LB.Sorted(tab)
    LB.shown = rows
    local guild = LB.MyGuild()
    local others = #rows - 1
    f.sub:SetText(("%s  ·  %d HordeSense user%s"):format(guild and ("<" .. guild .. "> and friends") or "Friends and group",
        #rows, #rows == 1 and "" or "s"))
    PaintTabs()
    for i, h in ipairs(f.heads) do Color(h, SORT_COL[tab] == i and GOLD or GREY_HEAD) end
    local pages = math.max(1, math.ceil(#rows / PER_PAGE))
    page = math.max(1, math.min(page, pages))
    local newest
    for i = 1, PER_PAGE do
        local r = f.rows[i]
        local n = (page - 1) * PER_PAGE + i
        local row = rows[n]
        r.row = row
        if row then
            local m = MEDAL[n]
            r.rank:SetText(n)
            if row.me then r.rank:SetTextColor(1, 1, 1)
            elseif m then r.rank:SetTextColor(m[1], m[2], m[3])
            else Color(r.rank, GOLD) end
            local c = row.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.classTag]
            local hex = c and ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
            r.name:SetText(hex .. row.name .. "|r" .. (row.me and " |cff999999(you)|r" or ""))
            local kd = (row.kills + row.d) > 0 and ("%.1f"):format(LB.Ratio(row)) or "-"
            r.cols[1]:SetText(Fmt(row.kills)) r.cols[1]:SetTextColor(0.33, 1, 0.33)
            r.cols[2]:SetText(Fmt(row.d)) r.cols[2]:SetTextColor(1, 0.33, 0.33)
            r.cols[3]:SetText(kd) r.cols[3]:SetTextColor(0.93, 0.93, 0.93)
            r.cols[4]:SetText(Fmt(row.wk)) r.cols[4]:SetTextColor(0.75, 0.9, 0.75)
            r.cols[5]:SetText(row.gy) r.cols[5]:SetTextColor(0.67, 0.67, 0.67)
            if row.me then for _, fs in ipairs(r.cols) do fs:SetTextColor(1, 1, 1) end end
            r:Show()
        else
            r:Hide()
        end
    end
    for _, row in ipairs(rows) do
        if row.t and (not newest or row.t > newest) then newest = row.t end
    end
    f.updated:SetText(newest and ("updated " .. Ago(newest) .. " ago") or "")
    f.empty:SetShown(others == 0)
    -- the window is as tall as its rows: a full page while there are pages,
    -- room for the "no one yet" note when you are alone
    local onPage = math.min(PER_PAGE, #rows - (page - 1) * PER_PAGE)
    local n = pages > 1 and PER_PAGE or math.max(onPage, others == 0 and 4 or 1)
    f:SetHeight(-ROWS_Y + n * ROW_H + (pages > 1 and PAGER or 0) + FOOT + 6)
    f.prev:SetShown(page > 1)
    f.next:SetShown(page < pages)
    f.pageText:SetShown(pages > 1)
    f.pageText:SetText(("%d / %d"):format(page, pages))
end

function LB.Open(keep)
    if not db then return end
    if not f then Build() end
    if f:IsShown() and not keep then f:Hide() return end
    Place()
    f:Show()
    f:Raise()    -- in front of the graveyard when opened from its Board button
    LB.Update()
    LB.Refresh()
    -- answers come in over the next few seconds
    C_Timer.After(3, function() if f:IsShown() then LB.Update() end end)
    C_Timer.After(8, function() if f:IsShown() then LB.Update() end end)
end
HS.OpenLeaderboard = LB.Open

----------------------------------------------------------------------
-- When to send
----------------------------------------------------------------------
LB.events = CreateFrame("Frame")
LB.events:RegisterEvent("PLAYER_ENTERING_WORLD")
LB.events:RegisterEvent("GROUP_ROSTER_UPDATE")
LB.events:RegisterEvent("FRIENDLIST_UPDATE")
local loggedIn, rosterPending, lastRoster = false, false, -1e9
local onlineFriends = {}
LB.events:SetScript("OnEvent", function(_, event)
    if not db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        if loggedIn then return end
        loggedIn = true
        -- the guild roster and friends list arrive a little after login
        C_Timer.After(10 + math.random() * 5, function()
            Safe("lb", function()
                local _, online = LB.Friends()
                for _, n in ipairs(online) do onlineFriends[Key(n)] = true end
                LB.Refresh(true)
            end)
        end)
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- new group members: ask the group, once a minute at most
        if rosterPending or GetTime() - lastRoster < REFRESH_GAP then return end
        rosterPending = true
        C_Timer.After(5, function()
            rosterPending = false
            lastRoster = GetTime()
            if Sharing() then Safe("lb", SendGroup, Payload("lbq")) end
        end)
    elseif event == "FRIENDLIST_UPDATE" and loggedIn and Sharing() then
        -- a friend came online: ask them
        local _, online = LB.Friends()
        local now, nowOnline = GetTime(), {}
        for _, n in ipairs(online) do
            local key = Key(n)
            nowOnline[key] = true
            if not onlineFriends[key] and not (LB.asked[key] and now - LB.asked[key] < REFRESH_GAP) then
                LB.asked[key] = now
                Send(Payload("lbq"), "WHISPER", n)
            end
        end
        onlineFriends = nowOnline
    end
end)
C_Timer.NewTicker(30, function() Safe("lb", LB.Tick) end)
