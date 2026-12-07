-- HordeSense leaderboard: every HordeSense user on your realm and faction
-- ("Everyone"), or only the ones you know ("Guild & friends"), ranked by
-- the kills and deaths their graveyards counted.
--
-- Addons have no server, so every HordeSense user sends its own totals in
-- one short addon message:
--   1;faction;lb;kills;assists;deaths;week;weekKills;weekDeaths;gyLevel;class;pub;rating
-- pub is "1" when the sender is on the realm-wide board (2.4.0+; older
-- versions stop at class and stay guild/friends/group only). rating is the
-- sender's rank rating (2.5.0+, Rating.lua); older versions leave it out.
-- "lbq" is the same message plus "send me yours". It goes
--   * to the guild and the group when you log in, and when your totals
--     change (at most once a minute),
--   * as a whisper to each online friend when you log in, when a friend
--     comes online, and when you open the board.
-- Totals are kept per account in HordeSenseDB.lb (name -> entry), so the
-- board shows people who are offline too, with when they were last heard.
-- "This week" starts Monday 00:00 UTC, the same for everyone.
--
-- Realm-wide (2.4.0): a hidden chat channel, HordeSenseBoard, that every
-- HordeSense user joins. Chat channels are per realm and faction, so the
-- board is too. On its own prefix (HordeSenseLB, so it never eats into the
-- sightings' message budget):
--   * my own "lb" totals: when I join, when they change (every 5 minutes at
--     most) and every 30 minutes
--   * "1;faction;lbs" = "I just came in, what do you know?"; one user (the
--     first whose random wait ends) answers with
--   * "1;faction;lbr;Name,k,a,d,week,wk,wd,gy,class,minutesAgo,rating|Name,..." =
--     the best players it knows, 5 per message, one message every 1.5 s.
-- lbs/lbr go to the guild too, so the board still spreads (guild to guild,
-- through friends) on a server that doesn't pass addon messages through
-- chat channels: WoW Classic blocks that, and Forever may too.
-- Only totals sent with pub = 1 are ever passed on to others.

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
local MAX_ENTRIES = 1000
local SEND_GAP = 60                 -- seconds between broadcasts of changed totals
local ANSWER_GAP = 30               -- seconds before the same player gets another answer
local REFRESH_GAP = 60              -- seconds between "send me yours" rounds
local FONT = "Fonts\\FRIZQT__.TTF"
local BOARD = "HordeSenseLB"         -- addon message prefix of the realm-wide board
local CH_NAME, CH_PASS = "HordeSenseBoard", "hsboard"
local CHAN_GAP = 300                 -- seconds between my changed totals on the channel
local CHAN_BEAT = 1800               -- ...and between unchanged ones
local SYNC_GAP = 600                 -- seconds between my "what do you know?" asks
local DUMP_GAP = 180                 -- after a dump on a channel, no other for this long
local DUMP_MAX = 60                  -- players in one dump
local QUEUE_GAP = 1.5                -- seconds between queued board messages
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, BOARD)
end

local function Short(n) return n and n:match("^[^-]+") or n end
local function Key(n) n = Short(n) return n and n:lower() end
-- my name: full ("Candle Burner") once learned, see ns.MyName in Core.lua
local function MyName() return ns.MyName() end
local IsMe = ns.IsMe
LB.MyName = MyName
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
        r = HS.Rating and HS.Rating.Get() or nil,
    }
end

-- on the realm-wide board (option "lbGlobal")
local function Public() return db and db.lbGlobal ~= false end

local function Payload(kind)
    local m = LB.Mine()
    local code = HS.CLASS_CODE and m.classTag and HS.CLASS_CODE[m.classTag] or ""
    return ("1;%s;%s;%d;%d;%d;%d;%d;%d;%d;%s;%s;%d"):format(db.faction, kind, m.k, m.a, m.d, m.week, m.wk, m.wd, m.gy,
        code, Public() and "1" or "0", m.r or 0), m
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
-- my totals as I sent them ("lbq" counted as "lb") -> when: an echo of
-- one of these from "Candle Burner" a moment later is me
local recent = {}
LB.recent = recent
local function Norm(msg) return (msg:gsub("^(1;[^;]*;)lbq;", "%1lb;")) end
local function Remember(msg)
    if msg:find("^1;[^;]*;lbq?;") then recent[Norm(msg)] = GetTime() end
