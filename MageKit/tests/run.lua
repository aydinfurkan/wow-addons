-- MageKit tests: what Quick Buff casts, on whom, and when. Run: python3 tests/run.py
dofile(HERE .. "/stub.lua")

local ns = {}
local function load()
    for _, f in ipairs({ "Util.lua", "Glass.lua", "Figure.lua", "Effects.lua", "Theme.lua", "Themes.lua", "Buffs.lua", "Decurse.lua", "CurseSquares.lua", "QuickBuff.lua", "TargetBuff.lua", "Consumables.lua", "Supplies.lua", "XP.lua", "FoodList.lua", "Range.lua", "Barrier.lua", "ArcaneBlast.lua", "Scrolls.lua", "Trade.lua", "Overlay.lua", "Portals.lua", "Welcome.lua", "News.lua", "Minimap.lua", "Options.lua", "Core.lua" }) do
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
    168, 7300, 7301, 1008, 8455, 10169, 10170, 604, 8450, 8451, 10173, 10174, 475 }
local ARMOR = 22783
-- The tests were written against the first defaults; Furkan's own set-up became
-- the defaults later (checked in "defaults: Furkan's set-up"). Put the old ones
-- back so each test keeps meaning what it says.
local function classicWorld()
    local db = ns.db
    db.when = {}
    for _, k in ipairs({ "intellect", "brilliance", "mage" }) do
        db.when[k] = { solo = true, group = true, dungeon = true, raid = true, pvp = true }
    end
    for _, g in pairs(db.gemWhen) do for _, c in ipairs(ns.CONTEXTS) do g[c] = true end end
    db.keep.water, db.keep.food = 20, 20
    db.range.style, db.range.aeCount = "text", false
    db.range.novaPoint = { "CENTER", "UIParent", "CENTER", 0, -92 }
    db.barrier.showTimer = true
    db.barrier.sides = { ice = "right", mana = "left", fire = "left", frost = "left" }
    db.blast.number, db.blast.castBar = true, false
end

local function reset()
    wipe(UNITS) RAID = nil TARGET = nil INSTANCE = nil COMBAT = false wipe(KNOWN) wipe(ITEMS) wipe(CHAT) wipe(MACROS) wipe(COOLDOWNS) wipe(BAGS) wipe(TOOLTIPS) wipe(REQ) wipe(ITEM_NAMES) RESTED = nil
    for _, id in ipairs(ALL_RANKS) do KNOWN[id] = true end
    ITEMS[17020] = 20
    UNITS.player = { name = "Me", class = "MAGE", level = 60, auras = { ARMOR } }
    ns.ResetSettings()
    classicWorld()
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
local slash = SlashCmdList.MAGEKIT   -- (a later test loads a second copy, which takes the command over)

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

test("raid: one Brilliance covers every raid group (Forever)", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.raid1 = UNITS.player
    RAID = { { unit = "raid1", subgroup = 1 } }
    for i = 2, 6 do  -- one person missing it in each of groups 2 to 6
        UNITS["raid" .. i] = { name = "G" .. i, class = "PRIEST", level = 60, far = i == 2 }
        RAID[i] = { unit = "raid" .. i, subgroup = i }
    end
    local attr, a = act()
    eq(attr.spell, "Arcane Brilliance", "spell")
    eq(a.groupSize, 4, "all in range count together")
    eq(attr.unit, "raid3", "cast on the first one in range")
    eq(button.who:GetText():find("group") == nil, true, "no group number")
    eq(button.more:GetText(), "Whole raid", "says who gets it")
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

test("only out-of-range people need a buff: nothing to cast on them", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Far", class = "PRIEST", level = 60, far = true }
    local attr, a = act()
    eq(attr.type, nil, "no cast")
    eq(a, nil, "no action")
end)

test("range: the spell check says nothing, the party range check decides", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Far", class = "PRIEST", level = 60 }
    local isr = IsSpellInRange
    IsSpellInRange = function() return nil end
    UnitInRange = function(u) return u ~= "party1", true end
    local attr = act()
    eq(attr.type, nil, "party1 out of range by UnitInRange")
    UnitInRange = function() return true, true end
    attr = act()
    eq(attr.unit, "party1", "in range")
    IsSpellInRange, UnitInRange = isr, nil
end)

test("low-level target gets a rank it can take", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 10 }
    local attr, a = act()
    eq(attr.spell, 1460, "level 10: cast by the rank's spell id")
    eq(a.spell, "Arcane Intellect(Rank 2)", "shown with the rank")
    UNITS.party1.level = 20
    attr = act()
    eq(attr.spell, 1461, "level 20")
    UNITS.party1.level = 46
    attr = act()
    eq(attr.spell, "Arcane Intellect", "level 46 takes the top rank")
end)

test("downranking only uses ranks I know", function()
    reset()
    KNOWN[1461] = nil  -- rank 3 not trained
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 20 }
    eq(act().spell, 1460, "falls back to rank 2")
end)

test("Amplify Magic is downranked too", function()
    reset()
    ns.SetWhenAll(ns.db, "intellect", false) ns.SetWhenAll(ns.db, "brilliance", false)
    ns.SetWhenAll(ns.db, "amplify", true)
    UNITS.party1 = { name = "Lowbie", class = "PRIEST", level = 25 }
    UNITS.player.auras = { ARMOR, 10170 }
    eq(act().spell, 8455, "level 25")
end)

test("unreadable auras: not counted as missing", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Hidden", class = "PRIEST", level = 60, auras = { "hidden" } }
    eq(act().type, nil, "nothing to cast")
end)

test("warriors get no Arcane Intellect", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "W", class = "WARRIOR", level = 60 }
    eq(act().type, nil, "nothing to cast")
end)

test("combat: something to do: the box says In combat and the click does nothing", function()
    reset()
    UNITS.player.auras = { ARMOR }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    eq(act().spell, "Arcane Intellect", "before combat")
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")  -- fires just before the lockdown
    COMBAT = true
    eq(button._attr.type, nil, "no cast in combat")
    eq(button.more._text, "In combat", "says so under the name")
    eq(button.lock._shown, true, "lock in the box")
    eq(button.icon._shown, true, "the action stays in view")
    eq(button.icon._desat, true, "greyed out")
    eq(button.allset._shown, false, "no big In combat text")
    QB:Refresh()  -- the ticker / an aura change in combat must not touch it
    button._scripts.PreClick(button)
    eq(button._attr.type, nil, "still nothing")
    COMBAT = false
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
    QB:Refresh()
    eq(button._attr.spell, "Arcane Intellect", "back after combat")
    eq(button.lock._shown, false, "lock gone")
    eq(button.icon._desat, false, "color back")
end)


test("secret frame sizes and positions (Forever) never error and fall back", function()
    reset()
    local function secretFrame()
        local o = CreateFrame("StatusBar")
        for _, m in ipairs({ "GetWidth", "GetLeft", "GetRight", "GetTop", "GetBottom", "GetEffectiveScale", "GetStringWidth" }) do
            o[m] = function() return SECRET end
        end
        return o
    end
    PlayerFrameHealthBar = secretFrame()
    PlayerPortrait = secretFrame()
    local oldW = button.GetWidth
    button.GetWidth = function() return SECRET end
    local ok, err = pcall(function() QB:Refresh() end)
    UNITS.party1 = { name = "Tank", class = "WARRIOR", level = 60, auras = {} }
    CompactPartyFrameMember1 = secretFrame()
    local ok2, err2 = pcall(function() QB:Refresh() end)
    PlayerFrameHealthBar, PlayerPortrait, CompactPartyFrameMember1 = nil, nil, nil
    button.GetWidth = oldW
    assert(ok, "solo: " .. tostring(err))
    assert(ok2, "party: " .. tostring(err2))
end)

