local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local Alert, ApplyPartyDrivers, MapYards, MyPosition, NearbyList, PREFIX, Print, QueueSounds, Safe, bar, plateDbg, remote, seen = ns.Alert, ns.ApplyPartyDrivers, ns.MapYards, ns.MyPosition, ns.NearbyList, ns.PREFIX, ns.Print, ns.QueueSounds, ns.Safe, ns.bar, ns.plateDbg, ns.remote, ns.seen

----------------------------------------------------------------------
-- Test and debug
----------------------------------------------------------------------
ns.RunTest = function()
    local guid = "HordeSense-Test-" .. math.random(1e6)
    ns.lastSound = 0
    Alert(guid, "Test Orc")
    if db.sound then QueueSounds(4) end -- one sound per fake player
    -- Five fake players, so every box type has something to show.
    local fakes = {
        { "Test Orc", 32, "Orc", "Rogue", "ROGUE" },
        { "Test Troll", 30, "Troll", "Warrior", "WARRIOR" },
        { "Test Undead", 20, "Undead", "Mage", "MAGE" },
        { "Test Undead Two", 20, "Undead", "Mage", "MAGE" },
        { "Test Tauren", 15, "Tauren", "Priest", "PRIEST" },
    }
    seen[guid] = nil
    for i, f in ipairs(fakes) do
        local g = guid .. "-" .. i
        seen[g] = { name = f[1], last = GetTime(), fake = true, details = {
            full = f[1] .. " Bloodfang", level = f[2], race = f[3], class = f[4],
            guild = "Test Guild", color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[f[5]], classTag = f[5] } }
        C_Timer.After(8, function() seen[g] = nil end)
    end
end

-- A fake sighting from a group member: an orange "+3", their rows
-- and a minimap marker a little north of you, for about 10 seconds.
-- It goes through the same code as a real message.
function HS.RunSharedTest()
    if not db.showShared then Print("turn on sharing sightings with my group first") end
    local map, x, y = MyPosition()
    if not map then map, x, y = 0, 0.5, 0.5 end
    local yd = MapYards(map)
    if yd then y = math.max(0, y - 25 / yd[2]) end   -- about 25 yards north
    remote["Test Party Member"] = nil
    HS.OnAddonMessage(PREFIX, ("1;%s;%d;%.4f;%.4f;Test Shaman,Test Hunter,Test Warlock;60:45:S,-1:80:H,58:0:L")
        :format(db.faction, map, x, y), "PARTY", "Test Party Member")
    HS.users["Test Party Member"] = nil   -- not a real HordeSense user
end

ns.RunDebug = function()
    Safe("debug", function()
        local plates = 0
        for i = 1, 40 do if UnitExists("nameplate" .. i) then plates = plates + 1 end end
        Print(("nameplates=%d nearby=%d nameplateShowEnemies=%s nameplateRange=%s bar=%s"):format(
            plates, #NearbyList(), tostring(GetCVar("nameplateShowEnemies")),
            tostring(GetCVar("nameplateMaxDistance")), tostring(bar:IsShown())))
        Print(("plate numbers: option=%s enemies=%s targeted=%s noPlate=%s shown=%s parentErr=%s anchorErr=%s"):format(
            tostring(db.plateCount), tostring(plateDbg.enemies), tostring(plateDbg.targeted),
            tostring(plateDbg.noPlate), tostring(plateDbg.shown),
            tostring(plateDbg.parentErr), tostring(plateDbg.anchorErr)))
    end)
end

----------------------------------------------------------------------
-- Quiet places: /hs quiet (here) | quiet zone | quiet list | quiet clear
----------------------------------------------------------------------
-- after the list changed: pause or resume right away
local function QuietChanged()
    local was = HS.On()
    HS.CheckInstance()
    if HS.On() ~= was then
        ApplyPartyDrivers()   -- out of combat now, or when combat ends
        if ns.UpdateBar then ns.UpdateBar() end
    end
end

-- mark or unmark where I stand; whole = the whole zone
function HS.QuietToggle(whole)
    local zone, place = HS.QuietWhere()
    if not zone then Print("the game does not say where you are right now; try again in a moment") return end
    if IsInInstance and IsInInstance() then Print("quiet places are for the open world; dungeons and raids have their own switch in the options") return end
    local key = whole and "*" or place
    if not key then
        Print(("you are on open land in %s, not in a named place. /hs quiet zone silences all of %s"):format(zone, zone))
        return
    end
    local z = db.quiet[zone]
    if z and z[key] then
        z[key] = nil
        if not next(z) then db.quiet[zone] = nil end
        Print(("%s is no longer a quiet place"):format(whole and ("all of " .. zone) or (place .. ", " .. zone)))
        -- still silent here through the other kind of entry: say so
        if HS.IsQuietHere() then
            if whole then
                Print(("still quiet here: %s is on the list (/hs quiet takes it off)"):format(place or "this place"))
            else
                Print(("still quiet here: all of %s is on the list (/hs quiet zone takes it off)"):format(zone))
            end
        end
    else
        if not z then z = {} db.quiet[zone] = z end
        z[key] = true
        Print(("%s is now a quiet place: HordeSense pauses there. /hs quiet%s again takes it off")
            :format(whole and ("all of " .. zone) or (place .. ", " .. zone), whole and " zone" or ""))
        if not whole then Print("a spot inside it with a name of its own (an inn, a keep) is marked separately") end
    end
    QuietChanged()
