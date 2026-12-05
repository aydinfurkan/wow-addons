-- MageKit tests: what Quick Buff casts, on whom, and when. Run: python3 tests/run.py
dofile(HERE .. "/stub.lua")

local ns = {}
local function load()
    for _, f in ipairs({ "Util.lua", "Buffs.lua", "QuickBuff.lua", "Consumables.lua", "Supplies.lua", "XP.lua", "Portals.lua", "Options.lua", "Core.lua" }) do
        assert(loadfile(REPO .. "/" .. f))("MageKit", ns)
    end
end

local failures, count = 0, 0
local function test(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if ok then io.write("ok    ", name, "\n")
    else failures = failures + 1 io.write("FAIL  ", name, "\n      ", tostring(err), "\n") end
end
local function eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- the world before each test: a level 60 mage who knows every rank, no group
local ALL_RANKS = { 1459, 1460, 1461, 10156, 10157, 23028, 6117, 22782, 22783, 7302, 7320, 10219, 10220,
    168, 7300, 7301, 1008, 8455, 10169, 10170, 604, 8450, 8451, 10173, 10174 }
local ARMOR = 22783
local function reset()
    wipe(UNITS) RAID = nil TARGET = nil INSTANCE = nil COMBAT = false wipe(KNOWN) wipe(ITEMS) wipe(CHAT) wipe(MACROS) wipe(COOLDOWNS) wipe(BAGS) wipe(TOOLTIPS) wipe(REQ) wipe(ITEM_NAMES) RESTED = nil
    for _, id in ipairs(ALL_RANKS) do KNOWN[id] = true end
    ITEMS[17020] = 20
    UNITS.player = { name = "Me", class = "MAGE", level = 60, auras = { ARMOR } }
    ns.ResetSettings()
    ns.RebuildBuffLookup()
end

-- login
MageKitDB = nil
load()
local f = nil
-- Core's event frame is the only frame with ADDON_LOADED; find it via the script it set
-- (CreateFrame returns fresh objects, so keep the first OnEvent we see)
local frames = {}
local realCreate = CreateFrame
CreateFrame = function(kind, name) local o = realCreate(kind, name) frames[#frames + 1] = o return o end
ns = {}
load()
CreateFrame = realCreate
for _, o in ipairs(frames) do if o._scripts.OnEvent then f = o end end
assert(f, "Core event frame")
UNITS.player = { name = "Me", class = "MAGE", level = 60, auras = {} }
for _, id in ipairs(ALL_RANKS) do KNOWN[id] = true end
f._scripts.OnEvent(f, "ADDON_LOADED", "MageKit")
f._scripts.OnEvent(f, "PLAYER_LOGIN")
local QB = ns.QuickBuff
local button = MageKitQuickBuff
assert(button and QB.button == button, "button created")

local function act()
    QB:Refresh()
    return button._attr, QB:PickAction(QB:Scan())
end

test("solo: Arcane Intellect on myself, top rank", function()
    reset()
    local attr = act()
    eq(attr.type, "spell", "type") eq(attr.spell, "Arcane Intellect", "spell") eq(attr.unit, "player", "unit")
end)

test("solo, all buffed: nothing to cast", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    local attr = act()
    eq(attr.type, nil, "type")
end)

test("armor falls back to Ice Armor when Mage Armor isn't learned", function()
    reset()
    KNOWN[6117], KNOWN[22782], KNOWN[22783] = nil, nil, nil
    UNITS.player.auras = { 10157 }
    local attr = act()
    eq(attr.spell, "Ice Armor", "spell")
end)

test("party of 3 missing: Arcane Brilliance", function()
    reset()
    UNITS.player.auras = { ARMOR }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    UNITS.party2 = { name = "B", class = "WARLOCK", level = 60, auras = { 10157 } }
    UNITS.party3 = { name = "C", class = "DRUID", level = 60 }
    local attr, a = act()
    eq(attr.spell, "Arcane Brilliance", "spell") eq(a.group, true, "group") eq(a.groupSize, 3, "groupSize")
end)

test("no Arcane Powder: single target instead", function()
    reset()
    ITEMS[17020] = 0
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    UNITS.party2 = { name = "B", class = "WARLOCK", level = 60 }
    local attr = act()
    eq(attr.spell, "Arcane Intellect", "spell")
end)

test("raid: Brilliance goes to the subgroup that needs it most", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.raid1 = UNITS.player
    RAID = { { unit = "raid1", subgroup = 1 } }
    for i = 2, 6 do  -- group 1: everyone buffed but one
        UNITS["raid" .. i] = { name = "G1_" .. i, class = "PRIEST", level = 60, auras = i > 2 and { 10157 } or nil }
        RAID[#RAID + 1] = { unit = "raid" .. i, subgroup = 1 }
    end
    for i = 7, 11 do -- group 2: four of five missing it
        UNITS["raid" .. i] = { name = "G2_" .. i, class = "PRIEST", level = 60, auras = i == 7 and { 10157 } or nil }
        RAID[#RAID + 1] = { unit = "raid" .. i, subgroup = 2 }
    end
    local attr, a = act()
    eq(attr.spell, "Arcane Brilliance", "spell")
    eq(a.subgroup, 2, "subgroup") eq(a.groupSize, 4, "groupSize")
    eq(attr.unit, "raid8", "anchor in group 2")
end)

test("raid: a tie goes to my own party", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.raid1 = UNITS.player
    RAID = { { unit = "raid1", subgroup = 1 } }
    -- group 3 comes first in the scan, so only the tie rule picks group 1
    for i = 2, 4 do
        UNITS["raid" .. i] = { name = "X" .. i, class = "PRIEST", level = 60 }
        RAID[i] = { unit = "raid" .. i, subgroup = 3 }
    end
    for i = 5, 7 do
        UNITS["party" .. (i - 4)] = { name = "P" .. i, class = "PRIEST", level = 60 }
        UNITS["raid" .. i] = UNITS["party" .. (i - 4)]
        RAID[i] = { unit = "raid" .. i, subgroup = 1 }
    end
    local _, a = act()
    eq(a.group, true, "group") eq(a.groupSize, 3, "groupSize") eq(a.subgroup, 1, "my subgroup wins the tie")
end)

test("out-of-range people don't count toward Brilliance", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    UNITS.party2 = { name = "B", class = "PRIEST", level = 60, far = true }
    UNITS.party3 = { name = "C", class = "PRIEST", level = 60, far = true }
    local attr, a = act()
    eq(a.group, nil, "group") eq(attr.spell, "Arcane Intellect", "spell") eq(attr.unit, "party1", "unit")
end)

test("low-level target gets a rank it can take", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 10 }
    local attr = act()
    eq(attr.spell, "Arcane Intellect(Rank 2)", "level 10")
    UNITS.party1.level = 20
    attr = act()
    eq(attr.spell, "Arcane Intellect(Rank 3)", "level 20")
    UNITS.party1.level = 46
    attr = act()
    eq(attr.spell, "Arcane Intellect", "level 46 takes the top rank")
end)

test("downranking only uses ranks I know", function()
    reset()
    KNOWN[1461] = nil  -- rank 3 not trained
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 20 }
    eq(act().spell, "Arcane Intellect(Rank 2)", "falls back to rank 2")
end)

test("Amplify Magic is downranked too", function()
    reset()
    ns.SetWhenAll(ns.db, "intellect", false) ns.SetWhenAll(ns.db, "brilliance", false)
    ns.SetWhenAll(ns.db, "amplify", true)
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 25 }
    UNITS.player.auras = { ARMOR, 10170 }
    eq(act().spell, "Amplify Magic(Rank 2)", "level 25")
end)

test("unreadable auras: not counted as missing", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Hidden", class = "PRIEST", level = 60, auras = { "hidden" } }
    eq(act().type, nil, "nothing to cast")
end)

test("warriors skipped when melee is off", function()
    reset()
    ns.db.skipManaless = true
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "W", class = "WARRIOR", level = 60 }
    eq(act().type, nil, "nothing to cast")
end)