end
local function Send(msg, channel, to)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    Remember(msg)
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
-- The realm-wide channel
----------------------------------------------------------------------
LB.chan = { heard = {} }    -- refused: the server said no; heard: key -> true (anyone heard on it)
local chan = LB.chan

function LB.ChannelId()
    if not GetChannelName then return nil end
    local ok, id = pcall(GetChannelName, CH_NAME)
    id = ok and tonumber(id)
    return id and id > 0 and id or nil
end

local function IsOurChannel(name)
    return type(name) == "string" and name:lower():find(CH_NAME:lower(), 1, true) ~= nil
end

-- keep it out of every chat window: nobody types in it, it only carries
-- addon messages
function LB.HideChannel()
    if not ChatFrame_RemoveChannel then return end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf then pcall(ChatFrame_RemoveChannel, cf, CH_NAME) end
    end
end

-- no "Joined Channel: HordeSenseBoard" lines in chat
if ChatFrame_AddMessageEventFilter then
    local function Ours(_, _, ...)
        return IsOurChannel((select(4, ...))) or IsOurChannel((select(9, ...)))
    end
    -- joined / left, and owner or password changes
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_CHANNEL_NOTICE", Ours)
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_CHANNEL_NOTICE_USER", Ours)
end

function LB.JoinChannel()
    if not db or not Public() or LB.ChannelId() then return end
    local join = JoinTemporaryChannel or JoinChannelByName
    if join then pcall(join, CH_NAME, CH_PASS) end
end

function LB.LeaveChannel()
    if LB.ChannelId() and LeaveChannelByName then pcall(LeaveChannelByName, CH_NAME) end
end

-- did the server take it? false only when it says no (older clients
-- answer true/nil, newer ones a result code where 0 is success)
local function SendTo(prefix, msg, channel, to)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    Remember(msg)
    if not send then return false end
    local ok, r = pcall(send, prefix, msg, channel, to)
    if not ok or r == false then return false end
    if type(r) == "number" and r ~= 0 then return false, r end
    return true
end