test("button: only Shift+drag moves it, and that unpins it", function()
    reset()
    local moved = 0
    button.StartMoving = function() moved = moved + 1 end
    IsShiftKeyDown = function() return false end
    button._scripts.OnDragStart(button)
    eq(moved, 0, "plain drag does nothing")
    eq(ns.db.anchor, "party", "still pinned")
    IsShiftKeyDown = function() return true end
    button._scripts.OnDragStart(button)
    eq(moved, 1, "shift+drag moves")
    eq(ns.db.anchor, "free", "unpinned")
    button._scripts.OnDragStop(button)
    IsShiftKeyDown, button.StartMoving = nil, nil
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
    eq(#MACROS, 3, "three macros")
    assert(GetMacroIndexByName("MK Portals") > 0, "portals macro")
    eq(body("MK Portals"), "/magekit portals", "portals body")
    eq(body("MK Mana"), "#showtooltip\n/use item:13444", "mana body")
    SlashCmdList.MAGEKIT("macros")
    eq(#MACROS, 3, "no duplicates")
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
    assert(said:find("No room for MK Portals, MK Health, MK Mana"), said)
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

test("supplies: water and food only where you ticked them", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8079] = 0
    eq(act().spell, "Conjure Water", "ticked everywhere by default")
    ns.db.supplyWhen.water.solo = nil
    eq(act().type, nil, "not solo")
    local water = ns.Supplies.InfoItems()[2]
    eq(water.low, false, "the All set box doesn't call it low") eq(water.spell, "Conjure Water", "but a click still makes some")
    INSTANCE = "party"
    eq(act().spell, "Conjure Water", "still in dungeons")
    INSTANCE = nil
    local db = {}
    ns.Supplies.MigrateWhen(db)
    eq(db.supplyWhen.food.raid, true, "an old save keeps conjuring everywhere")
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
    eq(#button.counts.items, 0, "no counts for a mage who can't conjure")
end)

test("supplies: all set shows water, food and gem counts", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    local who, more = button.who._text, button.more._text
    eq(who, "", "no words when all set")
    local items = button.counts.items
    eq(#items, 3, "gem, water, food")
    eq(items[1].count, 2, "gems") eq(items[2].count, 40, "water")
    eq(button.counts.slots[2].text._text, "40", "water slot")
    -- water and food conjure when clicked; the gem only shows its count
    eq(button.counts.slots[1]._attr.spell, nil, "gem part: no click")
    eq(button.counts.slots[2]._attr.spell, "Conjure Water", "water part")
    eq(button.counts.slots[3]._attr.spell, "Conjure Food", "food part")
    local r, g, b = button._backdropColor and unpack(button._backdropColor) or nil
    if r then assert(g > r and g > b, "green background") end
end)

test("polished box: the box shows icons of what comes after this click", function()
    button.GetWidth = function() return 200 end
    supplied()
    UNITS.player.auras = { 10157 }          -- armor missing
    ITEMS[8079] = 6 ITEMS[8076] = 3         -- water and food low
    act()
    eq(button.queue._shown, true, "box shown")
    eq(#button.queue.list, 2, "armor now, then water and food")
    eq(button.queue.text._text, "+2 more", "text after the icons")
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    eq(button.who._text, "|cfff2d27aConjure Water|r", "water next")
    eq(#button.queue.list, 1, "food after it")
    eq(button.queue.icons[2]._shown, false, "second icon hidden again")
    ITEMS[8079] = 40
    act()
    eq(button.queue._shown, false, "food is the last one: no box")
    button.GetWidth = nil
end)

test("all set: only the counts, in a grey outline, no text", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    eq(button.who._text, "", "no spell text")
    eq(button.icon._shown, false, "no icon")
    eq(button.allset._shown, false, "no All set text")
    eq(button.counts._shown, true, "counts in the box")
    eq(button.outline.shown, true, "grey outline")
    eq(button.halo._shown, false, "no glow or fill behind it")
    for _, slot in ipairs(button.counts.slots) do
        if slot._shown and slot.key == "gem" then eq(slot._attr.type, nil, "gem count is not clickable") end
        if slot._shown and slot.key == "water" then eq(slot._attr.type, "spell", "water still conjures") end
    end
    eq(button.queue._shown, false, "no box")
end)

test("glass: the look follows the state, and the box joins the row under it", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    eq(button.look, "set", "All set: grey outline")
    eq(button.panel.corners.BOTTOMLEFT.round, true, "counts sit inside the box: round all round")
    reset()
    UNITS.player.auras = { ARMOR }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    act()
    eq(button.look, "normal", "something to do: soft shadow")
    eq(button.outline.shown, false, "no outline")
    eq(button.halo._shown, true, "shadow back")
    eq(button.panel.corners.BOTTOMLEFT.round, not button.queue._shown, "round bottom only when nothing is under it")
    local haloSet = button.halo.SetColor
    local glowColor
    button.halo.SetColor = function(self, r, g, b, a) glowColor = { r, g, b, a } return haloSet(self, r, g, b, a) end
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    button.halo.SetColor = haloSet
    eq(button.look, "combat", "In combat: red tint")
    eq(glowColor[1] + glowColor[2] + glowColor[3], 0, "In combat: plain dark shadow, no red glow")
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
    QB:Refresh()
    eq(button.look, "normal", "back after combat")
end)

test("solo: smaller box, from your portrait to the end of your health bar", function()
    reset()
    UNITS.player.auras = { ARMOR }
    PlayerFrameHealthBar = CreateFrame("StatusBar")
    PlayerFrameHealthBar.GetWidth = function() return 120 end
    PlayerFrameHealthBar.GetRight = function() return 230 end
    PlayerPortrait = CreateFrame("Frame")
    PlayerPortrait.GetLeft = function() return 50 end
    local w
    button.SetWidth = function(_, v) w = v end
    act()
    eq(button.h, 32, "shorter solo")
    eq(w, 180, "portrait left to health bar right")
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    act()
    eq(button.h, 36, "full height in a group")
    PlayerFrameHealthBar, PlayerPortrait = nil, nil
    button.SetWidth = nil
end)

test("polished box: buff line 2 names the spell, not the count", function()
    button.GetWidth = function() return 200 end
    reset()
    ITEMS[17020] = 0
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    UNITS.party2 = { name = "B", class = "WARLOCK", level = 60 }
    act()
    eq(button.more._text, "Arcane Intellect", "spell under the name")
    eq(#button.queue.list, 1, "one icon for the buff")
    eq(button.queue.list[1].count, 2, "the other two people")
    eq(button.queue.icons[1].count._text, 2, "count on the icon")
    button.GetWidth = nil
end)

test("supplies: out-of-range buff lets you conjure meanwhile", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "Far", class = "PRIEST", level = 60, far = true }
    ITEMS[8079] = 0
    local attr = act()
    eq(attr.spell, "Conjure Water", "spell")
end)

test("supplies: in combat no conjure click either", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    ITEMS[8079] = 0
    act()
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    COMBAT = true
    eq(button._attr.type, nil, "no click in combat")
    COMBAT = false
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
end)

test("combat: all set stays all set", function()
    supplied()
    UNITS.player.auras = { ARMOR, 10157 }
    act()
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    COMBAT = true
    eq(button.allset._text, "All set", "unchanged")
    eq(button.counts._shown, true, "strip stays")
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
    local names = {}
    for _, panel in ipairs(panels) do names[#names + 1] = panel.name end
    eq(table.concat(names, ", "), "MageKit, Macros, Quick Buff, Reminder, Range, Barrier, Arcane Blast, Scrolls, Trade, Spell Overlay", "a tab per feature, macros on top")
    for _, panel in ipairs(panels) do panel._scripts.OnShow(panel) end
end)

test("options tabs: each starts with Enable <feature>, wired to its switch", function()
    reset()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local saved = {
        ["Macros"] = function() return ns.db.macrosOn end,
        ["Quick Buff"] = function() return ns.db.shown end,
        ["Reminder"] = function() return ns.db.cityReminder end,
        ["Barrier"] = function() return ns.db.barrier.enabled end,
        ["Arcane Blast"] = function() return ns.db.blast.enabled end,
        ["Scrolls"] = function() return ns.db.scrolls.enabled end,
        ["Trade"] = function() return ns.db.trade.enabled end,
        ["Spell Overlay"] = function() return ns.db.overlay.enabled end,
    }
    for i = 2, #panels do
        local pg = panels[i]
        if pg.name ~= "Range" then
            eq(pg.enable.label._text, "Enable " .. pg.name, pg.name .. " switch text")
            eq(saved[pg.name](), true, pg.name .. " on by default")
            pg.enable._checked = false
            pg.enable._scripts.OnClick(pg.enable)
            eq(saved[pg.name](), false, pg.name .. " off")
            eq(pg.block._shown, true, pg.name .. " off: the rest of the tab is greyed and blocked")
            local save = ns.db.barrier.enabled
            ns.db.barrier.enabled = true
            panels[6]._scripts.OnShow(panels[6])
            eq(panels[6].block._shown, false, "Barrier on: nothing blocked")
            ns.db.barrier.enabled = save
        end
    end
    eq(panels[9].name, "Trade") eq(panels[9].text._text, ns.Trade.ABOUT.text, "the scroll's text")
    assert(panels[9].picture, "and its picture")
    eq(panels[9].levels._text, ns.Trade.ABOUT.levels)
    eq(panels[5].showRange.label._text, "Enable Range", "range switch first")
    reset()
end)

test("enable switches: each feature off does nothing", function()
    reset()
    supplied()
    ns.db.shown = false
    QB:Refresh()
    eq(button._attr.type, nil, "Quick Buff off: button casts nothing")
    ns.db.shown = true
    ns.db.macrosOn = false
    ns.Portals:Toggle()
    eq(ns.Portals:IsOpen(), false, "Macros off: portal wheel stays shut")
    ns.db.macrosOn = true
    reset()
end)

-- Order page: the player sets what Quick Buff does first
local function ids() local out = {} for _, st in ipairs(QB.Order()) do out[#out + 1] = st.id end return table.concat(out, " ") end

test("order: default is curses, buffs, supplies, then XP", function()
    reset()
    eq(ids(), "decurse buff:intellect buff:armor buff:magic conjure:gem conjure:water conjure:food xp:food xp:bag xp:tent", "order")
end)

test("order: water moved to the top is conjured before buffs", function()
    supplied()
    ITEMS[8079] = 6
    for _ = 1, 5 do QB.MoveStep("conjure:water", -1) end
    eq(QB.Order()[1].id, "conjure:water", "top")
    local attr = act()
    eq(attr.spell, "Conjure Water", "spell")
    QB.ResetOrder()
    attr = act()
    eq(attr.spell, "Arcane Intellect", "back to default")
end)

test("order: armor above intellect, and the queue follows the order", function()
    supplied()
    UNITS.player.auras = {}
    ITEMS[8079] = 6
    QB.MoveStep("buff:armor", -1)
    local attr, a = act()
    eq(attr.spell, "Mage Armor", "armor first")
    local q = QB.Queue(QB:Scan(), a)
    eq(#q >= 2, true, "queue")
    eq(q[#q].icon, ns.Supplies.Conjured(ns.Supplies.CONJURE[2]).icon, "water last")
end)

test("order: edge moves refused, an old saved order gets new steps in place", function()
    reset()
    eq(QB.MoveStep("decurse", -1), false, "top can't go up")
    eq(QB.MoveStep("xp:tent", 1), false, "bottom can't go down")
    ns.db.order = { "conjure:food", "buff:intellect", "gone:step" }
    eq(ids(), "decurse conjure:food xp:food xp:bag xp:tent buff:intellect buff:armor buff:magic conjure:gem conjure:water", "merged after the step before them")
end)

-- Remove Lesser Curse: a step in the order, on per Solo / Group / Dungeon / Raid
test("decurse: a curse on you comes before your buffs", function()
    reset()
    UNITS.player.debuffs = { 1714 }
    local attr = act()
    eq(attr.spell, "Remove Lesser Curse", "spell")
    eq(attr.unit, "player", "on you")
    eq(button.more:GetText(), "Curse of Tongues", "names the curse")
    UNITS.player.debuffs = { 8122 }
    eq(act().spell, "Arcane Intellect", "magic is not a curse")
    UNITS.player.debuffs = nil
end)

test("decurse: party member in range, far ones wait, queue counts them", function()
    reset()
    UNITS.party1 = { name = "Tank", class = "WARRIOR", level = 60, auras = { 10157 }, debuffs = { 1714 } }
    UNITS.party2 = { name = "Heal", class = "PRIEST", level = 60, auras = { 10157 }, debuffs = { 1714 }, far = true }
    ns.db.groupThreshold = 5
    local attr, a = act()
    eq(attr.spell, "Remove Lesser Curse", "spell")
    eq(attr.unit, "party1", "the one in range")
    local q = QB.Queue(QB:Scan(), a)
    eq(q[1].icon, ns.Decurse.ICON, "queue starts with the far one")
    eq(q[1].count, 1, "one more cursed")
    UNITS.party1.debuffs = nil
    eq(act().spell ~= "Remove Lesser Curse", true, "far one can't be clicked")
end)

test("decurse: ticks per place, unlearned spell, order", function()
    reset()
    UNITS.player.debuffs = { 1714 }
    ns.Decurse.Set(ns.db, "solo", false)
    eq(act().spell ~= "Remove Lesser Curse", true, "off when solo")
    ns.Decurse.Set(ns.db, "solo", true)
    KNOWN[475] = nil
    eq(act().spell ~= "Remove Lesser Curse", true, "not learned")
    KNOWN[475] = true
    QB.MoveStep("decurse", 1)
    eq(act().spell, "Arcane Intellect", "moved below intellect")
    QB.ResetOrder()
    eq(act().spell, "Remove Lesser Curse", "back on top")
    UNITS.player.debuffs = nil
end)

test("quick buff page: one box per step, laid out in your order", function()
    reset()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local page = panels[3]
    page._scripts.OnShow(page)
    local n = 0
    for _ in pairs(page.boxes) do n = n + 1 end
    eq(n, #QB.Steps(), "a box per step")
    eq(page.boxes["decurse"].index, 1, "curses first")
    eq(page.boxes["buff:intellect"].index, 2, "then intellect")
    eq(page.boxes["conjure:gem"].h > page.boxes["conjure:water"].h, true, "gem box holds a row per gem")
    page.boxes["conjure:water"].down._scripts.OnClick()
    eq(QB.Order()[6].id, "conjure:food", "arrow moved water down")
    eq(page.boxes["conjure:water"].index, 7, "box follows")
    QB.ResetOrder()
end)

test("quick buff page: the wheel glides instead of jumping", function()
    reset()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local sc = panels[3].scroll
    local pos = 0
    sc.GetVerticalScroll = function() return pos end
    sc.SetVerticalScroll = function(_, v) pos = v end
    sc.GetVerticalScrollRange = function() return 300 end
    sc._scripts.OnMouseWheel(sc, -1)
    sc._scripts.OnMouseWheel(sc, -1)
    eq(pos, 0, "nothing moves at once")
    sc._scripts.OnUpdate(sc, 0.016)
    eq(pos > 0 and pos < 104, true, "part of the way")
    for _ = 1, 200 do if sc._scripts.OnUpdate then sc._scripts.OnUpdate(sc, 0.016) end end
    eq(pos, 104, "two notches = four rows")
    eq(sc._scripts.OnUpdate, nil, "stops when there")
    for _ = 1, 20 do sc._scripts.OnMouseWheel(sc, -1) end
    for _ = 1, 400 do if sc._scripts.OnUpdate then sc._scripts.OnUpdate(sc, 0.016) end end
    eq(pos, 300, "stops at the bottom")
end)

local function dragPage()
    reset()
    QB.ResetOrder()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local page = panels[3]
    page._shown = true
    page._scripts.OnShow(page)
    page.GetEffectiveScale = function() return 1 end
    -- the table's top edge is at 1000 on the screen, scrolled by `at`
    local at = 0
    page.scroll.GetVerticalScroll = function() return at end
    page.scroll.SetVerticalScroll = function(_, v) at = v end
    page.scroll.GetVerticalScrollRange = function() return 200 end
    page.scroll.GetTop = function() return 1000 end
    page.scroll.GetBottom = function() return 400 end
    page.content.GetTop = function() return 1000 + at end
    IsMouseButtonDown = function() return true end
    return page, function() return at end
end
local function settle(page)
    for _ = 1, 300 do
        if not page._scripts.OnUpdate then return end
        page._scripts.OnUpdate(page, 0.016)
    end
    error("never settles")
end

test("quick buff page: drag a step to a new place", function()
    local page = dragPage()
    local box, gem = page.boxes["buff:intellect"], page.boxes["conjure:gem"]
    local cy = 1000 - box.y - 10          -- hold it 10 below its top edge
    GetCursorPosition = function() return 500, cy end
    box._scripts.OnMouseDown(box, "LeftButton")
    local start, gemAt = box.y, gem.y
    cy = cy - 7
    page._scripts.OnUpdate(page, 0.016)
    eq(box.y, start + 7, "follows the cursor exactly")
    eq(QB.Order()[2].id, "buff:intellect", "a small move changes nothing")
    cy = 1000 - (gem.goal + gem.h) + box.h - 10 -- past the middle of the tall gem box
    page._scripts.OnUpdate(page, 0.016)
    eq(QB.Order()[5].id, "buff:intellect", "below the gem")
    eq(gem.y < gemAt and gem.y > gem.goal, true, "the gem box glides up, it doesn't jump")
    -- holding still doesn't flip it back and forth
    for _ = 1, 60 do page._scripts.OnUpdate(page, 0.016) eq(QB.Order()[5].id, "buff:intellect", "stays put") end
    eq(gem.y, gem.goal, "the gem box arrived")
    box._scripts.OnMouseUp(box)
    settle(page)
    eq(box.y, box.goal, "the dropped box glides into its place")
    IsMouseButtonDown = nil
    QB.ResetOrder()
end)

test("quick buff page: arrows glide, and dragging at the edge scrolls the table", function()
    local page, at = dragPage()
    local box = page.boxes["buff:intellect"]
    local y = box.y
    box.down._scripts.OnClick()
    eq(box.y, y, "not there at once")
    settle(page)
    eq(box.y, box.goal, "then in its place") eq(box.y > y, true, "further down")
    local cy = 1000 - box.y - 10
    GetCursorPosition = function() return 500, cy end
    box._scripts.OnMouseDown(box, "LeftButton")
    page._scripts.OnUpdate(page, 0.1)
    eq(at(), 0, "no scrolling in the middle")
    cy = 405
    for _ = 1, 100 do page._scripts.OnUpdate(page, 0.1) end
    eq(at(), 200, "scrolls down to the end")
    cy = 999
    for _ = 1, 100 do page._scripts.OnUpdate(page, 0.1) end
    eq(at(), 0, "and back up") eq(QB.Order()[1].id, "buff:intellect", "first place")
    IsMouseButtonDown = function() return false end
    settle(page)
    eq(box.y, 0, "released: at the top")
    IsMouseButtonDown = nil
    QB.ResetOrder()
end)

test("combat: settings still change, layout and new macros wait for combat to end", function()
    reset()
    COMBAT = true
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    SlashCmdList.MAGEKIT("target off")
    eq(ns.db.targetButton, false, "setting saved in combat")
    local made = 0
    local real = ns.CreateMacros
    ns.CreateMacros = function() made = made + 1 end
    ns.PickupMacro("portals")
    eq(made, 0, "not made in combat")
    COMBAT = false
    f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
    eq(made, 1, "made when combat ends")
    ns.CreateMacros = real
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
    eq(a.xp.key, "food", "food")
    eq(button.more._text, "XP bonus: +5% kill XP", "text")
end)

test("xp: Well Fed up, or eating, or at max level: nothing", function()
    leveling()
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    eq(act().type, nil, "well fed")
    leveling()
    UNITS.player.level = 60
    eq(act().type, nil, "max level: a pie has no caster stats")
end)

test("xp: conjured food never counts, and the highest level food you can eat wins", function()
    leveling()
    ITEMS[8076] = 20 BAGS[2] = 8076 TOOLTIPS[8076] = "Use: Restores health."
    ITEMS[13931] = 2 BAGS[3] = 13931 REQ[13931] = 45 TOOLTIPS[13931] = "well fed"
    ITEMS[3220] = 2 BAGS[4] = 3220 REQ[3220] = 20 TOOLTIPS[3220] = "well fed"
    eq(act().item, "item:" .. PIE, "pie (35) over 20, not the level 45 one")
end)

-- Right after login the game can hand out a tooltip without its "Use:" text.
test("xp: food whose tooltip loaded late is still found", function()
    leveling()
    local STEW = 990002
    UNITS.player.level = 51
    ITEMS[PIE] = nil
    ITEMS[STEW] = 5 BAGS[1] = STEW REQ[STEW] = 35 ITEM_NAMES[STEW] = "New Stew"
    TOOLTIPS[STEW] = "Requires Level 35"
    eq(act().type, nil, "no Use: text yet")
    TOOLTIPS[STEW] = "Use: If you spend at least 10 sec eating, you will become well fed and gain 22 Spell Damage for 15 min."
    advance(1)
    eq(act().item, "item:" .. STEW, "found once the text is there")
end)

test("xp: food on the list needs no tooltip, in any language", function()
    leveling()
    UNITS.player.level = 51
    ITEMS[PIE] = nil
    ITEMS[6887] = 5 BAGS[1] = 6887 REQ[6887] = 35 ITEM_NAMES[6887] = "Gefleckter Gelbschwanz"
    eq(act().item, "item:6887", "no tooltip at all")
    -- the buffs in the game's language stop it from eating again
    NAMES_EXTRA[1249520], NAMES_EXTRA[1129] = "Satt", "Essen"
    UNITS.player.auras = { ARMOR, 10157, 1129 }
    eq(act().type, nil, "eating")
    UNITS.player.auras = { ARMOR, 10157, 1249520 }
    eq(act().type, nil, "well fed")
    NAMES_EXTRA[1249520], NAMES_EXTRA[1129] = nil, nil
end)

test("xp: spell damage food first, then the other caster stats, then the highest level", function()
    leveling()
    UNITS.player.level = 59
    local function carry(id, req) ITEMS[id] = 5 BAGS[#BAGS + 1] = id REQ[id] = req end
    carry(250071, 45)                       -- +20 Strength
    eq(act().item, "item:250071", "level 45 over the level 35 pie")
    carry(249876, 45) eq(act().item, "item:249876", "+20 Spirit over Strength")
    carry(5095, 5) eq(act().item, "item:249876", "+1 spell damage doesn't beat it")
    carry(250066, 45) eq(act().item, "item:250066", "+20 Intellect")
    carry(6887, 35) eq(act().item, "item:6887", "+22 spell damage")
    carry(13935, 60) eq(act().item, "item:6887", "not one above your level")
end)

test("xp: each food group has its own ticks", function()
    leveling()
    ITEMS[6887] = 5 BAGS[2] = 6887 REQ[6887] = 35
    ns.db.foodWhen.spell.solo = nil
    eq(act().item, "item:" .. PIE, "spell damage food off: the pie, an unlisted food, is in Other")
    ns.db.foodWhen.other.solo = nil
    eq(act().type, nil, "both off")
    QB.ShowTooltip(button)
    assert(table.concat(GameTooltip.lines, "\n"):find("no food you ticked in your bags"), "says why")
    ns.db.foodWhen.spell.solo = true
    eq(act().item, "item:6887", "spell damage back on")
    for _, g in ipairs(ns.XP.FOOD_GROUPS) do ns.db.foodWhen[g.key].solo = nil end
    eq(ns.XP.Wanted("food", "solo"), false, "no group: food is off")
end)

test("xp: an old save's one food row becomes the ticks of every group", function()
    local db = { xpTentOff = true, xpWhen = { food = { raid = true } } }
    ns.XP.Migrate(db)
    for _, g in ipairs(ns.XP.FOOD_GROUPS) do
        eq(db.foodWhen[g.key].raid, true, g.key) eq(db.foodWhen[g.key].solo, nil, g.key)
    end
    db.foodWhen.spell.raid = nil
    ns.XP.Migrate(db)
    eq(db.foodWhen.spell.raid, nil, "your later choice stays")
    db = { xpTentOff = true, xpWhen = {} }
    ns.XP.Migrate(db)
    eq(next(db.foodWhen.other), nil, "food was off: stays off")
end)

test("xp: the table marks the rows that stop at max level", function()
    leveling()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local page = panels[3]
    local food, bag = page.boxes["xp:food"].rows, page.boxes["xp:bag"].rows
    ns.Options.RefreshAll()
    UNITS.player.level = 60
    ns.Options.RefreshAll()
    eq(bag[1].get("solo"), false, "no ticks at 60") eq(food[5].get("solo"), false, "other food too")
    bag[1].boxes[1]._scripts.OnEnter(bag[1].boxes[1])
    local red = {}
    bag[1].boxes[1].GetCheckedTexture = function() return { SetDesaturated = function() end, SetVertexColor = function(_, _, g) red.g = g end } end
    bag[1].set("solo", true)
    ns.Options.RefreshAll()
    eq(bag[1].get("solo"), true, "ticked by hand") eq(bag[1].get("group"), false) eq(food[5].get("solo"), false, "each on its own")
    eq(red.g, .15, "a red tick")
    bag[1].boxes[1]._scripts.OnEnter(bag[1].boxes[1])
    assert(GameTooltip.lines[1]:find("only helps XP"), "warns on hover")
    UNITS.player.level = 40
    eq(bag[1].get("group"), true, "your ticks below 60 are untouched")
    ns.Options.RefreshAll()
    eq(red.g, 1, "normal ticks while leveling")
    eq(food[1].xpOnly, nil, "spell damage food keeps working")
end)

test("food list: tabs, search, bags, levels and the food eaten next", function()
    leveling()
    ns.db.foodWhen.spell.solo = true
    local L = ns.FoodList
    local n = {}
    for _, g in ipairs(ns.XP.FOOD_GROUPS) do n[#n + 1] = #L.Foods(g.key) end
    eq(table.concat(n, " "), "8 17 9 24 52", "foods per group")
    eq(#L.Foods(), 110, "all of them") eq(L.Foods("spell")[1].amount, 28, "best first")
    ITEMS[6887] = 5 BAGS[1] = 6887 REQ[6887] = 35 ITEM_NAMES[6887] = "Spotted Yellowtail"
    SlashCmdList.MAGEKIT("foods")
    eq(L.frame._shown, true, "opens")
    local function shown() local c = 0 for _, r in ipairs(L.rows) do if r._shown then c = c + 1 end end return c end
    local function row(id) for _, r in ipairs(L.rows) do if r._shown and r.id == id then return r end end end
    eq(shown(), 8, "spell damage tab first")
    local fish, omelet = row(6887), row(L.Foods("spell")[1].id)
    eq(fish.name._text, "Spotted Yellowtail") eq(fish.note._text, "+22 spell damage")
    eq(fish.count._text, "x5") eq(fish.level._text, "35") eq(fish.mark._shown, true, "eaten next")
    eq(L.card.name._text, "Spotted Yellowtail") eq(L.card.head._text, "Quick Buff eats next")
    eq(omelet.name._text, "...", "name not loaded yet") eq(omelet.count._text, "") eq(omelet.level._text, "")
    ITEM_NAMES[omelet.id] = "Monster Omelet"
    L.frame._scripts.OnUpdate(L.frame, 0.6)
    eq(omelet.name._text, "Monster Omelet", "filled in once the game has it")
    assert(L.foot._text:find("Solo"), L.foot._text)
    -- another tab, the search over all groups, and only what you carry
    L.tabs.stam._scripts.OnClick()
    eq(shown(), 24, "stamina")
    L.frame.search:SetText(" spotted ") L.frame.search._scripts.OnTextChanged(L.frame.search)
    eq(shown(), 1, "found in another group") eq(L.rows[1].id, 6887)
    L.frame.search:SetText("") L.frame.search._scripts.OnTextChanged(L.frame.search)
    L.bags.GetChecked = function() return true end
    L.bags._scripts.OnClick(L.bags)
    eq(shown(), 0, "no stamina food in the bags") eq(L.empty._shown, true)
    L.bags.GetChecked = function() return false end
    L.bags._scripts.OnClick(L.bags)
    for id in pairs(ns.XP.FOOD_IDS) do ITEM_NAMES[id] = "Food" end
    L.frame._scripts.OnUpdate(L.frame, 0.6)
    eq(L.frame._scripts.OnUpdate, nil, "stops looking when all are there")
    -- nothing to eat: the best one for your level
    ITEMS[6887] = nil BAGS[1] = nil
    L:Refresh()
    assert(L.card.head._text:find("Best for your level"), L.card.head._text)
    L.tabs.spell._scripts.OnClick()
    L:Toggle()
    eq(L.frame._shown, false, "closes")
end)

test("xp: at max level only caster food, and no sleeping bag", function()
    leveling()
    UNITS.player.level = 60
    ITEMS[BAG] = 1 BAGS[2] = BAG
    ITEMS[250071] = 5 BAGS[3] = 250071 REQ[250071] = 45
    eq(act().type, nil, "Strength food and the bag are left alone")
    ITEMS[6887] = 5 BAGS[4] = 6887 REQ[6887] = 35
    eq(act().item, "item:6887", "spell damage food")
    eq(button.more._text, "Well Fed: +22 spell damage", "text")
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    eq(act().type, nil, "well fed")
end)

test("xp: at max level the XP-only ones work once switched back on", function()
    leveling()
    UNITS.player.level = 60
    wipe(BAGS)
    ns.db.xpWhen.tent = { solo = true }
    ITEMS[250071] = 5 BAGS[1] = 250071 REQ[250071] = 45
    eq(act().type, nil, "all off")
    ns.XP.SetAtMax("other", "solo", true)
    eq(act().item, "item:250071", "Strength food")
    UNITS.player.auras = { ARMOR, 10157, 1243969 }
    ITEMS[BAG] = 1 BAGS[2] = BAG
    eq(act().type, nil, "the bag has its own switch")
    ns.XP.SetAtMax("bag", "solo", true)
    eq(act().item, "item:" .. BAG, "sleeping bag")
    ITEMS[BAG] = nil
    ITEMS[TENT] = 1 BAGS[2] = TENT
    UNITS.player.auras = { ARMOR, 10157, 1243969, ns.XP.COZY_FIRE }
    eq(act().type, nil)
    ns.XP.SetAtMax("tent", "solo", true)
    eq(act().item, "item:" .. TENT, "tent at a campfire")
end)

test("xp: items that are not buff food are read less and less often", function()
    leveling()
    BAGS[1] = 990001 TOOLTIPS[990001] = "Use: Restores health."
    local real, reads = C_TooltipInfo.GetItemByID, 0
    C_TooltipInfo.GetItemByID = function(id) reads = reads + 1 return real(id) end
    for _ = 1, 600 do advance(1) ns.XP.IsWellFedFood(990001) end
    C_TooltipInfo.GetItemByID = real
    assert(reads >= 10 and reads <= 20, "reads in 10 minutes: " .. reads)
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
    UNITS.player.auras[4] = 7353
    eq(act().type, nil, "off by default")
    SlashCmdList.MAGEKIT("xp on")
    ns.db.xpWhen.tent = { solo = true }
    UNITS.player.auras[4] = nil
    eq(act().type, nil, "no campfire")
    UNITS.player.auras[4] = 7353
    eq(act().item, "item:" .. TENT, "at the fire")
    UNITS.player.debuffs = { 1229451 }
    eq(act().type, nil, "boosted rest")
    UNITS.player.debuffs = nil
    RESTED = 900
    eq(act().type, nil, "plenty rested")
end)

test("xp: an old save with the tent on gets it turned off once", function()
    local db = { xpWhen = { food = { solo = true }, tent = { solo = true } } }
    ns.XP.Migrate(db)
    eq(db.xpWhen.tent.solo, nil, "tent off") eq(db.xpWhen.food.solo, true, "food kept")
    db.xpWhen.tent.solo = true
    ns.XP.Migrate(db)
    eq(db.xpWhen.tent.solo, true, "your later choice stays")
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

-- ---------------------------------------------------------------------------
-- Range: how far the enemy target is
-- ---------------------------------------------------------------------------

local Range = ns.Range
local RANGE_SPELLS = { [2136] = "Fire Blast", [116] = "Frostbolt", [133] = "Fireball", [118] = "Polymorph", [122] = "Frost Nova" }
local SPELL_YARDS = { ["Fire Blast"] = 20, ["Frostbolt"] = 30, ["Polymorph"] = 30, ["Fireball"] = 35 }
local DIST, ENEMY = nil, true
local realInRange, realCID, realCanAttack = IsSpellInRange, CheckInteractDistance, UnitCanAttack
local function enemyAt(yards, opts)
    reset()
    for id, n in pairs(RANGE_SPELLS) do NAMES_EXTRA[id] = n KNOWN[id] = true end
    UNITS.mob = { name = "Defias Pillager", class = "WARRIOR", level = 20 }
    TARGET = "mob"
    DIST, ENEMY = yards, true
    IsSpellInRange = function(spell, u)
        if DIST == SECRET then return SECRET end
        return (SPELL_YARDS[spell] and DIST <= SPELL_YARDS[spell]) and 1 or 0
    end
    CheckInteractDistance = function(u, i) if DIST == SECRET then return SECRET end return DIST <= (i == 2 and 8 or 28) end
    UnitCanAttack = function() return ENEMY end
    for _, fr in pairs(Range.frames) do fr._shown = false end
    Range:SetPreview(false)
    Range:Apply()
end
local function shown() return Range.frame._shown and Range.frame.label._text or nil end
local function state() return Range.band and Range.band.state end

test("range: edges are 8, 28 and your spells' ranges, each once", function()
    enemyAt(25)
    local ys = {}
    for _, e in ipairs(Range.Edges()) do ys[#ys + 1] = e.yards end
    eq(table.concat(ys, " "), "8 20 28 30 35")
end)

test("range: text shows your yard range in its color", function()
    enemyAt(5)  eq(shown(), "0-8 yd") eq(Range.band.close, true, "close")
    enemyAt(15) eq(shown(), "8-30 yd") eq(Range.band.color[2], Range.DEFAULT_BANDS[2].color[2], "green")
    enemyAt(25) eq(shown(), "8-30 yd")
    enemyAt(29) eq(shown(), "8-30 yd")
    enemyAt(33) eq(shown(), "30-35 yd")
    enemyAt(50) eq(shown(), "35+ yd") eq(Range.band.hi, nil)
end)

test("range: show text and show glow", function()
    enemyAt(25)
    eq(Range.frame.label._shown, true) eq(Range.frame.halo._shown, true)
    ns.db.range.showText = false ns.db.range.glow = false Range:Update()
    eq(Range.frame.label._shown, false, "text off: only the color") eq(Range.frame.halo._shown, false, "glow off")
end)

test("range: your own ranges and colors", function()
    enemyAt(25)
    ns.db.range.bands = { { to = 20, color = { 1, 0, 0 } }, { to = 28, color = { 0, 1, 0 } }, { color = { 0, 0, 1 } } }
    Range:Update() eq(shown(), "20-28 yd") eq(Range.band.color[2], 1, "green")
    enemyAt(5)
    ns.db.range.bands = { { to = 20, color = { 1, 0, 0 } }, { color = { 0, 0, 1 } } }
    Range:Update() eq(shown(), "0-20 yd")
    enemyAt(31) ns.db.range.bands = { { to = 20, color = { 1, 0, 0 } }, { color = { 0, 0, 1 } } }
    Range:Update() eq(shown(), "20+ yd")
    enemyAt(15) ns.db.range.bands = { { to = 12, color = { 1, 0, 0 } }, { to = 25, color = { 0, 1, 0 } }, { color = { 0, 0, 1 } } }
    Range:Update() eq(shown(), "12-25 yd", "any yards: rounds up to the next edge the game tells (20)")
    Range.ResetBands() eq(#ns.db.range.bands, 4, "reset") eq(ns.db.range.bands[1].to, 8)
end)

test("range: reset settings brings the default ranges back", function()
    enemyAt(25) ns.db.range.bands = { { color = { 1, 1, 1 } } }
    ns.ResetSettings() eq(#Range.Bands(), 4)
end)

test("range: nothing for friendly, no target, or when the game hides range", function()
    enemyAt(25) ENEMY = false Range:Update() eq(shown(), nil, "friendly")
    enemyAt(25) TARGET = nil Range:Update() eq(shown(), nil, "no target")
    enemyAt(SECRET) Range:Update() eq(shown(), nil, "secret")
end)

test("range: off, only in combat", function()
    enemyAt(25) ns.db.range.enabled = false Range:Update() eq(shown(), nil, "off")
    enemyAt(25) ns.db.range.combatOnly = true Range:Update() eq(shown(), nil, "out of combat")
    COMBAT = true Range:Update() eq(shown(), "8-30 yd", "in combat") COMBAT = false
end)

test("range: options page shows a sample to move, without a target", function()
    enemyAt(25) TARGET = nil
    Range:SetPreview(true) eq(shown(), "8-30 yd", "sample")
    Range:SetPreview(false) eq(shown(), nil, "sample gone")
end)

test("range: half ring above: upside down over your head", function()
    enemyAt(25) ns.db.range.style = "top" Range:Update()
    local top = Range.frames.top
    eq(top._shown, true, "shown") eq(Range.frames.ring._shown, false, "the ring under you hidden")
    eq(Range.frame._shown, false, "text hidden") eq(top.label._text, "8-30") eq(top.up, true)
    eq(Range.DEFAULTS.topPoint[1], "BOTTOM") eq(Range.DEFAULTS.topPoint[5] > 0, true, "above the middle of the screen")
    enemyAt(5) ns.db.range.style = "top" Range:Update() eq(top.pulse, true, "pulses when too close")
    ns.db.range.style = "text" Range:Update()
end)

test("range: half ring style colors by band and pulses when too close", function()
    enemyAt(25) ns.db.range.style = "ring" Range:Update()
    local ring = Range.frames.ring
    eq(ring._shown, true, "ring shown") eq(Range.frame._shown, false, "text hidden")
    eq(ring.label._text, "8-30") eq(ring.pulse, false)
    enemyAt(5) ns.db.range.style = "ring" Range:Update()
    eq(ring.label._text, "0-8") eq(ring.pulse, true, "pulses")
    eq(ring.label._shown, true, "text under the ring")
    ns.db.range.showText = false Range:Update() eq(ring.label._shown, false, "Show text off")
    ns.db.range.showText = true
    enemyAt(50) ns.db.range.style = "ring" Range:Update() eq(ring.label._text, "35+") eq(ring.pulse, false)
    ns.db.range.style = "lights" Range:Update() eq(Range.frame._shown, true, "old spell lights falls back to text")
end)

test("range: move on screen shows a sample you drag without Shift, right-click locks", function()
    enemyAt(25) TARGET = nil ns.db.range.enabled = false
    SlashCmdList.MAGEKIT("range move")
    eq(Range.unlocked, true) eq(shown(), "8-30 yd", "sample even when off") eq(Range.frame.moveHint._shown, true)
    Range.frame._scripts.OnMouseUp(Range.frame, "RightButton")
    eq(Range.unlocked, false) eq(shown(), nil, "gone again") eq(Range.frame.moveHint._shown, false)
end)

test("range: /magekit range off and reset", function()
    enemyAt(25)
    SlashCmdList.MAGEKIT("range off") eq(ns.db.range.enabled, false)
    SlashCmdList.MAGEKIT("range on") eq(ns.db.range.enabled, true)
    ns.db.range.point = { "TOP", "UIParent", "TOP", 5, 5 }
    ns.db.range.style = "ring"
    SlashCmdList.MAGEKIT("reset") eq(ns.db.range.point[1], "CENTER") eq(ns.db.range.point[5], -120)
    eq(ns.db.range.arcPoint[5], -82) eq(ns.db.range.style, "top", "reset: half ring above (the default)")
    classicWorld()
end)
test("range page: ruler markers step and snap; switches grey out when off", function()
    enemyAt(15)
    Range.ResetBands()
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local page = panels[5]
    page._scripts.OnShow(page)
    eq(page.markers[1].label._text, "8") eq(page.markers[3].label._text, "35")
    eq(page.markers[4]._shown, false, "no marker at the open end")
    page.markers[2]._scripts.OnMouseWheel(page.markers[2], -1)
    eq(Range.Bands()[2].to, 28, "wheel down: 30 -> 28")
    page.markers[2]._scripts.OnMouseWheel(page.markers[2], 1)
    eq(Range.Bands()[2].to, 30, "and back")
    page.markers[3]._scripts.OnClick(page.markers[3], "RightButton")
    eq(#Range.Bands(), 3, "right-click joins two parts")
    eq(page.segs[3]._shown, true) eq(page.segs[4]._shown, false)
    page.segs[2].split._scripts.OnClick()
    eq(#Range.Bands(), 4, "+ splits")
    local at = {}
    for _, pin in ipairs(page.pins) do if pin._shown then at[#at + 1] = pin.yards .. ":" .. #pin.spells end end
    eq(table.concat(at, " "), "8:1 20:1 30:2 35:1", "one pin per range; Frostbolt + Polymorph share 30")
    for _, pin in ipairs(page.pins) do if pin.yards == 30 then eq(pin.more._text, "+1") end end
    Range.ResetBands()
    page.showRange._scripts.OnClick(page.showRange)
    eq(ns.db.range.enabled, false, "Show range off")
    eq(page.onlyCombat.label._font, "GameFontDisable", "Only in combat greyed out")
    ns.db.range.enabled = true
    page.counts.aeCount._scripts.OnClick(page.counts.aeCount)
    eq(ns.db.range.aeCount, true, "Arcane Explosion count on by itself")
    eq(ns.db.range.novaCount, true, "Frost Nova count on by default") eq(ns.db.range.coneCount, false)
    ns.db.range.aeCount = false
    page._scripts.OnHide(page)
end)

test("range: split any row in two, with a color of its own", function()
    enemyAt(15)
    Range.ResetBands()
    -- 8-30 can split at 20 or 28: the middle one it can (28 would be ceil(2/2)=1 -> 20).
    eq(Range.SplitBand(2), 2)
    local b = Range.Bands()
    eq(#b, 5) eq(b[2].to, 20) eq(b[3].to, 30, "old row keeps its end")
    eq(b[2].color[1] ~= b[3].color[1] or b[2].color[2] ~= b[3].color[2], true, "own color")
    eq(Range.SplitBand(1), nil, "0-8: nothing the game can tell inside")
    eq(Range.SplitBand(5), nil, "35+: nothing beyond Fireball")
    eq(Range.SplitBand(3), 3) eq(Range.Bands()[3].to, 28)
    Range.ResetBands()
end)
test("range: Nova count shows how many enemies are within 8 yd", function()
    enemyAt(15)
    ns.db.range.novaCount = true
    local dist = { nameplate1 = 5, nameplate2 = 7, nameplate3 = 20, nameplate4 = 3 }
    UNITS.nameplate1 = { name = "A", class = "WARRIOR", level = 20 }
    UNITS.nameplate2 = { name = "B", class = "WARRIOR", level = 20 }
    UNITS.nameplate3 = { name = "C", class = "WARRIOR", level = 20 }
    UNITS.nameplate4 = { name = "D", class = "WARRIOR", level = 20, dead = true }
    local ue = UnitExists
    UnitExists = function(u) return UNITS[u] ~= nil end
    CheckInteractDistance = function(u, i) local y = dist[u] or DIST if y == nil then return false end return y <= (i == 2 and 8 or 28) end
    Range:Update()
    eq(Range.counter._shown, true) eq(Range.counter.nova, 2, "two alive within 8 yd")
    eq(Range.counter.parts[1].label._text, "2")
    eq(Range.counter.cone, nil, "Cone of Cold count off: no Cone part")
    eq(Range.counter.parts[2].icon._shown, false)
    dist.nameplate1, dist.nameplate2 = 12, 12 Range:Update()
    eq(Range.counter._shown, false, "none close: hidden")
    Range:SetPreview(true) eq(Range.counter._shown, true, "sample on the options page") Range:SetPreview(false)
    ns.db.range.novaCount = false dist.nameplate1 = 5 Range:Update()
    eq(Range.counter._shown, false, "off")
    UnitExists = ue
    for k in pairs(dist) do UNITS[k] = nil end
end)
test("range: item checks add 10, 40 and 45 yd; Cone of Cold counts 8 yd", function()
    enemyAt(38)
    local realItem = C_Item
    local dist = { nameplate1 = 5, nameplate2 = 9 }
    C_Item = {
        IsItemDataCachedByID = function() return true end,
        IsItemInRange = function(id, u)
            for yards, list in pairs(Range.ITEMS) do
                for _, x in ipairs(list) do
                    if x == id then local y = dist[u] or DIST return y <= yards end
                end
            end
        end,
    }
    Range.edges = nil
    local ys = {}
    for _, e in ipairs(Range.Edges()) do ys[#ys + 1] = e.yards end
    eq(table.concat(ys, " "), "5 8 10 15 20 25 28 30 35 40 45")
    local lo, hi = Range.Measure("target")
    eq(lo, 35) eq(hi, 40, "38 yd: between 35 and 40")
    ns.db.range.novaCount = true
    ns.db.range.coneCount = true
    UNITS.nameplate1 = { name = "A", class = "WARRIOR", level = 20 }
    UNITS.nameplate2 = { name = "B", class = "WARRIOR", level = 20 }
    local ue = UnitExists
    UnitExists = function(u) return UNITS[u] ~= nil end
    CheckInteractDistance = function(u, i) local y = dist[u] or DIST return y <= (i == 2 and 8 or 28) end
    Range:Update()
    eq(Range.counter.nova, 1, "one in Nova") eq(Range.counter.cone, 1, "Cone of Cold is 8 yd: one")
    eq(Range.counter.ae, nil, "Arcane Explosion off: no part")
    eq(Range.counter.parts[3].label._text, "1")
    ns.db.range.novaCount, ns.db.range.coneCount, ns.db.range.aeCount = false, false, true
    Range:Update()
    eq(Range.counter.nova, nil) eq(Range.counter.ae, 2, "only Arcane Explosion")
    ns.db.range.aeCount = false
    UnitExists = ue
    UNITS.nameplate1, UNITS.nameplate2 = nil, nil
    C_Item = realItem
    Range.edges = nil
end)
test("range: Arctic Reach 2/2 moves Frost Nova and Cone of Cold to the 10 yd check", function()
    enemyAt(38)
    local realItem, ips, gt = C_Item, IsPlayerSpell, GetTime
    local dist = { nameplate1 = 5, nameplate2 = 9 }
    C_Item = {
        IsItemDataCachedByID = function() return true end,
        IsItemInRange = function(id, u)
            for yards, list in pairs(Range.ITEMS) do
                for _, x in ipairs(list) do
                    if x == id then local y = dist[u] or DIST return y <= yards end
                end
            end
        end,
    }
    local talent = {}
    IsPlayerSpell = function(id) return talent[id] or false end
    local clock = 100
    GetTime = function() return clock end
    Range.reachAt = nil
    ns.db.range.novaCount, ns.db.range.coneCount, ns.db.range.aeCount = true, true, false
    UNITS.nameplate1 = { name = "A", class = "WARRIOR", level = 20 }
    UNITS.nameplate2 = { name = "B", class = "WARRIOR", level = 20 }
    local ue = UnitExists
    UnitExists = function(u) return UNITS[u] ~= nil end
    CheckInteractDistance = function(u, i) local y = dist[u] or DIST return y <= (i == 2 and 8 or 28) end
    Range:Update()
    eq(Range.counter.nova, 1, "no talent: 8 yd") eq(Range.counter.cone, 1)
    talent[16757] = true clock = clock + 6 Range:Update()
    eq(Range.FrostReach(), 8, "rank 1 (8.8 yd) stays on 8") eq(Range.counter.cone, 1)
    talent[16758] = true clock = clock + 6 Range:Update()
    eq(Range.FrostReach(), 10, "rank 2: 10 yd")
    eq(Range.counter.nova, 2, "Nova 10 yd") eq(Range.counter.cone, 2, "Cone 10 yd")
    talent = {}
    local gti, gnt, gnn = GetTalentInfo, GetNumTalentTabs, GetNumTalents
    GetNumTalentTabs = function() return 3 end
    GetNumTalents = function() return 2 end
    GetTalentInfo = function(tab, i) if tab == 3 and i == 2 then return "Arctic Reach", "", 1, 1, 2, 2 end return "Other", "", 1, 1, 0, 3 end
    eq(Range.ArcticReachRank(), 2, "found in the talent tree by name")
    GetTalentInfo, GetNumTalentTabs, GetNumTalents = gti, gnt, gnn
    ns.db.range.novaCount, ns.db.range.coneCount = true, false
    UnitExists, C_Item, IsPlayerSpell, GetTime = ue, realItem, ips, gt
    UNITS.nameplate1, UNITS.nameplate2 = nil, nil
    Range.reachAt, Range.edges = nil, nil
end)
test("range page: Arcane, Fire and Frost presets fill the table", function()
    enemyAt(15)
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local page = panels[5]
    page._scripts.OnShow(page)
    eq(#page.presets, 3)
    page.presets[3]._scripts.OnClick()
    local b = Range.Bands()
    eq(#b, 4) eq(b[1].to, 8) eq(b[2].to, 30) eq(b[3].to, 35)
    eq(ns.db.range.novaCount, true, "Frost: Nova count") eq(ns.db.range.coneCount, true) eq(ns.db.range.aeCount, false)
    page.presets[2]._scripts.OnClick()
    eq(Range.Bands()[2].to, 20, "Fire: Fire Blast step")
    eq(ns.db.range.novaCount, true, "Fire: Frost Nova count") eq(ns.db.range.coneCount, false) eq(ns.db.range.aeCount, false)
    page.presets[1]._scripts.OnClick()
    eq(Range.Bands()[1].to, 10, "Arcane: Arcane Explosion")
    eq(ns.db.range.aeCount, true, "Arcane: Arcane Explosion count") eq(ns.db.range.novaCount, true, "Arcane: Frost Nova count")
    Range.Bands()[1].color[1] = 0
    eq(Range.PRESETS[1].bands[1].color[1] ~= 0, true, "presets are copied, not shared")
    Range.ResetBands()
    page._scripts.OnHide(page)
end)
IsSpellInRange, CheckInteractDistance, UnitCanAttack = realInRange, realCID, realCanAttack


-- Barrier bar: time and absorb left on Ice Barrier, Mana Shield, Fire / Frost Ward
local Barrier = ns.Barrier
local bev = Barrier.events._scripts.OnEvent
function UnitGUID(u) if u == "player" then return "Player-1" end end
Barrier.guid = "Player-1"
local function cast(id) bev(Barrier.events, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", id) end
local function barrierReset()
    reset()
    Barrier.instant = true  -- no animations (each has its own test)
    for _, f in ipairs(Barrier.bars) do f.ending, f.showing = nil, nil end
    for k in pairs(Barrier.shields) do Barrier.shields[k] = nil end
    wipe(Barrier.slots)
    -- (one barrier at a time shows on Barrier.frame; the two-barrier tests set sides)
    ns.db.barrier.side = "right"
    ns.db.barrier.sides = { ice = "right", mana = "right", fire = "right", frost = "right" }
    Barrier:Apply()  -- clears the paint cache
    Barrier:SetPreview(false)
    UnitGetTotalAbsorbs = nil
end
local function segValues()
    local filled = 0
    for i = 1, Barrier.frame.nSegs do
        local s = Barrier.frame.segs[i]
        if s._value >= s._max then filled = filled + 1 end
    end
    return filled
end
for _, s in ipairs(Barrier.frame.segs) do
    s.SetMinMaxValues = function(self, lo, hi) self._min, self._max = lo, hi end
    s.SetValue = function(self, v) self._value = v end
    s.SetStatusBarColor = function(self, r, g, b) self._color = { r, g, b } end
end
local function timeShown()
    -- the time line as a share of PIECES (the bright part is cropped to it)
    return math.floor((Barrier.frame.timeFrac or 0) * Barrier.PIECES + 0.5)
end

test("barrier: never asks for the combat log (Forever blocks it)", function()
    eq(Barrier.OnLog, nil)
end)

test("barrier: Ice Barrier cast shows a full bar that drains with time", function()
    barrierReset()
    eq(Barrier.frame._shown, false, "nothing up: hidden")
    cast(13033)
    eq(Barrier.frame._shown, true, "shown")
    eq(Barrier.Current().max, 818, "rank 4 absorb")
    eq(segValues(), Barrier.frame.nSegs, "all segments full")
    eq(timeShown(), Barrier.PIECES, "full time line")
    advance(30) Barrier:Update()
    eq(timeShown(), Barrier.PIECES / 2, "half the time line after 30 of 60 s")
    advance(31) Barrier:Update()
    eq(Barrier.frame._shown, false, "gone when it runs out")
end)

test("barrier: readable soaked hits go to the ward of that school, then Mana Shield", function()
    barrierReset()
    cast(10193)  -- Mana Shield
    advance(1)
    cast(10225)  -- Fire Ward
    eq(Barrier.Current().key, "fire", "newest shows")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", 300, 4)
    eq(Barrier.shields.fire.absorbed, 300, "fire hit: Fire Ward")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", 50, 1)
    eq(Barrier.shields.mana.absorbed, 50, "melee: Mana Shield")
end)

test("barrier: starts full, hits it soaks (UNIT_COMBAT ABSORB) take it down", function()
    barrierReset()
    cast(13033)
    eq(segValues(), Barrier.frame.nSegs, "full at the start")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "", 120, 1)
    eq(Barrier.Current().absorbed, 0, "a hit that got through: not soaked")
    bev(Barrier.events, "UNIT_COMBAT", "player", "ABSORB", "", 409, 1)
    Barrier:Update()
    eq(Barrier.frame.nSegs, 9, "818: 9 boxes of 100") eq(segValues(), 4, "409 left: 4 full boxes")
    bev(Barrier.events, "UNIT_COMBAT", "target", "ABSORB", "", 409, 1)
    eq(Barrier.Current().absorbed, 409, "someone else: ignored")
    bev(Barrier.events, "UNIT_COMBAT", "player", "ABSORB", "", SECRET, 1)
    eq(Barrier.Current().absorbed, 409, "secret amount: ignored, no error")
    bev(Barrier.events, "UNIT_COMBAT", "player", "ABSORB", "", 409, 1)
    Barrier:Update()
    eq(Barrier.frame._shown, false, "used up: gone")
end)

test("barrier: out of combat the buff's own number wins (0 = not given)", function()
    barrierReset()
    local pts = 0
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return { points = { pts } } end }
    cast(13033)
    eq(Barrier.source, "hits", "0 on the buff: ignored") eq(segValues(), Barrier.frame.nSegs, "full")
    barrierReset()
    pts = 900
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return { points = { 0, pts } } end }
    cast(13033)
    eq(Barrier.source, "buff") eq(Barrier.Current().max, 900, "real size from the first reading") eq(segValues(), Barrier.frame.nSegs)
    pts = 450 Barrier.ClearPoints() Barrier:Update()
    eq(segValues(), 4, "450 of 900: 4 full boxes")
    C_UnitAuras = nil Barrier.ClearPoints()
    wipe(CHAT) SlashCmdList.MAGEKIT("barrier")
    assert((CHAT[2] or ""):find("from hits"), CHAT[2])
end)

test("barrier: Mana Shield counts down per soaked hit (secret amounts), learns from the damage meter", function()
    barrierReset()
    ns.db.barrier.perHit = nil
    cast(10193)  -- 570
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    eq(Barrier.shields.mana.absorbed, 48, "2 soaked hits x 24")
    local mana = Barrier.shields.mana
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    eq(Barrier.shields.mana, nil, "a hit not soaked: taken as broken")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 4)
    eq(Barrier.shields.mana, mana, "soaked again: back, same shield")
    eq(Barrier.shields.mana.absorbed, 72, "a fire hit counts too (Mana Shield takes every school)")
    -- after the fight the meter says it soaked 100 in those 2 hits
    Enum = { DamageMeterSessionType = { Current = 1 }, DamageMeterType = { Absorbs = 2 } }
    C_DamageMeter = { GetCombatSessionSourceFromType = function() return { combatSpells = { { spellID = 10193, totalAmount = 100 } } } end }
    COMBAT = false
    Barrier:FightEnd()
    eq(Barrier.shields.mana.absorbed, 100, "exact after the fight")
    eq(math.floor(ns.db.barrier.perHit), 33, "learned 100 / 3 hits")
    C_DamageMeter, Enum = nil, nil
    ns.db.barrier.perHit = nil
end)

test("barrier: in combat a lost buff button next to a soaked hit = Mana Shield broke, learned", function()
    barrierReset()
    ns.db.barrier.perHit = nil
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    cast(10191)  -- 390
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    for i = 1, 10 do bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1) end
    eq(Barrier.shields.mana.absorbed, 240, "10 hits x 24")
    Barrier:CheckBreak()
    shownButtons = 2
    Barrier:CountButtons() Barrier:CheckBreak()
    eq(Barrier.shields.mana ~= nil, true, "waits a moment")
    advance(0.35)
    Barrier:CheckBreak()
    eq(Barrier.shields.mana, nil, "broke")
    eq(math.floor(ns.db.barrier.perHit), 37, "no damage meter: learned from the break, 390 / 10.5 hits")
    COMBAT = false BuffFrame = nil ns.db.barrier.perHit = nil
end)

test("barrier: damage per hit is learned per enemy (name and level), nearby levels share it", function()
    barrierReset()
    ns.db.barrier.perHit, ns.db.barrier.hitBy = nil, nil
    UNITS.boar = { name = "Boar", class = "WARRIOR", level = 30 }
    TARGET = "boar"
    local realCanAttack = UnitCanAttack
    UnitCanAttack = function() return true end
    eq(Barrier.EnemyKey(), "Boar (30)")
    Barrier.Learn(60, { ["Boar (30)"] = true })
    eq(Barrier.PerHit("Boar (30)"), 60) eq(ns.db.barrier.perHit, 60, "overall too")
    eq(Barrier.PerHit("Wolf (31)"), 60, "a level 31 enemy uses the level 30 one")
    Barrier.Learn(20, { ["Kobold (10)"] = true, ["Rat (10)"] = true })
    eq(ns.db.barrier.hitBy["Kobold (10)"], nil, "several enemies: only overall")
    eq(Barrier.PerHit("Kobold (10)"), 40, "falls back to overall (60+20)/2")
    cast(10193) bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    eq(Barrier.shields.mana.absorbed, 60, "the boar's own value")
    COMBAT = false TARGET = nil UnitCanAttack = realCanAttack
    ns.db.barrier.perHit, ns.db.barrier.hitBy = nil, nil
end)

test("barrier: in combat Ice Barrier breaking (buff button gone + absorb changed) hides it; a buff running out doesn't", function()
    barrierReset()
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    UNITS.player.auras = { ARMOR, 13033 }
    cast(13033)
    Barrier:ScanAuras()
    Barrier.buffExpiries = { GetTime() + 3 }   -- some other buff runs out in 3 s
    advance(1)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    UNITS.player.auras = { "hidden" }
    advance(2)  -- the other buff runs out now
    Barrier:CountButtons() shownButtons = 2 Barrier:CountButtons() Barrier:CheckBreak()
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    advance(0.35) Barrier:CheckBreak()
    eq(Barrier.shields.ice ~= nil, true, "a buff ran out: not a break")
    advance(5)
    bev(Barrier.events, "UNIT_ABSORB_AMOUNT_CHANGED", "player")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 16)
    shownButtons = 1 Barrier:CountButtons() Barrier:CheckBreak()
    advance(0.35) Barrier:CheckBreak()
    eq(Barrier.shields.ice, nil, "broke")
    eq(Barrier.frame._shown, false)
    COMBAT = false BuffFrame = nil
end)

test("barrier: in combat the buff bar is counted every tick (it may redraw after UNIT_AURA)", function()
    barrierReset()
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    cast(10191)
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    shownButtons = 2  -- no UNIT_AURA after the redraw
    local tick = Barrier.events._scripts.OnUpdate
    tick(Barrier.events, 0.1)
    eq(Barrier.lostAt ~= nil, true, "lost seen")
    Barrier.busy = true  -- the bar is still animating the last hit
    advance(0.35) tick(Barrier.events, 0.1)
    eq(Barrier.shields.mana, nil, "seen by the tick")
    COMBAT = false BuffFrame = nil ns.db.barrier.perHit = nil
end)

test("barrier: Mana Shield gone on the first hit it doesn't fully soak; a soaked hit brings it back", function()
    barrierReset()
    cast(10191)
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    eq(Barrier.shields.mana ~= nil, true, "soaked: still up")
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    eq(Barrier.shields.mana, nil, "a hit it didn't soak: broke")
    eq(Barrier.frame._shown, false)
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    eq(Barrier.shields.mana ~= nil, true, "soaked a hit: it was still up")
    eq(Barrier.frame._shown, true)
    COMBAT = false ns.db.barrier.perHit = nil
end)

test("barrier: a cast next to a lost buff button doesn't hide the break when a hit landed too", function()
    barrierReset()
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    cast(10191)
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    Barrier:CountButtons()
    cast(116)  -- Frostbolt lands as the shield breaks
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    shownButtons = 2 Barrier:CountButtons()
    advance(0.35) Barrier:CheckBreak()
    eq(Barrier.shields.mana, nil, "broke")
    COMBAT = false BuffFrame = nil ns.db.barrier.perHit = nil
end)

test("barrier: one box per 100 absorb, always the full height", function()
    barrierReset()
    cast(10191)  -- Mana Shield 390
    local f = Barrier.frame
    eq(f.nSegs, 4, "390: 4 boxes") eq(f.segs[5]._shown, false)
    eq(f.segs[4]._max - f.segs[4]._min, 90, "the top box holds the last 90")
    eq(f.segs[1].h < f.segs[4].h, true, "the top box has no gap above it")
    eq(f.segs[1].mask ~= nil, true, "cut to the curve by the arc mask")
    local x1 = Barrier.CurvePoint(0.5, "left") local x0 = Barrier.CurvePoint(0, "left")
    assert(x0 - x1 > 20, "a real arc: the middle bows out " .. (x0 - x1))
    eq(Barrier.Boxes(5000), Barrier.MAXSEG, "huge barriers stop at the cap")
end)

test("barrier: switching side moves the bar to the other side of you", function()
    barrierReset()
    ns.db.barrier.side, ns.db.barrier.point = "left", { "CENTER", "UIParent", "CENTER", -130, -40 }
    Barrier.SetSide("right")
    eq(ns.db.barrier.side, "right") eq(ns.db.barrier.point[4], 130) eq(ns.db.barrier.point[5], -40, "keeps its height")
    Barrier.SetSide("right")
    eq(ns.db.barrier.point[4], 130, "same side: stays")
    Barrier.SetSide("left")
    eq(ns.db.barrier.point[4], -130)
    eq(Barrier.DefaultPoint("right")[4], 130, "reset on the right side: right of you")
    eq(Barrier.DefaultPoint("left")[4], -130)
    eq(Barrier.DefaultPoint("right")[5], 0, "at the height of the screen middle")
    ns.db.barrier.side, ns.db.barrier.point = nil, nil
end)

test("barrier: animations: absorb eases down and flashes, a break turns red and shakes, then hides", function()
    barrierReset()
    Barrier.instant = false
    for _, sg in ipairs(Barrier.frame.segs) do
        sg.SetAlpha = function(self, a) self._alpha = a end
        sg.flash.SetAlpha = function(self, a) self._alpha = a end
        sg.SetPoint = function(self, _, _, _, x, y) self._x, self._y = x, y end
    end
    cast(13033)
    advance(0.05) Barrier:Update()
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", 409, 1)
    advance(0.05) Barrier:Update()
    local seg = Barrier.frame.segs[Barrier.frame.nSegs]
    assert(seg.flash._alpha > 0.5, "the emptied top segment flashes " .. tostring(seg.flash._alpha) .. " " .. Barrier.frame.nSegs .. " " .. tostring(seg.fill))
    assert(Barrier.frame.disp > 409 and Barrier.frame.disp < 818, "the bar eases down, not jumps: " .. tostring(Barrier.frame.disp))
    for _ = 1, 20 do advance(0.05) Barrier:Update() end
    eq(Barrier.frame.disp, 409, "settles on the real value") eq(seg.flash._alpha, 0, "flash gone")
    -- break: red and shaking for a moment, then hidden and put back
    Barrier:Remove("ice", "break")
    advance(0.3) Barrier:Update()
    eq(Barrier.frame._shown, true, "still playing")
    assert(seg._x ~= seg.bx, "shakes")
    eq(seg._color[1] > .9 and seg._color[2] < .2, true, "red")
    advance(0.4) Barrier:Update()
    eq(Barrier.frame._shown, false, "done") eq(seg._x, seg.bx, "back in place") eq(seg._alpha, 1)
    Barrier.instant = true
end)

test("barrier: review fixes: a damaged barrier read after combat keeps its size; estimates never remove Mana Shield", function()
    barrierReset()
    COMBAT = true
    cast(13033)  -- cast in combat: the buff can't be read
    advance(10)
    COMBAT = false
    C_UnitAuras = { GetPlayerAuraBySpellID = function() return { points = { 200 } } end }
    Barrier.ClearPoints() Barrier:Update()
    eq(Barrier.Current().max, 818, "200 is what is left, not the size")
    eq(segValues(), 2, "200 of 818")
    C_UnitAuras = nil Barrier.ClearPoints()
    barrierReset()
    cast(10193) COMBAT = true
    for _ = 1, 40 do bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1) end
    Barrier:Update()
    eq(Barrier.shields.mana ~= nil, true, "40 guessed hits: still up (only a real break removes it)")
    eq(Barrier.frame._shown, true)
    COMBAT = false
end)

test("barrier: opening the options mid-break puts the segments back", function()
    barrierReset()
    Barrier.instant = false
    cast(13033) Barrier:Update()
    Barrier:Remove("ice", "break")
    advance(0.2) Barrier:Update()
    eq(Barrier.frame.ending ~= nil, true)
    Barrier:SetPreview(true)
    eq(Barrier.frame.ending, nil, "stopped") eq(Barrier.frame._shown, true, "the sample shows")
    Barrier:SetPreview(false)
    Barrier.instant = true
end)

test("barrier: Fire Ward and Frost Ward get their colors, the others the default", function()
    barrierReset()
    local c = ns.db.barrier.colors
    local function top() return Barrier.frame.segs[Barrier.frame.nSegs] end
    cast(10225) eq(top()._color[1], c.fire[1], "fire")
    barrierReset()
    cast(28609) eq(top()._color[3], c.frost[3], "frost")
    barrierReset()
    cast(10193) eq(top()._color[2], c.default[2], "Mana Shield: default")
end)

test("barrier: the game's absorb total wins, even when it's secret", function()
    barrierReset()
    cast(13033)
    UnitGetTotalAbsorbs = function() return 200 end
    Barrier:Update()
    eq(Barrier.source, "game") eq(segValues(), 2, "200 of 818: 2 full boxes")
    UnitGetTotalAbsorbs = function() return SECRET end
    Barrier:Update()
    eq(Barrier.source, "hits", "secret out of combat: not trusted") eq(segValues(), Barrier.frame.nSegs, "full")
    COMBAT = true Barrier:Update()
    eq(Barrier.source, "game") eq(Barrier.frame.segs[1]._value, SECRET, "secret in combat goes straight to the bars")
    COMBAT = false
    eq(Barrier.frame._shown, true)
    UnitGetTotalAbsorbs = function() return 0 end
    Barrier:Update()
    eq(Barrier.frame._shown, false, "broke: gone")
    barrierReset() COMBAT = true
    UnitGetTotalAbsorbs = function() return SECRET end
    cast(10193) Barrier:Update()
    eq(Barrier.source, "hits", "Mana Shield never uses the game total (0 on Forever)") eq(segValues(), Barrier.frame.nSegs, "full")
    COMBAT = false
    UnitGetTotalAbsorbs = nil
end)

for _, s in ipairs(Barrier.frame2.segs) do
    s.SetMinMaxValues = function(self, lo, hi) self._min, self._max = lo, hi end
    s.SetValue = function(self, v) self._value = v end
    s.SetStatusBarColor = function(self, r, g, b) self._color = { r, g, b } end
end

test("barrier: each barrier shows on its own side; two set to the same side share both", function()
    barrierReset()
    ns.db.barrier.sides = { ice = "right", mana = "left", fire = "left", frost = "left" } Barrier:Apply()
    ns.db.barrier.side, ns.db.barrier.point = "right", Barrier.DefaultPoint("right")
    Barrier:Apply()
    local f1, f2 = Barrier.frame, Barrier.frame2
    eq(f1.side, "right") eq(f2.side, "left", "the second bar curves the other way")
    eq(f2._points and true or true, true)
    cast(13033)
    eq(f1._shown, true) eq(f2._shown, false, "one barrier: one bar")
    advance(2) cast(10225)
    eq(f1._shown, true) eq(f2._shown, true, "two barriers: both sides")
    eq(f1.showing.key, "ice", "Ice Barrier stays on your side")
    eq(f2.showing.key, "fire", "the ward goes on the other side")
    eq(f2.segs[1]._color[1], ns.db.barrier.colors.fire[1], "in its own color")
    Barrier:Remove("ice", "break") Barrier:Update()
    eq(f1._shown, false, "Ice Barrier gone")
    eq(f2.showing.key, "fire", "the ward keeps its side")
    cast(13033)
    eq(f1.showing.key, "ice", "a new Ice Barrier takes your side again")
end)

test("barrier: the second bar sits mirrored round you", function()
    barrierReset()
    local got
    Barrier.frame2.SetPoint = function(_, _, _, _, x, y) got = { x, y } end
    ns.db.barrier.side, ns.db.barrier.point = "left", { "CENTER", "UIParent", "CENTER", -150, -20 }
    Barrier:Apply()
    eq(got[1], 150) eq(got[2], -20)
    Barrier.frame2.SetPoint = nil
    ns.db.barrier.side, ns.db.barrier.point = "right", Barrier.DefaultPoint("right")
    Barrier:Apply()
end)

test("barrier: two barriers in the game's total: the ward is the back layer, Ice Barrier on top", function()
    barrierReset()
    ns.db.barrier.sides = { ice = "right", mana = "left", fire = "left", frost = "left" } Barrier:Apply()
    cast(13033) advance(1) cast(10225)  -- Ice Barrier 818, Fire Ward 875
    UnitGetTotalAbsorbs = function() return 1200 end
    Barrier:Update()
    eq(Barrier.frame2.shownLeft, 875, "the ward: still full")
    eq(Barrier.frame.shownLeft, 325, "Ice Barrier: the rest of the total")
    UnitGetTotalAbsorbs = function() return SECRET end
    COMBAT = true Barrier:Update()
    local ice, ward = Barrier.frame.segs[1], Barrier.frame2.segs[1]
    eq(ice._value, SECRET, "secret total straight to both bars")
    eq(ice._min, 875, "Ice Barrier's boxes start above the ward")
    eq(ward._min, 0, "the ward's boxes from 0")
    eq(Barrier.frame.number._shown, false, "the shared total isn't either one's number")
    COMBAT = false
end)


test("barrier: Ice Barrier with another barrier always cracks first", function()
    barrierReset()
    cast(10225) advance(1) cast(13033)  -- Fire Ward, then Ice Barrier
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", 300, 4)
    eq(Barrier.shields.ice.absorbed, 300, "a fire hit: Ice Barrier takes it, not the ward")
    eq(Barrier.shields.fire.absorbed, 0)
    UnitGetTotalAbsorbs = function() return 1200 end
    Barrier.shields.ice.absorbed, Barrier.shields.ice.exact = 0, nil
    Barrier:Update()
    eq(Barrier.shields.fire.known, 875, "the ward still full") eq(Barrier.shields.ice.known, 325, "Ice Barrier down first")
    UnitGetTotalAbsorbs = nil
    -- in combat a fire hit next to a lost buff button: Ice Barrier broke
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    Barrier:CountButtons()
    Barrier.absorbAt = GetTime()
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 4)
    shownButtons = 2 Barrier:CountButtons()
    advance(0.35) Barrier:CheckBreak()
    eq(Barrier.shields.ice, nil, "Ice Barrier broke") eq(Barrier.shields.fire ~= nil, true, "the ward stays")
    COMBAT = false BuffFrame = nil
end)

test("barrier: sides are set per barrier and stay put (Ice Barrier left, the others right)", function()
    barrierReset()
    ns.db.barrier.sides = { ice = "left", mana = "right", fire = "right", frost = "right" } Barrier:Apply()
    local function barOf(key)
        for _, f in ipairs(Barrier.bars) do if f._shown and f.showing and f.showing.key == key then return f.side end end
    end
    cast(10225)
    eq(barOf("fire"), "right", "a ward alone: right")
    cast(13033)
    eq(barOf("ice"), "left", "Ice Barrier: left") eq(barOf("fire"), "right")
    Barrier:Remove("fire", "break") Barrier:Update()
    eq(barOf("ice"), "left", "still left on its own")
    cast(10193) cast(10225)
    eq(barOf("mana"), "right", "Mana Shield on its side")
    eq(barOf("fire") == nil, true, "both sides taken: no third bar")
    -- swapped on the options page
    for k in pairs(Barrier.shields) do Barrier.shields[k] = nil end
    ns.db.barrier.sides = { ice = "right", mana = "left", fire = "left", frost = "left" } Barrier:Apply()
    cast(13033)
    eq(barOf("ice"), "right", "now right")
    Barrier:SetPreview(true)
    eq(Barrier.frame2.pKey, "fire", "the sample on the left: a ward")
    Barrier:SetPreview(false)
end)

test("barrier: Ice Barrier and Mana Shield can have their own colors", function()
    barrierReset()
    local c = ns.db.barrier.colors
    eq(Barrier.ColorOf("mana"), c.default, "at first: the shared default")
    c.ice = { .1, .2, .3 }
    eq(Barrier.ColorOf("ice")[1], .1, "Ice Barrier's own") eq(Barrier.ColorOf("mana"), c.default, "Mana Shield unchanged")
    cast(13033) eq(Barrier.frame.segs[Barrier.frame.nSegs]._color[1], .1, "drawn in it")
    c.ice = nil
end)
test("barrier: the options page shows a sample on both sides", function()
    barrierReset()
    ns.db.barrier.sides = { ice = "right", mana = "left", fire = "left", frost = "left" } Barrier:Apply()
    Barrier:SetPreview(true)
    eq(Barrier.frame._shown, true) eq(Barrier.frame2._shown, true)
    eq(Barrier.frame2.pKey, "fire", "a Fire Ward on the other side")
    Barrier:SetPreview(false)
    eq(Barrier.frame._shown, false) eq(Barrier.frame2._shown, false)
end)

test("barrier: Ice Barrier and a ward: a physical hit next to a lost buff button broke Ice Barrier", function()
    barrierReset()
    local shownButtons = 3
    local frames = {}
    for i = 1, 3 do frames[i] = { IsShown = function() return i <= shownButtons end } end
    BuffFrame = { auraFrames = frames }
    cast(13033) advance(1) cast(10225)
    advance(5)
    bev(Barrier.events, "PLAYER_REGEN_DISABLED") COMBAT = true
    Barrier:CountButtons()
    eq(Barrier.shields.fire ~= nil, true, "both up")
    Barrier.absorbAt = GetTime()
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "ABSORB", SECRET, 1)
    shownButtons = 2 Barrier:CountButtons()
    advance(0.35) Barrier:CheckBreak()
    eq(Barrier.shields.ice, nil, "Ice Barrier broke")
    eq(Barrier.shields.fire ~= nil, true, "the Fire Ward is still up")
    COMBAT = false BuffFrame = nil
end)

test("barrier: a barrier already up at login shows from your buffs; gone when the buff is", function()
    barrierReset()
    UNITS.player.auras = { ARMOR, 13033 }
    bev(Barrier.events, "PLAYER_ENTERING_WORLD")
    eq(Barrier.frame._shown, true, "from the buff")
    advance(5)
    UNITS.player.auras = { ARMOR }
    bev(Barrier.events, "UNIT_AURA", "player")
    eq(Barrier.frame._shown, false, "buff gone")
end)

test("barrier: off, preview, move, slash", function()
    barrierReset()
    SlashCmdList.MAGEKIT("barrier off") eq(ns.db.barrier.enabled, false)
    cast(13033) eq(Barrier.frame._shown, false, "off")
    SlashCmdList.MAGEKIT("barrier on") eq(Barrier.frame._shown, true)
    barrierReset()
    Barrier:SetPreview(true) eq(Barrier.frame._shown, true, "sample on the options page")
    Barrier:SetPreview(false) eq(Barrier.frame._shown, false)
    SlashCmdList.MAGEKIT("barrier move") eq(Barrier.unlocked, true) eq(Barrier.frame.moveHint._shown, true)
    Barrier.frame._scripts.OnMouseUp(Barrier.frame, "RightButton") eq(Barrier.unlocked, false)
    SlashCmdList.MAGEKIT("barrier debug") eq(Barrier.debug, true)
    wipe(CHAT)
    bev(Barrier.events, "UNIT_COMBAT", "player", "WOUND", "", SECRET, 1)
    assert((CHAT[1] or ""):find("hit: WOUND  amount secret school 1"), CHAT[1])
    SlashCmdList.MAGEKIT("barrier debug") eq(Barrier.debug, false)
    wipe(CHAT)
    SlashCmdList.MAGEKIT("barrier")
    assert((CHAT[1] or ""):find("game absorb missing"), CHAT[1])
    ns.db.barrier.side = "left" Barrier:Apply()
    SlashCmdList.MAGEKIT("reset") eq(ns.db.barrier.side, "right", "right by default") eq(ns.db.barrier.enabled, true)
end)

test("barrier: seconds left under the number, red in the last 5", function()
    barrierReset()
    local t = Barrier.frame.timer
    t.SetTextColor = function(self, r, g, b) self._color = { r, g, b } end
    cast(13033)
    eq(t._shown, true, "shown") eq(t._text, "60s", "full 60 s")
    eq(t._color[1] < 1, true, "not red yet")
    advance(54.5) Barrier:Update()
    eq(t._text, "6s", "rounds up")
    advance(1) Barrier:Update()
    eq(t._text, "5s") eq(t._color[1], 1, "red in the last 5") eq(t._color[2] < .3, true, "red")
    ns.db.barrier.showTimer = false Barrier:Apply()
    eq(t._shown, false, "off: hidden")
    ns.db.barrier.showTimer = nil
end)

test("welcome: once at first login, switches and Settings open the tab", function()
    local W = ns.Welcome
    ns.db.welcomeSeen = nil
    W:MaybeShow(ns.db)
    eq(W.frame._shown, true, "shown the first time")
    eq(ns.db.welcomeSeen, true)
    W.frame:Hide()
    W:MaybeShow(ns.db)
    eq(W.frame._shown, false, "not again")
    SlashCmdList.MAGEKIT("reset")
    eq(ns.db.welcomeSeen, true, "reset keeps it seen")
    SlashCmdList.MAGEKIT("welcome")
    eq(W.frame._shown, true, "/magekit welcome opens it")
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    local opened
    InterfaceOptionsFrame_OpenToCategory = function(pg) opened = pg end
    local h, refresh, rows = W.Rows(UIParent, 0, 0, 500, function(name) ns.Options:Open(name) end)
    eq(h, #ns.FEATURES * 82 - 6)
    rows["Range"].switch._scripts.OnClick(rows["Range"].switch)
    eq(ns.db.range.enabled, false, "On switch turns the feature off")
    refresh()
    eq(rows["Range"].icon._desat, true, "icon grey when off")
    ns.db.range.enabled = true
    refresh()
    eq(rows["Range"].icon._desat or false, false, "icon in color when on")
    ns.Options:Open("Range")
    eq(opened and opened.name, "Range", "Settings opens the Range tab")
    ns.Options:Open()
    eq(opened and opened.name, "MageKit")
    InterfaceOptionsFrame_OpenToCategory = nil
    W.frame:Hide()
end)

test("reset on a tab: only that tab's settings go back", function()
    ns.ResetSettings()
    ns.db.range.scale = 2 ns.db.barrier.scale = 2 ns.db.scanRaid = false
    ns.db.keep.powder = 40 ns.db.keep.water = 3 ns.db.cityReminder = false ns.db.macrosOn = false
    ns.db.bindZones.x = "y"
    ns.ResetSettings("Range")
    eq(ns.db.range.scale, 1, "Range back") eq(ns.db.barrier.scale, 2, "Barrier kept") eq(ns.db.scanRaid, false)
    ns.ResetSettings("Reminder")
    eq(ns.db.cityReminder, true) eq(ns.db.keep.powder ~= 40, true, "powder back") eq(ns.db.keep.water, 3, "water kept")
    ns.ResetSettings("Quick Buff")
    eq(ns.db.scanRaid, true) eq(ns.db.keep.water ~= 3, true, "water back") eq(ns.db.macrosOn, false, "macros kept")
    eq(ns.db.barrier.scale, 2) eq(ns.db.bindZones.x, "y", "learned places kept")
    ns.ResetSettings("Macros") eq(ns.db.macrosOn, true)
    ns.ResetSettings("Barrier") eq(ns.db.barrier.scale ~= 2, true)
    local panels = {}
    InterfaceOptions_AddCategory = function(panel) panels[#panels + 1] = panel end
    ns.Options:Init()
    InterfaceOptions_AddCategory = nil
    for i = 2, #panels do eq(panels[i].reset ~= nil, true, "reset button on " .. panels[i].name) end
    eq(panels[1].reset, nil, "none on the main page")
    ns.db.barrier.scale = 2
    local barrierPage
    for _, pg in ipairs(panels) do if pg.name == "Barrier" then barrierPage = pg end end
    barrierPage.reset._scripts.OnClick(barrierPage.reset)
    eq(ns.db.barrier.scale ~= 2, true, "the button resets its tab")
end)

test("minimap button: on the edge, click opens options, switch hides it", function()
    Minimap = CreateFrame("Frame")
    ns.Minimap.button = nil
    ns.Minimap:Create()
    local b = ns.Minimap.button
    eq(b ~= nil, true) eq(b._shown ~= false, true, "shown by default")
    local opened
    local open = ns.Options.Open
    ns.Options.Open = function() opened = true end
    b._scripts.OnClick(b, "LeftButton")
    ns.Options.Open = open
    eq(opened, true, "left-click opens the options")
    SlashCmdList.MAGEKIT("minimap off")
    eq(ns.db.minimap.hide, true) eq(b._shown, false, "hidden")
    SlashCmdList.MAGEKIT("minimap on")
    eq(b._shown, true)
    ns.db.minimap.angle = 90
    ns.ResetSettings("Range")
    eq(ns.db.minimap.angle, 90, "a tab reset leaves it")
    ns.Welcome.frame = ns.Welcome.frame
    Minimap = nil
end)

-- Themes (Theme.lua, Themes.lua): looks only
local Theme = ns.Theme
local function wear(key)
    ns.db.theme = key
    Theme:Apply()
    return Theme.current and Theme.current.key
end

test("themes: Christmas for everyone who hasn't picked, your pick stays", function()
    reset()
    eq(ns.db.theme, nil, "nothing saved") eq(wear(nil), "christmas", "on by itself")
    SlashCmdList.MAGEKIT("theme default")
    ns.ResetSettings("Quick Buff")
    eq(ns.db.theme, "default", "your pick is kept") eq(wear(ns.db.theme), nil, "nothing on")
    Theme.DEFAULT = "default"
    eq(wear(nil), nil, "season over: back to MageKit's own look")
    eq(wear("christmas"), "christmas", "unless you picked it")
    Theme.DEFAULT = "christmas"
    wear("default")
    SlashCmdList.MAGEKIT("theme christmas")
    eq(Theme.current.key, "christmas")
    SlashCmdList.MAGEKIT("theme nonsense")
    eq(ns.db.theme, "christmas", "unknown name changes nothing")
    ns.ResetSettings("Quick Buff")
    eq(ns.db.theme, "christmas", "a tab reset leaves it")
    SlashCmdList.MAGEKIT("theme default")
    eq(Theme.current, nil, "off again")
    eq(wear("removed"), nil, "a theme that is gone counts as default")
    ns.db.theme = "default"
end)

test("themes: colors change and come back, the button still casts", function()
    reset()
    local normal = ns.Glass.colors.normal
    wear("christmas")
    local d = button.deco
    eq(ns.Glass.Colors(button).normal ~= normal, true, "icy")
    eq(d._shown, true, "decorated") eq(d.figure._shown, true, "snowman")
    eq(act().spell, "Arcane Intellect", "still casts")
    eq(d.falling, true, "flakes fall")
    COMBAT = true
    d._scripts.OnUpdate(d, 1)
    eq(d.time, 0, "nothing moves in combat")
    COMBAT = false
    d._scripts.OnUpdate(d, 1)
    eq(d.time > 0, true, "moves again")
    UNITS.player.auras = { ARMOR, 10157 }
    QB:Refresh()
    eq(button.look, "set") eq(d.falling, false, "All set: no flakes")
    wear("default")
    eq(ns.Glass.Colors(button).normal, normal, "own colors back")
    eq(d._shown, false, "decorations gone")
end)

test("themes: only Quick Buff wears it", function()
    reset()
    local worn = {}
    local real = ns.Theme.Decorate
    ns.Theme.Decorate = function(f) worn[#worn + 1] = f end
    local own = {}
    for k, v in pairs(ns.Glass.colors) do own[k] = v end
    wear("christmas")
    for k, v in pairs(own) do eq(ns.Glass.colors[k], v, "MageKit's own " .. k) end
    eq(ns.Glass.Colors({}).normal, own.normal, "a box without decorations")
    local frame = ns.Welcome.frame
    ns.Welcome.frame = nil
    local w = ns.Welcome:Create()
    ns.Welcome.frame = frame
    ns.Range.CreateCount()
    eq(#worn, 0, "nothing else is decorated") eq(w.deco, nil, "nor the welcome window")
    ns.Theme.Decorate = real
    wear("default")
end)

test("themes: a new one only needs a Register, and the picker lists it", function()
    reset()
    ns.Minimap.button = nil   -- (the minimap test's, its minimap is gone)
    local under = ns.Glass.colors.under
    Theme.Register({ key = "autumn", name = "Autumn", colors = { normal = { { .4, .2, .1, .8 }, { .2, .1, .05, .8 } } } })
    local pick = ns.Options.ThemePicker(CreateFrame("Frame"), 0, 0)
    eq(#pick, 3, "default, christmas, autumn")
    pick[3]._scripts.OnClick(pick[3])
    eq(ns.db.theme, "autumn") eq(Theme.current.key, "autumn")
    eq(pick[3].on, true, "lit") eq(pick[1].on, false, "the others are not")
    eq(ns.Glass.Colors(button).normal[1][1], .4, "its color") eq(ns.Glass.Colors(button).under, under, "the rest stays")
    eq(button.deco.top._shown, false, "no strip") eq(button.deco.falling, false, "nothing falls")
    wear("christmas")
    eq(button.deco.lights._shown, true, "lights") eq(button.deco.figure._shown, true, "snowman")
    wear("autumn")   -- switching leaves nothing behind
    eq(button.deco.lights._shown, false) eq(button.deco.figure._shown, false) eq(button.deco.top._shown, false)
    Theme.LIST[#Theme.LIST], Theme.BY_KEY.autumn = nil, nil
    wear("default")
end)

-- The snowman on Quick Buff, put together and awake; tick(s) lets him move for s seconds.
local function snowman()
    reset()
    wear("christmas")
    local man = button.deco.figure
    man:Rest()
    return man, function(s)
        for _ = 1, math.floor(s / .05 + .5) do local f = man._scripts.OnUpdate if f then f(man, .05) end end
        advance(s)
    end
end

test("snowman: waves on hover, rolls his head on click", function()
    local man, tick = snowman()
    man._scripts.OnEnter(man)
    tick(.5)
    eq(man.wave, 1, "arm up")
    man._scripts.OnLeave(man)
    tick(.5)
    eq(man.wave, 0, "arm down") eq(man._scripts.OnUpdate, nil, "and idle again")
    man._scripts.OnClick(man, "LeftButton")
    tick(1)
    local x, y = ns.Figure.Trip(man.t, man.def.head)
    eq(x < -100, true, "head is away") eq(y, man.def.head.fall[2], "on the snow")
    man._scripts.OnClick(man, "LeftButton")
    eq(man.t > .5, true, "a second click doesn't start over")
    wear("christmas")
    eq(man.act, "roll", "a refresh doesn't stop it")
    tick(3)
    eq(man.act, nil, "head back on") eq(man._scripts.OnUpdate, nil, "idle")
    wear("default")
end)

test("snowman: every act starts and ends in his place, without jumps", function()
    local man = snowman()
    for name, act in pairs(ns.Figure.ACTS) do
        local last
        for i = 0, math.floor(act.time * 100) do
            local p = { x = 0, y = 0, turn = 0, hatX = 0, hatY = 0, hatTurn = 0, scarfY = 0, arm = 0, armY = 0, stars = 0, fallen = 0 }
            act.pose(p, i * .01, man.def)
            for _, k in ipairs({ "x", "y", "hatX", "hatY", "scarfY", "armY" }) do
                if i == 0 or i == math.floor(act.time * 100) then eq(math.abs(p[k]) < 3, true, name .. " " .. k .. " at home, " .. i) end
                if last then eq(math.abs(p[k] - last[k]) < 14, true, name .. " " .. k .. " smooth at " .. i) end
            end
            last = p
        end
    end
    wear("default")
end)

test("snowman: five quick clicks make him fall apart, slow ones don't", function()
    local man, tick = snowman()
    for _ = 1, 6 do man._scripts.OnClick(man, "LeftButton") tick(1.5) end
    eq(man.act ~= "crash" and not man.dizzy, true, "slow clicks only roll")
    man:Rest()
    for _ = 1, 5 do man._scripts.OnClick(man, "LeftButton") tick(.1) end
    eq(man.dizzy, true, "the head comes back first")
    tick(1.5)
    eq(man.act, "crash", "then he falls apart")
    man._scripts.OnClick(man, "LeftButton")
    man._scripts.OnClick(man, "RightButton")
    eq(man.act, "crash") eq(man.balls[1], nil, "no tricks while in pieces")
    tick(4)
    eq(man.act, nil, "whole again") eq(man._scripts.OnUpdate, nil, "idle")
    wear("default")
end)

test("snowman: right click throws a snowball onto the box", function()
    local man, tick = snowman()
    local random = math.random
    math.random = function(n) return n and 2 or .4 end   -- flies .5 s, melts in 5.4
    man._scripts.OnClick(man, "RightButton")
    local b = man.balls[1]
    eq(b.x < man.size * .5, true, "left of him") eq(b.y > man.size, true, "below the edge")
    eq(b.slide >= 0, true, "slides down")
    tick(.3)
    eq(b.ball._shown, true, "flies") eq(b.splat._shown, false)
    man._scripts.OnClick(man, "RightButton")
    tick(.3)
    eq(#man.balls, 2, "a second one doesn't wait") eq(b.splat._shown, true, "splat, the first stays")
    man._scripts.OnClick(man, "RightButton")
    tick(.6)
    eq(#man.balls, 3) eq(b.splat._shown, true)
    tick(4.8)
    eq(#man.balls, 2, "the first melts first") eq(b.splat._shown, false)
    tick(2)
    eq(#man.balls, 0, "all melted") eq(man._scripts.OnUpdate, nil, "idle")
    local spare = #man.spare
    man._scripts.OnClick(man, "RightButton")
    eq(#man.spare, spare - 1, "textures are used again")
    man:Rest()
    eq(#man.balls, 0)
    math.random = function(n) return n and 1 or .4 end
    man._scripts.OnClick(man, "RightButton")
    eq(man.balls[1].gold, true, "one in a hundred is golden") eq(man.act, nil)
    local d, bulb = button.deco, button.deco.lights.bulbs[1].tex
    local red = bulb._color[3]
    eq(ns.Glass.Colors(button), ns.Glass.themed, "still flying")
    tick(.6)
    eq(man.act, "toss", "he cheers when it lands")
    eq(d.golden, true) eq(ns.Glass.Colors(button), ns.Glass.gold, "the box is gold")
    eq(bulb._color[2], .76, "the lights too") eq(d.top._color[3], .48, "and the snow")
    QB:Refresh()
    eq(ns.Glass.Colors(button).combat, ns.Glass.colors.combat, "but not In combat")
    tick(9)
    eq(#man.balls, 1, "stays longer than the others")
    tick(4)
    eq(d.golden, false, "melted: back to normal") eq(bulb._color[3], red) eq(d.top._color[3], 1)
    man._scripts.OnClick(man, "RightButton")
    tick(1)
    eq(d.golden, true)
    man._scripts.OnEvent(man, "PLAYER_REGEN_DISABLED")
    eq(d.golden, false, "a fight ends it")
    man._scripts.OnEvent(man, "PLAYER_REGEN_ENABLED")
    man:Rest()
    math.random = random
    local small, large, short, long, near, far = 99, 0, 99, 0, -999, 999
    local left = man.size * 1.05 - button.deco.w           -- the box's left end
    local looks, last = {}, nil
    for _ = 1, 200 do
        man._scripts.OnClick(man, "RightButton")
        eq(man.lastSplat ~= last, true, "another shape each time")
        last = man.lastSplat
        looks[last] = true
        local n = man.balls[#man.balls]
        small, large = math.min(small, n.size), math.max(large, n.size)
        short, long = math.min(short, n.melt), math.max(long, n.melt)
        near, far = math.max(near, n.x), math.min(far, n.x)
        eq(n.x - n.size / 2 >= left - .01, true, "never past the box")
        eq(n.slide >= 0, true)
    end
    eq(far < left + 14, true, "reaches the far left") eq(near > -man.size * .3, true, "and close to him")
    eq(#looks, #man.def.splat, "every shape comes up")
    eq(large > small * 2, true, "small and big ones") eq(long > short * 2, true, "melt at different times")
    man:Rest()
    wear("default")
end)

test("snowman: throws his hat when Quick Buff becomes All set", function()
    local man, tick = snowman()
    act()
    eq(button.look, "normal") eq(man.act, nil, "not yet")
    UNITS.player.auras = { ARMOR, 10157 }
    QB:Refresh()
    eq(button.look, "set") eq(man.act, "toss", "hat up")
    tick(2)
    QB:Refresh()
    eq(man.act, nil, "once, not on every refresh")
    ns.Theme.SetLook(button.deco, "combat") ns.Theme.SetLook(button.deco, "set")
    eq(man.act, nil, "not after a fight")
    wear("default")
end)

test("snowman: sleeps while you are AFK, looks at the mouse nearby", function()
    local man, tick = snowman()
    man.GetCenter = function() return 100, 100 end
    man.GetEffectiveScale = function() return 1 end
    local cursor = GetCursorPosition
    GetCursorPosition = function() return 60, 100 end
    for _ = 1, 40 do man:Watch(.05) end
    eq(man.lookX < -4, true, "looks left")
    GetCursorPosition = function() return 900, 100 end
    for _ = 1, 60 do man:Watch(.05) end
    eq(math.abs(man.lookX) < .1, true, "too far away")
    man.GetCenter = function() return SECRET, SECRET end
    man:Watch(.05)   -- no error on hidden values
    GetCursorPosition = cursor
    man.GetCenter, man.GetEffectiveScale = nil, nil
    local away = true
    UnitIsAFK = function() return away end
    man._scripts.OnEvent(man, "PLAYER_FLAGS_CHANGED")
    tick(1)
    eq(man.nap, 1, "asleep") eq(man.shownFace, "sleep")
    man:Cheer()
    eq(man.act, nil, "sleeps through All set")
    away = SECRET
    man._scripts.OnEvent(man, "PLAYER_FLAGS_CHANGED")
    tick(1)
    eq(man.nap, 0, "awake") eq(man.shownFace, "awake") eq(man._scripts.OnUpdate, nil, "idle")
    UnitIsAFK = nil
    wear("default")
end)

test("snowman and lights: keep still in combat, clicks go through", function()
    local man, tick = snowman()
    local bulb = button.deco.lights.bulbs[1]
    eq(man._mouse, true) eq(bulb.hit._mouse, true)
    man._scripts.OnClick(man, "LeftButton")
    man._scripts.OnClick(man, "RightButton")
    tick(.5)
    man._scripts.OnEvent(man, "PLAYER_REGEN_DISABLED")
    button.deco.lights._scripts.OnEvent(button.deco.lights, "PLAYER_REGEN_DISABLED")
    eq(man.act, nil, "a fight puts him back together") eq(man.balls[1], nil)
    eq(man._mouse, false, "clicks pass") eq(bulb.hit._mouse, false, "through the bulbs too")
    COMBAT = true
    UnitIsAFK = function() return true end
    man._scripts.OnEvent(man, "PLAYER_FLAGS_CHANGED")
    man._scripts.OnEnter(man)
    man._scripts.OnClick(man, "LeftButton")
    man._scripts.OnClick(man, "RightButton")
    man:Cheer()
    eq(man.act or man.balls[1] or man._scripts.OnUpdate, nil, "nothing starts")
    COMBAT, UnitIsAFK = false, nil
    man._scripts.OnEvent(man, "PLAYER_REGEN_ENABLED")
    button.deco.lights._scripts.OnEvent(button.deco.lights, "PLAYER_REGEN_ENABLED")
    eq(man._mouse, true, "and back") eq(bulb.hit._mouse, true)
    wear("default")
end)

test("lights: click a bulb for the next color, right click for off and on", function()
    snowman()
    local l = button.deco.lights
    local hit = l.bulbs[2].hit
    local click = function(b) hit._scripts.OnClick(hit, b) return l.picked[2] end
    eq(click("LeftButton"), 3, "green to gold") eq(click("LeftButton"), 4) eq(click("LeftButton"), 1, "round again")
    eq(click("RightButton"), 0) eq(l.bulbs[2].off, true, "off")
    button.deco._scripts.OnSizeChanged(button.deco)
    eq(l.bulbs[2].off, true, "stays off when the box changes")
    eq(click("RightButton"), 1, "on, same color") eq(l.bulbs[2].off, false)
    COMBAT = true
    eq(click("LeftButton"), 1, "not in combat")
    COMBAT = false
    wear("default")
end)

test("lights: one color on all of them starts its effect", function()
    local man, tick = snowman()
    local d = button.deco
    ns.Theme.SetLook(d, "normal")
    man:Rest()
    local l = d.lights
    local kind = function() return d.effect.def and d.effect.def.kind end
    local paint = function(c) for i = 1, l.count do l.picked[i] = c end end
    local click = function(i, b) l.bulbs[i].hit._scripts.OnClick(l.bulbs[i].hit, b or "LeftButton") end
    eq(kind(), nil, "mixed colors: none")
    for c, name in ipairs({ "embers", "aurora", "stars", "blizzard" }) do
        paint(c)
        l.picked[1] = (c - 2) % 4 + 1
        click(1)   -- the last one turns to color c
        eq(kind(), name, "color " .. c)
        eq(d.falling, name == "aurora", "own bits instead of the flakes")
        for _ = 1, 100 do d._scripts.OnUpdate(d, .1) end
        for i = 1, l.count do eq(ns.Effects.Bulb(d.effect, i) <= 1, true) end
    end
    eq(man.act, "toss", "he likes it")
    l.count = l.count + 1
    d._scripts.OnSizeChanged(d)
    eq(kind(), "blizzard", "a wider box keeps it")
    click(2, "RightButton")
    eq(kind(), nil, "one light off ends it") eq(d.falling, true, "flakes again") eq(d.effect.tex[1]._shown, false)
    click(2, "RightButton")
    eq(kind(), "blizzard", "and back on")
    ns.Theme.SetLook(d, "combat")
    eq(kind(), nil, "not in combat")
    ns.Theme.SetLook(d, "set")
    eq(kind(), "blizzard", "also with All set")
    wear("default")
    eq(kind(), nil, "gone with the theme") eq(d.effect.tex[1]._shown, false)
    ns.Theme.SetLook(d, "normal")
end)

test("lights: all off is night, and the snowman is scared", function()
    local man, tick = snowman()
    local d = button.deco
    local l = d.lights
    ns.Theme.SetLook(d, "normal")
    man:Rest()
    local both = function(s) for _ = 1, s / .05 do d._scripts.OnUpdate(d, .05) tick(.05) end end
    local click = function(i) l.bulbs[i].hit._scripts.OnClick(l.bulbs[i].hit, "RightButton") end
    for i = 1, l.count - 1 do click(i) end
    both(.5)
    eq(d.effect.def, nil, "one is still on") eq(man.scared, nil)
    click(l.count)
    eq(d.effect.def.kind, "night") eq(man.act, nil, "nothing to cheer about") eq(d.falling, false)
    both(2)
    man._scripts.OnClick(man, "LeftButton")
    man._scripts.OnClick(man, "RightButton")
    eq(man.act or man.balls[1], nil, "too scared to play")
    eq(man.scared, 0) eq(man.shownFace, "scared") eq(d.effect.tex[3]._shown, true)
    both(3)
    eq(man.scared, 1, "something looks at him") eq(man.fright, 1)
    both(4)
    eq(man.scared, 0, "gone again")
    UnitIsAFK = function() return true end
    man._scripts.OnEvent(man, "PLAYER_FLAGS_CHANGED")
    both(1)
    eq(man.nap, 0, "too scared to sleep")
    UnitIsAFK = nil
    man._scripts.OnEvent(man, "PLAYER_FLAGS_CHANGED")
    man._scripts.OnEvent(man, "PLAYER_REGEN_DISABLED")
    eq(man.scared, nil, "a fight ends it") eq(man._scripts.OnUpdate, nil)
    man._scripts.OnEvent(man, "PLAYER_REGEN_ENABLED")
    both(.2)
    eq(man.scared ~= nil, true, "and it is still dark after")
    click(1)
    eq(d.effect.def, nil, "light") eq(man.act, "toss", "he is happy")
    both(3)
    eq(man.scared, nil) eq(man.shownFace, "awake") eq(man._scripts.OnUpdate, nil, "idle")
    wear("default")
end)

test("themes: a hidden (secret) width doesn't stop them", function()
    reset()
    local d = button.deco
    d.GetWidth = function() return SECRET end
    for _, key in ipairs({ "christmas" }) do
        wear(key)
        eq(type(d.w), "number", "falls back")
        d._scripts.OnSizeChanged(d)
        d._scripts.OnUpdate(d, 1)
    end
    d.GetWidth = nil
    wear("default")
end)

-- Arcane Blast bar: stacks from your casts, 18 s from the first, corrected by the buff
local Blast = ns.Blast
local blev = Blast.events._scripts.OnEvent
local function blastCast(id) blev(Blast.events, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", id) end
local function blastReset()
    reset()
    KNOWN[Blast.SPELL] = true
    Blast.state.stacks, Blast.state.start, Blast.state.expires = 0, 0, 0
    Blast.state.full, Blast.state.warned, Blast.state.gainAt = nil, nil, nil
    Blast.test, Blast.preview, Blast.unlocked = nil, nil, nil
    Blast:Apply()
end

test("arcane blast: casts add stacks up to 4, the timer runs from the first", function()
    blastReset()
    eq(Blast.frame._shown, false, "no stacks: hidden")
    blastCast(Blast.SPELL)
    eq(Blast.Stacks(), 1) eq(Blast.frame._shown, true, "shown with a stack")
    eq(Blast.frame.number._text, 1, "stack number")
    eq(Blast.frame.segs[1].shownLit, Blast.frame.segs[1].full, "lit at once, no fill sweep")
    assert(Blast.ShakeX(0.05) ~= 0, "a new stack shakes") eq(Blast.ShakeX(0.5), 0, "then stops")
    advance(5) blastCast(Blast.SPELL)
    advance(5) blastCast(Blast.SPELL) blastCast(Blast.SPELL) blastCast(Blast.SPELL)
    eq(Blast.Stacks(), 4, "capped at 4")
    eq(math.floor(Blast.state.expires - GetTime() + 0.5), 8, "18 s from the first cast, not refreshed")
    Blast:Update()
    eq(Blast.frame.halo._shown, true, "glow at 4 stacks")
    eq(Blast.frame.secs._text, "8.0", "decimals under 10 s")
    advance(8.1) Blast:Update()
    eq(Blast.Stacks(), 0, "dropped") eq(Blast.frame._shown, false, "hidden again")
    blastCast(Blast.SPELL)
    eq(Blast.Stacks(), 1, "a new run starts at 1")
    eq(Blast.state.expires, GetTime() + 18, "with a fresh timer")
end)

test("arcane blast: warning line turns orange then red in the last seconds", function()
    blastReset()
    local r, g = Blast.LineColor(10, 3)
    local _, light = Blast.Colors()
    eq(r, light[1]) eq(g, light[2])
    local _, g2, _, warn = Blast.LineColor(2, 3)
    eq(warn, true)
    local _, g3 = Blast.LineColor(0.2, 3)
    assert(g3 < g2, "redder near the end")
    SOUNDS = {}
    PlaySound = function(id) SOUNDS[#SOUNDS + 1] = id end
    ns.db.blast.soundWarn, ns.db.blast.sound4 = true, true
    blastCast(Blast.SPELL) blastCast(Blast.SPELL) blastCast(Blast.SPELL) blastCast(Blast.SPELL)
    eq(#SOUNDS, 1, "sound at 4 stacks")
    advance(16) Blast:Update() Blast:Update()
    eq(#SOUNDS, 2, "warning sound once")
    PlaySound = nil
end)

test("arcane blast: the buff puts count and time right out of combat; hidden in combat keeps counting", function()
    blastReset()
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
        if id == Blast.BUFF and AB_AURA then return AB_AURA end
    end }
    blastCast(Blast.SPELL)
    AB_AURA = { applications = 3, expirationTime = GetTime() + 6 }
    blev(Blast.events, "UNIT_AURA", "player")
    eq(Blast.Stacks(), 3, "count from the buff") eq(Blast.state.expires, GetTime() + 6, "time from the buff")
    AB_AURA = { applications = SECRET, expirationTime = SECRET }
    COMBAT = true
    blastCast(Blast.SPELL)
    blev(Blast.events, "UNIT_AURA", "player")
    eq(Blast.Stacks(), 4, "secret buff in combat: own count")
    COMBAT = false
    AB_AURA = nil
    blev(Blast.events, "UNIT_AURA", "player")
    eq(Blast.Stacks(), 0, "buff gone out of combat: no stacks")
    C_UnitAuras = nil
end)

test("arcane blast: visibility, no talent, off, instances only, previews", function()
    blastReset()
    ns.db.blast.show = "always"
    Blast:Update() eq(Blast.frame._shown, true, "always")
    KNOWN[Blast.SPELL] = nil
    Blast:Update() eq(Blast.frame._shown, false, "no Arcane Blast: hidden")
    KNOWN[Blast.SPELL] = true
    ns.db.blast.show = "combat"
    Blast:Update() eq(Blast.frame._shown, false, "combat mode, out of combat")
    COMBAT = true Blast:Update() eq(Blast.frame._shown, true, "in combat") COMBAT = false
    ns.db.blast.instancesOnly = true
    blastCast(Blast.SPELL)
    eq(Blast.frame._shown, false, "open world: hidden")
    INSTANCE = "raid" Blast:Update() eq(Blast.frame._shown, true, "raid: shown")
    ns.db.blast.enabled = false
    Blast:Update() eq(Blast.frame._shown, false, "off")
    Blast:SetPreview(true) eq(Blast.frame._shown, true, "options sample") Blast:SetPreview(false)
    ns.db.blast.enabled = true
    eq(Blast:Test(), true)
    advance(7) Blast:Update()
    eq(Blast.frame.number._text, 4, "test reaches 4 stacks")
    advance(13) Blast:Update()
    eq(Blast.test, nil, "test ends after the countdown")
    SlashCmdList.MAGEKIT("blast off") eq(ns.db.blast.enabled, false)
    SlashCmdList.MAGEKIT("blast on") eq(ns.db.blast.enabled, true)
    SlashCmdList.MAGEKIT("blast")
    ns.ResetSettings("Arcane Blast")
    eq(ns.db.blast.instancesOnly, false, "tab reset")
end)

test("arcane blast: Arcane Wrath icon when ready, off by default", function()
    blastReset()
    KNOWN[Blast.WRATH] = true
    WRATH_CD = { 0, 0 }
    GetSpellCooldown = function() return WRATH_CD[1], WRATH_CD[2] end
    Blast:Update()
    eq(Blast.frame.wrath._shown, false, "off by default")
    ns.db.blast.wrath = true
    Blast:Update()
    eq(Blast.frame.wrath._shown, true, "ready: shown, even without stacks")
    eq(Blast.frame.box._shown, false, "no stacks: only the icon")
    WRATH_CD = { GetTime(), 30 }
    Blast:Update()
    eq(Blast.frame.wrath._shown, false, "on cooldown: hidden (ready only)")
    ns.db.blast.wrathAlways = true
    Blast:Update()
    eq(Blast.frame.wrath._shown, true, "always: shown on cooldown")
    GetSpellCooldown = nil
    ns.db.blast.wrath, ns.db.blast.wrathAlways = false, false
end)

test("arcane blast: curved style draws on the barrier's curve and keeps its own spot", function()
    blastReset()
    local f, d = Blast.frame, ns.db.blast
    eq(d.style, "bar", "straight at first")
    d.point = { "CENTER", "UIParent", "CENTER", 10, 20 }
    d.style = "arc"
    Blast:Apply()
    eq(f._shown, false, "no stacks: hidden")
    local fill = {}
    for i, s in ipairs(f.arc.segs) do rawset(s, "SetValue", function(_, v) fill[i] = v end) end
    blastCast(Blast.SPELL) blastCast(Blast.SPELL)
    eq(f.arc._shown, true, "curve shown") eq(f.box._shown, false, "straight box hidden") eq(f.track._shown, false)
    eq(table.concat(fill, ","), "1,1,0,0", "a box per stack, from the bottom")
    eq(f.arc.timeFrac, 1, "full time line") eq(f.arc.time._shown, true)
    advance(9) Blast:Update()
    eq(f.arc.timeFrac, .5, "half the time left") eq(f.secs._text, "9.0", "seconds too")
    advance(9.1) Blast:Update()
    eq(f._shown, false, "dropped: hidden")
    -- the side mirrors its spot; the straight bar's stays
    eq(d.arcPoint[4], 175) Blast.SetSide("left") eq(d.arcPoint[4], -175, "mirrored") Blast.SetSide("left") eq(d.arcPoint[4], -175)
    Blast:Apply() eq(f.arc.side, "left")
    d.arcPoint[4], d.castBar = -300, true
    Blast.ResetPoint()
    eq(d.arcPoint[4], -175, "reset on its side") eq(d.point[4], 10, "straight spot kept") eq(d.castBar, true)
    -- back to straight: the curve goes away at once
    blastCast(Blast.SPELL)
    d.style = "bar"
    Blast:Apply()
    eq(f.arc._shown, false) eq(f.box._shown, true) eq(f.track._shown, true) eq(f.time._shown, true)
    for _, s in ipairs(f.arc.segs) do rawset(s, "SetValue", nil) end
end)

test("arcane blast: curved style warns in the last seconds and hides for a lone Arcane Wrath icon", function()
    blastReset()
    ns.db.blast.style, ns.db.blast.soundWarn, ns.db.blast.wrath = "arc", true, true
    KNOWN[Blast.WRATH] = true
    GetSpellCooldown = function() return 0, 0 end
    local played, real = 0, PlaySound
    PlaySound = function() played = played + 1 end
    Blast:Apply()
    eq(Blast.frame.wrath._shown, true) eq(Blast.frame.arc._shown, false, "no stacks: only the icon")
    blastCast(Blast.SPELL)
    eq(Blast.frame.arc._shown, true)
    advance(16) Blast:Update() Blast:Update()
    eq(played, 1, "one warning")
    PlaySound, GetSpellCooldown = real, nil
end)

-- Scrolls: right-click an untranslated scroll to comprehend it
local Scrolls = ns.Scrolls
GameTooltip.GetOwner = function(self) return self.owner end
local function bagButton(bag, slot)
    local parent = CreateFrame("Frame")
    parent.GetID = function() return bag end
    local b = CreateFrame("Button")
    b.GetParent = function() return parent end
    b.GetID = function() return slot end
    b.IsVisible = function() return true end
    return b
end
local function hover(btn, bag, slot)
    GameTooltip:SetOwner(btn)
    Scrolls:OnBagTooltip(GameTooltip, bag, slot)
end

test("scrolls: untranslated scrolls are found by id, or by the game's tooltip line", function()
    reset()
    BAGS[1], BAGS[2], BAGS[3], BAGS[4] = 211780, 17020, 281018, 999001
    eq(Scrolls.IsScroll(0, 1), 211780, "KWYJIBO")
    eq(Scrolls.IsScroll(0, 2), nil, "Arcane Powder is not a scroll")
    eq(Scrolls.IsScroll(0, 3), 281018, "a skill 175 scroll")
    eq(Scrolls.IsScroll(0, 4), nil, "unknown item, no tooltip API")
    C_TooltipInfo.GetBagItem = function(bag, slot)
        return { lines = { { leftText = "Scroll: NEW ONE" }, { leftText = "A Mage can decipher this with their Comprehension skill." } } }
    end
    eq(Scrolls.IsScroll(0, 4), 999001, "unknown id, but the tooltip says so")
    BAGS[5] = 999002
    C_TooltipInfo.GetBagItem = function(bag, slot)
        return { lines = { { leftText = "Scroll: ANOTHER" }, { leftText = "Requires Comprehension (50)" } } }
    end
    eq(Scrolls.IsScroll(0, 5), 999002, "or its Requires Comprehension line")
    BAGS[5] = nil
    C_TooltipInfo.GetBagItem = nil
    eq(#Scrolls.Find(), 3, "three in the bags")
    BAGS[4] = SECRET
    eq(Scrolls.IsScroll(0, 4), nil, "a secret value is never a scroll")
end)

test("scrolls: hovering a scroll arms a right-click Comprehend Scroll on that slot", function()
    reset()
    KNOWN[Scrolls.SPELL] = true
    BAGS[1], BAGS[2] = 17020, 211854
    local btn = bagButton(0, 2)
    hover(btn, 0, 2)
    local o = Scrolls.overlay
    assert(o, "secure button made")
    eq(o._shown, true, "shown over the slot")
    eq(o._attr.type2, "spell", "right-click casts a spell")
    eq(o._attr.spell, Scrolls.SPELL, "Comprehend Scroll (id while the name isn't loaded)")
    eq(o._attr["target-bag"], 0) eq(o._attr["target-slot"], 2)
    eq(o._attr.type1, nil, "left-click does nothing of ours")
    assert(table.concat(GameTooltip.lines, "|"):find("Right%-click"), "tooltip hint")
    eq(o._attr.useOnKeyDown, false, "acts on release")
    -- clicks: a plain right-click casts; anything else goes to the bag slot
    local clicks = {}
    btn.Click = function(_, b) clicks[#clicks + 1] = b end
    local function click(b)
        o._scripts.PreClick(o, b, false)
        o._scripts.PostClick(o, b, false)
    end
    click("RightButton")
    eq(o._attr.type2, "spell", "right-click casts")
    eq(#clicks, 0, "and isn't passed on")
    click("LeftButton")
    eq(clicks[1], "LeftButton", "left-click goes to the slot (pick up, move)")
    IsModifierKeyDown = function() return true end
    click("RightButton")
    eq(o._attr.type2, nil, "modified right-click: no cast")
    eq(clicks[2], "RightButton", "passed on")
    IsModifierKeyDown = nil
    MerchantFrame = CreateFrame("Frame")
    click("RightButton")
    eq(o._attr.type2, nil, "at a merchant: no cast")
    eq(clicks[3], "RightButton", "the slot sells it")
    MerchantFrame = nil
    click("RightButton")
    eq(o._attr.type2, "spell", "merchant gone: casts again")
    local picked, hadContainer = nil, C_Container
    C_Container = { PickupContainerItem = function(b, sl) picked = b .. ":" .. sl end }
    o._scripts.OnDragStart(o)
    eq(picked, "0:2", "drag picks the scroll up")
    C_Container = hadContainer
    btn.Click = nil
    -- the mouse moves to a slot that isn't a scroll: the button goes away
    hover(bagButton(0, 1), 0, 1)
    eq(o._shown, false, "not a scroll: hidden")
    -- the scroll gets read: the button goes away
    hover(btn, 0, 2)
    eq(o._shown, true)
    BAGS[2] = 17020
    Scrolls.events._scripts.OnEvent(Scrolls.events, "BAG_UPDATE_DELAYED")
    eq(o._shown, false, "slot changed: hidden")
end)

test("scrolls: no button in combat, without the spell, or with the switches off", function()
    reset()
    BAGS[1] = 213543
    local btn = bagButton(0, 1)
    UNITS.player.class = "WARRIOR"
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, false, "not a mage, spell not known: nothing")
    UNITS.player.class = "MAGE"
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, true, "a mage: armed even when the game doesn't say the spell is known")
    Scrolls:HideOverlay()
    KNOWN[Scrolls.SPELL] = true
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, true, "learned: armed")
    Scrolls.events._scripts.OnEvent(Scrolls.events, "PLAYER_REGEN_DISABLED")
    eq(Scrolls.overlay._shown, false, "combat starts: hidden before lockdown")
    COMBAT = true
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, false, "in combat: never armed")
    COMBAT = false
    ns.db.scrolls.rightClick = false
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, false, "right-click off")
    ns.db.scrolls.rightClick = true
    ns.db.scrolls.enabled = false
    hover(btn, 0, 1)
    eq(Scrolls.overlay._shown, false, "feature off")
    ns.db.scrolls.enabled = true
    -- a tooltip for another slot's button never arms over the wrong button
    local other = bagButton(0, 5)
    other.GetBagID = function() return 0 end
    hover(other, 0, 1)
    eq(Scrolls.overlay._shown, false, "owner shows another slot: skipped")
end)

test("scrolls: /magekit scrolls on|off and the report", function()
    reset()
    SlashCmdList.MAGEKIT("scrolls off")
    eq(ns.db.scrolls.enabled, false)
    SlashCmdList.MAGEKIT("scrolls on")
    eq(ns.db.scrolls.enabled, true)
    BAGS[1] = 211780
    SlashCmdList.MAGEKIT("scrolls")
    assert(table.concat(CHAT, "\n"):find("bag 0 slot 1"), "lists the scroll")
    ns.db.scrolls.hint = false
    ns.ResetSettings("Scrolls")
    eq(ns.db.scrolls.hint, true, "tab reset")
end)

-- Spell Overlay: proc art around you with seconds left
local Overlay = ns.Overlay
local function ovEvent(e, a1, a2, a3)
    Overlay.events._scripts.OnEvent(Overlay.events, e, a1, a2, a3)
    -- (events only mark a rescan; the next OnUpdate runs it)
    if Overlay.dirty then Overlay.dirty = nil Overlay:Scan() Overlay:Update() end
end
local OV_NAMES = { [5143] = "Arcane Missiles", [11366] = "Pyroblast", [133] = "Fireball", [116] = "Frostbolt",
    [400640] = "Ice Lance", [12536] = "Clearcasting", [400589] = "Missile Barrage", [12043] = "Presence of Mind",
    [400625] = "Heating Up", [400670] = "Fingers of Frost", [1449] = "Arcane Explosion",
    [10230] = "Frost Nova", [122] = "Frost Nova", [12494] = "Frostbite" }
for id, n in pairs(OV_NAMES) do NAMES_EXTRA[id] = n end
COSTS, CASTS = {}, {}   -- spell name -> mana cost / cast time in ms
C_Spell = {
    GetSpellPowerCost = function(name) local c = COSTS[name] if c == nil then return nil end return { { cost = c } } end,
    GetSpellInfo = function(x)
        local name = type(x) == "number" and GetSpellInfo(x) or x
        if not name then return nil end
        return { name = name, castTime = CASTS[name] }
    end,
}
local function ovReset()
    reset()
    wipe(COSTS) wipe(CASTS) wipe(Overlay.gameArt) wipe(Overlay.gameGlow) wipe(Overlay.names) wipe(Overlay.known)
    Overlay.dirty = nil
    for _, st in pairs(Overlay.state) do st.active, st.stacks, st.src, st.spentAt, st.expires = false, 0, nil, nil, nil end
    Overlay.test, Overlay.preview, Overlay.heatBase = nil, nil, nil
    Overlay:Apply()
end
-- (art fades out over a tenth of a second: let it finish before looking)
local function settle() advance(0.11) Overlay:Animate() end
local function art(key) settle() return Overlay.frame.art[key]._shown end
local function frameShown() settle() return Overlay.frame._shown end

test("spell overlay: the buff shows the art out of combat; a spending cast clears it", function()
    ovReset()
    Overlay:Update()
    eq(frameShown(), false, "nothing up: hidden")
    UNITS.player.auras = { ARMOR, 400589 }
    ovEvent("UNIT_AURA", "player")
    eq(Overlay.state.barrage.active, true, "Missile Barrage from its buff")
    eq(art("barrage"), true, "its art shows") eq(frameShown(), true)
    eq(Overlay.frame.art.barrage.tex.left._shown and Overlay.frame.art.barrage.tex.right._shown, true, "left and right")
    UNITS.player.auras = { ARMOR }
    ovEvent("UNIT_AURA", "player")
    eq(art("barrage"), false, "buff gone: art gone")
    eq(frameShown(), false)
end)

test("spell overlay: in combat (buffs hidden) the game's own alerts and free Missiles count", function()
    ovReset()
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    KNOWN[5143] = true KNOWN[133] = true KNOWN[116] = true
    COSTS["Arcane Missiles"], COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100, 100
    ovEvent("UNIT_AURA", "player")
    eq(Overlay.state.barrage.active, false, "paid Missiles: no Barrage")
    COSTS["Arcane Missiles"] = 0
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, true, "free Missiles: Barrage") eq(Overlay.state.barrage.src, "guess")
    eq(Overlay.state.clearcasting.active, false, "only Missiles free: not Clearcasting")
    ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 5143)
    eq(Overlay.state.barrage.active, false, "Missiles cast: spent at once")
    COSTS["Arcane Missiles"], COSTS["Fireball"], COSTS["Frostbolt"] = 0, 0, 0
    advance(1) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, true, "everything free: Clearcasting")
    eq(Overlay.state.barrage.active, false, "and not Barrage")
    -- Fingers of Frost: only the game's glow on Ice Lance tells
    ovEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 400640)
    eq(Overlay.state.fingers.active, true, "Ice Lance glows: Fingers of Frost")
    eq(Overlay.state.fingers.stacks, 1, "a new proc: 1 stack (left side)")
    ovEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 400640)
    eq(Overlay.state.fingers.active, true, "glow gone a moment: no blink")
    advance(.6) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.fingers.active, false, "glow gone")
    ovEvent("UNIT_AURA", "player", "x", SECRET)  -- secret values never break it
    COMBAT = false
end)

test("spell overlay: Heating Up from Pyroblast's cast time, art grows", function()
    ovReset()
    KNOWN[11366] = true KNOWN[133] = true
    CASTS["Pyroblast"], CASTS["Fireball"] = 6000, 3000
    ovEvent("UNIT_AURA", "player")   -- out of combat, no buff: learns how they compare
    eq(Overlay.heatBase, 2, "Pyroblast takes twice a Fireball")
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    CASTS["Pyroblast"] = 4500
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.heating.stacks, 1, "25% faster: 1 stack")
    eq(art("heating"), true, "art from 1 stack by default")
    ns.db.overlay.heatingFrom = 3
    Overlay:Update()
    eq(art("heating"), false, "set to 3: not yet")
    CASTS["Pyroblast"], CASTS["Fireball"] = 1650, 2200   -- with haste too: still 3 stacks
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.heating.stacks, 3, "75% faster: 3 stacks")
    eq(art("heating"), true, "art at 3")
    eq(Overlay.frame.art.heating2._shown and Overlay.frame.art.heating3._shown, true, "3 stacks: 3 rings")
    ns.db.overlay.heatingFrom = 1
    CASTS["Pyroblast"] = 1650 * 2 / 1.5   -- 50% faster: 2 stacks
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.heating.stacks, 2, "2 stacks")
    eq(art("heating"), true, "ring 1")
    eq(Overlay.frame.art.heating2._shown, true, "ring 2")
    eq(Overlay.frame.art.heating3._shown, false, "no ring 3")
    eq(Overlay.GlowCount, nil, "no button glow any more")
    COMBAT = false
end)

test("spell overlay: switches, the game's own art, combat only, test and preview", function()
    ovReset()
    UNITS.player.auras = { ARMOR, 12536 }
    ovEvent("UNIT_AURA", "player")
    eq(art("clearcasting"), true, "Clearcasting")
    ns.db.overlay.procs.clearcasting = false Overlay:Update()
    eq(art("clearcasting"), false, "its switch off")
    ns.db.overlay.procs.clearcasting = true
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 12536)
    eq(art("clearcasting"), true, "the game sends its alert but draws nothing (Forever): ours shows")
    SpellActivationOverlayFrame = CreateFrame("Frame")
    SpellActivationOverlayFrame.overlaysInUse = { [12536] = {} }
    SpellActivationOverlayFrame.IsVisible = function() return true end
    Overlay:Update()
    eq(art("clearcasting"), false, "the game draws it: not twice")
    ns.db.overlay.leaveGame = false Overlay:Update()
    eq(art("clearcasting"), true, "unless asked")
    ns.db.overlay.combatOnly = true Overlay:Update()
    eq(art("clearcasting"), false, "only in combat")
    SpellActivationOverlayFrame = nil
    ns.db.overlay.combatOnly = false
    ns.db.overlay.enabled = false Overlay:Update()
    eq(frameShown(), false, "feature off")
    ns.db.overlay.enabled = true
    UNITS.player.auras = { ARMOR }
    ovEvent("UNIT_AURA", "player")
    Overlay:SetPreview(true)
    eq(art("barrage") and art("fingers"), true, "options page preview")
    eq(Overlay.frame.art.fingers.tex.right._shown, true, "Fingers of Frost at 2 stacks: both sides")
    Overlay:SetPreview(false)
    eq(frameShown(), false, "preview gone")
    Overlay:Test()
    eq(art("clearcasting") and art("barrage") and art("pom") and art("heating") and art("fingers") and art("frozen"), true,
        "test shows every proc at once")
    eq(Overlay.frame.art.heating2._shown, false, "Heating Up starts at 1 ring")
    advance(2) Overlay:Update()
    eq(Overlay.frame.art.heating2._shown, true, "then 2 rings")
    eq(Overlay.frame.art.fingers.tex.right._shown, true, "Fingers of Frost at 2")
    advance(2) Overlay:Update()
    eq(Overlay.frame.art.heating3._shown, true, "then 3 rings")
    advance(20) Overlay:Update()
    eq(Overlay.test, nil, "test ends") eq(frameShown(), false)
end)

test("spell overlay: frozen target from its debuff, the game's alert, or your Frost Nova landing", function()
    ovReset()
    UNITS.mob = { name = "Boar", class = "WARRIOR", level = 60, auras = {}, debuffs = {} }
    TARGET = "mob"
    ovEvent("PLAYER_TARGET_CHANGED")
    eq(Overlay.state.frozen.active, false, "not frozen")
    UNITS.mob.debuffs = { 12494 }
    ovEvent("UNIT_AURA", "target")
    eq(Overlay.state.frozen.active, true, "Frostbite: frozen") eq(art("frozen"), true)
    eq(Overlay.frame.art.frozen.tex.topcw._shown, true, "art above you, turned")
    UNITS.mob.debuffs = {}
    ovEvent("UNIT_AURA", "target")
    eq(art("frozen"), false, "thawed")
    -- in combat the debuffs hide: your Frost Nova on a target within 10 yards counts
    COMBAT = true
    UNITS.mob.debuffs = { "hidden" }
    NEAR = true
    function CheckInteractDistance() return NEAR end
    ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 10230)
    eq(Overlay.state.frozen.active, true, "your Nova landed") eq(Overlay.state.frozen.src, "your Frost Nova")
    advance(9) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.frozen.active, false, "Nova ran out")
    NEAR = false
    ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 10230)
    eq(Overlay.state.frozen.active, false, "target too far for your Nova")
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 122)
    eq(Overlay.state.frozen.active, true, "the game's own alert")
    ovEvent("SPELL_ACTIVATION_OVERLAY_HIDE", 122)
    eq(Overlay.state.frozen.active, false)
    -- Forever in combat: hidden debuffs may be left out of the list (empty), and
    -- only the 8-yard distance check answers on enemies
    UNITS.mob.debuffs = {}
    local asked
    function CheckInteractDistance(u, i) asked = i if i == 2 then return true end error("blocked") end
    advance(1) ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 122)
    eq(asked, 2, "asks the 8-yard check")
    eq(Overlay.state.frozen.active, true, "empty debuff list in combat: your Nova still counts")
    eq(art("frozen"), true, "frost art above you")
    advance(9) ovEvent("SPELL_UPDATE_USABLE")
    function CheckInteractDistance() error("blocked") end
    ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 122)
    eq(Overlay.state.frozen.active, true, "distance check blocked: your Nova counts")
    COMBAT = false
    CheckInteractDistance = nil
    TARGET = nil UNITS.mob = nil
end)

test("spell overlay: looks like Spell Activation Overlay on Forever (spots, sizes, no breathing, half out of combat)", function()
    ovReset()
    local look = { Overlay.Look(Overlay.BY_KEY.clearcasting, 1) }
    eq(look[2], .75, "Clearcasting sits further out")
    eq(({ Overlay.Look(Overlay.BY_KEY.barrage, 1) })[2], .32, "Missile Barrage a bit out")
    local h1 = { Overlay.Look(Overlay.BY_KEY.heating, 1) }
    local h3 = { Overlay.Look(Overlay.BY_KEY.heating, 3) }
    eq(h1[1] < h3[1], true, "Heating Up: inner ring smaller")
    eq(h1[3] < h3[3], true, "and dimmer")
    -- rings spread apart: each ring's inner edge well past the one inside it
    local function edge(k) local sz, out = Overlay.Look(Overlay.BY_KEY.heating, k) return (1 + out) * 128 * sz end
    eq(edge(2) - edge(1) > 30 and edge(3) - edge(2) > 30, true, "rings not on top of each other")
    Overlay.frame.art.barrage.SetAlpha = function(self, v) self._alpha = v end
    UNITS.player.auras = { ARMOR, 400589 }
    ovEvent("UNIT_AURA", "player")
    settle() advance(.3) Overlay:Animate()
    eq(Overlay.frame.art.barrage.outer, .32, "placed out")
    local function alpha() local a = Overlay.frame.art.barrage return a._alpha end
    local outside = alpha()
    eq(Overlay.DEFAULTS.pulse, nil, "no breathing switch")
    advance(.5) Overlay:Animate()
    eq(Overlay.frame.art.barrage.scaled, 1, "no breathing: same size")
    COMBAT = true Overlay:Update()
    Overlay:Animate()
    eq(outside, 1, "out of combat: full strength") eq(alpha(), 1, "same in combat")
    COMBAT = false
end)

test("spell overlay: events only mark a rescan; scans are throttled and cheap", function()
    ovReset()
    local scans = 0
    local real = Overlay.Scan
    Overlay.Scan = function(self) scans = scans + 1 return real(self) end
    local ev = Overlay.events
    for _ = 1, 50 do ev._scripts.OnEvent(ev, "SPELL_UPDATE_COOLDOWN") end
    eq(scans, 0, "50 events: no scan yet")
    eq(Overlay.dirty, true, "just marked")
    for _ = 1, 10 do ev._scripts.OnUpdate(ev, 0.016) end
    eq(scans, 1, "one scan for the lot")
    for _ = 1, 50 do ev._scripts.OnEvent(ev, "UNIT_AURA", "player") ev._scripts.OnUpdate(ev, 0.016) end
    eq(scans <= 6, true, "at most 5 a second while events pour in (" .. scans .. ")")
    for _ = 1, 20 do ev._scripts.OnUpdate(ev, 0.016) end   -- (the last pending one)
    scans = 0
    for _ = 1, 60 do ev._scripts.OnUpdate(ev, 0.016) end
    eq(scans, 0, "out of combat, no events: no scans")
    COMBAT = true
    for _ = 1, 60 do ev._scripts.OnUpdate(ev, 0.016) end
    eq(scans >= 1 and scans <= 3, true, "in combat: a poll every half second (" .. scans .. ")")
    COMBAT = false
    Overlay.Scan = real
    ns.db.overlay.enabled = false
    scans = 0
    Overlay.Scan = function(self) scans = scans + 1 return real(self) end
    ev._scripts.OnEvent(ev, "UNIT_AURA", "player")
    for _ = 1, 60 do ev._scripts.OnUpdate(ev, 0.016) end
    eq(scans, 0, "feature off: nothing runs")
    Overlay.Scan = real
end)

test("spell overlay: /magekit overlay on|off|test and the report, tab reset", function()
    ovReset()
    SlashCmdList.MAGEKIT("overlay off")
    eq(ns.db.overlay.enabled, false, "off")
    SlashCmdList.MAGEKIT("overlay on")
    eq(ns.db.overlay.enabled, true, "on")
    wipe(CHAT)
    SlashCmdList.MAGEKIT("overlay")
    assert(table.concat(CHAT, "\n"):find("Missile Barrage"), "report lists the procs")
    SlashCmdList.MAGEKIT("overlay test")
    eq(Overlay.test ~= nil, true, "test from chat")
    Overlay.test = nil
    ns.db.overlay.scale = 1.5
    ns.ResetSettings("Spell Overlay")
    eq(ns.db.overlay.scale, .8, "tab reset (80% by default)")
end)

-- A battleground: raid group, five people in your party, buffs hidden by the game.
local function battleground()
    reset()
    INSTANCE = "pvp"
    wipe(QB.memory) wipe(QB.refused)
    UNITS.player.auras = { "hidden" }
    UNITS.raid1 = UNITS.player
    RAID = { { unit = "raid1", subgroup = 1 } }
    for i = 2, 4 do
        UNITS["raid" .. i] = { name = "BG" .. i, class = "PRIEST", level = 60, auras = { "hidden" } }
        UNITS["party" .. (i - 1)] = UNITS["raid" .. i]
        RAID[i] = { unit = "raid" .. i, subgroup = 1 }
    end
end
-- Clicks the button and has the game report the cast.
local function click(spellID)
    button._scripts.PreClick(button)
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", spellID)
end

test("PvP raid: buffs are hidden, so it goes by what you cast", function()
    battleground()
    eq(ns.Context(), "pvp")
    eq(act().spell, "Arcane Brilliance", "nothing known: buffs the party once")
    click(23028)
    eq(act().spell, "Mage Armor", "then your armor, the party is remembered")
    click(22783)
    eq(act().type, nil, "all done")
    advance(26 * 60)
    eq(act().spell, "Mage Armor", "armor is running out, Brilliance is not")
    click(22783)
    eq(act().type, nil)
    advance(-26 * 60)
end)

test("PvP raid: 'a more powerful spell is already active' moves on to the next one", function()
    battleground()
    local function err(text) f._scripts.OnEvent(f, "UI_ERROR_MESSAGE", 51, text) end
    local BOUNCED = "A more powerful spell is already active"
    local before = ns.db.groupThreshold
    ns.db.groupThreshold = 0                        -- one at a time
    local first = act()
    eq(first.spell, "Arcane Intellect")
    local who = first.unit
    err(BOUNCED)
    eq(act().unit, who, "no click: not ours")
    button._scripts.PreClick(button) err("Out of range.")
    eq(act().unit, who, "another error")
    button._scripts.PreClick(button) err(BOUNCED)
    assert(act().unit ~= who, "still on " .. tostring(who))
    -- the target button shows them as buffed
    eq(QB.BuffLeft(who, "intellect"), math.huge)
    advance(601)
    eq(act().unit, who, "tries again later")
    button._scripts.PreClick(button) err(BOUNCED)
    UNITS[who].dead = true act() UNITS[who].dead = false
    eq(act().unit, who, "died: the buff is gone")
    advance(-601)
    wipe(QB.refused)
    ns.db.groupThreshold = before
end)

test("PvP raid: only the one who died needs it again", function()
    battleground()
    act() click(23028) act() click(22783)
    COMBAT = true UNITS.raid3.dead = true QB:Refresh() UNITS.raid3.dead = false COMBAT = false
    local a = act()
    eq(a.spell, "Arcane Intellect") assert(a.unit == "raid3" or a.unit == "party2", a.unit)
    click(10157)
    eq(act().type, nil, "done")
end)

test("PvP raid: what was read before the match counts", function()
    battleground()
    for i = 1, 4 do UNITS["raid" .. i].auras = { 10157, 22783 } end
    eq(act().type, nil, "all buffed, readable")
    for i = 1, 4 do UNITS["raid" .. i].auras = { "hidden" } end
    eq(act().type, nil, "still remembered")
end)

test("PvP raid: a cast that failed isn't remembered, and other raids don't guess", function()
    battleground()
    act()
    button._scripts.PreClick(button)
    eq(act().spell, "Arcane Brilliance", "no cast reported: still needed")
    INSTANCE = nil
    eq(ns.Context(), "raid", "a raid in the open world")
    eq(act().type, nil, "unreadable for a moment: nothing claimed")
    C_Secrets = { ShouldAurasBeSecret = function() return true end }
    eq(act().spell, "Arcane Brilliance", "the game says buffs are hidden: by memory")
    C_Secrets = nil
end)

test("PvP raid: one Brilliance is remembered for every raid group, also when the game hides who is who", function()
    local isUnit = UnitIsUnit
    for _, hidden in ipairs({ false, true }) do
        battleground()
        for i = 5, 10 do
            UNITS["raid" .. i] = { name = "BG" .. i, class = "PRIEST", level = 60, auras = { "hidden" } }
            RAID[i] = { unit = "raid" .. i, subgroup = 2 }
        end
        if hidden then UnitIsUnit = function() return SECRET end end
        local casts = 0
        for _ = 1, 4 do
            if act().spell == "Arcane Brilliance" then casts = casts + 1 click(23028) end
        end
        UnitIsUnit = isUnit
        eq(casts, 1, "one cast for both groups")
    end
end)

test("PvP raid: a click that cast nothing doesn't credit a later cast by hand", function()
    battleground()
    ns.db.when.brilliance = {}
    local first = act()
    eq(first.spell, "Arcane Intellect")
    click(10157)
    local who = act().unit
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    eq(act().unit, who, "one click, one cast")
    COMBAT = true button._scripts.PreClick(button, "LeftButton") COMBAT = false
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    eq(act().unit, who, "a press in combat")
    button._scripts.PreClick(button, "RightButton")
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    eq(act().unit, who, "a right-click")
    NAMES_EXTRA[999157] = "Arcane Intellect"
    click(999157)
    assert(act().unit ~= who, "a rank MageKit doesn't know the id of")
    NAMES_EXTRA[999157] = nil
end)

test("rebuff time longer than the buff doesn't cast it in a loop", function()
    battleground()
    local renew = ns.QuickBuff.RENEW
    ns.QuickBuff.RENEW = 1800
    ns.db.when.intellect, ns.db.when.brilliance = {}, {}
    ns.db.when.dampen = { pvp = true }
    for _ = 1, 5 do local s = act().spell if s then click(s:find("Dampen") and 10174 or 22783) end end
    ns.QuickBuff.RENEW = renew
    eq(act().type, nil, "all fresh")
end)

test("reset of the Quick Buff tab puts the order back; open windows follow your place", function()
    reset()
    ns.QuickBuff.MoveStepTo("buff:armor", 1)
    assert(ns.db.order)
    ns.ResetSettings("Quick Buff")
    eq(ns.db.order, nil)
    local n, refresh = 0, ns.Options.Refresh
    ns.PlaceChanged()
    ns.Options.Refresh = function() n = n + 1 end
    ns.PlaceChanged()
    eq(n, 0, "nothing changed")
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60 }
    ns.PlaceChanged()
    eq(n, 1, "joined a group")
    ns.Options.Refresh = refresh
    ns.XP.SetAtMax("other", "dungeon", true)
    assert(ns.FoodList.GroupLine("other"):find("Dungeon"), ns.FoodList.GroupLine("other"))
end)

test("PvP raid: a game that returns no buffs at all isn't read as everyone missing them", function()
    battleground()
    C_Secrets = { ShouldAurasBeSecret = function() return true end }
    for i = 1, 4 do UNITS["raid" .. i].auras = {} end
    act() click(23028) act() click(22783)
    eq(act().type, nil, "remembered although the list is empty")
    C_Secrets = nil
    CHAT = {}
    SlashCmdList.MAGEKIT("buffs")
    assert(CHAT[1]:find("PvP raid"), CHAT[1])
end)

test("PvE raid and PvP raid have their own ticks", function()
    battleground()
    ns.db.when.intellect.pvp, ns.db.when.brilliance.pvp, ns.db.when.mage.pvp = nil, nil, nil
    eq(act().type, nil, "off in battlegrounds")
    INSTANCE = "raid"
    for i = 1, 4 do UNITS["raid" .. i].auras = {} end
    eq(act().spell, "Arcane Brilliance", "on in raids")
end)

test("food: clam dishes, Spirit and Stamina food, and food without the XP bonus", function()
    reset()
    local X = ns.XP
    eq(X.FoodGroup(16971), "spirit") eq(X.FoodNote(16971), "+12 Spirit and Stamina") eq(X.FoodGroup(16766), "stam")
    for _, g in ipairs(X.FOOD_GROUPS) do ns.db.foodWhen[g.key] = { solo = true } end
    BAGS[1], BAGS[2] = 21023, 2681            -- Chimaerok Chops, Roasted Boar Meat
    UNITS.player.level = 50
    eq(X.BestFood("solo"), 2681, "leveling: the XP first")
    BAGS[2] = nil
    eq(X.BestFood("solo"), 21023, "nothing else: still Well Fed")
    BAGS[2] = 250068                          -- Savory Turtle Stew, +20
    UNITS.player.level = 60
    eq(X.BestFood("solo"), 21023, "at 60: the best stats")
end)

test("columns: old saves copy Raid to PvP raid and Group to both healer ticks, once", function()
    local db = { when = { intellect = { raid = true }, amplify = { group = true }, dampen = { solo = true } },
                 supplyWhen = { water = { raid = true }, food = {} }, decurseWhen = { raid = true } }
    ns.MigrateColumns(db)
    eq(db.when.intellect.pvp, true) eq(db.when.amplify.nohealer, true) eq(db.when.dampen.nohealer, nil)
    eq(db.supplyWhen.water.pvp, true) eq(db.supplyWhen.food.pvp, nil) eq(db.decurseWhen.pvp, true)
    db.when.intellect.pvp = nil
    ns.MigrateColumns(db)
    eq(db.when.intellect.pvp, nil, "your later choice stays")
end)

test("group: Amplify with a healer, Dampen without", function()
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.party1 = { name = "A", class = "PRIEST", level = 60, auras = { 10157 } }
    ns.SetWhen(ns.db, "amplify", "group", true)
    ns.SetWhen(ns.db, "dampen", "nohealer", true)
    eq(ns.db.when.amplify.group, true, "different columns don't clear each other")
    eq(act().spell, "Amplify Magic", "a priest can heal")
    UnitGroupRolesAssigned = function() return "DAMAGER" end
    eq(act().spell, "Dampen Magic", "but this one is damage")
    UnitGroupRolesAssigned = function() return "NONE" end
    UNITS.party1.class = "WARRIOR"
    eq(act().spell, "Dampen Magic", "no role, no healing class")
    UnitGroupRolesAssigned = function() return "HEALER" end
    eq(act().spell, "Amplify Magic", "healer role")
    UnitGroupRolesAssigned = nil
    ns.SetWhen(ns.db, "amplify", "nohealer", true)
    eq(ns.db.when.dampen.nohealer, nil, "one or the other")
end)

-- Target button: beside Quick Buff, Arcane Intellect on a friendly player you select
local function slide() for _ = 1, 4 do ns.TargetBuff:Animate(.3) end end   -- lets every animation end
local function friend(level, auras)
    reset()
    UNITS.player.auras = { ARMOR, 10157 }
    UNITS.friend = { name = "Friend", class = "WARRIOR", level = level or 60, auras = auras or {} }
    TARGET = "friend"
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED")
    slide()
    return MageKitTargetBuff
end

test("target button: shows up when you select someone, gone when you don't", function()
    local b = friend()
    eq(b._shown, true) eq(b._attr.type, "spell") eq(b._attr.spell, "Arcane Intellect") eq(b._attr.unit, "target")
    eq(b.icon._desat, false, "bright: they need it")
    eq(act().type, nil, "Quick Buff itself leaves your target alone")
    TARGET = nil
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED")
    eq(b._attr.type, nil, "casts nothing while it slides back") eq(b._shown, true)
    slide()
    eq(b._shown, false)
    TARGET = "player"
    ns.TargetBuff:Refresh() slide()
    eq(b._shown, false, "not for yourself: Quick Buff does that")
    TARGET, UNITS.friend.dead = "friend", true
    ns.TargetBuff:Refresh() slide()
    eq(b._shown, false, "dead")
end)

test("target button: grey with the time left when they have it, the right rank, range", function()
    local b = friend(60, { 23028 })
    eq(b._shown, true) eq(b.icon._desat, true) eq(b.time._text, "30m")
    local renew = ns.QuickBuff.RENEW
    ns.QuickBuff.RENEW = 31 * 60
    ns.TargetBuff:Refresh()
    ns.QuickBuff.RENEW = renew
    eq(b.icon._desat, false, "runs out soon: bright again")
    b = friend(20)
    eq(b._attr.spell, 1461, "level 20: rank 3") eq(b.time._text, "")
    UNITS.friend.far = true
    ns.TargetBuff:Refresh()
    eq(b.icon._color[2], .4, "out of range: red")
    b._scripts.OnEnter(b)
    assert(table.concat(GameTooltip.lines, "|"):find("Out of range"))
end)

test("target button: hidden at the pull, untouched in combat, back after", function()
    local b = friend()
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    eq(b._shown, false)
    COMBAT = true
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED")
    b._scripts.PreClick(b, "LeftButton")
    eq(b._shown, false)
    COMBAT = false
    act()
    eq(b._shown, true)
end)

test("target button: on and off", function()
    local b = friend()
    slash("target off")
    act() slide()
    eq(ns.db.targetButton, false) eq(b._shown, false)
    slash("target on")
    act()
    eq(b._shown, true)
    KNOWN[1459], KNOWN[1460], KNOWN[1461], KNOWN[10156], KNOWN[10157] = nil, nil, nil, nil, nil
    act() slide()
    eq(b._shown, false, "spell not learned")
end)

test("target button: where the game hides buffs it remembers your cast", function()
    local b = friend(60, { "hidden" })
    eq(b.icon._desat, false, "nothing known")
    b._scripts.PreClick(b, "LeftButton")
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    ns.TargetBuff:Refresh()
    eq(b.icon._desat, true) eq(b.time._text, "30m")
    wipe(QB.memory)
    TARGET = nil
end)

test("target button: right of Quick Buff, left only when there is no room", function()
    local b = friend()
    local at
    b.SetPoint = function(_, p) at = p end
    button.GetRight, UIParent.GetRight = function() return 500 end, function() return 1000 end
    b.side = nil
    ns.TargetBuff:Refresh()
    eq(at, "TOPLEFT")
    button.GetRight = function() return 990 end
    ns.TargetBuff:Refresh()
    eq(at, "TOPRIGHT")
    button.GetRight = function() return SECRET end
    ns.TargetBuff:Refresh()
    eq(at, "TOPLEFT", "hidden by the game: the usual side")
    button.GetRight, UIParent.GetRight, b.SetPoint = nil, nil, nil
    TARGET = nil
end)

test("target button: slides out joined to the box, pops, flashes when the buff lands", function()
    local TB, widths = ns.TargetBuff, {}
    local b = friend()
    TARGET = nil ns.TargetBuff:Refresh() slide()
    eq(button.joinR, button, "the box ends at its own edge")
    b.SetWidth = function(_, w) widths[#widths + 1] = w end
    TARGET = "friend"
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED")
    eq(b._shown, true) eq(button.joinR, b, "one panel over both") eq(TB.anim._shown, true)
    TB:Animate(.08) TB:Animate(.08) TB:Animate(.2)
    assert(widths[1] > 1 and widths[1] < 36, "part way out")
    assert(widths[2] > widths[1] and widths[3] > widths[2], "grows")
    eq(widths[#widths], (button.h or 36) + 2, "full width") eq(TB.anim._shown, false, "then rests")
    UNITS.other = { name = "Other", class = "PRIEST", level = 60, auras = {} }
    TARGET = "other"
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED")
    eq(TB.pop, 1, "someone else: a pop, no new slide") eq(TB.p, 1)
    slide()
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    eq(TB.flash, 0, "not cast from the button")
    b._scripts.PreClick(b, "LeftButton")
    f._scripts.OnEvent(f, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10157)
    eq(TB.flash, 1) slide() eq(TB.flash, 0)
    -- a pull in the middle of the slide back: put away at once
    TARGET = nil TB:Refresh() TB:Animate(.05)
    f._scripts.OnEvent(f, "PLAYER_REGEN_DISABLED")
    eq(b._shown, false) eq(TB.p, 0) eq(button.joinR, button) eq(TB.anim._shown, false)
    b.SetWidth = nil
    act()
end)

test("right-click on Quick Buff and the target button opens the Quick Buff tab", function()
    local b = friend()
    local real, tab = ns.Options.Open, nil
    ns.Options.Open = function(_, t) tab = t end
    button._scripts.PostClick(button, "RightButton")
    eq(tab, "Quick Buff") tab = nil
    b._scripts.PostClick(b, "RightButton")
    eq(tab, "Quick Buff")
    ns.Options.Open = real
    TARGET = nil
end)

test("options: settings are picture switches over the table; healer rows", function()
    reset()
    local panels, old = {}, InterfaceOptions_AddCategory
    InterfaceOptions_AddCategory = function(p) panels[#panels + 1] = p end
    ns.Options:Init()
    InterfaceOptions_AddCategory = old
    local page = panels[3]
    page._scripts.OnShow(page)
    -- the settings are tiles: a picture and an on / off switch, nothing else
    local T = page.tiles
    local function flip(id) T[id].switch._scripts.OnClick(T[id].switch) return T[id].switch.on end
    local n = 0
    for _ in pairs(T) do n = n + 1 end
    eq(n, 4)
    local raid, party = T.raid.pair[1], T.raid.pair[2]
    eq(raid.on, true) eq(party.on, false)
    party._scripts.OnClick(party) eq(ns.db.scanRaid, false) eq(raid.on, false) eq(party.on, true)
    party._scripts.OnClick(party) eq(ns.db.scanRaid, false, "a second click changes nothing")
    raid._scripts.OnClick(raid) eq(ns.db.scanRaid, true)
    raid._scripts.OnEnter(raid) eq(GameTooltip.lines[1], "Who gets buffs") raid._scripts.OnLeave(raid)
    eq(flip("party"), false) eq(ns.db.anchor, "free") flip("party") eq(ns.db.anchor, "party")
    eq(flip("target"), false) eq(ns.db.targetButton, false) flip("target") eq(ns.db.targetButton, true)
    ns.db.curses.alone, ns.db.curses.raid = false, false
    eq(flip("curse"), false) eq(ns.db.curses.enabled, false)
    eq(flip("curse"), true) eq(ns.db.curses.enabled, true)
    eq(ns.db.curses.alone, true, "on is on everywhere") eq(ns.db.curses.raid, true)
    eq(#page.themes, #ns.Theme.Choices(), "themes")
    page.themes[1]._scripts.OnClick()
    eq(ns.db.theme, ns.Theme.Choices()[1].value, "picks it")
    local magic = page.boxes["buff:magic"].rows
    eq(#magic, 4, "each with a row for a group without a healer")
    magic[4].set("group", true)
    eq(ns.db.when.dampen.nohealer, true) eq(magic[3].get("group"), nil) eq(magic[4].get("group"), true)
    -- table settings: only the number, explained on hover
    local keep, brill = page.boxes["conjure:water"].stepper, page.boxes["buff:intellect"].stepper
    ns.Options.RefreshAll()
    eq(keep.value._text, "20") eq(brill.value._text, "3")
    keep._scripts.OnEnter(keep)
    eq(GameTooltip.lines[1], "Keep 20 water") assert(GameTooltip.lines[2]:find("fewer than 20"))
    brill._scripts.OnClick(brill)
    eq(brill.menu._shown, true, "a click opens a slider")
    local bs = brill.menu.slider.slider
    bs._scripts.OnValueChanged(bs, 4)
    eq(brill.value._text, "4") eq(brill.menu._shown, true, "stays open while you drag")
    page.sliders.catcher._scripts.OnClick() eq(brill.menu._shown, false, "a click elsewhere closes it")
    brill._scripts.OnClick(brill) page._scripts.OnHide(page)
    eq(brill.menu._shown, false, "leaving the page closes it")
    ns.db.theme = nil
end)

test("defaults: Furkan's set-up (Quick Buff, Range, Barrier, Arcane Blast)", function()
    reset()
    ns.ResetSettings()
    local db = ns.db
    local function on(t) local o = {} for _, c in ipairs({ "solo", "group", "dungeon", "raid", "pvp" }) do if t and t[c] then o[#o + 1] = c end end return table.concat(o, ",") end
    eq(on(db.when.intellect), "solo,group,dungeon,raid,pvp", "Arcane Intellect everywhere")
    eq(on(db.when.brilliance), "raid,pvp", "Arcane Brilliance in raids")
    eq(on(db.when.ice), "solo,group,pvp", "Ice Armor solo, in groups and in PvP raids")
    eq(on(db.when.mage), "dungeon,raid", "Mage Armor in dungeons and PvE raids")
    eq(on(db.when.dampen), "solo", "Dampen Magic solo")
    eq(db.when.dampen.nohealer, true, "and in a group without a healer") eq(db.when.amplify and db.when.amplify.nohealer, nil)
    eq(on(db.when.amplify), "", "no Amplify Magic")
    eq(on(db.gemWhen.citrine) .. "|" .. on(db.gemWhen.ruby), "|solo,group,dungeon,raid,pvp", "only Mana Ruby")
    eq(on(db.gemWhen.jade) .. on(db.gemWhen.agate), "", "no Jade or Agate")
    eq(db.keep.water, 10) eq(db.keep.food, 10)
    eq(on(db.xpWhen.food), "solo,group,dungeon") eq(on(db.xpWhen.bag), "solo,group") eq(on(db.xpWhen.tent), "")
    eq(on(db.decurseWhen), "solo,group,dungeon,raid,pvp") eq(db.scanRaid, true)
    eq(db.range.style, "top") eq(db.range.aeCount, true) eq(db.range.novaPoint[4], 0) eq(db.range.novaPoint[5], -65)
    eq(db.barrier.showTimer, false)
    eq(db.barrier.sides.ice .. db.barrier.sides.mana .. db.barrier.sides.fire .. db.barrier.sides.frost, "leftrightrightright")
    eq(db.blast.castBar, true) eq(db.blast.number, false)
    -- an old saved table (before the per-place table) still moves over as it was
    local old = { enabled = { intellect = true, armor = true }, choice = { armor = "frost" } }
    ns.MigrateWhen(old)
    eq(on(old.when.frost), "solo,group,dungeon,raid,pvp", "old set-up kept") eq(on(old.when.brilliance), "solo,group,dungeon,raid,pvp")
    classicWorld()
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

-- how long the countdown layer is (nil: not shown); the art under it is never cut
local function ovCut(key, side)
    local t = Overlay.frame.art[key].tex[side or "left"]
    assert(t.cut == nil, "the art itself stays whole")
    return t.cd._shown and t.cd.cut or nil
end

test("spell overlay: countdown from the buff's time, kept when combat hides it", function()
    ovReset()
    UNITS.player.auras = { ARMOR, 400589 }   -- (the stub's buffs run out in 1800 s)
    ovEvent("UNIT_AURA", "player")
    settle()
    local a = Overlay.frame.art.barrage
    eq(a.expires, GetTime() - 0.11 + 1800, "the buff's own end time")
    eq(ovCut("barrage"), 1, "starts at full length") eq(ovCut("barrage", "right"), 1, "both sides")
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    KNOWN[5143] = true
    COSTS["Arcane Missiles"] = 0
    local e = a.expires
    advance(10) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, true, "still up (free Missiles)")
    eq(a.expires, e, "hidden in combat: keeps the end time the buff said")
    ns.db.overlay.timer = false Overlay:Update()
    eq(a.expires, nil, "Countdown off") eq(ovCut("barrage"), nil, "no countdown layer")
    eq(Overlay.frame.art.barrage.tex.left._shown, true, "the art still shows")
    ns.db.overlay.timer = true
    COMBAT = false
end)

test("spell overlay: countdown shrinks the art toward its middle, then it's gone", function()
    eq(Overlay.CutAt(0, 10, 0), 1, "full at the start")
    eq(Overlay.CutAt(0, 10, 5), .5, "evenly: half at half time")
    eq(Overlay.CutAt(0, 10, 10), 0, "collapsed fully at the end")
    eq(Overlay.CutAt(nil, nil, 3), 1, "no time: full")
    ovReset()
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    KNOWN[5143] = true
    COSTS["Arcane Missiles"] = 0
    ovEvent("SPELL_UPDATE_USABLE")
    local a = Overlay.frame.art.barrage
    local t0 = GetTime()
    eq(a.expires, t0 + 15, "Missile Barrage: 15 s from when it came up")
    eq(ovCut("barrage"), 1, "full")
    eq(Overlay.animating, true, "animates while it counts down")
    advance(7.5) Overlay:Animate()
    eq(ovCut("barrage"), .5, "half time: the layer is half as long") eq(ovCut("barrage", "right"), .5, "both sides")
    eq(Overlay.frame.art.barrage.tex.left._shown, true, "the art under it stays")
    advance(0.5) ovEvent("SPELL_UPDATE_USABLE")
    eq(a.expires, t0 + 15, "a rescan doesn't start it over")
    advance(7.1) Overlay:Animate()
    eq(Overlay.dirty, true, "time's up: rescan")
    ovEvent("SPELL_UPDATE_USABLE")
    eq(art("barrage"), false, "time's up: gone, even though Missiles still look free")
    COMBAT = false
end)

test("spell overlay: no number on the art", function()
    ovReset()
    UNITS.player.auras = { ARMOR, 400589 }
    ovEvent("UNIT_AURA", "player")
    settle()
    eq(Overlay.frame.art.barrage.tex.left.count, nil, "no countdown text")
end)

test("spell overlay: Fingers of Frost in combat like Spell Activation Overlay: left at 1, both at 2, right goes first", function()
    ovReset()
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.stacks, 1, "first proc: 1 stack")
    eq(art("fingers"), true)
    local tex = Overlay.frame.art.fingers.tex
    eq(tex.left._shown, true, "left side") eq(tex.right._shown, false, "no right side yet")
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.stacks, 2, "procs again while up: 2 stacks")
    settle()
    eq(tex.left._shown and tex.right._shown, true, "both sides")
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.stacks, 2, "never more than 2")
    local t0 = GetTime() - 0.11   -- (art() let the fade-in run a moment)
    eq(Overlay.frame.art.fingers.expires, t0 + 15, "15 s")
    advance(1) ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 400640)
    settle()
    eq(Overlay.state.fingers.stacks, 1, "one Ice Lance: one charge left")
    eq(tex.left._shown, true, "left stays") eq(tex.right._shown, false, "right goes")
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.stacks, 1, "the game updating its alert right after: still 1")
    advance(1) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.fingers.stacks, 1, "a rescan keeps one")
    eq(Overlay.frame.art.fingers.expires, t0 + 15, "same clock")
    advance(1) ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 400640)
    eq(art("fingers"), false, "second Ice Lance: gone")
    ovEvent("SPELL_ACTIVATION_OVERLAY_HIDE", 400670)
    advance(1) ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.stacks, 1, "procs again: 1 stack, left side")
    COMBAT = false
end)

test("spell overlay: Frozen target counts as yours with just Frost Nova", function()
    ovReset()
    KNOWN[122] = true
    wipe(CHAT)
    Overlay.Report()
    assert(table.concat(CHAT, "\n"):find("Frozen target: talent true"), "Frost Nova is enough")
    KNOWN[122] = nil
end)

test("spell overlay: in combat an empty buff list means 'can't tell' (Forever leaves hidden buffs out)", function()
    ovReset()
    COMBAT = true
    UNITS.player.auras = {}
    KNOWN[5143] = true
    COSTS["Arcane Missiles"] = 0
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, true, "free Missiles still tell Barrage")
    ovEvent("SPELL_ACTIVATION_OVERLAY_SHOW", 400670)
    eq(Overlay.state.fingers.active, true, "the game's Fingers of Frost alert")
    eq(Overlay.state.fingers.stacks, 1, "left side")
    COMBAT = false
    ovEvent("UNIT_AURA", "player")
    eq(Overlay.state.fingers.active, false, "out of combat the list is the truth")
end)

test("spell overlay: your Frost Nova stays on the enemies it caught when you switch targets", function()
    ovReset()
    UNITS.boar = { name = "Boar", class = "WARRIOR", level = 60, auras = {}, debuffs = { "hidden" } }
    UNITS.wolf = { name = "Wolf", class = "WARRIOR", level = 60, auras = {}, debuffs = { "hidden" } }
    UNITS.bear = { name = "Bear", class = "WARRIOR", level = 60, auras = {}, debuffs = { "hidden" } }
    local plates = { nameplate1 = "boar", nameplate2 = "wolf", nameplate3 = "bear" }
    local yards = { boar = 3, wolf = 6, bear = 20 }
    local realExists = UnitExists
    function UnitGUID(u) local k = plates[u] or (u == "target" and TARGET) return k and ("Creature-" .. k) end
    function UnitExists(u) if plates[u] then return true end return realExists(u) end
    function CheckInteractDistance(u, i)
        local k = plates[u] or (u == "target" and TARGET)
        if i ~= 2 then error("blocked") end
        return k and yards[k] <= 8
    end
    COMBAT = true
    TARGET = "boar"
    ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 122)
    eq(art("frozen"), true, "Boar frozen")
    yards.wolf = 12   -- (it was caught, then you stepped back)
    local fa = Overlay.frame.art.frozen
    local since, started = fa.since, fa.started
    advance(1)
    TARGET = "wolf" Overlay.events._scripts.OnEvent(Overlay.events, "PLAYER_TARGET_CHANGED")
    eq(Overlay.state.frozen.active, true, "switch to the Wolf: it was caught too (checked at once)")
    eq(fa.since, since, "no fade-in again: no flicker") eq(fa.started, started, "countdown goes on")
    eq(art("frozen"), true, "drawn again")
    TARGET = "bear" ovEvent("PLAYER_TARGET_CHANGED")
    eq(art("frozen"), false, "the Bear was too far: not frozen")
    TARGET = "boar" ovEvent("PLAYER_TARGET_CHANGED")
    eq(art("frozen"), true, "back to the Boar: frozen again")
    advance(9) ovEvent("SPELL_UPDATE_USABLE")
    eq(art("frozen"), false, "Nova ran out")
    COMBAT = false
    UnitGUID, CheckInteractDistance, UnitExists = nil, nil, realExists
    TARGET = nil UNITS.boar, UNITS.wolf, UNITS.bear = nil, nil, nil
end)

test("spell overlay: art opacity 60% by default; old 80% / 50% moves once", function()
    eq(Overlay.DEFAULTS.alpha, .6, "default 60%")
    local d = { alpha = .8 }
    Overlay.Migrate(d)
    eq(d.alpha, .6, "the old default 80% moves to 60%")
    local mid = { alpha = .5, alphaVersion = 1 }
    Overlay.Migrate(mid)
    eq(mid.alpha, .6, "the short-lived 50% moves to 60%")
    d.alpha = .8 Overlay.Migrate(d)
    eq(d.alpha, .8, "only once: set it back to 80% and it stays")
    local mine = { alpha = .65 }
    Overlay.Migrate(mine)
    eq(mine.alpha, .65, "your own value stays")
end)

test("spell overlay: a late end time keeps the countdown as far along as it is", function()
    ovReset()
    UNITS.mob = { name = "Boar", class = "WARRIOR", level = 60, auras = {}, debuffs = {} }
    TARGET = "mob"
    ovEvent("PLAYER_TARGET_CHANGED")
    -- (the stub's debuffs end in 1800 s: more than Frozen's 8 s, so it starts full)
    UNITS.mob.debuffs = { 122 }
    ovEvent("UNIT_AURA", "target")
    local fa = Overlay.frame.art.frozen
    eq(fa.started, GetTime(), "longer than usual: starts now")
    TARGET = nil UNITS.mob = nil
    ovEvent("PLAYER_TARGET_CHANGED")
    -- Missile Barrage read 5 s into its 15 s: a third of the way already
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    local sb = Overlay.state.barrage
    sb.active, sb.stacks, sb.expires, sb.src = true, 1, GetTime() + 10, "buff"
    Overlay:Update()
    eq(Overlay.frame.art.barrage.started, GetTime() - 5, "started 5 s ago")
    COMBAT = false
end)

test("spell overlay: Clearcasting and Missile Barrage up together both show; a guess flicker doesn't blink", function()
    ovReset()
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    KNOWN[5143] = true KNOWN[133] = true KNOWN[116] = true
    COSTS["Arcane Missiles"], COSTS["Fireball"], COSTS["Frostbolt"] = 0, 100, 100
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, true, "Missile Barrage")
    COSTS["Fireball"], COSTS["Frostbolt"] = 0, 0   -- Clearcasting procs too: everything free
    advance(1) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, true, "Clearcasting")
    eq(Overlay.state.barrage.active, true, "Missile Barrage stays (can't tell, not spent)")
    eq(art("clearcasting") and art("barrage"), true, "both visible")
    -- a cost the game can't give for a moment: no blink
    COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100
    advance(.3) ovEvent("SPELL_UPDATE_USABLE")
    eq(art("clearcasting"), true, "off for a moment: still shown")
    COSTS["Fireball"], COSTS["Frostbolt"] = 0, 0
    advance(.3) ovEvent("SPELL_UPDATE_USABLE")
    eq(art("clearcasting"), true, "back: never blinked")
    -- a Fireball spends Clearcasting; Barrage stays
    advance(1) ovEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
    COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100
    advance(.7) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, false, "Clearcasting spent")
    eq(Overlay.state.barrage.active, true, "Missile Barrage still up")
    -- really gone: off after half a second
    COSTS["Arcane Missiles"] = 100
    advance(.3) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, true, "just went off: waits")
    advance(.6) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.barrage.active, false, "half a second later: gone")
    COMBAT = false
end)

test("spell overlay: while you cast, guesses wait (Clearcasting doesn't show and hide over and over)", function()
    ovReset()
    COMBAT = true
    UNITS.player.auras = { "hidden" }
    KNOWN[5143] = true KNOWN[133] = true KNOWN[116] = true
    COSTS["Arcane Missiles"], COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100, 100
    local casting = true
    function UnitCastingInfo() if casting then return "Frostbolt" end end
    COSTS["Fireball"], COSTS["Frostbolt"] = 0, 0   -- the costs jump about mid-cast
    ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, false, "mid-cast: not shown")
    COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100
    advance(.3) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, false, "still not")
    casting = false
    COSTS["Fireball"], COSTS["Frostbolt"] = 0, 0
    advance(.3) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, true, "cast done, everything free: Clearcasting")
    casting = true
    COSTS["Fireball"], COSTS["Frostbolt"] = 100, 100
    advance(.8) ovEvent("SPELL_UPDATE_USABLE")
    eq(Overlay.state.clearcasting.active, true, "casting again: stays up, no blink")
    UnitCastingInfo = nil
    COMBAT = false
end)

test("spell overlay: Missiles under Missile Barrage don't take Clearcasting away", function()
    ovReset()
    UNITS.player.auras = { 12536, 400589 }
    Overlay:Scan() Overlay:Update()
    COMBAT = true
    UNITS.player.auras = {}
    Overlay:OnCast(5143)
    eq(Overlay.state.barrage.active, false, "Barrage spent")
    eq(Overlay.state.clearcasting.active, true, "Clearcasting stays")
    Overlay:OnCast(133)
    eq(Overlay.state.clearcasting.active, false, "a Fireball spends it")
    COMBAT = false
end)

-- The game's aura frame (Forever): it draws the buff procs, also in combat
local function fakeAuraGame()
    local made = {}
    C_Secrets = { GetSpellAuraSecrecy = function() return 1 end }
    C_AddOns = C_AddOns or {}
    local oldLoad = C_AddOns.LoadAddOn
    C_AddOns.LoadAddOn = function(n) made.loaded = n return true end
    AuraContainerSortMethod, AuraContainerSortDirection = { ExpirationOnly = 5 }, { Reverse = 1 }
    local oldEnum = Enum
    Enum = { StatusBarFillStyle = { StandardNoRangeFill = 9 }, StatusBarTimerDirection = { RemainingTime = 1 } }
    local realCF = CreateFrame
    CreateFrame = function(kind, name, parent, tmpl)
        local c = realCF(kind, name)
        if kind ~= "AuraContainer" then return c end
        made.container, made.template, made.slots, made.enabled = c, tmpl, {}, {}
        c.AddAuraSlot = function(self, key, filter, o)
            local b = realCF("Frame")
            local bar = realCF("StatusBar")
            bar.art, bar.cd, bar.mask = realCF("Texture"), realCF("Texture"), realCF("MaskTexture")
            bar.cooldown, bar.durationBar = realCF("Cooldown"), realCF("StatusBar")
            b.applicationBar, b.fadeIn = bar, {}
            b.SetApplicationBar = function(_, _, opt) b.apps = opt end
            b.SetDurationBar = function(_, _, opt) b.dur = opt end
            b.AddAuraShownAnimation = function(_, g) b.fades = g end
            o.initializeFrame(b)
            made.enabled[key] = true
            -- from here on the piece and all in it are off limits, as in the game
            for _, x in ipairs({ b, bar, bar.art, bar.cd, bar.mask, bar.cooldown, bar.durationBar }) do
                for _, m in ipairs({ "SetShown", "Show", "Hide", "SetAlpha", "SetTexture", "SetVertexColor" }) do
                    x[m] = function() error("calling '" .. m .. "' on bad self (Attempt to access forbidden object)", 2) end
                end
            end
            made.slots[key] = { filter = filter, ids = o.candidateFilters.includeSpellIDs, b = b, tmpl = o.templateNames[1] }
            return b
        end
        c.SetAuraSlotEnabled = function(self, key, on) made.enabled[key] = on end
        c.GetAuraSlotFrame = function(self, key) return made.slots[key] and made.slots[key].b end
        return c
    end
    return made, function()
        CreateFrame, Enum, C_Secrets = realCF, oldEnum, nil
        C_AddOns.LoadAddOn = oldLoad
        AuraContainerSortMethod, AuraContainerSortDirection = nil, nil
    end
end

test("spell overlay: the game's aura frame draws the buff procs (Fingers of Frost left at 1, right at 2)", function()
    ovReset()
    local made, undo = fakeAuraGame()
    Overlay.native = nil
    local ok, err = pcall(function()
        local n = Overlay:InitNative()
        eq(n ~= nil, true, "set up")
        eq(made.loaded, "Blizzard_AuraContainer", "loads the game's aura frame")
        eq(made.template, "CustomAuraContainerTemplate", "the game's template")
        local l, r = made.slots.magekit_fingers_left, made.slots.magekit_fingers_right
        eq(l.ids[400670] and r.ids[400670], true, "watches the Fingers of Frost buff")
        eq(l.filter, "HELPFUL", "a buff")
        eq(l.tmpl, "MageKitAuraButtonTemplate", "our piece")
        eq(l.b.apps.minApplications, 1, "left from 1 stack")
        eq(r.b.apps.minApplications, 2, "right from 2 stacks")
        eq(made.slots.magekit_barrage_left.b.apps.minApplications, 0, "Missile Barrage: any stack")
        eq(made.slots.magekit_pom_top ~= nil, true, "Presence of Mind on top")
        -- Heating Up: a ring per stack, each from its own count (and copies for "from N")
        eq(made.slots.magekit_heating_r1f1_left.b.apps.minApplications, 1, "ring 1 from 1 stack")
        eq(made.slots.magekit_heating_r2f2_right.b.apps.minApplications, 2, "ring 2 from 2")
        eq(made.slots.magekit_heating_r3f3_left.b.apps.minApplications, 3, "ring 3 from 3")
        eq(made.slots.magekit_heating_r1f3_left.b.apps.minApplications, 3, "ring 1's copy for from-3")
        eq(made.slots.magekit_heating_r2f1_left, nil, "no ring 2 below 2 stacks")
        Overlay:Update()
        eq(made.enabled.magekit_heating_r1f1_left, true, "from 1: ring 1 from 1 stack")
        eq(made.enabled.magekit_heating_r1f3_left, false, "its from-3 copy off")
        ns.db.overlay.heatingFrom = 3
        Overlay:Update()
        eq(made.enabled.magekit_heating_r1f1_left, false, "from 3: ring 1 waits for 3")
        eq(made.enabled.magekit_heating_r1f3_left, true, "ring 1 shows at 3")
        eq(made.enabled.magekit_heating_r3f3_right, true, "ring 3 at 3")
        ns.db.overlay.heatingFrom = 1
        Overlay:Update()
        eq(made.slots.magekit_frozen_topcw, nil, "Frozen target stays MageKit's own")
        eq(l.b.dur.direction, 1, "countdown follows the time left")
        eq(l.b.fades ~= nil, true, "fades in")

        -- a Fingers of Frost buff: the game draws it, MageKit's own art doesn't
        UNITS.player.auras = { 400670 }
        Overlay:Scan() Overlay:Update()
        eq(art("fingers"), false, "no second copy of the art")
        eq(made.enabled.magekit_fingers_left, true, "slot on")
        eq(made.enabled.magekit_fingers_left_plain, false, "its copy without countdown off")
        eq(frameShown(), true, "the frame holding the game's art stays shown")

        -- settings: proc off, then combat only
        ns.db.overlay.procs.fingers = false
        Overlay:Update()
        eq(made.enabled.magekit_fingers_left, false, "proc off: slot off")
        eq(made.enabled.magekit_fingers_right, false, "both pieces")
        ns.db.overlay.procs.fingers = true
        ns.db.overlay.combatOnly = true
        Overlay:Update()
        eq(made.enabled.magekit_fingers_left, false, "combat only, out of combat: off")
        COMBAT = true
        Overlay:Update()
        eq(made.enabled.magekit_fingers_left, true, "in combat: on")
        COMBAT = false
        ns.db.overlay.combatOnly = false

        -- countdown off: the layer hides
        ns.db.overlay.timer = false
        Overlay:Update()
        eq(made.enabled.magekit_fingers_left, false, "countdown off: that piece off")
        eq(made.enabled.magekit_fingers_left_plain, true, "the copy without countdown on")
        eq(made.slots.magekit_fingers_left_plain.b.applicationBar.cd._shown, false, "no countdown layer on it")
        eq(made.slots.magekit_fingers_right_plain.b.apps.minApplications, 2, "the copy counts stacks too")
        ns.db.overlay.timer = true
        Overlay:Update()
        eq(made.enabled.magekit_fingers_left, true, "countdown back")
        eq(made.enabled.magekit_fingers_left_plain, false, "the copy off again")

        -- the options sample draws MageKit's own art; the game's waits
        Overlay:SetPreview(true)
        eq(made.enabled.magekit_barrage_left, false, "sample: game art off")
        eq(made.enabled.magekit_barrage_left_plain, false, "both copies")
        eq(art("fingers"), true, "sample shows")
        Overlay:SetPreview(false)
        eq(made.enabled.magekit_barrage_left, true, "back on")
    end)
    Overlay.native = nil
    undo()
    UNITS.player.auras = {}
    if not ok then error(err, 0) end
end)

test("spell overlay: a piece the game's aura frame can't set up: MageKit draws everything itself", function()
    ovReset()
    local made, undo = fakeAuraGame()
    Enum.StatusBarFillStyle = nil   -- (Fingers of Frost's stack pieces fail to set up)
    Overlay.native = nil
    local n = Overlay:InitNative()
    undo()
    eq(n, nil, "not used")
    eq(Overlay:Native(Overlay.BY_KEY.barrage), false, "MageKit draws Missile Barrage")
    Overlay.native = nil
end)

test("spell overlay: without the game's aura frame MageKit draws everything itself", function()
    ovReset()
    Overlay.native = nil
    eq(Overlay:InitNative(), nil, "no C_Secrets: none")
    eq(Overlay:Native(Overlay.BY_KEY.fingers), false, "MageKit draws Fingers of Frost")
    Overlay.native = nil
end)

-- Quick Buff's curse drawer; the game's aura frame lights it
local function curseWorld(noAuras)
    reset()
    COMBAT = false
    local w = { watch = {}, containers = {}, drivers = {} }
    local function safe() assert(not COMBAT, "locked in combat") end
    RegisterUnitWatch = function(b) safe() w.watch[b.unit] = true end
    UnregisterUnitWatch = function(b) safe() w.watch[b.unit] = nil end
    -- what the game makes of the macro conditions
    local function decide(f, v)
        local inRaid, group = RAID ~= nil, RAID ~= nil or UNITS.party1 ~= nil
        for part in v:gmatch("[^;]+") do
            local cond, act = part:match("(%[.-%])") or "", part:match("(%a+)%s*$")
            local yes = true
            for c in cond:gmatch("[%w:]+") do
                if c == "combat" then yes = yes and (w.fight or COMBAT)
                elseif c == "group" then yes = yes and group
                elseif c == "group:raid" then yes = yes and inRaid
                elseif c == "nogroup:raid" then yes = yes and not inRaid
                else error("condition " .. c) end
            end
            if yes then
                f:SetShown(act == "show")
                break
            end
        end
    end
    -- a fight starts: the game shows the buttons, then locks them
    function w.pull() w.fight = true w.game() COMBAT = true end
    function w.peace() w.fight, COMBAT = nil, false w.game() end
    function w.game() for f, v in pairs(w.drivers) do decide(f, v) end end   -- the group changed
    RegisterStateDriver = function(f, _, v) safe() w.drivers[f] = v decide(f, v) end
    UnregisterStateDriver = function(f) safe() w.drivers[f] = nil end
    local realCF, oldAddOns = CreateFrame, C_AddOns
    if not noAuras then C_AddOns = { LoadAddOn = function(n) w.loaded = n return true end } end
    CreateFrame = function(kind, name, parent, tmpl)
        local o = realCF(kind, name)
        o._tmpl, o._parent, o.pts = tmpl, parent, {}
        if tmpl and tmpl:find("Secure") then       -- the game locks these in combat
            for _, m in ipairs({ "SetPoint", "ClearAllPoints", "SetScale", "SetSize", "SetHeight" }) do
                o[m] = function(self, ...)
                    safe()
                    self["_" .. m] = { ... }
                    if m == "ClearAllPoints" then self.pts = {} elseif m == "SetPoint" then self.pts[#self.pts + 1] = { ... } end
                end
            end
            o.SetShown = function(self, v) safe() self._shown = v and true or false end
            o.SetFrameRef = function(self, k, f) self.refs = { [k] = f } end
        end
        if kind == "AuraContainer" then
            for _, m in ipairs({ "SetPoint", "ClearAllPoints" }) do   -- a secure button hangs on it: locked too
                o[m] = function(self, ...)
                    safe()
                    if m == "ClearAllPoints" then self.pts = {} else self.pts[#self.pts + 1] = { ... } end
                end
            end
            o.AddAuraGroup = function(_, _, filter, opt)
                assert(opt.maxFrameCount == 1)
                o.filter, o.types, o.wide = filter, opt.candidateFilters.includeDispelTypes, opt.layout.elementWidth
                o.ids = opt.candidateFilters.includeSpellIDs
                for _ = 1, 10 do                       -- the game makes them ten at a time
                    local a = realCF("AuraButton")
                    a.SetIcon = function(_, t) a.icon = t end
                    a.CreateAnimationGroup = function()
                        local g = {}
                        g.CreateAnimation = function()
                            local s = setmetatable({}, { __index = function() return function() end end })
                            s.SetOrigin = function(_, ...) s.from = { ... } end
                            g[#g + 1] = s
                            return s
                        end
                        return g
                    end
                    a.AddAuraShownAnimation = function(_, g) a.slide = g end
                    opt.initializeFrame(a)
                    o.aura = a
                end
            end
            o.SetFlowLayoutAnchorPoint = function(_, p) o.from = p end
            o.SetFlowLayoutGrowthDirection = function(_, h) o.grow = h end
            o.SetUnit = function(_, u) o.unit = u end
            o.SetEnabled = function(_, v) o.on = v end
            o.UpdateAllAuras = function() o.updates = (o.updates or 0) + 1 end
            w.containers[#w.containers + 1] = o
        elseif tmpl and tmpl:find("DisableUntrustedLayoutScripts") then
            o.SetPoint = function(self, ...) if tmpl:find("Secure") then safe() end self.pts[#self.pts + 1] = { ... } end
            o.ClearAllPoints = function(self) if tmpl:find("Secure") then safe() end self.pts = {} end
        end
        return o
    end
    AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Down = -1, Up = 1 } }
    -- Where the game puts the left or right edge of f, from the left edge of the row;
    -- w.cursed = { party1 = true }: a container is one button wide with a curse, else 1 px.
    w.cursed = {}
    function w.edge(row, f, edge)
        if f == row then return edge == "LEFT" and 0 or ns.Curses.W end
        local at = {}
        for _, p in ipairs(f.pts) do
            local e = p[1]:match("LEFT") or p[1]:match("RIGHT")
            local other = type(p[2]) == "table" and p[2] or row
            at[e] = w.edge(row, other, (p[3] or p[1]):match("LEFT") or "RIGHT") + (p[4] or 0)
        end
        if f.unit and f.wide then
            local wide = w.cursed[f.unit] and f.on and f.wide or 1
            at.LEFT = at.LEFT or at.RIGHT - wide
            at.RIGHT = at.RIGHT or at.LEFT + wide
        end
        return at[edge]
    end
    local C = ns.Curses
    for _, k in ipairs({ "sample", "party", "raid", "set", "sets", "events", "native",
        "err", "dirty", "waiting", "preview", "side", "high" }) do C[k] = nil end
    function w.done()
        CreateFrame, C_AddOns = realCF, oldAddOns
        for _, k in ipairs({ "sample", "party", "raid", "set", "sets" }) do C[k] = nil end
        AnchorUtil = nil
    end
    return w, C
end
local function curseTest(name, noAuras, fn)
    test("curse button: " .. name, function()
        local w, C = curseWorld(noAuras)
        local ok, err = pcall(fn, w, C)
        COMBAT = false
        w.done()
        if not ok then error(err, 0) end
    end)
end

curseTest("a secure button per person casts Remove Lesser Curse on them, lit by the game", false, function(w, C)
    UNITS.party1 = { name = "Palador", class = "WARRIOR", level = 60 }
    C:Create()
    eq(w.loaded, "Blizzard_AuraContainer", "the game's aura frame")
    eq(C.native, true, "used")
    eq(#w.containers, 5, "one per person")
    for i, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
        local b, c = C.party.people[i], C.party.people[i].aura
        eq(b._tmpl:find("SecureActionButtonTemplate") ~= nil, true, "secure")
        eq(b._tmpl:find("DisableUntrustedLayoutScriptsTemplate") ~= nil, true, "may hang on a container")
        eq(b._attr.unit, unit, "fixed unit")
        eq(b._attr["*type1"], "spell") eq(b._attr["*spell1"], "Remove Lesser Curse")
        eq(b._attr["*type2"], nil, "right-click doesn't cast")
        eq(c.unit, unit, "watches the same person")
        eq(c.filter, "HARMFUL") eq(c.types.Curse, true, "curses") eq(c.types.Magic, nil, "only curses")
        eq(c.aura._mouse, false, "clicks go through") eq(c.on, true, "on")
        eq(c.aura.icon ~= nil, true, "the curse's icon")
        eq(#c.aura.slide, 2, "the game plays the slide: the part and its icon") eq(c.aura.slide[1].from[1], "LEFT")
    end
    eq(C.raid, nil, "no raid set until there is a raid")
end)

-- What you see in the one place in view: whose button, and the number.
local function look(w, C, row)
    local W, on, number = C.W, nil, nil
    for _, b in ipairs(row.people) do
        local l, r = w.edge(row, b, "LEFT"), w.edge(row, b, "RIGHT")
        eq(r - l, w.cursed[b.unit] and b.aura.on and W or 0, b.unit .. ": one button wide, or nothing")
        if r > l and l == 0 then eq(on, nil, "one at a time") on = b.unit end
    end
    local base = w.edge(row, row.strip, "LEFT")
    for _, t in pairs(row.counts) do
        local x = base + t.pts[1][4]                  -- its right edge
        if x > 0 and x <= W then eq(x, W - 2, "at the right") eq(number, nil) number = t.text._text end
    end
    return on, number, w.edge(row, row.gate, "RIGHT") - w.edge(row, row.gate, "LEFT")
end

curseTest("one big button: the first cursed person, and +n for the others", false, function(w, C)
    C:Create()
    for _, side in ipairs({ "RIGHT", "LEFT" }) do
        local r, ur = button.GetRight, UIParent.GetRight
        if side == "LEFT" then
            button.GetRight = function() return 1000 end UIParent.GetRight = function() return 1010 end
        end
        C:Place(true)
        button.GetRight, UIParent.GetRight = r, ur
        eq(C.side, side)
        eq(C.party._SetPoint[3], "TOP" .. side, "at that end of the box") eq(C.party._SetPoint[2], button)
        for _, case in ipairs({
            { {}, nil, nil, 0 },
            { { "player" }, "player", nil, 1 },
            { { "party3" }, "party3", nil, 1 },
            { { "party1", "party4" }, "party1", "+1", 2 },
            { { "player", "party1", "party2", "party3", "party4" }, "player", "+4", 5 },
        }) do
            w.cursed = {}
            for _, u in ipairs(case[1]) do w.cursed[u] = true end
            local on, number, gate = look(w, C, C.party)
            eq(on, case[2], "whose button") eq(number, case[3], "the number")
            eq(gate, case[4] * C.W + 1, "the purple button shows only with a curse")
        end
    end
end)

curseTest("only in combat, as high as the box; gone when Quick Buff is off", false, function(w, C)
    C:Create()
    eq(C.party._shown, false, "out of combat the target button has this place")
    eq(C.party._parent, button, "part of the box")
    eq(C.W, (button.h or 36) + 2, "as wide as the target button")
    local old, was = C.party, button.h
    button.h = 40 C:Place()
    eq(C.party ~= old, true, "its own set for another height, not a scaled one") eq(C.W, 42)
    eq(w.drivers[old], nil, "the other one is away") eq(C.party.people[1].aura.wide, 43)
    button.h = was C:Place()
    eq(C.party, old, "and back")
    w.pull()
    eq(C.party._shown, true, "the game shows it")
    C:Place() C:Paint()                     -- (the stub errors on any locked call)
    w.peace()
    eq(C.party._shown, false)
    slash("hide") w.fight = true w.game()
    eq(C.party._shown, false, "off with Quick Buff")
    w.fight = nil slash("show")
end)

curseTest("combat: nothing locked is touched, changes wait for the end", false, function(w, C)
    C:Create()
    w.pull()
    ns.db.curses.enabled = false
    C:Apply()
    C:OnEvent("GROUP_ROSTER_UPDATE")
    eq(C.party._shown, true, "still there")
    eq(C.party.people[2].aura.updates, 1, "a new party1: the game looks again")
    w.peace()
    C:OnEvent("PLAYER_REGEN_ENABLED")
    eq(w.drivers[C.party], nil, "off after the fight") eq(C.party._shown, false)
    eq(C.party.people[1].aura.on, false, "nothing left running")
end)

curseTest("a reload in combat sets up when the fight ends", false, function(_, C)
    COMBAT = true
    C:Create()
    eq(C.party, nil, "not in combat")
    C:Apply() C:Place() C:Paint()
    C.Report()
    COMBAT = false
    C:OnEvent("PLAYER_REGEN_ENABLED")
    eq(C.party ~= nil, true, "made")
end)

curseTest("switches: alone, spell not learned", false, function(w, C)
    C:Create()
    eq(w.drivers[C.party], "[combat] show; hide")
    ns.db.curses.alone = false C:Apply()
    eq(w.drivers[C.party], "[combat,group] show; hide")
    w.pull() eq(C.party._shown, false, "alone: not there") w.peace()
    KNOWN[475] = nil C:OnEvent("SPELLS_CHANGED")
    eq(w.drivers[C.party], nil, "spell not known: never") eq(C.party._shown, false)
    KNOWN[475] = true ns.db.curses.alone = true C:OnEvent("SPELLS_CHANGED")
    eq(w.drivers[C.party], "[combat] show; hide", "learned: there")
end)

curseTest("the target button makes room for the sample; both gone when a fight starts", false, function(_, C)
    local b = friend()
    C:Create()
    eq(C.sample._shown, false)
    eq(ns.TargetBuff.Pick() ~= nil, true)
    C:SetPreview(true)
    eq(C.sample._shown, true)
    eq(ns.TargetBuff.Pick(), nil) eq(ns.TargetBuff.Part(), nil)
    C:Animate(.12) eq(C.sample.p, .5, "slides like the target button")
    local wide
    C.sample.view.SetWidth = function(_, v) wide = v end
    C:Animate(1) eq(wide, C.W, "all out")
    C:SetPreview(false)
    eq(C.sample._shown, true, "slides back") eq(ns.TargetBuff.Pick(), nil, "its place is still taken")
    C:Animate(1)
    eq(C.sample._shown, false)
    eq(ns.TargetBuff.Pick() ~= nil, true, "back")
    C:SetPreview(true)
    C:OnEvent("PLAYER_REGEN_DISABLED")
    eq(C.sample._shown, false)
    eq(b._shown, false, "not left there, locked")
    TARGET = nil
end)

curseTest("pointing at the target button's setting shows a sample that casts nothing", false, function(_, C)
    local T = ns.TargetBuff
    local b = friend()
    TARGET = nil
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED") slide()
    eq(b._shown, false, "nobody selected")
    C:Create()
    local panels, old = {}, InterfaceOptions_AddCategory
    InterfaceOptions_AddCategory = function(p) panels[#panels + 1] = p end
    ns.Options:Init()
    InterfaceOptions_AddCategory = old
    local page = panels[3]
    page._scripts.OnShow(page)
    local target, curse = page.tiles.target.switch, page.tiles.curse.switch
    target._scripts.OnEnter(target) slide()
    eq(b._shown, true, "sample") eq(b:GetAttribute("type"), nil, "casts nothing")
    b._scripts.PreClick(b, "LeftButton") b._scripts.OnEnter(b) eq(T.cast, nil)
    -- over to the curse button's setting and back
    target._scripts.OnLeave(target) curse._scripts.OnEnter(curse)
    eq(b._shown, false, "makes room") eq(C.sample._shown, true)
    curse._scripts.OnLeave(curse) target._scripts.OnEnter(target)
    eq(b._shown, false, "waits for its place")
    C:Animate(1) slide()
    eq(C.sample._shown, false) eq(b._shown, true, "then slides out")
    -- a real target takes over, and stays when the mouse leaves
    TARGET = "friend"
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED") slide()
    eq(b:GetAttribute("type"), "spell")
    target._scripts.OnLeave(target) slide()
    eq(b._shown, true, "for your target")
    TARGET = nil
    f._scripts.OnEvent(f, "PLAYER_TARGET_CHANGED") slide()
    eq(b._shown, false)
    target._scripts.OnEnter(target) slide()
    T:HideForCombat()
    eq(b._shown, false, "a fight starts") eq(T.preview, false)
    target._scripts.OnLeave(target)
    ns.db.targetButton = false
    target._scripts.OnEnter(target) slide() eq(b._shown, false, "switched off: no sample")
    ns.db.targetButton = true
    page._scripts.OnHide(page) slide()
    eq(T.preview, false, "page closed") eq(b._shown, false)
end)

curseTest("the sample's icon is in front of its panel, the count in front of the icon", false, function(_, C)
    C:Create()
    local panel = {}
    local real = ns.Glass.Panel
    ns.Glass.Panel = function(f, ...) panel[f] = true return real(f, ...) end
    local iconOn
    local round = ns.Glass.RoundIcon
    ns.Glass.RoundIcon = function(f, icon) iconOn = f return round(f, icon) end
    local s = C:NewSample()
    ns.Glass.Panel, ns.Glass.RoundIcon = real, round
    eq(panel[s.part], true)
    eq(iconOn._parent, s.part, "a child is drawn over its parent")
    eq(s.count._parent, iconOn)
end)

curseTest("out of range or dead: not watched, not counted; unknown range is", false, function(w, C)
    UNITS.party1 = { name = "Far", class = "ROGUE", far = true }
    UNITS.party2 = { name = "Dead", class = "ROGUE", dead = true }
    UNITS.party3 = { name = "Ok", class = "ROGUE" }
    C:Create()
    w.pull()
    local function on(i) return C.party.people[i].aura.on end
    C:Paint()
    eq(on(1), true, "you") eq(on(2), false, "far") eq(on(3), false, "dead") eq(on(4), true, "in range")
    w.cursed = { party1 = true, party2 = true, party3 = true }
    local who, number = look(w, C, C.party)
    eq(who, "party3", "the one you can help, not the far one") eq(number, nil, "and nobody else counts")
    UNITS.party1.far = nil
    C:Paint()
    who, number = look(w, C, C.party)
    eq(who, "party1", "back in range, in the fight") eq(number, "+1")
    local old = IsSpellInRange
    UNITS.party1.far = true
    IsSpellInRange = function() return SECRET end
    C:Paint()
    IsSpellInRange = old
    eq(on(2), true, "game won't say: watched")
end)

curseTest("no aura frame: no button, no error, the report says so", true, function(w, C)
    C:Create()
    eq(C.native, false) eq(C.party, nil)
    w.pull() C:Paint() C.Report() w.peace()
    C:SetPreview(true) eq(C.sample._shown, true) C:SetPreview(false)
end)

curseTest("raid: everyone counts, the first cursed one shows", false, function(w, C)
    RAID = {}
    for i = 1, 4 do
        UNITS["raid" .. i] = { name = "R\195\169mi" .. i, class = "PRIEST" }
        RAID[i] = { unit = "raid" .. i, subgroup = 1 }
    end
    C:Create()
    eq(#C.raid.people, 40) eq(#w.containers, 45)
    w.cursed = { raid3 = true, raid17 = true, raid40 = true }
    local on, number = look(w, C, C.raid)
    eq(on, "raid3") eq(number, "+2")
    for i = 1, 40 do w.cursed["raid" .. i] = true end
    on, number = look(w, C, C.raid)
    eq(on, "raid1") eq(number, "+39")
    w.pull()
    eq(C.raid._shown, true) eq(C.party._shown, false, "party button away meanwhile")
    C:Paint()
    C:OnEvent("GROUP_ROSTER_UPDATE")
    w.peace()
    C:OnEvent("PLAYER_REGEN_ENABLED")
    C.Report()
    RAID = nil C:Apply()
    w.pull()
    eq(C.party._shown, true, "raid over: the party button") eq(C.raid._shown, false)
    w.peace()
    eq(w.drivers[C.raid], "[combat,group:raid] show; hide", "ready for the next raid, also mid-fight")
    RAID = {} for i = 1, 4 do UNITS["raid" .. i] = nil end ns.db.curses.raid = false C:Apply()
    w.pull()
    eq(C.raid._shown, false, "switched off") eq(C.party._shown, true, "your own party instead")
    w.peace()
end)

curseTest("/magekit curses on|off and the tab reset", false, function(w, C)
    C:Create()
    slash("curses off")
    eq(ns.db.curses.enabled, false) eq(w.drivers[C.party], nil)
    ns.db.curses.raid = false
    ns.ResetSettings("Quick Buff")
    eq(ns.db.curses.enabled, true) eq(ns.db.curses.raid, true)
end)

curseTest("pointing at its settings on the Quick Buff tab shows a sample", false, function(_, C)
    C:Create()
    local panels, old = {}, InterfaceOptions_AddCategory
    InterfaceOptions_AddCategory = function(p) panels[#panels + 1] = p end
    ns.Options:Init()
    InterfaceOptions_AddCategory = old
    local page = panels[3]
    page._scripts.OnShow(page)
    local say = page.tiles.curse.switch
    say._scripts.OnEnter(say)
    eq(C.preview, true) eq(C.sample._shown, true, "sample")
    say._scripts.OnLeave(say)
    C:Animate(1)
    eq(C.preview, false, "mouse away: sample gone") eq(C.sample._shown, false)
    say._scripts.OnEnter(say) page._scripts.OnHide(page)
    eq(C.preview, false, "page closed")
end)

curseTest("target button: the game shows who has Intellect when MageKit can't read it", false, function(w)
    ns.TargetBuff.button = nil
    local b = friend(60, { "hidden" })
    local c = b.game
    eq(c.filter, "HELPFUL") eq(c.unit, "target") eq(c.ids[23028], true, "Brilliance too") eq(c.ids[10157], true)
    eq(c.on, true, "can't read them: the game looks") eq(b.check._shown, false)
    eq(c.updates > 0, true, "at the new target")
    UNITS.friend.auras = { 10157 }
    ns.TargetBuff:Refresh()
    eq(c.on, false, "MageKit sees it itself") eq(b.check._shown, true, "a check: already has it")
    UNITS.friend.auras = {}
    ns.TargetBuff:Refresh()
    eq(c.on, true) eq(b.check._shown, false)
    slash("target")
    TARGET = nil ns.TargetBuff.button = nil
end)

-- What's new: once after an update
test("news: the newest entry is this version, and every tab it opens exists", function()
    local toc = io.open(REPO .. "/MageKit.toc"):read("*a")
    eq(ns.News.LIST[1].version, toc:match("## Version: (%S+)"), "add this release to News.LIST")
    local tabs = {}
    for _, ft in ipairs(ns.FEATURES) do tabs[ft.name] = true end
    for _, v in ipairs(ns.News.LIST) do for _, item in ipairs(v.items) do
        if item.tab then eq(tabs[item.tab], true, item.tab) end
    end end
end)

test("news: once after an update, not for someone new, not in combat", function()
    reset()
    local N, list = ns.News, ns.News.LIST
    N.LIST = { { version = "2.10.0", items = { { name = "c", text = "", tab = "Trade" } } },
        { version = "2.9.0", items = { { name = "b", text = "" } } }, { version = "2.8.0", items = { { name = "a", text = "" } } } }
    local function login(seen, isNew)
        N.frame = nil
        local db = { newsSeen = seen }
        N:MaybeShow(db, isNew)
        return N.frame and #N.frame.items, db.newsSeen
    end
    local rows, seen = login(nil, true) eq(rows, nil, "new: the welcome instead") eq(seen, "2.10.0")
    rows, seen = login(nil) eq(rows, 1, "from before this window: the newest") eq(seen, "2.10.0")
    eq(login("2.8.0"), 2, "both missed versions") eq(login("2.10.0"), nil, "seen") eq(login("3.0.0"), nil, "went back")
    COMBAT = true
    rows, seen = login("2.9.0") eq(rows, nil) eq(seen, "2.9.0", "next login")
    COMBAT = false
    N.frame = nil slash("news") eq(N.frame._shown, true)
    local opened, open = nil, ns.Options.Open
    ns.Options.Open = function(_, tab) opened = tab end
    N.frame.settings._scripts.OnClick()
    ns.Options.Open = open
    eq(opened, "Trade") eq(N.frame._shown, false)
    ns.db.newsSeen = "2.9.0" ns.ResetSettings() eq(ns.db.newsSeen, "2.9.0", "reset keeps it")
    N.LIST, N.frame = list, nil
end)

-- Trade: the water button on the trade window
local Trade = ns.Trade
local SLOTS, MINE, CURSOR_AT   -- bag 0: { id, count, locked }; my trade slots; what is on the cursor
local WATER_SPELLS = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 }
local FOOD_SPELLS = { 587, 597, 990, 6129, 10144, 10145, 28612 }
local function tradeEvent(e, ...) Trade.events._scripts.OnEvent(Trade.events, e, ...) end
local function tradeTest(name, fn)
    test("trade: " .. name, function()
        reset()
        local old = { C_Container, GetTradePlayerItemLink, GetTradePlayerItemInfo, ClickTradeButton, ClearCursor, GetSpellInfo, C_Spell }
        C_Spell = nil
        GetSpellInfo = function(id) for _, s in ipairs(WATER_SPELLS) do if s == id then return "Conjure Water" end end return old[6](id) end
        SLOTS, MINE, CURSOR_AT = {}, {}, nil
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local s = bag == 0 and SLOTS[slot]
                return s and { itemID = s[1], stackCount = s[2], isLocked = s[3] } or nil
            end,
            PickupContainerItem = function(_, slot) CURSOR_AT = slot SLOTS[slot][3] = true end,
        }
        GetTradePlayerItemLink = function(i) return MINE[i] and "|Hitem:" .. MINE[i][1] .. ":0|h" end
        GetTradePlayerItemInfo = function(i) if MINE[i] then return "Water", 1, MINE[i][2] end end
        ClickTradeButton = function(i) MINE[i], CURSOR_AT = SLOTS[CURSOR_AT], nil end
        ClearCursor = function() CURSOR_AT = nil end
        TradeFrame, TradeFrameTradeButton = CreateFrame("Frame"), CreateFrame("Button")
        for _, id in ipairs(WATER_SPELLS) do KNOWN[id] = true end
        for _, id in ipairs(FOOD_SPELLS) do KNOWN[id] = true end
        UNITS.npc = { name = "Bob", class = "PRIEST", level = 60, auras = {} }
        local ok, err = pcall(fn)
        COMBAT = false
        tradeEvent("TRADE_CLOSED")
        C_Container, GetTradePlayerItemLink, GetTradePlayerItemInfo, ClickTradeButton, ClearCursor, GetSpellInfo, C_Spell = unpack(old, 1, 7)
        TradeFrame, TradeFrameTradeButton = nil, nil
        if not ok then error(err, 0) end
    end)
end
-- One click: what the game's secure code would do in between.
local function tradeClick(key)
    local b = Trade.buttons[key]
    b._scripts.PreClick(b)
    local did = b._attr.type
    b._scripts.PostClick(b)
    return did
end
local function does(key, kind, what) eq(Trade.buttons[key].action.kind, kind, what or key) end

tradeTest("each click puts one stack in, water or food", function()
    SLOTS[1], SLOTS[2], SLOTS[3] = { 8079, 20 }, { 8079, 20 }, { 22895, 20 }
    MINE[1] = { 17020, 1 }
    tradeEvent("TRADE_SHOW")
    eq(Trade.buttons.water._shown, true) eq(Trade.buttons.food._shown, true)
    eq(tradeClick("water"), nil, "putting casts nothing")
    eq(MINE[2][1], 8079) eq(MINE[3], nil, "one stack") eq(CURSOR_AT, nil)
    tradeClick("food") eq(MINE[3][1], 22895)
    tradeClick("water") eq(MINE[4][1], 8079)
    does("water", "conjure", "none left") does("food", "conjure")
    tradeEvent("TRADE_CLOSED") eq(Trade.buttons.water._shown, false) eq(Trade.buttons.food._shown, false)
end)

tradeTest("no full stack: a click conjures until there is one", function()
    tradeEvent("TRADE_SHOW")
    eq(tradeClick("water"), "spell") eq(Trade.buttons.water._attr.spell, "Conjure Water")
    SLOTS[1] = { 8079, 10 } tradeEvent("BAG_UPDATE_DELAYED")
    eq(tradeClick("water"), "spell") eq(next(MINE), nil)
    SLOTS[1] = { 8079, 20 } tradeEvent("BAG_UPDATE_DELAYED")
    eq(tradeClick("water"), nil) eq(MINE[1][2], 20)
    eq(tradeClick("food"), "spell") eq(Trade.buttons.food._attr.spell, 28612)
end)

tradeTest("waits while the last one is on its way; slot 7 doesn't count as that", function()
    SLOTS[1], SLOTS[2], SLOTS[3] = { 8079, 20, true }, { 8079, 20 }, { 22895, 20 }
    tradeEvent("TRADE_SHOW") does("water", "wait") does("food", "wait", "the slot isn't free")
    tradeClick("water") eq(next(MINE), nil)
    MINE[7] = { 8079, 20 } tradeEvent("TRADE_PLAYER_ITEM_CHANGED")
    tradeClick("water") eq(MINE[1], SLOTS[2])
end)

tradeTest("a full trade: nothing more", function()
    SLOTS[1] = { 8079, 20 }
    for i = 1, 6 do MINE[i] = { 17020, 1 } end
    tradeEvent("TRADE_SHOW") does("water", "full") does("food", "full")
    eq(tradeClick("water"), nil) eq(MINE[6][1], 17020)
end)

tradeTest("a low level gets a rank they can use, by spell id", function()
    UNITS.npc.level = 30
    SLOTS[1] = { 8079, 20 }
    tradeEvent("TRADE_SHOW")
    does("water", "conjure", "crystal water needs 55")
    eq(Trade.buttons.water._attr.spell, 6127, "Conjure Water rank 4: needs 25")
    eq(Trade.buttons.food._attr.spell, 6129, "Conjure Food rank 4")
    UNITS.npc.level = SECRET
    tradeEvent("TRADE_SHOW") does("water", "put", "level unknown: the best")
end)

tradeTest("gone in combat, back after it, and off with its switch", function()
    local function shown(v, what) for _, b in pairs(Trade.buttons) do eq(b._shown, v, what) end end
    tradeEvent("TRADE_SHOW")
    tradeEvent("PLAYER_REGEN_DISABLED") shown(false, "before the lockdown")
    COMBAT = true tradeEvent("BAG_UPDATE_DELAYED") shown(false)
    COMBAT = false tradeEvent("PLAYER_REGEN_ENABLED") shown(true)
    slash("trade off") shown(false)
    slash("trade on") shown(true)
end)

tradeTest("no spell: gives what there is; nothing at all: no buttons", function()
    for _, id in ipairs(FOOD_SPELLS) do KNOWN[id] = nil end
    for _, id in ipairs(WATER_SPELLS) do KNOWN[id] = nil end
    SLOTS[1] = { 8079, 7 }
    tradeEvent("TRADE_SHOW") does("food", "off")
    tradeClick("water") eq(MINE[1][2], 7)
    MINE, SLOTS = {}, {}
    tradeEvent("TRADE_SHOW") eq(Trade.buttons.water._shown, false)
end)

io.write(("\n%d tests, %d failed\n"):format(count, failures))
return failures == 0