test("combat: the button keeps casting what it had at the pull", function()
    reset()
    UNITS.player.auras = { ARMOR }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    eq(act().spell, "Arcane Intellect", "before combat")
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")  -- fires just before the lockdown
    COMBAT = true
    eq(button._attr.type, "spell", "still casts in combat")
    eq(button._attr.spell, "Arcane Intellect", "same spell in combat")
    QB:Refresh()  -- the ticker / an aura change in combat must not touch it
    button._scripts.PreClick(button)
    eq(button._attr.spell, "Arcane Intellect", "unchanged")
    COMBAT = false
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
    QB:Refresh()
    eq(button._attr.spell, "Arcane Intellect", "after combat")
end)

test("buff my target outside the group, after the group is done", function()
    reset()
    ns.db.buffTarget = true
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.stranger = { name = "S", class = "PRIEST", level = 60 }
    TARGET = "stranger"
    local attr = act()
    eq(attr.unit, "target", "unit")
end)

test("slash: brilliance threshold and armor choice", function()
    reset()
    SlashCmdList.MAGEKIT("brilliance 4")
    eq(ns.db.groupThreshold, 4, "threshold")
    SlashCmdList.MAGEKIT("brilliance 0")
    eq(ns.db.when.brilliance.raid, nil, "off")
    SlashCmdList.MAGEKIT("armor ice")
    eq(ns.db.when.ice.solo, true, "ice on") eq(ns.db.when.mage.solo, nil, "mage off")
end)