-- board messages wait in one line, one every 1.5 s, so a dump never hits
-- the game's limit (10 at once, then 1 a second, per prefix)
local queue = {}
LB.queue = queue
-- where: "CHANNEL" or "GUILD"
local function Queue(msg, where)
    queue[#queue + 1] = { msg = msg, where = where }
end
local function SendNext()
    local q = table.remove(queue, 1)
    if not q then return end
    if q.where == "CHANNEL" then
        local id = LB.ChannelId()
        if not id or chan.refused then return end
        local ok, code = SendTo(BOARD, q.msg, "CHANNEL", id)
        if not ok then
            -- the server doesn't pass addon messages through chat channels:
            -- stop trying until the next login, the guild still works
            chan.refused = code or true
            for i = #queue, 1, -1 do if queue[i].where == "CHANNEL" then table.remove(queue, i) end end
        end
    elseif q.where == "GUILD" then
        if LB.MyGuild() then SendTo(BOARD, q.msg, "GUILD") end
    end
end
LB.SendNext = SendNext
local function ChannelOpen() return Public() and LB.ChannelId() and not chan.refused end

-- my totals on the channel: when they change (every 5 minutes at most) and
-- every 30 minutes
local chanSent, chanSentAt = nil, -1e9
function LB.ChannelTick(force)
    if not db or not Sharing() or not ChannelOpen() then return end
    local msg = Payload("lb")
    local now = GetTime()
    if force or now - chanSentAt >= CHAN_BEAT or (msg ~= chanSent and now - chanSentAt >= CHAN_GAP) then
        chanSent, chanSentAt = msg, now
        Queue(msg, "CHANNEL")
    end
end

-- "what do you know?" to the channel and the guild
local lastSync = -1e9
local dumpAt = {}     -- where -> when the last dump started
function LB.Sync(force)
    if not db then return end
    local now = GetTime()
    if not force and now - lastSync < SYNC_GAP then return end
    lastSync = now
    local msg = "1;" .. db.faction .. ";lbs"
    if Public() and ChannelOpen() then
        Queue(msg, "CHANNEL")
        -- someone dumped just before I asked: the others wait a few minutes
        -- before the next one, so ask once more then if nothing came
        C_Timer.After(DUMP_GAP + 20, function()
            if not (dumpAt.CHANNEL and dumpAt.CHANNEL >= now) and ChannelOpen() then Queue(msg, "CHANNEL") end
        end)
    end
    if Public() and LB.MyGuild() then Queue(msg, "GUILD") end
end

-- the players worth passing on: the top of each tab, only those who are on
-- the realm-wide board themselves (pub)
function LB.DumpRows()
    if type(db.lb) ~= "table" then return {} end
    local week, now = LB.WeekId(), time()
    local all = {}
    for name, e in pairs(db.lb) do
        if type(e) == "table" and e.pub and now - (e.t or 0) <= KEEP then
            local thisWeek = e.week == week
            all[#all + 1] = { name = name, e = e, kills = (e.k or 0) + (e.a or 0), d = e.d or 0,
                wk = thisWeek and e.wk or 0, gy = e.gy or 1, r = e.r or -1 }
        end
    end
    local pick, out = {}, {}
    local function Top(n, cmp, ok)
        table.sort(all, cmp)
        local c = 0
        for _, r in ipairs(all) do
            if c >= n then break end
            if not ok or ok(r) then
                c = c + 1
                if not pick[r.name] then pick[r.name] = true out[#out + 1] = r end
            end
        end
    end
    Top(30, function(x, y) return x.r > y.r end, function(r) return r.r >= 0 end)
    Top(30, function(x, y) return x.kills > y.kills end)
    Top(15, function(x, y) return x.wk > y.wk end, function(r) return r.wk > 0 end)
    Top(10, function(x, y) return x.kills / math.max(1, x.d) > y.kills / math.max(1, y.d) end,
        function(r) return r.kills + r.d >= 10 end)
    Top(DUMP_MAX, function(x, y) return x.gy > y.gy end)
    while #out > DUMP_MAX do table.remove(out) end
    return out
end

function LB.DumpMessages()
    local head = "1;" .. db.faction .. ";lbr;"
    local msgs, cur, n = {}, {}, 0
    local now = time()
    for _, r in ipairs(LB.DumpRows()) do
        local e = r.e
        local code = HS.CLASS_CODE and e.classTag and HS.CLASS_CODE[e.classTag] or ""
        local part = ("%s,%d,%d,%d,%d,%d,%d,%d,%s,%d%s"):format(r.name, e.k or 0, e.a or 0, e.d or 0, e.week or 0,
            e.wk or 0, e.wd or 0, e.gy or 1, code, math.floor(math.max(0, now - (e.t or now)) / 60),
            e.r and ("," .. e.r) or "")
        if n >= 5 or #head + #table.concat(cur, "|") + #part + 1 > 250 then
            msgs[#msgs + 1] = head .. table.concat(cur, "|")
            cur, n = {}, 0
        end
        cur[#cur + 1] = part
        n = n + 1
    end
    if n > 0 then msgs[#msgs + 1] = head .. table.concat(cur, "|") end
    return msgs
end

-- someone asked: answer after a random wait, unless someone else's dump
-- starts first (one dump per newcomer burst, not one per listener)
local asks = {}     -- where -> when first asked
LB.asks, LB.dumpAt = asks, dumpAt
local function Asked(where)
    if not Sharing() or not Public() then return end
    local now = GetTime()
    if asks[where] then return end
    asks[where] = now
    C_Timer.After(2 + math.random() * 8, function()
        local since = asks[where]
        asks[where] = nil
        if not since or (dumpAt[where] and dumpAt[where] >= since) then return end
        if dumpAt[where] and GetTime() - dumpAt[where] < DUMP_GAP then return end
        local msgs = LB.DumpMessages()
        if #msgs == 0 then return end
        dumpAt[where] = GetTime()
        for _, m in ipairs(msgs) do Queue(m, where) end
    end)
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

-- a rating as sent: a whole number up to 9999, else nil
local function Rating(v)
    v = Num(v)
    return v and v <= 9999 and v or nil
end

-- one player's totals into the saved list. t: when they were current
-- (time()). Returns the entry, or nil when what I have is newer.
local function Store(who, k, a, d, week, wk, wd, gy, code, t, rating)
    db.lb = type(db.lb) == "table" and db.lb or {}
    local key = Key(who)
    local e = db.lb[who]
    if not e then
        -- the same player under another spelling: keep one entry
        for n, x in pairs(db.lb) do if Key(n) == key then e = x db.lb[n] = nil db.lb[who] = e break end end
    end
    if e and (e.t or 0) > t then return nil end
    if not e then e = {} db.lb[who] = e end
    e.k, e.a, e.d, e.week, e.wk, e.wd, e.gy = k, a, d, week, wk, wd, math.max(1, math.min(100, gy))
    e.r = rating      -- nil: an older version, no rating
    local tag = HS.CLASS_OF and HS.CLASS_OF[code or ""]
    if tag then e.classTag = tag end
    e.t = t
    return e
end

local function ValidName(n)
    -- Forever names can have a surname: one space inside is fine
    return type(n) == "string" and n ~= "" and #n <= 48 and not n:find("[%c,|;%-%%%d\t\n]")
        and not n:find("^ ") and not n:find(" $") and not n:find("  ")
end

-- a dump: "Name,k,a,d,week,wk,wd,gy,class,minutesAgo|..."
local function OnDump(payload, sender)
    local me = MyName()
    local now = time()
    local n = 0
    for part in (payload or ""):gmatch("[^|]+") do
        local name, k, a, d, week, wk, wd, gy, code, ago, rating = strsplit(",", part)
        k, a, d, week, wk, wd, gy, ago = Num(k), Num(a), Num(d), Num(week), Num(wk), Num(wd), Num(gy), Num(ago)
        if ValidName(name) and k and a and d and week and wk and wd and gy and ago
            and not IsMe(name) and ago * 60 <= KEEP then
            local e = Store(name, k, a, d, week, wk, wd, gy, code, now - ago * 60, Rating(rating))
            if e then
                e.pub = true
                e.via = Short(sender)
                n = n + 1
            end
        end
        if n >= DUMP_MAX then break end
    end
    if n > 0 and LB.frame and LB.frame:IsShown() then LB.Update() end
end

-- from Share.lua's addon message handler (prefix HordeSense) and from the
-- board's own prefix (HordeSenseLB, board = true)
function LB.OnMessage(msg, channel, sender, board)
    if not db then return end
    local ver, faction, kind, k, a, d, week, wk, wd, gy, code, pub, rating = strsplit(";", msg)
    if ver ~= "1" or faction ~= db.faction then return end
    local who = Short(sender)
    if not who or who == "" then return end
    local mine = IsMe(who)
    if not mine and ns.MaybeMe(who) and (kind == "lb" or kind == "lbq") and channel ~= "WHISPER" then
        -- "Candle Burner" sending exactly what I sent a moment ago: my own
        -- echo, and my full name
        local at = recent[Norm(msg)]
        if at and GetTime() - at <= 15 then ns.LearnMyName(who) mine = true end
    end
    if channel == "CHANNEL" then
        if not board then return end
        if mine then chan.echo = true return end
        chan.heard[Key(who)] = true
    elseif mine then
        return
    end
    -- the board's own kinds: only on its prefix, from the channel or the guild
    if kind == "lbs" or kind == "lbr" then
        if not board or (channel ~= "CHANNEL" and channel ~= "GUILD") then return end
        if channel == "GUILD" and not LB.MyGuild() then return end
        if kind == "lbs" then Asked(channel)
        else
            dumpAt[channel] = GetTime()
            local payload = msg:match("^1;[^;]*;lbr;(.*)$")
            OnDump(payload, sender)
        end
        return
    end
    if kind ~= "lb" and kind ~= "lbq" then return end
    if kind == "lbq" and channel ~= "CHANNEL" then Answer(channel, sender) end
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
    elseif channel ~= "CHANNEL" then
        return
    end
    local e = Store(who, k, a, d, week, wk, wd, gy, code, now, Rating(rating))
    if not e then return end
    -- straight from the player: they decide if they are passed on
    e.pub = pub == "1" or nil
    e.via = nil
    if guild then e.guild = guild end
    if group then e.group = now end
    if friend then e.friend = now end
    if channel == "CHANNEL" then e.realm = now
    elseif not e.pub then e.realm = nil end    -- they turned the realm board off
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

-- everyone on the board. scope "all": every HordeSense user heard from (the
-- realm channel, dumps, guild, friends, group); "mine": my guild, my friends,
-- people I grouped with this week. Me in both.
-- Each row: { name, kills, d, wk, wd, gy, classTag, t, me, why }
function LB.Scope() return db and db.lbScope == "mine" and "mine" or "all" end
function LB.Rows(scope)
    scope = scope or LB.Scope()
    LB.Prune()
    local rows = {}
    local guild = LB.MyGuild()
    local friends = LB.Friends()
    local now, week = time(), LB.WeekId()
    -- a copy of me saved by an older version: drop it, I'm the "(you)" row.
    -- "Candle Burner" with exactly my totals is me under my full name.
    local m = LB.Mine()
    -- (only with some kills or deaths and the same class and level: two
    -- fresh players with my first name would both be 0 / 0)
    for name, e in pairs(db.lb) do
        if not IsMe(name) and ns.MaybeMe(name) and m.k + m.a + m.d > 0 and e.k == m.k and e.a == m.a
            and e.d == m.d and e.gy == m.gy and (not e.classTag or e.classTag == m.classTag) then
            ns.LearnMyName(name)
        end
    end
    for name in pairs(db.lb) do if IsMe(name) then db.lb[name] = nil end end
    local me = MyName()
    for name, e in pairs(db.lb) do
        local why
        if guild and e.guild == guild then why = "Guild"
        elseif friends[Key(name)] then why = "Friend"
        elseif e.group and now - e.group <= GROUP_KEEP then why = "Grouped with you"
        elseif scope == "all" then
            -- "via" players came in someone else's list: they may be guild-only
            -- (2.3.0) people that passed it on. Only pub ones are shown.
            if e.realm or (e.pub and e.via) then why = e.via and not e.realm and ("Shared by " .. e.via) or "Realm" end
        end
        if why then
            local thisWeek = e.week == week
            rows[#rows + 1] = { name = name, kills = (e.k or 0) + (e.a or 0), k = e.k or 0, a = e.a or 0,
                d = e.d or 0, wk = thisWeek and e.wk or 0, wd = thisWeek and e.wd or 0, gy = e.gy or 1,
                classTag = e.classTag, t = e.t, why = why, r = e.r }
        end
    end
    rows[#rows + 1] = { name = me or "You", kills = m.k + m.a, k = m.k, a = m.a, d = m.d, wk = m.wk,
        wd = m.wd, gy = m.gy, classTag = m.classTag, me = true, r = m.r }
    return rows
end

function LB.Ratio(r) return r.kills / math.max(1, r.d) end
local MIN_FIGHTS = 10     -- K/D tab: fewer kills + deaths than this go to the bottom

LB.SORTS = {
    { "Rating", function(x, y)
        local rx, ry = x.r or -1, y.r or -1    -- no rating (older version): at the bottom
        if rx ~= ry then return rx > ry end
        if x.kills ~= y.kills then return x.kills > y.kills end
    end },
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

function LB.Sorted(tab, scope)
    local rows = LB.Rows(scope)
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
local W = 560
local PAD = 16                -- left and right margin of the table
local RANK_R = 36             -- right edge of the rank numbers
local NAME_X = 46             -- left edge of the names
local TABS_Y = -62
local HEAD_Y = -94            -- column headers
local ROWS_Y = HEAD_Y - 20    -- top of the first row
local FOOT = 36               -- the hint and "updated" line at the bottom
local PAGER = 22              -- the "< 1 / 3 >" line, only when there is more than one page
local COLS = {   -- header, right edge (x from the window's left)
    { "Rating", 284 }, { "Kills", 340 }, { "Deaths", 398 }, { "K/D", 446 }, { "Week", 496 }, { "GY", W - PAD - 4 },
}
-- names stop short of the widest rating ("1,234 ")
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
    -- who is on it: two words under the title, the chosen one gold
    f.scopes = {}
    local SCOPES = { { "all", "Everyone" }, { "mine", "Guild & friends" } }
    local sw = 0
    for i, sc in ipairs(SCOPES) do
        local b = CreateFrame("Button", nil, f)
        b.text = Text(b, 12, TAB_OFF[1], TAB_OFF[2], TAB_OFF[3])
        b.text:SetPoint("CENTER")
        b.text:SetText(sc[2])
        b.w = math.ceil(tonumber(b.text:GetStringWidth()) or 60) + 16
        b:SetSize(b.w, 18)
        b.scope = sc[1]
        b:SetScript("OnClick", function() db.lbScope = sc[1] page = 1 LB.Update() end)
        b:SetScript("OnEnter", function() if LB.Scope() ~= sc[1] then Color(b.text, TAB_HOVER) end end)
        b:SetScript("OnLeave", function() LB.Update() end)
        f.scopes[i] = b
        sw = sw + b.w
    end
    f.scopes[1]:SetPoint("TOPLEFT", f, "TOP", -sw / 2, -38)
    f.scopes[2]:SetPoint("LEFT", f.scopes[1], "RIGHT", 0, 0)
    f.dot = Text(f, 12, TAB_OFF[1], TAB_OFF[2], TAB_OFF[3])
    f.dot:SetPoint("CENTER", f.scopes[1], "RIGHT", 0, 0)
    f.dot:SetText("·")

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
        -- my own row: a soft gold band with a gold edge on the left
        r.mine = r:CreateTexture(nil, "BACKGROUND")
        r.mine:SetAllPoints()
        r.mine:SetColorTexture(1, 0.82, 0, 0.13)
        r.mineEdge = r:CreateTexture(nil, "ARTWORK")
        r.mineEdge:SetPoint("TOPLEFT")
        r.mineEdge:SetPoint("BOTTOMLEFT")
        r.mineEdge:SetWidth(2)
        r.mineEdge:SetColorTexture(1, 0.82, 0, 0.9)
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
            local tier = HS.Rating and HS.Rating.Tier(row.r)
            if tier then
                GameTooltip:AddDoubleLine("Rating", ("%s %s"):format(tier[1], Fmt(row.r)), 1, 1, 1, tier[3][1], tier[3][2], tier[3][3])
            else
                GameTooltip:AddDoubleLine("Rating", "needs HordeSense 2.5.0", 1, 1, 1, 0.5, 0.5, 0.5)
            end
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

    -- footer: the hint on the left, "updated" on the right, and the pages
    -- on their own line above, so nothing overlaps
    -- "You: #12 of 318" on the left: click it to jump to your page
    f.hint = CreateFrame("Button", nil, f)
    f.hint:SetSize(220, 16)
    f.hint:SetPoint("BOTTOMLEFT", PAD, 11)
    f.hint.text = Text(f.hint, 11, 0.53, 0.53, 0.53, "LEFT")
    f.hint.text:SetPoint("LEFT")
    f.hint:SetScript("OnClick", function()
        if LB.myRank then page = math.ceil(LB.myRank / PER_PAGE) LB.Update() end
    end)
    f.hint:SetScript("OnEnter", function() f.hint.text:SetTextColor(1, 1, 1) end)
    f.hint:SetScript("OnLeave", function() f.hint.text:SetTextColor(0.53, 0.53, 0.53) end)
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
local SORT_COL = { 1, 2, 4, 5, 6 }

function LB.Update()
    if not f or not db then return end
    local scope = LB.Scope()
    local rows = LB.Sorted(tab, scope)
    LB.shown = rows
    local others = #rows - 1
    for _, b in ipairs(f.scopes) do Color(b.text, b.scope == scope and GOLD or TAB_OFF) end
    LB.myRank = nil
    for i, row in ipairs(rows) do if row.me then LB.myRank = i break end end
    f.hint.text:SetText(("You: #%d of %d"):format(LB.myRank or 1, #rows))
    f.hint:SetWidth(math.ceil(tonumber(f.hint.text:GetStringWidth()) or 120) + 4)
    if scope == "all" then
        f.empty:SetText(LB.ChannelId() and not chan.refused
            and "No one else yet. HordeSense users on your realm show up here once they run 2.4.0 or later."
            or "No one else yet. Guild mates, friends and group members show up here once they run HordeSense 2.3.0 or later.")
    else
        f.empty:SetText("No one else yet. Guild mates, friends and group members show up here once they run HordeSense 2.3.0 or later.")
    end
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
            r.cols[2]:SetText(Fmt(row.kills)) r.cols[2]:SetTextColor(0.33, 1, 0.33)
            r.cols[3]:SetText(Fmt(row.d)) r.cols[3]:SetTextColor(1, 0.33, 0.33)
            r.cols[4]:SetText(kd) r.cols[4]:SetTextColor(0.93, 0.93, 0.93)
            r.cols[5]:SetText(Fmt(row.wk)) r.cols[5]:SetTextColor(0.75, 0.9, 0.75)
            r.cols[6]:SetText(row.gy) r.cols[6]:SetTextColor(0.67, 0.67, 0.67)
            if row.me then for _, fs in ipairs(r.cols) do fs:SetTextColor(1, 1, 1) end end
            -- the rating in its tier's colour, mine too
            local tier = HS.Rating and HS.Rating.Tier(row.r)
            r.cols[1]:SetText(row.r and Fmt(row.r) or "-")
            if tier then Color(r.cols[1], tier[3]) else r.cols[1]:SetTextColor(0.5, 0.5, 0.5) end
            r.mine:SetShown(row.me and true or false)
            r.mineEdge:SetShown(row.me and true or false)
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
    f:Raise()    -- in front of the graveyard
    LB.Update()
    LB.Refresh()
    LB.Sync()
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
LB.events:RegisterEvent("CHAT_MSG_ADDON")
local loggedIn, rosterPending, lastRoster = false, false, -1e9
local onlineFriends = {}
-- join the realm channel, then say hello on it once it is there
function LB.StartChannel()
    if not db or not Public() then return end
    LB.JoinChannel()
    local tries = 0
    local function Check()
        tries = tries + 1
        if LB.ChannelId() then
            LB.HideChannel()
            LB.ChannelTick(true)
            LB.Sync(true)
        elseif tries < 6 then
            C_Timer.After(5, Check)
        else
            LB.Sync(true)    -- no channel: the guild still answers
        end
    end
    C_Timer.After(2, Check)
end

-- the option: on joins, off leaves
function LB.SetGlobal(on)
    db.lbGlobal = on and true or false
    if on then LB.StartChannel() else LB.LeaveChannel() end
end

LB.events:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
    if not db then return end
    if event == "CHAT_MSG_ADDON" then
        if prefix == BOARD and type(msg) == "string" then Safe("lb", LB.OnMessage, msg, channel, sender, true) end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        MyName()    -- read it now, before combat can hide it
        if loggedIn then return end
        loggedIn = true
        -- the guild roster and friends list arrive a little after login
        C_Timer.After(10 + math.random() * 5, function()
            Safe("lb", function()
                local _, online = LB.Friends()
                for _, n in ipairs(online) do onlineFriends[Key(n)] = true end
                LB.Refresh(true)
                -- after General, Trade and the rest, so it never takes their numbers
                LB.StartChannel()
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
C_Timer.NewTicker(30, function() Safe("lb", LB.Tick) Safe("lb", LB.ChannelTick) end)
C_Timer.NewTicker(QUEUE_GAP, function() Safe("lb", SendNext) end)

-- /hs lb status
function LB.Status()
    local id = LB.ChannelId()
    local heard = 0
    for _ in pairs(chan.heard) do heard = heard + 1 end
    local n = 0
    for _ in pairs(type(db.lb) == "table" and db.lb or {}) do n = n + 1 end
    if not Public() then
        Print("leaderboard: realm-wide board off (options), guild & friends only")
    elseif chan.refused then
        Print(("leaderboard: this server doesn't pass addon messages through chat channels (%s). Sharing through guild and friends only."):format(tostring(chan.refused)))
    elseif not id then
        Print("leaderboard: not in the realm channel yet")
    else
        Print(("leaderboard: realm channel %d (%s), %s, heard %d player%s on it"):format(id, CH_NAME,
            chan.echo and "working" or "no echo of my own message yet", heard, heard == 1 and "" or "s"))
    end
    Print(("leaderboard: %d players saved, %d message%s waiting to send"):format(n, #queue, #queue == 1 and "" or "s"))
end
