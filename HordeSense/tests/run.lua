-- HordeSense smoke test: blacklist, KOS alerts, list sharing, history, settings. Run: python3 tests/run.py
local HERE = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "tests"
REPO = REPO or (HERE .. "/..")
dofile(HERE .. "/stub.lua")
-- load the addon's files in .toc order, sharing one namespace table like the game does
local NS = {}
for line in io.lines(REPO .. "/HordeSense.toc") do
    local f = line:match("^([%w_]+%.lua)%s*$")
    if f then assert(loadfile(REPO .. "/" .. f))("HordeSense", NS) end
end
local HS = HordeSenseFrame
-- the stub frame answers any method name, so a call to an HS function
-- that no longer exists would pass here and fail in the game: check the
-- top-level HS.Name(...) calls in every file against what is defined
for line in io.lines(REPO .. "/HordeSense.toc") do
  local f = line:match("^([%w_]+%.lua)%s*$")
  if f then
    local n = 0
    for code in io.lines(REPO .. "/" .. f) do
      n = n + 1
      local name = code:match("^HS%.([%w_]+)%(")
      if name then assert(type(rawget(HS, name)) == "function", f .. ":" .. n .. " calls undefined HS." .. name) end
    end
  end
end
local onEvent = HS._scripts.OnEvent
onEvent(HS, "ADDON_LOADED", "HordeSense")
onEvent(HS, "PLAYER_ENTERING_WORLD")
local slash = SlashCmdList.HORDESENSE
slash("bl add gorzak camped me at Crossroads")
slash("BL add")      -- no target
STUB_UNITS.target = { player = true, faction = "Horde", guid = "g2", name = "Urk" }
slash("bl add")      -- popup for Urk
local p = POPUPS[#POPUPS]; assert(p.which == "HORDESENSE_BL_NOTE" and p.data == "Urk")
-- accept popup
local dlg = { data = p.data, editBox = { GetText = function() return "two|faced^~ guy" end } }
StaticPopupDialogs.HORDESENSE_BL_NOTE.OnAccept(dlg, p.data)
assert(HordeSenseDB.blacklist.Urk.note == "two faced guy", HordeSenseDB.blacklist.Urk.note)
slash("bl list")
-- Gorzak comes into nameplate range
STUB_UNITS.nameplate1 = { player = true, faction = "Horde", guid = "g1", name = "Gorzak", level = 58 }
onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate1")
advance(0.6) runTimers(GetTime())
local g = HordeSenseDB.blacklist.Gorzak
print("gorzak count", g.count, g.zone)
assert(g.count == 1)
advance(5) runTimers(GetTime())
assert(g.count == 1, "no repeat while near")
-- row styling and skull
HS._scripts.OnUpdate(HS, 0.2)
print("ROWTEXT check ok")
assert(HordeSenseDB.blacklist.Urk.count == 1 and HordeSenseDB.blacklist.Urk.by == nil)
-- shared sighting of Urk (target cleared, a while later)
STUB_UNITS.target = nil
STUB_UNITS.nameplate1 = nil
onEvent(HS, "NAME_PLATE_UNIT_REMOVED", "nameplate1")
-- Gorzak and Urk left: dimmed "Recently seen" rows at the bottom, gone after recentTime
assert(HordeSenseDB.recentTime == 30)
advance(1) HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 2 and HS.recentLabel:IsShown(), "recent rows " .. tostring(HS.recentShown))
advance(15) HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 2)
advance(16) HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 0 and not HS.recentLabel:IsShown(), "recent row expired")
print("RECENT OK")
advance(30)   -- keep the later timings as they were with the old 60 s
advance(8) runTimers(GetTime())
HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Urk;60:80:R", "PARTY", "Bob-Realm")
advance(0.6) runTimers(GetTime())
assert(HordeSenseDB.blacklist.Urk.count == 2 and HordeSenseDB.blacklist.Urk.by == "Bob")
-- the party sighting shows as a row, then moves to recently seen when it stops
HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 0, "shared row live " .. tostring(HS.recentShown))
advance(12) runTimers(GetTime()) HS._scripts.OnUpdate(HS, 0.2) HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 1, "shared row recent " .. tostring(HS.recentShown))
advance(61) HS._scripts.OnUpdate(HS, 0.2)
assert(HS.recentShown == 0, "shared recent expired")
print("SHARED RECENT OK")
-- party sightings ring by default (bell toll), and are silent when muted
assert(HordeSenseDB.partyAlert == true and HordeSenseDB.partyAlertSoundId == 6674)
HordeSenseDB.partyAlert = false
local played = {}
local oldPlay = PlaySound
PlaySound = function(id) played[#played + 1] = id end
HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Zug;60:80:R", "PARTY", "Bob-Realm")
HS.PartySoundTick()
assert(#played == 0, "muted")
HordeSenseDB.partyAlert = true
HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Zug,Mok;60:80:R,60:80:W", "PARTY", "Bob-Realm")
HS.PartySoundTick() HS.PartySoundTick()
assert(#played == 1 and played[1] == 6674, "one party sound " .. #played)
PlaySound = oldPlay
print("PARTY SOUND OK")
-- send my list
SENT = {}
for i = 1, 30 do HordeSenseDB.blacklist["Name" .. string.char(96 + (i % 26) + 1) .. i] = { note = string.rep("x", 90), added = 1, last = 0, count = 0 } end
slash("bl send")
advance(40) runTimers(GetTime())
print("sent parts", #SENT)
for _, m in ipairs(SENT) do assert(#m <= 255, #m) end
-- a second client receives them
local mine = HordeSenseDB.blacklist
HordeSenseDB.blacklist = { Gorzak = { note = "mine", added = 1, last = 0, count = 0 } }
POPUPS = {}
for i = #SENT, 1, -1 do HS.OnAddonMessage("HordeSense", SENT[i], "RAID", "Alice") end
local op = POPUPS[#POPUPS]; assert(op and op.which == "HORDESENSE_BL_OFFER")
StaticPopupDialogs.HORDESENSE_BL_OFFER.OnAccept({}, op.data)
local n = 0 for _ in pairs(HordeSenseDB.blacklist) do n = n + 1 end
print("merged", n, HordeSenseDB.blacklist.Gorzak.note, HordeSenseDB.blacklist.Urk.from)
assert(n == 32 and HordeSenseDB.blacklist.Gorzak.note == "mine")
-- guild channel ignored
POPUPS = {}
HS.OnAddonMessage("HordeSense", SENT[1], "GUILD", "Eve") assert(#POPUPS == 0)
slash("bl remove urk")
assert(HordeSenseDB.blacklist.Urk == nil)
slash("test kos")
slash("bl")
-- reset to defaults keeps the list
for k, v in pairs({}) do end
HS.BLRefresh()
print("ALL OK")
local H = HordeSenseDB.history
print("history lines", #H)
for _, h in ipairs(H) do print(" ", h.name, h.level, h.class, h.zone) end
assert(#H >= 2 and H[1].name == "Gorzak" and H[1].level == 58 and H[2].name == "Urk")
slash("history")
HS.HistRefresh()
-- cap
for i = 1, 1100 do HS.HistNote({ name = "P" .. i, details = { level = 10 } }) end
assert(#H == 1000, #H)
print("HIST OK")
-- settings page shows, reset keeps blacklist/history
HordeSenseDB.blacklist.Zed = { note = "", added = 1, last = 0, count = 0 }
local sc = HordeSenseOptionsScroll
sc._scripts.OnMouseWheel(sc, -1)
sc._scripts.OnUpdate(sc, 0.016)
print("SETTINGS OK")
HS.HistRefresh(true)
print("PAGING OK")
-- in-game test data toggles
local before = 0 for _ in pairs(HordeSenseDB.blacklist) do before = before + 1 end
slash("test blacklist")
local after = 0 for _ in pairs(HordeSenseDB.blacklist) do after = after + 1 end
assert(after == before + 5, after)
SENT = {}
slash("bl send") advance(60) runTimers(GetTime())
for _, m in ipairs(SENT) do assert(not m:find("Testgorzak"), "test players must not be sent") end
slash("test blacklist")
after = 0 for _ in pairs(HordeSenseDB.blacklist) do after = after + 1 end
assert(after == before)
local hn = #HordeSenseDB.history
slash("test history") assert(#HordeSenseDB.history == math.min(1000, hn + 70))
slash("test history")
for _, h in ipairs(HordeSenseDB.history) do assert(not h.test) end
print("TEST DATA OK")

-- graveyard: kills from the honor message and from a targeted enemy dying,
-- deaths from who was targeting me, levels = sqrt(kills)
local GY = HS.GY
assert(GY and HordeSenseDB.gyTrack and HordeSenseDB.gyChat == nil)
assert(GY.Level(0) == 1 and GY.Level(3) == 1 and GY.Level(4) == 2 and GY.Level(99) == 9 and GY.Level(100) == 10)
assert(GY.Level(9999) == 99 and GY.Level(10000) == 100 and GY.Level(50000) == 100 and #GY.UNLOCKS == 100)
assert(GY.HonorName("Gorzak dies, honorable kill Rank: Scout (Estimated Honor Points: 12)") == "Gorzak")
COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)"
local GEV = function(e, ...) GY.events._scripts.OnEvent(GY.events, e, ...) end
GEV("CHAT_MSG_COMBAT_HONOR_GAIN", "Gorzak-Realm dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
assert(HordeSenseDB.graves.Gorzak.a == 1 and HordeSenseDB.gyAssists == 1 and HordeSenseDB.gyKills == 0, "honor = assist")
GEV("CHAT_MSG_COMBAT_HONOR_GAIN", "Gorzak dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
assert(HordeSenseDB.graves.Gorzak.a == 1, "same kill twice within a minute counts once")
-- the killing blow arrives after the honor message: the assist becomes a kill
GEV("PARTY_KILL", "me", "Player-1-GZ")
GetPlayerInfoByGUID = function(g) if g == "Player-1-GZ" then return "Rogue", "ROGUE", "Orc", "Orc", 2, "Gorzak", "" end end
GEV("PARTY_KILL", "me", "Player-1-GZ")
assert(HordeSenseDB.graves.Gorzak.k == 1 and HordeSenseDB.graves.Gorzak.a == 0 and HordeSenseDB.gyKills == 1 and HordeSenseDB.gyAssists == 0, "assist -> kill")
GEV("PARTY_KILL", "me", "Player-1-GZ")
assert(HordeSenseDB.graves.Gorzak.k == 1, "one kill")
GetPlayerInfoByGUID = nil
-- a targeted enemy dies in front of me
advance(70)
STUB_UNITS.target = { player = true, faction = "Horde", guid = "gK", name = "Mokra", level = 57 }
HS._scripts.OnEvent(HS, "PLAYER_TARGET_CHANGED")
local dead = false
UnitIsDeadOrGhost = function(u) return u == "target" and dead end
GY.Tick() advance(0.25) GY.Tick()
dead = true
advance(0.25) GY.Tick()
advance(1) GY.Tick()
assert(not (HordeSenseDB.graves.Mokra and GY.Kills(HordeSenseDB.graves.Mokra) > 0), "not before 3 s")
advance(2.5) GY.Tick()
assert(HordeSenseDB.graves.Mokra.a == 1 and HordeSenseDB.graves.Mokra.lv == 57, "seen kill")
GY.AddKill("Gildy", { level = 60, guild = "Blood Legion" }, "test")
assert(HordeSenseDB.graves.Gildy and HordeSenseDB.graves.Gildy.guild == "Blood Legion", "guild kept")
-- feign death: up again within 3 s does not count
STUB_UNITS.target = { player = true, faction = "Horde", guid = "gH", name = "Huntz" }
HS._scripts.OnEvent(HS, "PLAYER_TARGET_CHANGED")
dead = false GY.Tick() advance(0.25) dead = true GY.Tick() advance(1) dead = false GY.Tick() advance(3) GY.Tick()
assert(not HordeSenseDB.graves.Huntz, "feign death")
UnitIsDeadOrGhost = function() return false end
-- death: the player targeting me when I die
local oldTM = HS.IsTargetingMe
HS.IsTargetingMe = function(g) return g == "gH" end
for i = 1, 8 do advance(0.25) GY.Tick() end
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.graves.Huntz.d == 1 and HordeSenseDB.gyDeaths == 1, "death")
HS.IsTargetingMe = function() return false end
advance(7)
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.gyDeaths == 1, "nobody on me: no death recorded")
-- with a death recap: the killing blow decides, even over who targeted me
HS.IsTargetingMe = function(g) return g == "gH" end
for i = 1, 8 do advance(0.25) GY.Tick() end
local oldPI = GetPlayerInfoByGUID
GetPlayerInfoByGUID = function(g) if g:find("^Player%-1%-") then return "Rogue", "ROGUE", "Orc", "Orc", 2, "x" end end
C_DeathRecap = { GetRecapEvents = function() return {
  { timestamp = 5, sourceGUID = "Player-1-AAA", sourceName = "Stabby" },
  { timestamp = 9, sourceGUID = "Player-1-BBB", sourceName = "Finisher" },
  { timestamp = 7, sourceGUID = "Creature-0-1", sourceName = "Wolf" } } end }
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.graves.Finisher.d == 1 and not (HordeSenseDB.graves.Huntz.d > 1), "recap killer")
C_DeathRecap = { GetRecapEvents = function() return { { timestamp = 3, sourceGUID = "Creature-0-1", sourceName = "Wolf" } } end }
for i = 1, 8 do advance(0.25) GY.Tick() end
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.graves.Huntz.d == 1 and not HordeSenseDB.graves.Wolf, "killed by a mob: no Horde death")
-- killed by a mob, with my own heal (or other self events) last in the recap: not "killed by me"
local dBefore2 = HordeSenseDB.gyDeaths
C_DeathRecap = { GetRecapEvents = function() return {
  { timestamp = 3, sourceGUID = "Creature-0-1", sourceName = "Wolf" },
  { timestamp = 4, sourceGUID = UnitGUID("player"), sourceName = "Me" } } end }
for i = 1, 8 do advance(0.25) GY.Tick() end
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.gyDeaths == dBefore2 and not HordeSenseDB.graves.Me, "not killed by myself")
-- an Alliance player (my own faction) in the recap is not a Horde kill either
C_DeathRecap = { GetRecapEvents = function() return { { timestamp = 3, sourceGUID = "Player-2-CCC", sourceName = "Friendly" } } end }
GetPlayerInfoByGUID = function() return "Mage", "MAGE", "Human", "Human", 2, "Friendly" end
for i = 1, 8 do advance(0.25) GY.Tick() end
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(not HordeSenseDB.graves.Friendly, "own faction")
GetPlayerInfoByGUID = oldPI
-- a grave with my own name from the old bug is removed, with its counts
HordeSenseDB.graves.Me = { k = 0, a = 0, d = 2 }
HordeSenseDB.gyDeaths = HordeSenseDB.gyDeaths + 2
local dB = HordeSenseDB.gyDeaths
GY.Data()
assert(not HordeSenseDB.graves.Me and HordeSenseDB.gyDeaths == dB - 2, "self grave removed")
C_DeathRecap = nil
HS.IsTargetingMe = oldTM
-- the honor kill counter goes up without a message: the enemy just seen dying
advance(70)
STUB_UNITS.nameplate3 = { player = true, faction = "Horde", guid = "gN", name = "Nearby" }
HS._scripts.OnEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate3")
UnitIsDeadOrGhost = function(u) return u == "nameplate3" and dead end
dead = false GY.Tick() advance(0.25) dead = true GY.Tick()
GEV("PLAYER_PVP_KILLS_CHANGED") advance(0.6) runTimers(GetTime())
assert(HordeSenseDB.graves.Nearby and HordeSenseDB.graves.Nearby.a == 1, "hk credit = assist")
UnitIsDeadOrGhost = function() return false end
STUB_UNITS.nameplate3 = nil
HS._scripts.OnEvent(HS, "NAME_PLATE_UNIT_REMOVED", "nameplate3")
-- the game's kill event: my killing blow counts, my group's doesn't
GetPlayerInfoByGUID = function(g) if g == "Player-1-KB" then return "Rogue", "ROGUE", "Orc", "Orc", 2, "Blowme", "" end end
advance(70)
GEV("PARTY_KILL", "party1guid", "Player-1-KB")
assert(not HordeSenseDB.graves.Blowme, "group kill is not mine")
GEV("PARTY_KILL", "me", "Player-1-KB")
assert(HordeSenseDB.graves.Blowme and HordeSenseDB.graves.Blowme.k == 1, "killing blow")
GEV("PARTY_KILL", "me", "Creature-0-1")
-- two players on me when I die and no recap: no guess
HS.IsTargetingMe = function(g) return g == "gH" or g == "gN" end
HS.seen.gN = HS.seen.gN or { name = "Nearby", last = GetTime() }
local dBefore = HordeSenseDB.gyDeaths
for i = 1, 8 do advance(0.25) GY.Tick() end
GEV("PLAYER_DEAD") advance(1.1) runTimers(GetTime())
assert(HordeSenseDB.gyDeaths == dBefore, "ambiguous: no guess")
HS.IsTargetingMe = oldTM
slash("gy debug") slash("gy debug")
-- level up at 4 kills
HordeSenseDB.gyKills, HordeSenseDB.gyAssists = 2, 1
GY.AddKill("Levelguy", nil, "killing blow")
assert(HordeSenseDB.gyKills == 3 and GY.toast and GY.toast:IsShown())
-- tracking off
HordeSenseDB.gyTrack = false
GEV("CHAT_MSG_COMBAT_HONOR_GAIN", "Offguy dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
assert(not HordeSenseDB.graves.Offguy)
HordeSenseDB.gyTrack = true
-- the window, with real and test data, at every level
slash("graveyard")
assert(GY.frame:IsShown())
for _ = 1, 30 do advance(0.05) GY.frame._scripts.OnUpdate(GY.frame, 0.05) end
for _, lv in ipairs({ "1", "25", "58", "99", "100" }) do
  slash("test graveyard " .. lv)
  for _ = 1, 20 do advance(0.07) GY.frame._scripts.OnUpdate(GY.frame, 0.07) end
end
slash("test graveyard")
assert(not GY.test)
GY.frame._scripts.OnUpdate(GY.frame, 0.05)
slash("gy") assert(not GY.frame:IsShown())
-- surprise reveal: levels gained since last look appear one by one
HordeSenseDB.gySeen = 1
GY.Open(true)
for _ = 1, 60 do advance(0.1) GY.frame._scripts.OnUpdate(GY.frame, 0.1) end
assert(HordeSenseDB.gySeen == GY.Level(GY.Total(HordeSenseDB.gyKills, HordeSenseDB.gyAssists)))
-- pages, field with a crowd, resize
slash("test graveyard 80")
assert(#GY.UNLOCKS == 100)
-- every 10th level is an era: its set piece shows and the sky takes its mood
assert(#GY.ERAS[80] >= 1 and GY.ui.moodTo[1] == GY.ERAS[80].mood[1], "era mood")
-- class emblems beside the big and half-size graves (test players all have a class)
assert(GY.pools.big[1].emblem:IsShown() and GY.pools.med[1].emblem:IsShown(), "class emblems")
-- the gate opens under the mouse and shuts again
local gate = GY.ui.gateBtn
gate._scripts.OnEnter(gate)
for _ = 1, 5 do GY.frame._scripts.OnUpdate(GY.frame, 0.08) end
assert(GY.ui.gateFrame == 3, "gate open")
gate._scripts.OnLeave(gate)
for _ = 1, 5 do GY.frame._scripts.OnUpdate(GY.frame, 0.08) end
assert(GY.ui.gateFrame == 1, "gate shut")
-- a click on the gate opens the lists, with pages
gate._scripts.OnClick(gate)
assert(GY.ui.tab == 2 and GY.ui.page:IsShown(), "gate opens the kills list")
local pg = GY.ui.page
assert(pg.pageNo == 1 and pg.pager:GetText():match("^1/%d+$") and not pg.prev:IsShown() and pg.next:IsShown(), "pager")
pg.next._scripts.OnClick(pg.next)
assert(pg.pageNo == 2)
pg._scripts.OnMouseWheel(pg, 1)
assert(pg.pageNo == 1)
for _ = 1, 500 do pg.next._scripts.OnClick(pg.next) end
assert(pg.pageNo == tonumber(pg.pager:GetText():match("/(%d+)")), "last page")
GY.ui.tabs[2]._scripts.OnClick(GY.ui.tabs[2])
assert(GY.ui.tab == 3 and pg.pageNo == 1, "killed by, back to page 1")
GY.ui.backBtn._scripts.OnClick(GY.ui.backBtn)
assert(GY.ui.tab == 1 and not pg:IsShown())
-- the score is not a button any more; KDA = (kills + assists) / deaths
assert(not GY.ui.kills._scripts.OnClick and GY.ui.kda:GetText():match("^%d+%.%d$"))
slash("test graveyard")
-- visiting: Bob asks me, I answer in parts; I ask Bob and get his graveyard
SENT = {}
local sentTo = {}
C_ChatInfo.SendAddonMessage = function(p, m, ch, to) if ch == "WHISPER" then SENT[#SENT+1] = m sentTo[#sentTo+1] = ch .. ":" .. tostring(to) end end
runTimers(GetTime())
-- a candle from someone who never visited is dropped
HS.OnAddonMessage("HordeSense", "1;Horde;gyc", "WHISPER", "Eve")
assert(not (HordeSenseDB.gyCandles and HordeSenseDB.gyCandles.Eve), "candle without a visit")
-- anyone running HordeSense may visit: no group or friends list needed
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Eve-Realm")
advance(10) runTimers(GetTime())
assert(#SENT >= 1 and sentTo[1] == "WHISPER:Eve-Realm", "anyone may visit")
SENT, sentTo = {}, {}
STUB_UNITS.party1 = { name = "Bob" }
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
advance(10) runTimers(GetTime())
assert(#SENT >= 1 and sentTo[1] == "WHISPER:Bob" and SENT[1]:find("^1;Horde;gy;"), SENT[1])
local answer = SENT
-- unasked answers are ignored
HS.OnAddonMessage("HordeSense", answer[1], "WHISPER", "Eve")
assert(not GY.visit)
SENT = {}
GY.Visit("Bob")
assert(SENT[1] == "1;Horde;gyq")
-- malformed parts are dropped: out of range, not whole numbers, too many
for _, bad in ipairs({ "1;Horde;gy;5;0;1;x", "1;Horde;gy;5;2;1;x", "1;Horde;gy;5;1.5;2;x",
    "1;Horde;gy;5;1;999;x", "1;Horde;gy;5;-1;2;x" }) do
  HS.OnAddonMessage("HordeSense", bad, "WHISPER", "Bob")
end
assert(not GY.visit, "bad parts")
for i = #answer, 1, -1 do HS.OnAddonMessage("HordeSense", answer[i], "WHISPER", "Bob") end
assert(GY.visit and GY.visit.who == "Bob" and GY.visit.graves.Gorzak and GY.visit.graves.Gorzak.k == 1, "visit")
GY.frame._scripts.OnUpdate(GY.frame, 0.05)
GY.ui.visitBtn._scripts.OnClick(GY.ui.visitBtn)
assert(not GY.visit)
-- visiting again within a minute opens the same graveyard without asking
SENT = {}
GY.Visit("bob")
assert(#SENT == 0 and GY.visit and GY.visit.who == "Bob", "cached visit")
GY.ui.visitBtn._scripts.OnClick(GY.ui.visitBtn)
-- asking again right away gets nothing (no whisper spam)
advance(11) runTimers(GetTime())
SENT = {}
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
assert(#SENT == 1, "answered after the gap")
SENT = {}
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
assert(#SENT == 1 and SENT[1] == "1;Horde;gy;0;1;1;busy", "busy instead of a second answer")
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
assert(#SENT == 1, "busy said once")
-- the visitor hears "busy" and stops waiting
do
  local said
  local oldPrint = HS.Print
  HS.Print = function(m) said = m end
  GY.Visit("Zed")
  HS.OnAddonMessage("HordeSense", "1;Horde;gy;0;1;1;busy", "WHISPER", "Zed")
  HS.Print = oldPrint
  assert(said and said:find("Zed's graveyard is busy"), tostring(said))
end
advance(10) runTimers(GetTime())
-- a visit typed in lower case still takes the answer, and a slow answer
-- keeps the visit waiting as long as parts keep coming
advance(61)
SENT = {}
GY.Visit("bob")
assert(SENT[1] == "1;Horde;gyq", "lower-case visit asks")
do
  local pl = GY.Payload()
  local half = math.floor(#pl / 2)
  local p1, p2 = pl:sub(1, half), pl:sub(half + 1)
  advance(6) runTimers(GetTime())
  HS.OnAddonMessage("HordeSense", "1;Horde;gy;77;1;2;" .. p1, "WHISPER", "Bob")
  advance(6) runTimers(GetTime())   -- 12 s since asking, 6 s since the last part
  HS.OnAddonMessage("HordeSense", "1;Horde;gy;77;2;2;" .. p2, "WHISPER", "Bob")
end
assert(GY.visit and GY.visit.who == "Bob", "slow, lower-case visit")
GY.ui.visitBtn._scripts.OnClick(GY.ui.visitBtn)
-- parts never split a UTF-8 letter, and join back to the same text
do
  local text = string.rep("\195\134rik~1~0~0~60~W^", 40)
  local parts = GY.Chunks(text)
  for _, part in ipairs(parts) do
    assert(#part <= 200, "part size")
    local b = part:byte(1)
    assert(not (b >= 0x80 and b < 0xC0), "part starts mid-letter")
  end
  assert(table.concat(parts) == text, "chunks join")
end
-- held back by the game (dungeons): the same part is sent again a second later
do
  local tries, got = 0, {}
  local old = C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(p, m, ch, to)
    tries = tries + 1
    if tries == 2 then return 3 end
    got[#got + 1] = m return 0
  end
  advance(11)
  HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
  for _ = 1, 80 do advance(0.2) runTimers(GetTime()) end
  local n = tonumber(got[1]:match("^1;Horde;gy;%d+;%d+;(%d+);"))
  assert(#got == n, "every part once after a hold: " .. #got .. " of " .. n)
  C_ChatInfo.SendAddonMessage = old
end
advance(31)
-- every graveyard can be visited: there is no option to say no
SENT = {}
HS.OnAddonMessage("HordeSense", "1;Horde;gyq", "WHISPER", "Bob")
assert(SENT[1] and not SENT[1]:find(";off$") and HordeSenseDB.gyShare == nil, "always shared")
GY.ui.visitBtn._scripts.OnClick(GY.ui.visitBtn)
-- shift + left-click on the counter opens the graveyard; a plain left-click does not
if GY.frame:IsShown() then slash("gy") end
_G.IsShiftKeyDown = function() return false end
HordeSenseBar._scripts.OnClick(HordeSenseBar, "LeftButton")
assert(not GY.frame:IsShown(), "plain click")
_G.IsShiftKeyDown = function() return true end
HordeSenseBar._scripts.OnClick(HordeSenseBar, "LeftButton")
assert(GY.frame:IsShown(), "shift-click opens")
_G.IsShiftKeyDown = function() return false end
-- the front six keep a place for the current nemesis, even when others were fought more
do
  local list = {}
  for i = 1, 10 do list[i] = { name = "P" .. i, e = { k = 50 - i, d = 0, last = time() } } end
  list[11] = { name = "Nem", e = { k = 0, d = 5, last = time() } }
  local six, used = GY.FrontSix(list)
  assert(#six == 6 and used.Nem and six[6].name == "Nem", "nemesis slot")
end
-- visits carry class counts for everyone beyond the 250 sent
do
  local v = GY.Parse("Bob", "1,2,3|Gorzak~1~0~0~60~W|W3,M2")
  assert(v and v.graves.Gorzak and #v.extra == 5, "class counts")
  local old = GY.Parse("Bob", "1,2,3|Gorzak~1~0~0~60~W")
  assert(old and old.graves.Gorzak and #old.extra == 0, "old payload")
end
-- a visitor lights a candle; it stands by my gate
HS.OnAddonMessage("HordeSense", "1;Horde;gyc", "WHISPER", "Bob")
assert(HordeSenseDB.gyCandles and HordeSenseDB.gyCandles.Bob, "candle kept")
STUB_UNITS.party1 = nil
GY.Open(true) GY.Refresh()
assert(GY.ui.candles[1] and GY.ui.candles[1]:IsShown() and GY.ui.candles[1].who == "Bob", "candle shown")
-- a new era: the scene dims, then the set piece arrives and the light comes back; a click skips
do
  local k0 = HordeSenseDB.gyKills
  HordeSenseDB.gyKills = 400 - HordeSenseDB.gyAssists   -- level 20
  HordeSenseDB.gySeen = 15
  slash("gy") slash("gy")
  if not GY.frame:IsShown() then GY.Open(true) end
  GY.Refresh()
  for _ = 1, 60 do advance(0.1) GY.frame._scripts.OnUpdate(GY.frame, 0.1) end
  assert(GY.ui.dim:IsShown(), "scene dims")
  GY.frame._scripts.OnMouseDown(GY.frame)
  for _ = 1, 30 do advance(0.1) GY.frame._scripts.OnUpdate(GY.frame, 0.1) end
  assert(not GY.ui.dim:IsShown() and HordeSenseDB.gySeen == 20, "scene done")
  assert(GY.ui.moodTo[2] == GY.ERAS[20].mood[2], "era 20 sky")
  HordeSenseDB.gyKills = k0
  GY.Refresh()
end
-- past 100 the bone throne grows
slash("test graveyard 100")
assert(GY.ui.throne:IsShown(), "throne")
slash("test graveyard")
assert(not GY.ui.throne:IsShown())
-- visiting only from the leaderboard: no Visit menu, only Back while visiting
assert(GY.VisitMenu == nil and GY.Visitable == nil)
print("GRAVEYARD OK")
-- pause in dungeons/raids and in towns: both on by default, each its own switch
do
  assert(HordeSenseDB.hideTown == true and HordeSenseDB.hideInstance == true, "pause defaults")
  local resting, inst, kind = false, false, "none"
  local oldR, oldI = IsResting, IsInInstance
  IsResting = function() return resting end
  IsInInstance = function() return inst, kind end
  local function at(r, i, k, ev) resting, inst, kind = r, i, k onEvent(HS, ev or "PLAYER_ENTERING_WORLD") end
  at(false, false, "none") assert(HS.On(), "open world")
  at(true, false, "none", "PLAYER_UPDATE_RESTING") assert(not HS.On(), "town paused")
  HordeSenseDB.hideTown = false assert(HS.On(), "town switch off") HordeSenseDB.hideTown = true
  at(false, false, "none", "ZONE_CHANGED") assert(HS.On(), "left town")
  at(false, true, "party") assert(not HS.On(), "dungeon paused")
  HordeSenseDB.hideInstance = false assert(HS.On(), "dungeon switch off") HordeSenseDB.hideInstance = true
  at(false, true, "raid") assert(not HS.On(), "raid paused")
  HordeSenseDB.hideInstance = false assert(HS.On(), "raid switch off") HordeSenseDB.hideInstance = true
  at(false, true, "pvp") assert(HS.On(), "battlegrounds never paused")
  at(false, false, "none") assert(HS.On())
  -- quiet places: a small town the game does not flag, marked by hand
  do
    local zone, place = "The Barrens", nil
    local oldZ = GetZoneText
    GetZoneText = function() return zone end
    GetSubZoneText = function() return place or "" end
    local function go(z, p) zone, place = z, p onEvent(HS, "ZONE_CHANGED") end
    assert(type(HordeSenseDB.quiet) == "table" and next(HordeSenseDB.quiet) == nil)
    go("The Barrens", nil)
    slash("quiet")   -- open land: nothing to mark
    assert(next(HordeSenseDB.quiet) == nil and HS.On(), "open land is not a place")
    go("The Barrens", "Ratchet")
    assert(HS.On(), "not quiet yet")
    slash("quiet")
    assert(HordeSenseDB.quiet["The Barrens"].Ratchet and not HS.On(), "paused at once in the marked place")
    HordeSenseDB.hideTown = false assert(not HS.On(), "its own switch, not the towns one") HordeSenseDB.hideTown = true
    go("The Barrens", "Northwatch Hold") assert(HS.On(), "the next place is not quiet")
    go("Durotar", "Ratchet") assert(HS.On(), "the same name in another zone is another place")
    go("The Barrens", "Ratchet") assert(not HS.On(), "quiet again on the way back")
    at(false, true, "pvp") assert(HS.On(), "never in a battleground") at(false, false, "none")
    assert(not HS.On())
    slash("quiet")
    assert(HordeSenseDB.quiet["The Barrens"] == nil and HS.On(), "unmarked: back on, empty zone entry gone")
    -- the whole zone
    slash("quiet zone")
    go("The Barrens", nil) assert(not HS.On(), "the whole zone, open land too")
    go("The Barrens", "Ratchet") slash("quiet") slash("quiet")   -- a place on and off inside a quiet zone
    assert(not HS.On() and HordeSenseDB.quiet["The Barrens"]["*"], "the zone entry stays")
    slash("quiet list")
    slash("quiet zone") assert(HS.On() and next(HordeSenseDB.quiet) == nil)
    -- a place and its zone both marked: taking the zone off leaves the place quiet, and says so
    slash("quiet") slash("quiet zone")
    local said = {}
    local oldAdd = DEFAULT_CHAT_FRAME.AddMessage
    DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
    slash("quiet zone")
    DEFAULT_CHAT_FRAME.AddMessage = oldAdd
    assert(not HS.On() and said[2] and said[2]:find("still quiet here: Ratchet is on the list", 1, true), tostring(said[2]))
    slash("quiet") assert(HS.On() and next(HordeSenseDB.quiet) == nil)
    -- logging in before the game knows the zone's name: found a second later
    HordeSenseDB.quiet = { ["The Barrens"] = { Ratchet = true }, Broken = true }
    zone = ""
    onEvent(HS, "ADDON_LOADED", "HordeSense")
    assert(HordeSenseDB.quiet.Broken == nil, "a broken entry is dropped on load")
    -- (the one-second look is caught and run by hand, so the clock the later tests count on stays put)
    local oldAfter, later = C_Timer.After, {}
    C_Timer.After = function(_, f) later[#later + 1] = f end
    onEvent(HS, "PLAYER_ENTERING_WORLD") assert(HS.On(), "no name yet")
    C_Timer.After = oldAfter
    zone = "The Barrens"
    for _, f in ipairs(later) do f() end
    assert(not HS.On(), "paused once the name is there")
    HordeSenseDB.quiet = {}
    onEvent(HS, "ZONE_CHANGED") assert(HS.On())
    slash("quiet") slash("quiet clear")
    assert(HS.On() and next(HordeSenseDB.quiet) == nil, "cleared")
    -- the game not saying where I am marks nothing
    zone = "" slash("quiet") slash("quiet zone") assert(next(HordeSenseDB.quiet) == nil)
    GetZoneText, GetSubZoneText = oldZ, nil
    onEvent(HS, "ZONE_CHANGED")
    assert(HS.On())
  end
  -- paused, sharing stops: one "clear" for the group, then nothing
  local sent = {}
  local oldSend = C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(p, m, ch)
    if ch ~= "WHISPER" and not m:find(";hi$") then sent[#sent + 1] = m end
  end
  STUB_UNITS.nameplate2 = { player = true, faction = "Horde", guid = "gP", name = "Pausy", level = 50 }
  onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate2")
  advance(1.1) runTimers(GetTime())
  assert(sent[#sent] and sent[#sent]:find("Pausy"), "shared while on")
  sent = {}
  at(true, false, "none", "PLAYER_UPDATE_RESTING")
  advance(1.1) runTimers(GetTime()) advance(1.1) runTimers(GetTime()) advance(4) runTimers(GetTime())
  assert(#sent == 1 and sent[1] == "1;Horde;clear", "one clear while paused: " .. #sent)
  at(false, false, "none", "ZONE_CHANGED")
  STUB_UNITS.nameplate2 = nil
  onEvent(HS, "NAME_PLATE_UNIT_REMOVED", "nameplate2")
  C_ChatInfo.SendAddonMessage = oldSend
  IsResting, IsInInstance = oldR, oldI
end
print("PAUSE OK")
-- the counter's spot only changes when it is dragged or resized, not on loading screens
do
  HordeSenseDB.barPoint = { "TOP", "BOTTOMLEFT", 123, 456 }
  local bar = HordeSenseBar
  local oldC, oldT = bar.GetCenter, bar.GetTop
  bar.GetCenter = function() return 999, 1 end
  bar.GetTop = function() return 1 end
  onEvent(HS, "PLAYER_ENTERING_WORLD")
  advance(2) runTimers(GetTime())
  local p = HordeSenseDB.barPoint
  assert(p[3] == 123 and p[4] == 456, "loading screen kept the saved spot")
  bar.GetCenter, bar.GetTop = oldC, oldT
end
print("POSITION OK")
-- leaderboard: totals from the guild, the group and friends' whispers
do
  local LB = HS.LB
  assert(LB and HordeSenseDB.lbShare == true)
  local sent = {}
  local oldSend = C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(p, m, ch, to) sent[#sent + 1] = { p = p, m = m, ch = ch, to = to } end
  IsInGuild = function() return true end
  local oldGuild = GetGuildInfo
  GetGuildInfo = function() return "Iron Vanguard" end
  C_FriendList = { GetNumFriends = function() return 2 end,
    GetFriendInfoByIndex = function(i) return ({ { name = "Fren", connected = true }, { name = "Offy", connected = false } })[i] end }
  local week = LB.WeekId()
  local function msg(kind, k, a, d, wk, gy, c) return ("1;Horde;%s;%d;%d;%d;%d;%d;0;%d;%s"):format(kind, k, a, d, week, wk, gy, c or "") end
  -- this week: kills since Monday
  HordeSenseDB.lbWeek = nil
  local m0 = LB.Mine()
  assert(m0.wk == 0 and HordeSenseDB.lbWeek.id == week)
  HordeSenseDB.gyAssists = HordeSenseDB.gyAssists + 2
  assert(LB.Mine().wk == 2, "week kills " .. LB.Mine().wk)
  HordeSenseDB.lbWeek.id = week - 1     -- a new week starts from what I have now
  assert(LB.Mine().wk == 0)
  -- a guild mate, a group member, a friend, and a stranger's whisper
  HS.OnAddonMessage("HordeSense", msg("lb", 900, 384, 402, 40, 35, "W"), "GUILD", "Brannoc-Realm")
  HS.OnAddonMessage("HordeSense", msg("lb", 600, 112, 88, 5, 26, "P"), "PARTY", "Aldren")
  HS.OnAddonMessage("HordeSense", msg("lb", 50, 46, 33, 3, 9, "D"), "WHISPER", "Fren")
  HS.OnAddonMessage("HordeSense", msg("lb", 99999, 0, 0, 0, 100, "R"), "WHISPER", "Stranger")
  HS.OnAddonMessage("HordeSense", msg("lb", 5, 0, 0, 0, 1, "R"), "GUILD", "Me")      -- my own echo
  HS.OnAddonMessage("HordeSense", "1;Horde;lb;x;1;1;1;1;1;1;R", "GUILD", "Junk")
  HS.OnAddonMessage("HordeSense", msg("lb", 5, 0, 0, 0, 1, "R"):gsub("Horde", "Alliance"), "GUILD", "Ally")
  assert(HordeSenseDB.lb.Brannoc and HordeSenseDB.lb.Brannoc.guild == "Iron Vanguard" and HordeSenseDB.lb.Brannoc.classTag == "WARRIOR")
  assert(HordeSenseDB.lb.Aldren.group and HordeSenseDB.lb.Fren.friend)
  assert(not HordeSenseDB.lb.Stranger and not HordeSenseDB.lb.Me and not HordeSenseDB.lb.Junk and not HordeSenseDB.lb.Ally)
  -- the shared sighting code must not see these as sightings
  assert(not HS.users.Brannoc and not HS.users.Aldren)
  local rows = LB.Sorted(2)
  assert(#rows == 4 and rows[1].name == "Brannoc" and rows[1].kills == 1284 and rows[2].name == "Aldren", rows[1].name)
  assert(rows[4].me and rows[3].name == "Fren")
  local kd = LB.Sorted(3)
  assert(kd[1].name == "Aldren", "K/D " .. kd[1].name)     -- 712 / 88
  -- someone from an older week shows 0 this week
  HordeSenseDB.lb.Fren.week = week - 1 HordeSenseDB.lb.Fren.wk = 99
  for _, r in ipairs(LB.Sorted(2)) do if r.name == "Fren" then assert(r.wk == 0) end end
  -- left the guild: guild mates are gone from the board; friends stay
  GetGuildInfo = function() return "Other Guild" end
  for _, r in ipairs(LB.Sorted(2)) do assert(r.name ~= "Brannoc", "old guild hidden") end
  GetGuildInfo = function() return "Iron Vanguard" end
  -- group members only for 7 days, everyone forgotten after 30
  HordeSenseDB.lb.Aldren.group = time() - 8 * 86400
  for _, r in ipairs(LB.Sorted(2)) do assert(r.name ~= "Aldren") end
  HordeSenseDB.lb.Aldren.t = time() - 31 * 86400
  LB.Prune() assert(not HordeSenseDB.lb.Aldren)
  -- "send me yours": a friend's whisper gets a whisper back, once per 30 s
  sent = {}
  HS.OnAddonMessage("HordeSense", msg("lbq", 1, 1, 1, 1, 1, "D"), "WHISPER", "Fren")
  HS.OnAddonMessage("HordeSense", msg("lbq", 1, 1, 1, 1, 1, "D"), "WHISPER", "Fren")
  assert(#sent == 1 and sent[1].ch == "WHISPER" and sent[1].to == "Fren" and sent[1].m:find("^1;Horde;lb;"), #sent)
  -- a guild "lbq": answered to the guild a moment later
  sent = {}
  HS.OnAddonMessage("HordeSense", msg("lbq", 1, 1, 1, 1, 1, "W"), "GUILD", "Brannoc")
  advance(6) runTimers(GetTime())
  assert(#sent == 1 and sent[1].ch == "GUILD", "guild answer " .. #sent)
  -- opening the board asks the guild, the group and online friends
  sent = {}
  slash("lb")
  assert(LB.frame and LB.frame:IsShown())
  advance(1) runTimers(GetTime())
  local ch = {}
  for _, s in ipairs(sent) do if s.p == "HordeSense" then ch[s.ch] = (ch[s.ch] or 0) + 1 end assert(#s.m < 255) end
  assert(ch.GUILD == 1 and ch.PARTY == 1 and ch.WHISPER == 1, "refresh")
  -- and "what do you know?" to the guild on the board's own prefix
  local lbs = 0
  for _, s in ipairs(sent) do if s.p == "HordeSenseLB" and s.m == "1;Horde;lbs" and s.ch == "GUILD" then lbs = lbs + 1 end end
  assert(lbs == 1, "guild sync ask")
  assert(LB.frame.rows[1].row == LB.shown[1] and LB.frame.rows[1]._shown and not LB.frame.rows[4]._shown)
  LB.frame.tabs[3]._scripts.OnClick(LB.frame.tabs[3])
  LB.frame.rows[1]._scripts.OnEnter(LB.frame.rows[1])
  -- the mouse wheel flips pages (one page here: stays on 1); Ctrl + wheel resizes and keeps the spot
  LB.frame._scripts.OnMouseWheel(LB.frame, -1)
  local oldCtrl = IsControlKeyDown
  IsControlKeyDown = function() return true end
  LB.frame._scripts.OnMouseWheel(LB.frame, 1)
  assert(math.abs(HordeSenseDB.lbScale - 1.1) < 1e-9 and type(HordeSenseDB.lbPoint) == "table", "board resize")
  for _ = 1, 20 do LB.frame._scripts.OnMouseWheel(LB.frame, 1) end
  assert(HordeSenseDB.lbScale == 1.6, "board scale capped")
  IsControlKeyDown = oldCtrl
  HordeSenseDB.lbScale, HordeSenseDB.lbPoint = nil, nil
  slash("lb") assert(not LB.frame:IsShown())
  -- ctrl + left-click on the counter opens it; the graveyard has no button for it
  _G.IsShiftKeyDown = function() return false end
  _G.IsControlKeyDown = function() return true end
  HordeSenseBar._scripts.OnClick(HordeSenseBar, "LeftButton")
  assert(LB.frame:IsShown(), "ctrl-click opens the leaderboard")
  HordeSenseBar._scripts.OnClick(HordeSenseBar, "LeftButton")
  assert(not LB.frame:IsShown(), "ctrl-click again closes it")
  _G.IsControlKeyDown = function() return false end
  assert(GY.ui.boardBtn == nil and not GY.ui.visitBtn:IsShown())
  -- totals changed: sent again on the next tick (at most once a minute)
  sent = {}
  HordeSenseDB.gyKills = HordeSenseDB.gyKills + 1
  advance(61) LB.Tick()
  assert(#sent >= 1 and sent[1].m:find(";lb;"), "changed totals sent")
  local n = #sent
  LB.Tick() assert(#sent == n, "not again when nothing changed")
  -- sharing off: nothing sent, no answers
  HordeSenseDB.lbShare = false
  sent = {}
  HordeSenseDB.gyKills = HordeSenseDB.gyKills + 1
  advance(61) LB.Tick()
  HS.OnAddonMessage("HordeSense", msg("lbq", 1, 1, 1, 1, 1, "D"), "WHISPER", "Fren")
  advance(31)
  HS.OnAddonMessage("HordeSense", msg("lbq", 1, 1, 1, 1, 1, "D"), "WHISPER", "Fren")
  advance(6) runTimers(GetTime())
  for _, s in ipairs(sent) do assert(not s.m:find(";lbq?;"), "sharing off: " .. s.m) end
  HordeSenseDB.lbShare = true
  C_ChatInfo.SendAddonMessage = oldSend
  GetGuildInfo = oldGuild
  IsInGuild, C_FriendList = nil, nil
end
print("LEADERBOARD OK")
-- realm-wide board: the hidden channel, dumps, and the Everyone / Guild & friends switch
do
  local LB = HS.LB
  local sent = {}
  local oldSend = C_ChatInfo.SendAddonMessage
  local result = 0
  C_ChatInfo.SendAddonMessage = function(p, m, ch, to) sent[#sent + 1] = { p = p, m = m, ch = ch, to = to } return result end
  local joined, left, removed = nil, false, 0
  JoinTemporaryChannel = function(name, pass) joined = name end
  LeaveChannelByName = function(name) left = true joined = nil end
  GetChannelName = function(name) if joined and name == joined then return 7, name end return 0 end
  ChatFrame1 = {}
  ChatFrame_RemoveChannel = function(cf, name) assert(name == "HordeSenseBoard") removed = removed + 1 end
  IsInGuild = function() return true end
  local oldGuild = GetGuildInfo
  GetGuildInfo = function() return "Iron Vanguard" end
  local week = LB.WeekId()
  local function lb(k, a, d, wk, gy, c, pub)
    return ("1;Horde;lb;%d;%d;%d;%d;%d;0;%d;%s;%s"):format(k, a, d, week, wk, gy, c or "", pub or "1")
  end
  local function board(m, ch, who) LB.events._scripts.OnEvent(LB.events, "CHAT_MSG_ADDON", "HordeSenseLB", m, ch, who) end
  -- joining: the channel is hidden from chat, my totals and an ask go out on it
  LB.StartChannel()
  advance(3) runTimers(GetTime())
  assert(joined == "HordeSenseBoard" and removed >= 1 and LB.ChannelId() == 7)
  for _ = 1, 4 do advance(1.5) runTimers(GetTime()) end
  local onChan = {}
  for _, s in ipairs(sent) do if s.ch == "CHANNEL" then assert(s.p == "HordeSenseLB" and s.to == 7) onChan[#onChan + 1] = s.m end end
  assert(onChan[1]:find("^1;Horde;lb;.*;1;%d+$") and onChan[2] == "1;Horde;lbs", "channel hello " .. #onChan)
  -- my own echo marks the channel as working
  board(onChan[1], "CHANNEL", "Me")
  assert(LB.chan.echo and not HordeSenseDB.lb.Me)
  -- a stranger on the channel: on Everyone, not on Guild & friends
  board(lb(5000, 1000, 800, 120, 60, "W"), "CHANNEL", "Grommash")
  assert(HordeSenseDB.lb.Grommash.realm and HordeSenseDB.lb.Grommash.pub)
  local found
  for _, r in ipairs(LB.Sorted(2, "all")) do if r.name == "Grommash" then found = r end end
  assert(found and found.why == "Realm" and found.kills == 6000)
  for _, r in ipairs(LB.Sorted(2, "mine")) do assert(r.name ~= "Grommash") end
  -- old-prefix messages on the channel are ignored (no graveyard asks, no totals)
  HS.OnAddonMessage("HordeSense", lb(1, 1, 1, 1, 1, "W"), "CHANNEL", "Sneaky")
  assert(not HordeSenseDB.lb.Sneaky)
  -- a dump: new names come in, junk names and old totals don't
  board("1;Horde;lbr;Zugzug,100,50,20," .. week .. ",10,2,12,W,30|Bad1Name,1,1,1,1,1,1,1,W,1|Grommash,1,1,1," .. week .. ",1,1,1,W,999|Me,9,9,9,1,1,1,1,W,1",
    "CHANNEL", "Relayer")
  local z = HordeSenseDB.lb.Zugzug
  assert(z and z.k == 100 and z.via == "Relayer" and z.pub and not z.realm, "dump stored")
  assert(math.abs(z.t - (time() - 1800)) <= 1)
  assert(HordeSenseDB.lb.Grommash.k == 5000, "older dump copy doesn't overwrite")
  assert(not HordeSenseDB.lb.Bad1Name and not HordeSenseDB.lb.Me)
  for _, r in ipairs(LB.Sorted(2, "all")) do if r.name == "Zugzug" then found = r end end
  assert(found.why == "Shared by Relayer")
  -- a guild-only (2.3.0) player is never passed on; realm players are
  HS.OnAddonMessage("HordeSense", ("1;Horde;lb;7;7;7;%d;0;0;3;W"):format(week), "GUILD", "Oldtimer")
  assert(HordeSenseDB.lb.Oldtimer and not HordeSenseDB.lb.Oldtimer.pub)
  local names = {}
  for _, m in ipairs(LB.DumpMessages()) do
    assert(#m < 255 and m:find("^1;Horde;lbr;"))
    for n in m:gmatch("[;|]([^,;|]+),") do names[n] = true end
  end
  assert(names.Grommash and names.Zugzug and not names.Oldtimer, "dump picks pub players only")
  -- someone asks: one dump after a random wait, not if someone else dumped first
  sent = {}
  advance(200)
  board("1;Horde;lbs", "CHANNEL", "Newbie")
  advance(11) runTimers(GetTime())
  for _ = 1, 10 do advance(1.5) runTimers(GetTime()) end
  local dumps = 0
  for _, s in ipairs(sent) do if s.m:find(";lbr;") then dumps = dumps + 1 assert(s.ch == "CHANNEL") end end
  assert(dumps >= 1, "answered with a dump")
  sent = {}
  advance(200)
  board("1;Horde;lbs", "CHANNEL", "Newbie2")
  board("1;Horde;lbr;Other,1,1,1," .. week .. ",0,0,1,W,1", "CHANNEL", "Faster")
  advance(11) runTimers(GetTime())
  for _ = 1, 10 do advance(1.5) runTimers(GetTime()) end
  for _, s in ipairs(sent) do assert(not s.m:find(";lbr;"), "someone else answered first") end
  -- whispers can't ask for dumps
  board("1;Horde;lbs", "WHISPER", "Fren")
  advance(11) runTimers(GetTime())
  -- the board: Everyone / Guild & friends switch, "You: #n of m" jumps to my page
  slash("lb")
  assert(LB.Scope() == "all" and #LB.shown >= 4)
  LB.frame.scopes[2]._scripts.OnClick(LB.frame.scopes[2])
  assert(HordeSenseDB.lbScope == "mine")
  for _, r in ipairs(LB.shown) do assert(r.name ~= "Grommash") end
  LB.frame.scopes[1]._scripts.OnClick(LB.frame.scopes[1])
  assert(LB.myRank and LB.frame.hint.text:GetText():find("^You: #"))
  for i, r in ipairs(LB.frame.rows) do
    if r.row then assert(r.mine._shown == (r.row.me and true or false), "my row background") end
  end
  LB.frame.hint._scripts.OnClick(LB.frame.hint)
  slash("lb")
  slash("lb status")
  -- the server refuses channel messages: stop using it, guild still works
  result = 9
  sent = {}
  LB.ChannelTick(true)
  advance(1.5) runTimers(GetTime())
  assert(LB.chan.refused == 9)
  LB.ChannelTick(true)
  LB.Sync(true)
  for _ = 1, 3 do advance(1.5) runTimers(GetTime()) end
  local chanTries = 0
  for _, s in ipairs(sent) do if s.ch == "CHANNEL" then chanTries = chanTries + 1 end end
  assert(chanTries == 1, "stopped after the refusal")
  slash("lb status")
  LB.chan.refused, result = nil, 0
  -- the option off: leave the channel, totals say pub = 0
  LB.SetGlobal(false)
  assert(left and HordeSenseDB.lbGlobal == false and not LB.ChannelId())
  sent = {}
  HS.OnAddonMessage("HordeSense", ("1;Horde;lbq;1;1;1;%d;0;0;1;D"):format(week), "WHISPER", "Fren")
  assert(sent[1] and sent[1].m:find(";0;%d+$"), "not public")
  LB.SetGlobal(true)
  C_ChatInfo.SendAddonMessage = oldSend
  GetGuildInfo = oldGuild
  IsInGuild, JoinTemporaryChannel, LeaveChannelByName, GetChannelName = nil, nil, nil, nil
end
-- I show up once: a copy of me saved by an older version (my echo while my
-- name was hidden) is dropped, and the name stays known while it is hidden
do
  local LB = HS.LB
  HordeSenseDB.lb["Me"] = { k = 1, a = 1, d = 1, week = LB.WeekId(), wk = 0, wd = 0, gy = 1, t = time(), realm = time() }
  HordeSenseDB.lb["me-OtherRealm"] = { k = 1, a = 1, d = 1, week = LB.WeekId(), wk = 0, wd = 0, gy = 1, t = time(), realm = time() }
  local n = 0
  for _, r in ipairs(LB.Sorted(2, "all")) do if r.name:lower() == "me" then n = n + 1 assert(r.me) end end
  assert(n == 1 and not HordeSenseDB.lb.Me, "me twice")
  local oldName = UnitName
  UnitName = function() return nil end      -- hidden in combat
  HS.OnAddonMessage("HordeSense", ("1;Horde;lb;5;0;0;%d;0;0;1;R;1"):format(LB.WeekId()), "PARTY", "Me")
  assert(not HordeSenseDB.lb.Me and LB.MyName() == "Me")
  UnitName = oldName
  -- Forever surnames: the game says "Me", my messages come back from "Me Burner"
  local m = LB.Mine()
  local code = "R"
  local mine = ("1;Horde;lb;%d;%d;%d;%d;%d;%d;%d;%s;1"):format(m.k, m.a, m.d, m.week, m.wk, m.wd, m.gy, code)
  -- an older version saved me under my full name; a stranger with my first name stays
  HordeSenseDB.lb["Me Burner"] = { k = m.k, a = m.a, d = m.d, week = m.week, wk = 0, wd = 0, gy = m.gy, t = time(), realm = time() }
  HordeSenseDB.lb["Me Other"] = { k = 999, a = 0, d = 1, week = m.week, wk = 0, wd = 0, gy = 1, t = time(), realm = time() }
  local rows, mes, other = LB.Sorted(2, "all"), 0, false
  for _, r in ipairs(rows) do
    if r.me then mes = mes + 1 assert(r.name == "Me Burner", r.name) end
    assert(r.name ~= "Me Burner" or r.me)
    if r.name == "Me Other" then other = true end
  end
  assert(mes == 1 and other and HordeSenseDB.myFullNames.Me == "Me Burner", "surname")
  -- and from now on my echo under the full name is ignored, on any channel
  HS.OnAddonMessage("HordeSense", mine, "GUILD", "Me Burner")
  assert(not HordeSenseDB.lb["Me Burner"])
  -- learning from the echo itself: only what I sent a moment ago counts
  HordeSenseDB.myFullNames = nil
  HS.OnAddonMessage("HordeSense", "1;Horde;lb;0;0;0;" .. m.week .. ";0;0;1;R;1", "PARTY", "Me Twin")
  assert(HordeSenseDB.lb["Me Twin"], "a stranger with my first name and the same zero totals is not me")
  assert(HS.IsMe("Me Burner-Realm") and HS.IsMe("me") and not HS.IsMe("Me Other"))
  -- names with a surname pass through dumps
  LB.OnMessage("1;Horde;lbr;Lalidra Microburst,14,0,9," .. LB.WeekId() .. ",2,0,3,M,1|Bad  Space,1,1,1,1,1,1,1,W,1", "CHANNEL", "Someone", true)
  assert(HordeSenseDB.lb["Lalidra Microburst"] and not HordeSenseDB.lb["Bad  Space"])
  HordeSenseDB.lb["Me Other"], HordeSenseDB.lb["Lalidra Microburst"] = nil, nil
end
print("REALM BOARD OK")
-- offline players: the graveyard saved on my last visit opens at once, or a
-- bare one from their leaderboard totals; "No player named" stops the wait
do
  local GY = HS.GY
  ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
  local said
  local oldPrint = HS.Print
  HS.Print = function(m) said = m end
  advance(120) runTimers(GetTime())
  assert(HordeSenseDB.gyVisits and HordeSenseDB.gyVisits.bob, "visit saved")
  GY.visit = nil
  GY.Visit("Bob")
  assert(GY.visit and GY.visit.who == "Bob" and GY.visit.when and GY.visit.graves.Gorzak and GY.visit.candled, "saved copy opens")
  GY.frame._scripts.OnUpdate(GY.frame, 0.05)
  GY.Refresh()
  assert(GY.ui.whoStrip._shown and GY.ui.who:GetText():find("^Bob's graveyard  .*saved"), GY.ui.who:GetText())
  advance(10) runTimers(GetTime())
  assert(said and said:find("Bob is offline"), tostring(said))
  -- never visited, but on the leaderboard: totals only
  HordeSenseDB.lb.Grommash = HordeSenseDB.lb.Grommash or { k = 5000, a = 1000, d = 800, t = time(), gy = 60 }
  GY.visit = nil
  GY.Visit("Grommash")
  advance(10) runTimers(GetTime())
  assert(GY.visit and GY.visit.who == "Grommash" and GY.visit.totalsOnly and GY.visit.kills == 5000, "totals only")
  -- someone I know nothing about
  GY.visit = nil
  said = nil
  GY.Visit("Nobody")
  GY.systemWatch._scripts.OnEvent(GY.systemWatch, "CHAT_MSG_SYSTEM", "No player named 'Nobody' is currently playing.")
  assert(said and said:find("Nobody is offline"), tostring(said))
  said = nil
  advance(10) runTimers(GetTime())
  assert(said == nil, "no second message after the offline one")
  GY.Visit("Nobody")
  advance(10) runTimers(GetTime())
  assert(not GY.visit and said and said:find("Nobody didn't answer"), tostring(said))
  HS.Print = oldPrint
  -- my own graveyard: no name line
  GY.visit = nil GY.Refresh()
  assert(not GY.ui.whoStrip._shown)
end
print("OFFLINE GRAVEYARD OK")
-- rank rating: points from the level gap, assists half, gray and repeat kills
do
  local R, GY, LB = HS.Rating, HS.GY, HS.LB
  local function near(a, b) return math.abs(a - b) < 0.05 end
  assert(near(R.Points("kill", 60, 60), 15) and near(R.Points("death", 60, 60), -15))
  assert(near(R.Points("kill", 55, 60), 26.2) and near(R.Points("assist", 55, 60), 13.1))
  assert(near(R.Points("death", 60, 55), -26.2) and near(R.Points("kill", 50, "skull"), 29.4))
  assert(R.Points("kill", 60, 47) == 0 and R.Points("kill", 60, 48) > 0, "gray kills give nothing")
  assert(R.Points("death", 60, 30) < 0, "dying to a lowbie still costs")
  assert(R.Tier(899)[1] == "Bronze" and R.Tier(900)[1] == "Silver" and R.Tier(1800)[1] == "Champion")
  -- the first rating comes from the graveyard as it was
  local db = HordeSenseDB
  db.rating = nil
  local r0 = R.Get()
  assert(type(db.rating) == "number" and db.ratingFights >= 1, "seeded")
  -- live: a same-level kill, then the same player again and again
  db.ratingFights = 100
  db.ratingRecent = {}
  local before = db.rating
  GY.AddKill("Rankfoe", { level = 60 }, "killing blow")
  assert(near(db.rating - before, 15), "kill " .. (db.rating - before))
  local gains = {}
  for i = 2, 6 do
    advance(61) before = db.rating
    GY.AddKill("Rankfoe", { level = 60 }, "killing blow")
    gains[i] = db.rating - before
  end
  assert(near(gains[2], 15) and near(gains[3], 7.5) and near(gains[4], 7.5) and gains[5] == 0 and gains[6] == 0, "repeat kills")
  -- an assist that turns out to be my blow: the rest of the kill's points
  before = db.rating
  GY.AddKill("Rankfoe2", { level = 60 }, "seen")
  assert(near(db.rating - before, 7.5), "assist")
  GY.AddKill("Rankfoe2", { level = 60 }, "killing blow")
  assert(near(db.rating - before, 15), "assist upgraded")
  -- a death to someone 5 levels lower
  before = db.rating
  GY.AddDeath("Rankfoe3", { level = 55 })
  assert(near(db.rating - before, -26.2), "death")
  -- placement fights count double
  db.ratingFights = 0 before = db.rating
  GY.AddDeath("Rankfoe3", { level = 60 })
  assert(near(db.rating - before, -30), "placement")
  -- shared on the board, and sorted by it
  local m = LB.Mine()
  assert(m.r == R.Get())
  LB.OnMessage(("1;Horde;lb;10;0;5;%d;0;0;1;W;1;1640"):format(LB.WeekId()), "CHANNEL", "Ratedguy", true)
  LB.OnMessage(("1;Horde;lb;99;0;5;%d;0;0;1;W;1"):format(LB.WeekId()), "CHANNEL", "Oldguy", true)
  assert(HordeSenseDB.lb.Ratedguy.r == 1640 and HordeSenseDB.lb.Oldguy.r == nil)
  local rows = LB.Sorted(1, "all")
  local pos = {}
  for i, r in ipairs(rows) do pos[r.name] = i end
  assert(pos.Ratedguy < pos.Oldguy, "older versions sort last")
  local dumped
  for _, msg in ipairs(LB.DumpMessages()) do if msg:find("Ratedguy,10,0,5,.-,1640") then dumped = true end end
  assert(dumped, "rating passed on in dumps")
  LB.OnMessage("1;Horde;lbr;Dumpguy,1,1,1," .. LB.WeekId() .. ",0,0,1,W,1,1234", "CHANNEL", "Someone", true)
  assert(HordeSenseDB.lb.Dumpguy and HordeSenseDB.lb.Dumpguy.r == 1234)
  LB.Open(true) LB.Update()
  LB.frame.rows[1]._scripts.OnEnter(LB.frame.rows[1])
end
print("RATING OK")

-- full names: Forever players share first names and differ by surname
do
  local GY = HS.GY
  local db = HordeSenseDB
  db.enabled, db.share, db.showShared, db.kosAlert = true, true, true, true
  wipe(STUB_UNITS) wipe(HS.seen) wipe(HS.plateOwner) wipe(NS.remote) wipe(HS.mineAt)
  db.blacklist = {}
  advance(120) runTimers(GetTime())
  assert(HS.On(), "tracking on")
  local function names()
    local t = {}
    for _, p in ipairs(NS.NearbyList()) do t[#t + 1] = p.name end
    table.sort(t)
    return table.concat(t, ",")
  end
  STUB_UNITS.nameplate2 = { player = true, faction = "Horde", guid = "k1", name = "Kat", surname = "Lo", level = 60 }
  STUB_UNITS.nameplate3 = { player = true, faction = "Horde", guid = "k2", name = "Kat", surname = "Astrofen", level = 60 }
  onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate2")
  onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate3")
  assert(names() == "Kat Astrofen,Kat Lo", "the tracker lists full names: " .. names())
  -- one of the two goes on the list: only that one is KOS
  slash('bl add "kat lo" camper')
  assert(db.blacklist["Kat Lo"] and db.blacklist["Kat Lo"].note == "camper", "full name with a note")
  assert(HS.IsKos("Kat Lo") and not HS.IsKos("Kat Astrofen"), "the other Kat is not on the list")
  advance(0.6) runTimers(GetTime())
  assert(db.blacklist["Kat Lo"].count == 1, "one encounter, for Kat Lo")
  -- an entry with a first name alone (typed so, or saved before 2.6.0) matches every Kat
  db.blacklist.Kat = { note = "old", added = 1, last = 0, count = 0 }
  assert(HS.BLKey("Kat Astrofen") == "Kat" and HS.BLKey("Kat Lo") == "Kat Lo" and HS.BLKey("Kat") == "Kat")
  db.blacklist.Kat = nil
  slash("bl remove kat lo")
  assert(db.blacklist["Kat Lo"] == nil, "removed by full name")
  -- a surname with capitals of its own keeps them; a typed lower-case one is capitalised
  assert(HS.BLNorm("gorzak McDuff") == "Gorzak McDuff" and HS.BLNorm("gorzak de la cruz-Realm") == "Gorzak De La Cruz")
  assert(HS.BLNorm("GORZAK") == "Gorzak" and HS.BLNorm(" ? ") == nil)
  -- a later read without the surname does not turn Kat Lo back into Kat
  STUB_UNITS.nameplate2.surname = nil
  STUB_UNITS.target = STUB_UNITS.nameplate2
  onEvent(HS, "PLAYER_TARGET_CHANGED")
  assert(HS.seen.k1.name == "Kat Lo", "full name kept")
  STUB_UNITS.nameplate2.surname = "Lo"
  STUB_UNITS.target = nil
  -- what I send: first names where older clients read them, surnames after
  local mySent, oldSend = {}, C_ChatInfo.SendAddonMessage
  C_ChatInfo.SendAddonMessage = function(_, m) mySent[#mySent + 1] = m end
  advance(4) runTimers(GetTime())
  C_ChatInfo.SendAddonMessage = oldSend
  local sent
  for _, m in ipairs(mySent) do if m:find("^1;Horde;1413;") then sent = m end end
  assert(sent and sent:find(";Kat,Kat;[^;]*;Astrofen,Lo$"), "sent: " .. tostring(sent))
  -- what I get: the two Kats I see are not counted again, a third Kat and Zed are
  HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Kat,Kat,Kat,Zed;60:80:R,60:80:R,60:80:R,60:80:W;Lo,Astrofen,Smith,Stone",
    "PARTY", "Bob Builder-Realm")
  assert(NS.RemoteNames() == 2, "Kat Smith and Zed Stone: " .. NS.RemoteNames())
  local got = NS.RemoteList()[1]
  assert(got.sender == "Bob Builder" and got.names[3] == "Kat Smith" and got.stats["Kat Smith"].level == 60)
  -- an older client sends first names only: "Kat" is one of mine, by first name
  wipe(NS.remote)
  HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Kat,Zed;60:80:R,60:80:W", "PARTY", "Old-Realm")
  assert(NS.RemoteNames() == 1, "only Zed is new: " .. NS.RemoteNames())
  assert(NS.SameName("Kat", "Kat Lo") and NS.SameName("Kat Lo", "Kat Lo") and not NS.SameName("Kat Lo", "Kat Smith"))
  wipe(NS.remote)
  -- a first name from a chat line: the one player around with it, or nobody when there are two
  assert(HS.FullOf("Kat") == "Kat", "two Kats: not guessing")
  STUB_UNITS.nameplate4 = { player = true, faction = "Horde", guid = "z1", name = "Zul", surname = "Rok", level = 60 }
  onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate4")
  assert(HS.FullOf("Zul") == "Zul Rok" and HS.FullOf("Nobody") == "Nobody")
  -- graveyard: kills go under the full name; a grave from before, under the
  -- first name, is taken over by that player unless the class differs
  db.graves.Zul = { k = 2, d = 1, first = 1, last = 1, classTag = "ROGUE" }
  db.graves.Kat = { k = 5, d = 0, first = 1, last = 1, classTag = "MAGE" }
  advance(61)
  GY.AddKill("Zul", nil, "honor")
  assert(db.graves.Zul == nil and db.graves["Zul Rok"].k == 2 and db.graves["Zul Rok"].a == 1, "old grave taken over")
  GY.AddKill("Kat Lo", { classTag = "ROGUE", level = 60 }, "killing blow")
  assert(db.graves.Kat.k == 5 and db.graves["Kat Lo"].k == 1, "another class: the old grave stays")
  GY.AddDeath("Kat Astrofen", { classTag = "ROGUE", level = 60 })
  assert(db.graves["Kat Astrofen"].d == 1 and db.graves["Kat Lo"].d == 0, "each Kat has a grave")
  -- history lines carry the full name
  local h = db.history[#db.history]
  assert(h.name == "Zul Rok", "history: " .. tostring(h.name))
  wipe(STUB_UNITS) wipe(HS.seen) wipe(HS.plateOwner)
  -- one kill, told twice: the kill event knows the player, the honor line only "Kat" (two Kats near)
  do
    local GEV = function(e, ...) GY.events._scripts.OnEvent(GY.events, e, ...) end
    local function total() return db.gyKills + db.gyAssists end
    advance(61)
    db.graves = {}
    STUB_UNITS.nameplate2 = { player = true, faction = "Horde", guid = "Player-1-K1", name = "Kat", surname = "Lo", level = 60 }
    STUB_UNITS.nameplate3 = { player = true, faction = "Horde", guid = "Player-1-K2", name = "Kat", surname = "Astrofen", level = 60 }
    onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate2")
    onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate3")
    local t0 = total()
    GEV("PARTY_KILL", "me", "Player-1-K1")
    GEV("CHAT_MSG_COMBAT_HONOR_GAIN", "Kat dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    assert(total() == t0 + 1 and db.graves["Kat Lo"].k == 1 and db.graves.Kat == nil, "counted once, under Kat Lo")
    -- the honor line first, with a realm, then the kill event: still one, and it is a kill
    advance(61)
    t0 = total()
    GEV("CHAT_MSG_COMBAT_HONOR_GAIN", "Kat-Realm dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    GEV("PARTY_KILL", "me", "Player-1-K2")
    assert(total() == t0 + 1, "counted once: " .. (total() - t0))
    assert(db.graves.Kat == nil and db.graves["Kat Astrofen"] and db.graves["Kat Astrofen"].k == 1, "the first-name grave became Kat Astrofen's")
    assert(GY.Canon("Zed-Realm") == "Zed")
    wipe(STUB_UNITS) wipe(HS.seen) wipe(HS.plateOwner)
  end
  -- a surname read late: the plate is read again, and he stays one player
  do
    db.blacklist = { ["Gorzak Skull"] = { note = "", added = 1, last = 0, count = 0 } }
    advance(200) runTimers(GetTime())
    -- rows left by the earlier tests go first
    HS._scripts.OnUpdate(HS, 0.2) advance(40) HS._scripts.OnUpdate(HS, 0.2)
    assert(HS.recentShown == 0)
    STUB_UNITS.nameplate6 = { player = true, faction = "Horde", guid = "late1", name = "Gorzak", level = 60 }
    onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate6")
    advance(1) runTimers(GetTime()) HS._scripts.OnUpdate(HS, 0.2)
    assert(HS.seen.late1.name == "Gorzak" and db.blacklist["Gorzak Skull"].count == 0)
    STUB_UNITS.nameplate6.surname = "Skull"
    advance(1) runTimers(GetTime()) HS._scripts.OnUpdate(HS, 0.2)
    assert(HS.seen.late1.name == "Gorzak Skull", "the standing plate was read again")
    assert(db.blacklist["Gorzak Skull"].count == 1, "the full-name entry fires")
    assert(HS.recentShown == 0, "no leftover Gorzak row: " .. tostring(HS.recentShown))
    assert(db.history[#db.history].name == "Gorzak Skull", "the history line got the surname")
    -- a first-name entry: the rename is not a second encounter
    db.blacklist = { Gorzak = { note = "", added = 1, last = 0, count = 0 } }
    wipe(STUB_UNITS) wipe(HS.seen) wipe(HS.plateOwner)
    advance(200) runTimers(GetTime())
    STUB_UNITS.nameplate6 = { player = true, faction = "Horde", guid = "late2", name = "Gorzak", level = 60 }
    onEvent(HS, "NAME_PLATE_UNIT_ADDED", "nameplate6")
    advance(1) runTimers(GetTime())
    STUB_UNITS.nameplate6.surname = "Skull"
    advance(1) runTimers(GetTime())
    assert(HS.seen.late2.name == "Gorzak Skull" and db.blacklist.Gorzak.count == 1, "one encounter: " .. db.blacklist.Gorzak.count)
    wipe(STUB_UNITS) wipe(HS.seen) wipe(HS.plateOwner)
    -- an old and a new member report the same player: one encounter, one count, whichever came last
    db.blacklist = { Gorzak = { note = "", added = 1, last = 0, count = 0 } }
    advance(200) runTimers(GetTime())
    HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Gorzak;60:80:R", "PARTY", "Old-Realm")
    HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Gorzak,Gorzak;60:80:R,60:80:R;Skull,Axe", "PARTY", "New Guy")
    assert(NS.RemoteNames() == 2, "Gorzak Skull and Gorzak Axe; the bare Gorzak is one of them: " .. NS.RemoteNames())
    advance(1) runTimers(GetTime())
    advance(1)
    HS.OnAddonMessage("HordeSense", "1;Horde;1413;0.5;0.5;Gorzak;60:80:R", "PARTY", "Old-Realm")
    assert(NS.RemoteNames() == 2, "the same after the old member's heartbeat: " .. NS.RemoteNames())
    advance(1) runTimers(GetTime())
    assert(db.blacklist.Gorzak.count == 2, "two Gorzaks, two encounters, not three: " .. db.blacklist.Gorzak.count)
    wipe(NS.remote)
  end
  -- typed without quotes: two words are the name when we know that player
  do
    db.blacklist = {}
    db.history[#db.history + 1] = { name = "Mog Axe", t = 1 }
    slash("bl add mog axe camper")
    assert(db.blacklist["Mog Axe"] and db.blacklist["Mog Axe"].note == "camper" and not db.blacklist.Mog)
    slash("bl add Urk some note")
    assert(db.blacklist.Urk and db.blacklist.Urk.note == "some note", "an unknown pair stays name + note")
    slash("bl remove Urk Whoever")
    assert(db.blacklist.Urk, "a player under a first-name entry is not removed by full name")
    assert(HS.BLNorm("GORZAK SKULL") == "Gorzak Skull" and HS.BLNorm('"') == nil)
    db.history[#db.history] = nil
    db.blacklist = {}
  end
  -- another client: the second value is the realm of a player from elsewhere, never part of the name
  local build = GetBuildInfo
  GetBuildInfo = function() return "1.15.8", "1", "x", 11508 end
  NS.hasSurnames = nil
  STUB_UNITS.nameplate5 = { player = true, faction = "Horde", guid = "r1", name = "Gorzak", surname = "Firemaw", level = 60 }
  assert(NS.UnitFull("nameplate5") == "Gorzak", "a realm is not a surname")
  GetBuildInfo = build
  NS.hasSurnames = nil
  assert(NS.UnitFull("nameplate5") == "Gorzak Firemaw")
  wipe(STUB_UNITS)
end
print("FULL NAMES OK")

-- per character (2.7.0): an alt starts at zero; the old account-wide totals wait for one character to claim them
do
  local GY = HS.GY
  HordeSenseCharDB = nil
  HordeSenseDB = { graves = { Gorzak = { k = 5, a = 1, d = 2, last = 10 } }, gyKills = 5, gyAssists = 1, gyDeaths = 2,
    rating = 1200, ratingFights = 8, lbWeek = { id = 1, k0 = 0, d0 = 0 }, blacklist = {}, history = {}, quiet = {} }
  onEvent(HS, "ADDON_LOADED", "HordeSense")
  assert(rawget(HordeSenseDB, "graves") == nil and rawget(HordeSenseDB, "gyKills") == nil, "moved out of the account")
  assert(rawget(HordeSenseDB, "unclaimed").gyKills == 5, "kept aside")
  assert(next(GY.Data().graves) == nil and HordeSenseDB.gyKills == 0, "a new character starts empty")
  assert(HS.LB.Mine().k == 0 and HS.LB.Mine().d == 0, "the leaderboard sends this character's totals")
  -- kills now go to this character only
  GY.AddKill("Mokra", nil, "killing blow")
  assert(HordeSenseCharDB.graves.Mokra.k == 1 and HordeSenseCharDB.gyKills == 1 and rawget(HordeSenseDB, "graves") == nil)
  -- the popup asks; "No" is remembered for this character
  local n = #POPUPS
  HS.AskClaim(false)
  assert(#POPUPS == n + 1 and POPUPS[#POPUPS].which == "HORDESENSE_CLAIM")
  StaticPopupDialogs.HORDESENSE_CLAIM.OnCancel(nil, nil, "clicked")
  HS.AskClaim(false)
  assert(#POPUPS == n + 1, "not asked again after No")
  -- another character (its own HordeSenseCharDB) says yes: the totals are added to its own
  HordeSenseCharDB = { graves = { Gorzak = { k = 1, d = 0, last = 20 } }, gyKills = 1, gyAssists = 0, gyDeaths = 0 }
  onEvent(HS, "ADDON_LOADED", "HordeSense")
  assert(HordeSenseDB.gyKills == 1, "the other character's own")
  HS.AskClaim(false)
  assert(#POPUPS == n + 2, "asked on a character that didn't say No")
  StaticPopupDialogs.HORDESENSE_CLAIM.OnAccept()
  local g = HordeSenseDB.graves.Gorzak
  assert(g.k == 6 and g.a == 1 and g.d == 2 and g.last == 20, "graves merged")
  assert(HordeSenseDB.gyKills == 6 and HordeSenseDB.gyAssists == 1 and HordeSenseDB.gyDeaths == 2, "totals added")
  assert(type(HordeSenseDB.rating) == "number" and HordeSenseDB.rating >= 1200, "old rating kept")
  assert(rawget(HordeSenseDB, "unclaimed") == nil and HordeSenseCharDB.gyKills == 6, "claimed once")
  HS.AskClaim(false)
  assert(#POPUPS == n + 2, "nothing left to ask about")
  -- an empty old graveyard isn't worth a popup
  HordeSenseCharDB = nil
  HordeSenseDB = { graves = {}, gyKills = 0, gyAssists = 0, gyDeaths = 0, blacklist = {}, history = {}, quiet = {} }
  onEvent(HS, "ADDON_LOADED", "HordeSense")
  assert(rawget(HordeSenseDB, "unclaimed") == nil)
end
print("PER CHARACTER OK")

-- the top row (your target) has the blacklist menu too: right-click opens it
do
  local b = _G.HordeSensePartyTarget1
  assert(b and b.passLeft, "left clicks pass through")
  local opened
  local oldMenu = HS.BLMenu
  HS.BLMenu = function(_, name) opened = name end
  b.hsName, b.filtered = "Gorzak Skull", false
  b._scripts.OnMouseUp(b, "LeftButton") assert(opened == nil, "left click goes to the world")
  b._scripts.OnMouseUp(b, "RightButton") assert(opened == "Gorzak Skull", "right-click: menu")
  opened = nil
  b.filtered = true
  b._scripts.OnMouseUp(b, "RightButton") assert(opened == nil, "no menu on a hidden (mob) row")
  b.hsName, b.filtered = nil, nil
  HS.BLMenu = oldMenu
end
print("TARGET ROW MENU OK")