-- Buffs table: each buff on per Solo / Group / Dungeon / Raid
test("buff table: defaults are on everywhere", function()
    reset()
    for _, ctx in ipairs(ns.CONTEXTS) do
        eq(ns.db.when.intellect[ctx], true, "intellect " .. ctx)
        eq(ns.db.when.mage[ctx], true, "mage armor " .. ctx)
    end
    eq(ns.db.when.amplify, nil, "amplify off")
end)

test("buff table: old settings carry over", function()
    local db = { enabled = { intellect = false, armor = true, magic = true }, choice = { armor = "ice", magic = "dampen" } }
    ns.MigrateWhen(db)
    eq(db.when.intellect, nil, "intellect off")
    eq(db.when.ice.dungeon, true, "ice") eq(db.when.dampen.raid, true, "dampen")
    eq(db.when.mage, nil, "mage armor not picked")
end)

test("buff table: context follows the group", function()
    reset()
    eq(ns.Context(), "solo", "solo")
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    eq(ns.Context(), "group", "group")
    INSTANCE = "party"
    eq(ns.Context(), "dungeon", "dungeon")
    INSTANCE = nil
    RAID = { { unit = "player", subgroup = 1 } }
    eq(ns.Context(), "raid", "raid")
end)

test("buff table: Amplify Magic only in dungeons", function()
    reset()
    ns.SetWhen(ns.db, "amplify", "dungeon", true)
    UNITS.player.auras = { ARMOR, 10157 }
    eq(act().type, nil, "solo: off")
    INSTANCE = "party"
    eq(act().spell, "Amplify Magic", "dungeon: on")
    INSTANCE = nil
end)

test("buff table: a different armor per column", function()
    reset()
    ns.SetWhen(ns.db, "ice", "solo", true)
    eq(ns.db.when.mage.solo, nil, "picking Ice clears Mage in that column")
    eq(ns.db.when.mage.group, true, "other columns untouched")
    UNITS.player.auras = { 10157 }
    eq(act().spell, "Ice Armor", "solo: Ice Armor")
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60, auras = { 10157 } }
    eq(act().spell, "Mage Armor", "group: Mage Armor")
end)

test("buff table: Brilliance only never casts single Arcane Intellect", function()
    reset()
    ns.SetWhenAll(ns.db, "intellect", false)
    UNITS.player.auras = { ARMOR }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    eq(act().type, nil, "2 missing, threshold 3: nothing")
    UNITS.party2 = { name = "B", class = "PRIEST", level = 60 }
    eq(act().spell, "Arcane Brilliance", "3 missing: Brilliance")
end)

test("buff table: none in this column means no buff", function()
    reset()
    for _, k in ipairs({ "intellect", "brilliance", "mage" }) do ns.SetWhen(ns.db, k, "solo", false) end
    eq(act().type, nil, "nothing solo")
end)

-- ---------------------------------------------------------------------------
-- Potion macros and the portal ring
-- ---------------------------------------------------------------------------
local Cons = ns.Consumables
local function mana() return Cons.MACROS[2] end
local function health() return Cons.MACROS[1] end
local function body(name) return MACROS[GetMacroIndexByName(name)].body end