end

function HS.QuietList()
    local lines = {}
    for zone, z in pairs(db.quiet) do
        local places = {}
        for place in pairs(z) do if place ~= "*" then places[#places + 1] = place end end
        table.sort(places)
        if z["*"] then
            lines[#lines + 1] = zone .. " (all of it)"
        elseif #places > 0 then
            lines[#lines + 1] = zone .. ": " .. table.concat(places, ", ")
        end
    end
    table.sort(lines)
    if #lines == 0 then Print("no quiet places yet. Stand in one and type /hs quiet") return end
    Print(("quiet places (%d zone%s):"):format(#lines, #lines == 1 and "" or "s"))
    for _, l in ipairs(lines) do Print("  " .. l) end
end

function HS.QuietClear()
    wipe(db.quiet)
    Print("quiet places cleared")
    QuietChanged()
end

function HS.QuietSlash(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "" or arg == "here" then HS.QuietToggle(false)
    elseif arg == "zone" then HS.QuietToggle(true)
    elseif arg == "list" then HS.QuietList()
    elseif arg == "clear" then HS.QuietClear()
    else Print("/hs quiet (the place you stand in) | quiet zone (the whole zone) | quiet list | quiet clear") end
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_HORDESENSE1 = "/hordesense"
SLASH_HORDESENSE2 = "/hs"
SlashCmdList.HORDESENSE = function(msg)
    -- blacklist commands keep their case (names and notes)
    local first, rest = (msg or ""):match("^%s*(%S*)%s*(.-)$")
    first = (first or ""):lower()
    if first == "bl" or first == "blacklist" or first == "kos" then
        HS.BLSlash(rest)
        return
    end
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        ApplyPartyDrivers()   -- out of combat now, or when combat ends
        Print(db.enabled and "enabled" or "disabled")
    elseif cmd == "chat" then
        db.chat = not db.chat
        Print("chat lines " .. (db.chat and "on" or "off"))
    elseif cmd == "sound" then
        db.sound = not db.sound
        Print("sound " .. (db.sound and "on" or "off"))
    elseif cmd == "faction" and (arg == "horde" or arg == "alliance") then
        db.faction = arg == "horde" and "Horde" or "Alliance"
        wipe(seen)
        Print("now counting " .. db.faction .. " players")
    elseif cmd == "quiet" or cmd == "silent" then
        HS.QuietSlash(arg)
    elseif cmd == "test" and arg == "party" then
        HS.RunSharedTest()
    elseif cmd == "test" and arg == "targeted" then
        HS.RunTargetedTest()
    elseif cmd == "test" and arg == "kos" then
        HS.RunKosTest()
    elseif cmd == "test" and (arg == "blacklist" or arg == "bl") then
        HS.BLTestToggle()
    elseif cmd == "test" and (arg:match("^graveyard") or arg:match("^gy")) then
        if HS.GY then HS.GY.TestToggle(arg:match("(%d+)")) end
    elseif cmd == "test" and arg == "history" then
        HS.HistTestToggle()
    elseif cmd == "test" then
        ns.RunTest()
    elseif cmd == "debug" then
        ns.RunDebug()
    elseif cmd == "clicks" then
        ns.clickDebug = not ns.clickDebug
        Print("click report " .. (ns.clickDebug and "on: click a row and look at chat" or "off"))
    elseif (cmd == "graveyard" or cmd == "gy") and arg == "debug" then
        if HS.GY then HS.GY.DebugToggle() end
    elseif cmd == "graveyard" or cmd == "gy" then
        if HS.OpenGraveyard then HS.OpenGraveyard() end
    elseif (cmd == "lb" or cmd == "leaderboard" or cmd == "board") and arg == "status" then
        if HS.LB then HS.LB.Status() end
    elseif cmd == "lb" or cmd == "leaderboard" or cmd == "board" then
        if HS.OpenLeaderboard then HS.OpenLeaderboard() end
    elseif cmd == "claim" then
        if HS.AskClaim then HS.AskClaim(true) end
    elseif cmd == "history" or cmd == "log" then
        if HS.OpenHistory then HS.OpenHistory() end
    elseif cmd == "config" or cmd == "options" then
        ns.OpenSettings()
    else
        Print("/hs on | off | sound | chat | test | test party | test targeted | test kos | test blacklist | test history | test graveyard [level] | history | gy | lb | lb status | gy debug | claim | config | debug | faction horde or alliance")
        Print("blacklist: /hs bl | bl add [Name] [note] | bl remove [Name] | bl list | bl send | bl clear")
        Print("quiet places: /hs quiet (pause where you stand) | quiet zone | quiet list | quiet clear")
        Print(("status: %s, sound %s, counting %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
        if db.enabled and HS.Paused() then
            Print("paused here: " .. ((HS.inQuiet and "one of your quiet places (/hs quiet)")
                or (HS.inDungeon and "a dungeon or raid") or "a town or inn"))
        end
    end
end