test("mana: biggest gem, then biggest potion, alternating", function()
    reset()
    ITEMS[8008], ITEMS[5513], ITEMS[13443], ITEMS[3827] = 1, 1, 3, 5
    local seq = Cons.Sequence(mana())
    eq(table.concat(seq, ","), "8008,13443,5513,13443", "sequence")
    local b = Cons.Body(mana(), seq)
    assert(b:find("^#showtooltip\n/castsequence reset=combat item:8008, item:13443, item:5513, item:13443"), b)
    assert(#b <= 255, "fits in a macro")
end)

test("mana: gem on cooldown out of combat, potion goes first", function()
    reset()
    ITEMS[8008], ITEMS[13444] = 1, 2
    COOLDOWNS[8008] = 60
    eq(table.concat(Cons.Sequence(mana()), ","), "13444,8008,13444", "sequence")
end)

test("mana: only potions, or nothing at all", function()
    reset()
    ITEMS[3827] = 4
    eq(Cons.Body(mana(), Cons.Sequence(mana())), "#showtooltip\n/use item:3827", "potion only")
    ITEMS[3827] = nil
    eq(Cons.Body(mana(), Cons.Sequence(mana())), "#showtooltip item:13444\n/use item:13444", "empty")
end)

test("health: one Healthstone (the best) then the best potion", function()
    reset()
    ITEMS[5509], ITEMS[19012], ITEMS[929], ITEMS[13446] = 1, 1, 5, 2
    eq(table.concat(Cons.Sequence(health()), ","), "19012,13446", "sequence")
end)

test("macros: created once, rewritten on bag changes, never in combat", function()
    reset()
    ITEMS[13444] = 1
    SlashCmdList.MAGEKIT("macros")
    eq(#MACROS, 4, "four macros")
    assert(GetMacroIndexByName("MK Portals") > 0, "portals macro")
    eq(body("MK Portals"), "/magekit portals", "portals body")
    eq(body("MK Mana"), "#showtooltip\n/use item:13444", "mana body")
    SlashCmdList.MAGEKIT("macros")
    eq(#MACROS, 4, "no duplicates")
    ITEMS[8008] = 1
    Cons:Update()
    assert(body("MK Mana"):find("item:8008, item:13444"), body("MK Mana"))
    EDITS = 0
    Cons:Update()
    eq(EDITS, 0, "no edit without a change")
    COMBAT = true
    ITEMS[8008] = nil
    Cons:Update()  -- must not error
    COMBAT = false
end)

test("mana: the gem goes back to the front once its cooldown ends", function()
    reset()
    ITEMS[5513], ITEMS[3827] = 1, 5
    SlashCmdList.MAGEKIT("macros")
    COOLDOWNS[5513] = 60
    Cons:Update()
    assert(body("MK Mana"):find("reset=combat item:3827, item:5513"), body("MK Mana"))
    eq(Cons.waiting, true, "waiting on the gem")
    COOLDOWNS[5513] = nil
    Cons:Update()  -- what the ticker does
    assert(body("MK Mana"):find("reset=combat item:5513, item:3827"), body("MK Mana"))
    eq(Cons.waiting, false, "nothing left to wait for")
end)

test("mana: old text put back (macro window closing) is fixed, without looping", function()
    reset()
    ITEMS[5513], ITEMS[3827] = 1, 5
    SlashCmdList.MAGEKIT("macros")
    local good = body("MK Mana")
    advance(10)
    MACROS[GetMacroIndexByName("MK Mana")].body = "#showtooltip\n/castsequence reset=combat item:3827, item:5513"
    Cons:Update()
    eq(body("MK Mana"), good, "rewritten")
    MACROS[GetMacroIndexByName("MK Mana")].body = "old"
    EDITS = 0
    Cons:Update()
    eq(EDITS, 0, "not the same text again within a few seconds")
    advance(5)
    Cons:Update()
    eq(body("MK Mana"), good, "rewritten later")
end)

test("macros: no room left, a message instead of an error", function()
    reset()
    for i = 1, MAX_MACROS do MACROS[i] = { name = "x" .. i, body = "" } end
    SlashCmdList.MAGEKIT("macros")
    local said = table.concat(CHAT, "\n")
    assert(said:find("No room for MK Portals, MK Health, MK Mana, MK Sit"), said)
end)

test("sit: best water and best food, conjured first at the same level", function()
    reset()
    local sit = Cons.MACROS[3]
    eq(sit.name, "MK Sit", "third macro")
    ITEMS[8766], ITEMS[8078], ITEMS[1179] = 10, 5, 3        -- Morning Glory Dew, Sparkling Water, Ice Cold Milk
    ITEMS[8950], ITEMS[22895] = 4, 2                        -- Cherry Pie, Cinnamon Roll
    eq(table.concat(Cons.Sequence(sit), ","), "8078,22895", "sequence")
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8078\n/use item:22895", "body")
    eq(ns.Consumables:Icon("sit"), "Interface\\Icons\\Spell_Nature_Sleep", "icon: fixed sit icon")
    eq(Cons.SitIcon(), "Spell_Nature_Sleep", "macro icon")
end)

test("sit: only water, only food, or nothing", function()
    reset()
    local sit = Cons.MACROS[3]
    ITEMS[159] = 1
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:159", "water only")
    ITEMS[159], ITEMS[4540] = nil, 2
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:4540", "food only")
    ITEMS[4540] = nil
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit", "nothing: just sit (shows the best water)")
end)

test("sit: reads mana from UnitMana when UnitPower has nothing", function()
    reset()
    local sit = Cons.MACROS[3]
    ITEMS[8079], ITEMS[8076] = 20, 20
    UNITS.player.hp = 100
    local up, upm = UnitPower, UnitPowerMax
    UnitPower, UnitPowerMax = function() return nil end, function() return nil end
    UnitMana, UnitManaMax = function() return 100 end, function() return 100 end
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit", "full: just sit")
    UnitMana = function() return 30 end
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8079", "low mana: drink")
    UnitPower, UnitPowerMax, UnitMana, UnitManaMax = up, upm, nil, nil
end)

test("sit: every macro named MK Sit is kept up to date, and /magekit sit reports", function()
    reset()
    ITEMS[8079] = 20
    UNITS.player.hp = 100
    MACROS[1] = { name = "MK Sit", body = "#showtooltip Basic Campfire Kit\n/sit\n/use item:8079" }
    MACROS[2] = { name = "MK Sit", body = "#showtooltip Basic Campfire Kit\n/sit\n/use item:8079" }
    GetMacroInfo = function(i) return MACROS[i] and MACROS[i].name end
    UNITS.player.mana = 100
    Cons.last = {}
    Cons:Update()
    eq(MACROS[1].body, "/sit", "first copy")
    eq(MACROS[2].body, "/sit", "second copy")
    SlashCmdList.MAGEKIT("sit")
    local all = table.concat(CHAT, "\n")
    assert(all:find("Mana missing: false") and all:find("Macro #2"), all)
    GetMacroInfo = nil
end)

test("sit: hidden (secret) mana and health still drop water and food when full", function()
    reset()
    local sit = Cons.MACROS[3]
    ITEMS[8079], ITEMS[8076] = 20, 20
    local S = {}
    local function secret(v) return setmetatable({ v = v }, S) end
    S.__sub = function(a, b)   -- the game allows arithmetic on secrets; the result is secret too
        local x = type(a) == "table" and a.v or a
        local y = type(b) == "table" and b.v or b
        return secret(x - y)
    end
    issecretvalue = function(x) return getmetatable(x) == S end
    C_StringUtil = { TruncateWhenZero = function(x) if x.v == 0 then return "" end return secret(tostring(x.v)) end }
    local up, uh = UnitPower, UnitHealth
    local mana, hp = 100, 100
    UnitPower = function() return secret(mana) end
    UnitHealth = function() return secret(hp) end
    UnitPowerMissing = function() return secret(100 - mana) end
    UnitHealthMissing = function() return secret(100 - hp) end
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit", "both full: just sit")
    mana = 40
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8079", "low mana: drink")
    hp = 50
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8079\n/use item:8076", "both low")
    UnitPowerMissing, UnitHealthMissing = nil, nil
    mana, hp = 100, 100
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit", "no Missing API: max minus current, still full")
    UnitPower, UnitHealth, issecretvalue, C_StringUtil = up, uh, nil, nil
end)

test("sit: the macro is made from the options page and follows your bags", function()
    reset()
    ITEMS[8079] = 20
    ns.PickupMacro("sit")
    eq(CURSOR, "MK Sit", "on the cursor")
    eq(body("MK Sit"), "/sit\n/use item:8079", "water only")
    ITEMS[8076] = 20
    Cons:Update()
    eq(body("MK Sit"), "/sit\n/use item:8079\n/use item:8076", "food added after a bag change")
end)

test("sit: no water at full mana, no food at full health", function()
    reset()
    local sit = Cons.MACROS[3]
    ITEMS[8079], ITEMS[8076] = 20, 20
    UNITS.player.mana = 100
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8076", "full mana: food only")
    UNITS.player.mana, UNITS.player.hp = 40, 100
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit\n/use item:8079", "full health: water only")
    UNITS.player.mana = 100
    eq(Cons.Body(sit, Cons.Sequence(sit)), "/sit", "both full: just sit (shows your water)")
end)

test("portal ring: known spells only, closes after a cast", function()
    reset()
    KNOWN[3567], KNOWN[11417], KNOWN[3563] = true, true, true
    ITEMS[17031], ITEMS[17032] = 5, 0
    SlashCmdList.MAGEKIT("portals")
    local ring = MageKitPortalRing
    assert(ring and ring:IsShown(), "ring open")
    eq(MageKitPortalButton1._attr.spell1, "Teleport: Orgrimmar", "first")
    eq(MageKitPortalButton2._attr.spell1, "Portal: Orgrimmar", "second")
    eq(MageKitPortalButton3._attr.spell1, "Teleport: Undercity", "third")
    assert(MageKitPortalButton2.noRune, "no Rune of Portals")
    assert(not MageKitPortalButton1.noRune, "has Rune of Teleportation")
    ring._scripts.OnUpdate(ring, 1)  -- open animation ends
    MageKitPortalButton1._scripts.PostClick(MageKitPortalButton1)
    ring._scripts.OnUpdate(ring, 1)  -- fade out ends
    assert(not ring:IsShown(), "closed after a click")
    SlashCmdList.MAGEKIT("portals")
    SlashCmdList.MAGEKIT("portals")
    ring._scripts.OnUpdate(ring, 1)
    assert(not ring:IsShown(), "macro toggles it shut")
end)

test("portal ring: Hearthstone in the middle, hover grows the icon", function()
    reset()
    KNOWN[3567] = true
    ITEMS[6948] = 1
    COOLDOWNS[6948] = 600
    SlashCmdList.MAGEKIT("portals")
    local hs = MageKitPortalHearth
    assert(hs:IsShown(), "hearthstone shown")
    eq(hs._attr.type1, "item", "type") eq(hs._attr.item1, "item:6948", "item")
    assert(MageKitPortalRing.anim == "open", "opening animation")
    local b = MageKitPortalButton1
    b._scripts.OnEnter(b)
    assert(b.glow:IsShown(), "glow on hover")
    local slice = MageKitPortalRing.current.slices[b.slice]
    assert(#slice > 0 and slice[1]:IsShown(), "slice lights up")
    b._scripts.OnLeave(b)
    assert(not b.glow:IsShown(), "glow off")
    assert(not slice[1]:IsShown(), "slice off")
    MageKitPortalRing:Hide() MageKitPortalRing.anim = nil
    ITEMS[6948] = nil
    SlashCmdList.MAGEKIT("portals")
    assert(not hs:IsShown(), "no hearthstone, no center button")
    MageKitPortalRing:Hide()
end)

test("portal ring: not in combat, and nothing known", function()
    reset()
    COMBAT = true
    SlashCmdList.MAGEKIT("portals")
    assert((CHAT[#CHAT] or ""):find("out of combat"), CHAT[#CHAT])
    COMBAT = false
    SlashCmdList.MAGEKIT("portals")
    assert((CHAT[#CHAT] or ""):find("don't know any"), CHAT[#CHAT])
    assert(not MageKitPortalRing:IsShown(), "stays shut")
end)

test("options page: dragging a macro icon makes the macro and picks it up", function()
    reset()
    ITEMS[8008], ITEMS[13444] = 1, 1
    ns.PickupMacro("mana")
    eq(CURSOR, "MK Mana", "on the cursor")
    eq(#MACROS, 1, "only that macro made")
    ns.PickupMacro("portals")
    eq(CURSOR, "MK Portals", "portals on the cursor")
    ns.PickupMacro("mana")
    eq(#MACROS, 2, "no duplicate")
    eq(ns.Consumables:Icon("mana"), 9000 + 8008, "icon shows the gem")
    eq(ns.Consumables:Icon("health"), 9000 + 13446, "nothing held: biggest potion icon")
end)

test("portal ring: Hearthstone shows its zone once MageKit has seen it", function()
    reset()
    KNOWN[3567] = true
    ITEMS[6948] = 1
    SlashCmdList.MAGEKIT("portals")
    eq(MageKitPortalHearth._attr.item1, "item:6948", "hearth")
    -- not there yet: no zone
    assert(not ns.Portals.BindZone("Powderfuse Port"), "unknown zone")
    MageKitPortalRing:Hide()
    -- standing at the inn teaches it
    SUBZONE, ZONE = "Powderfuse Port", "Searing Gorge"
    ns.db.bindZones["Powderfuse Port"] = nil
    local ev = ns.Portals.events
    ev._scripts.OnEvent(ev, "ZONE_CHANGED")
    eq(ns.Portals.BindZone("Powderfuse Port"), "Searing Gorge", "learned")
    SUBZONE, ZONE = "", "Elwynn Forest"
end)

-- Supplies: conjure what's low once the buffs are done, counts when all set, city reminder
NAMES_EXTRA[10140] = "Conjure Water" NAMES_EXTRA[10139] = "Conjure Water"
NAMES_EXTRA[10145] = "Conjure Food"
NAMES_EXTRA[10054] = "Conjure Mana Ruby" NAMES_EXTRA[10053] = "Conjure Mana Citrine"
local CONJURE = { 10139, 10140, 10145, 10054, 10053 }
local function supplied()
    reset()
    for _, id in ipairs(CONJURE) do KNOWN[id] = true end
    ITEMS[8079] = 40 ITEMS[8076] = 40 ITEMS[8008] = 1 ITEMS[8007] = 1
end

test("supplies: buffs come before conjuring", function()
    supplied()
    ITEMS[8079] = 0
    local attr = act()
    eq(attr.spell, "Arcane Intellect", "spell")
end)

test("supplies: all buffed, water low: Conjure Water", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8079] = 6
    local attr, a = act()
    eq(attr.type, "spell", "type") eq(attr.spell, "Conjure Water", "spell")
    eq(a.conjure.count, 6, "count")
    eq(button.more._text, "6 left (keep 20)", "text")
end)

test("supplies: water counts every rank you carry", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8079] = 10 ITEMS[8078] = 12
    local attr = act()
    eq(attr.type, nil, "nothing to do")
end)

test("supplies: mana gem first, the biggest one you don't have", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8008] = 0 ITEMS[8007] = 0 ITEMS[8079] = 0
    local attr = act()
    eq(attr.spell, "Conjure Mana Ruby", "spell")
    ITEMS[8008] = 1
    attr = act()
    eq(attr.spell, "Conjure Mana Citrine", "second gem")
end)

test("supplies: gems you don't know never nag", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    local attr = act()
    eq(attr.type, nil, "Ruby and Citrine held, Jade and Agate not known")
end)

test("supplies: gem table per place", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8008] = 0 ITEMS[8007] = 0
    ns.db.gemWhen.ruby.solo = nil
    eq(act().spell, "Conjure Mana Citrine", "solo: Ruby unticked")
    ns.db.gemWhen.citrine.solo = nil
    eq(act().type, nil, "solo: no gems wanted")
    INSTANCE = "party"
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60, auras = { 10157 } }
    eq(act().spell, "Conjure Mana Ruby", "dungeon: Ruby still ticked")
    INSTANCE = nil
end)

test("supplies: threshold 0 turns it off", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8076] = 0
    ns.db.keep.food = 0
    local attr = act()
    eq(attr.type, nil, "food off")
end)

test("supplies: food when water is fine", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8076] = 3
    local attr = act()
    eq(attr.spell, "Conjure Food", "spell")
end)

test("supplies: unknown conjure spells never come up", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    local attr = act()
    eq(attr.type, nil, "type")
    eq(button.more._text, "", "no counts for a mage who can't conjure")
end)

test("supplies: all set shows water, food and gem counts", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    local who, more = button.who._text, button.more._text
    assert(who:find("All set"), who)
    assert(more:find("40") and more:find(":0|t|cffffffff2|r"), more)
end)

test("polished box: +N more box counts what comes after this click", function()
    supplied()
    UNITS.player.auras = { 10157 }          -- armor missing
    ITEMS[8079] = 6 ITEMS[8076] = 3         -- water and food low
    act()
    eq(button.queue._shown, true, "box shown")
    eq(button.queue.text._text, "+2 more", "armor now, then water and food")
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    eq(button.who._text, "|cffffd100Conjure Water|r", "water next")
    eq(button.queue.text._text, "+1 more", "food after it")
    ITEMS[8079] = 40
    act()
    eq(button.queue._shown, false, "food is the last one: no box")
end)

test("polished box: all set is green with no box", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    eq(button.who._text, "|cff40e040All set|r", "green")
    eq(button.queue._shown, false, "no box")
end)

test("polished box: buff line 2 names the spell, not the count", function()
    reset()
    ITEMS[17020] = 0
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    UNITS.party2 = { name = "B", class = "WARLOCK", level = 60 }
    act()
    eq(button.more._text, "Arcane Intellect", "spell under the name")
    eq(button.queue.text._text, "+2 more", "the other two")
end)

test("supplies: out-of-range buff lets you conjure meanwhile", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Far", class = "PRIEST", level = 60, far = true }
    ITEMS[8079] = 0
    local attr = act()
    eq(attr.spell, "Conjure Water", "spell")
end)

test("supplies: in combat the button stays put", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8079] = 0
    act()
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    COMBAT = true
    eq(button._attr.spell, "Conjure Water", "still conjures in combat")
    COMBAT = false
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
end)

test("supplies: tooltip lists supplies and reagents", function()
    supplied()
    for _, id in ipairs({ 23028, 3567, 11417 }) do KNOWN[id] = true end
    ITEMS[17031] = 2
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    QB.ShowTooltip(button)
    local all = table.concat(GameTooltip.lines, "\n")
    assert(all:find("Water: |cffffffff40|r / 20"), all)
    assert(all:find("Rune of Teleportation: |cffff5555" .. "2|r / 5"), all)
end)

test("city reminder: once per visit, only when something is low", function()
    supplied()
    KNOWN[3567] = true
    ITEMS[17031] = 2
    wipe(CHAT)
    ZONE = "Orgrimmar"
    ns.Supplies:CheckCity()
    ns.Supplies:CheckCity()
    local n = 0
    for _, m in ipairs(CHAT) do if tostring(m):find("Buy reagents: Rune of Teleportation 2/5") then n = n + 1 end end
    eq(n, 1, "reminded once")
    ZONE = "Durotar"
    ns.Supplies:CheckCity()
    ZONE = "Orgrimmar"
    ns.Supplies:CheckCity()
    n = 0
    for _, m in ipairs(CHAT) do if tostring(m):find("Buy reagents") then n = n + 1 end end
    eq(n, 2, "again on the next visit")
    ZONE = "Durotar"
    ns.Supplies:CheckCity()
    ITEMS[17031] = 10
    ZONE = "Orgrimmar"
    wipe(CHAT)
    ns.Supplies:CheckCity()
    eq(#CHAT, 0, "nothing low, no reminder")
    ZONE = "Durotar"
    ns.Supplies:CheckCity()
    ITEMS[17031] = 0
    ns.db.cityReminder = false
    ZONE = "Orgrimmar"
    ns.Supplies:CheckCity()
    eq(#CHAT, 0, "reminder off")
    ZONE = "Elwynn Forest"
    ns.Supplies:CheckCity()
end)

test("city reminder: Arcane Powder is off by default", function()
    supplied()
    ITEMS[17020] = 0
    eq(ns.db.keep.powder, 0, "default")
    eq(ns.Supplies.ReminderText(), nil, "no powder reminder")
end)

test("city reminder: reagents for spells you don't know are ignored", function()
    supplied()
    ITEMS[17032] = 0 ITEMS[17020] = 0
    KNOWN[23028] = nil
    eq(ns.Supplies.ReminderText(), nil, "no portals or Brilliance known")
end)

test("/magekit keep sets a threshold", function()
    supplied()
    SlashCmdList.MAGEKIT("keep water 35")
    eq(ns.db.keep.water, 35, "water")
    SlashCmdList.MAGEKIT("keep portal 99")
    eq(ns.db.keep.portal, 20, "capped")
end)

test("options pages: every page draws without errors", function()
    supplied()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    eq(#panels, 4, "MageKit, Buffs, Supplies, XP bonus")
    for _, panel in ipairs(panels) do panel._scripts.OnShow(panel) end
end)

-- XP bonus: cooked food, sleeping bag, camp tent while leveling
local PIE, BAG, TENT = 8950, 211527, 279978
local function leveling()
    supplied()
    UNITS.player.level = 40
    UNITS.player.auras = { ARMOR, 10157 }
    RESTED = 500
    ITEMS[PIE] = 5 BAGS[1] = PIE REQ[PIE] = 35 ITEM_NAMES[PIE] = "Cherry Pie"
    TOOLTIPS[PIE] = "Use: Restores health. If you spend at least 10 seconds eating you will become well fed."
end

test("xp: no Well Fed, cooked food in bags: eat it", function()
    leveling()
    local attr, a = act()
    eq(attr.type, "item", "type") eq(attr.item, "item:" .. PIE, "item")
    eq(a.xp.xp.key, "food", "food")
    eq(button.more._text, "XP bonus: +5% kill XP", "text")
end)

test("xp: Well Fed up, or eating, or at max level: nothing", function()
    leveling()
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    eq(act().type, nil, "well fed")
    leveling()
    UNITS.player.level = 60
    eq(act().type, nil, "max level")
end)

test("xp: conjured food never counts, and the highest level food you can eat wins", function()
    leveling()
    ITEMS[8076] = 20 BAGS[2] = 8076 TOOLTIPS[8076] = "Use: Restores health."
    ITEMS[13931] = 2 BAGS[3] = 13931 REQ[13931] = 45 TOOLTIPS[13931] = "well fed"
    ITEMS[3220] = 2 BAGS[4] = 3220 REQ[3220] = 20 TOOLTIPS[3220] = "well fed"
    eq(act().item, "item:" .. PIE, "pie (35) over 20, not the level 45 one")
end)

test("xp: supplies come first, then XP", function()
    leveling()
    ITEMS[8079] = 0
    eq(act().spell, "Conjure Water", "water first")
end)

test("xp: sleeping bag when its buff is missing and it is ready", function()
    leveling()
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    ITEMS[BAG] = 1 BAGS[2] = BAG
    eq(act().item, "item:" .. BAG, "bag")
    COOLDOWNS[BAG] = 600
    eq(act().type, nil, "cooling down")
end)

test("xp: camp tent only at a campfire, with low rested XP and no Boosted Rest", function()
    leveling()
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    ITEMS[TENT] = 1 BAGS[2] = TENT
    RESTED = 10
    eq(act().type, nil, "no campfire")
    UNITS.player.auras[4] = 7353
    eq(act().item, "item:" .. TENT, "at the fire")
    UNITS.player.debuffs = { 1229451 }
    eq(act().type, nil, "boosted rest")
    UNITS.player.debuffs = nil
    RESTED = 900
    eq(act().type, nil, "plenty rested")
end)

test("xp: table per place and /magekit xp off", function()
    leveling()
    INSTANCE = "raid"
    eq(act().type, nil, "off in raids by default")
    INSTANCE = nil
    SlashCmdList.MAGEKIT("xp off")
    eq(act().type, nil, "all off")
    SlashCmdList.MAGEKIT("xp on")
    eq(act().item, "item:" .. PIE, "back on")
end)

test("xp: tooltip lists the bonuses", function()
    leveling()
    act()
    QB.ShowTooltip(button)
    local text = table.concat(GameTooltip.lines, "\n")
    assert(text:find("XP bonus:"), text)
    assert(text:find("Well Fed %(cooked food%): |cffff5555missing"), text)
end)

test("options button on a non-mage: a message, no error", function()
    local saved = ns
    ns = {}
    load()
    MageKitDB = {}
    -- PLAYER_LOGIN never builds anything for a non-mage, so Options:Open has no panel
    MageKit_OpenOptions()
    local said = CHAT[#CHAT] or ""
    assert(said:find("only runs on mages"), said)
    ns = saved
end)

io.write(("\n%d tests, %d failed\n"):format(count, failures))
return failures == 0
