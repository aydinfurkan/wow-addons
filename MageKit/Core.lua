-- MageKit: saved settings, events and slash commands.
local addonName, ns = ...
local Util = ns.Util
local QB = ns.QuickBuff

BINDING_HEADER_MAGEKIT = "MageKit"
_G["BINDING_NAME_CLICK MageKitQuickBuff:LeftButton"] = "Quick Buff"

local DEFAULTS = {
    shown = true,
    width = 130,            -- button width when no party or player frame can be found
    point = { "CENTER", "UIParent", "CENTER", 0, -180 },
    anchor = "party",       -- "party": pinned under the bottom party frame (player frame when solo); "free": drag it
    groupThreshold = 3,     -- Arcane Brilliance when this many people need it
    targetButton = true,    -- a part of Quick Buff that slides out to buff your friendly target (TargetBuff.lua)
    scanRaid = true,        -- in a raid, single-target buffs cover the whole raid
    atMax = {},             -- where the XP-only ones (food group other, bag, tent) run at max level: key -> { place }
    -- when = { row = { solo, group, dungeon, raid, pvp } }: built by ns.MigrateWhen (Buffs.lua)
    bindZones = {},         -- Hearthstone place -> its zone, learned in game
    keep = {},              -- supply -> conjure / buy below this many (0 = off); filled from Supplies
    cityReminder = true,    -- Reagents: remind to buy low reagents when you enter a capital
    macrosOn = true,        -- Macros tab: MK Portals, MK Health, MK Mana (off = they do nothing)
    range = ns.Range.DEFAULTS, -- range label under your character (Range.lua)
    -- theme: "default" or a theme's key (Themes.lua), saved only once you pick one
    minimap = ns.Minimap.DEFAULTS, -- minimap button (Minimap.lua)
    barrier = ns.Barrier.DEFAULTS, -- barrier bar beside your character (Barrier.lua)
    blast = ns.Blast.DEFAULTS,     -- Arcane Blast stacks bar (ArcaneBlast.lua)
    scrolls = ns.Scrolls.DEFAULTS, -- right-click untranslated scrolls (Scrolls.lua)
    trade = ns.Trade.DEFAULTS,     -- the water button on the trade window (Trade.lua)
    curses = ns.Curses.DEFAULTS,   -- Quick Buff's buttons to remove curses in combat (CurseSquares.lua)
    overlay = ns.Overlay.DEFAULTS, -- proc art around you + countdown (Overlay.lua)
}

local function ApplyDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if db[k] == nil then
            if type(v) == "table" then
                db[k] = {}
                ApplyDefaults(db[k], v)
            else
                db[k] = v
            end
        elseif type(v) == "table" and type(db[k]) == "table" and k ~= "point" then
            ApplyDefaults(db[k], v)
        end
    end
end

-- A fresh copy of every default setting, as a first login would make it.
local function Fresh()
    local fresh = {}
    ApplyDefaults(fresh, DEFAULTS)
    ns.MigrateWhen(fresh)
    ns.Supplies.MigrateGems(fresh)
    ns.Supplies.MigrateWhen(fresh)
    ns.XP.Migrate(fresh)
    ns.Decurse.Migrate(fresh)
    ns.MigrateColumns(fresh)
    return fresh
end

-- Which saved settings belong to which options tab. Quick Buff has the rest.
local REAGENTS = { powder = true, teleport = true, portal = true }
local OWN = { macrosOn = "Macros", cityReminder = "Reminder", range = "Range", barrier = "Barrier", blast = "Arcane Blast", scrolls = "Scrolls", trade = "Trade", overlay = "Spell Overlay",
              bindZones = false, welcomeSeen = false, newsSeen = false, keep = false, minimap = false }

-- Everything back to defaults, or with `tab` ("Range", "Quick Buff", ...) only
-- that tab's settings.
function ns.ResetSettings(tab)
    local db = ns.db
    local fresh = Fresh()
    if not tab then
        local seen, news = db.welcomeSeen, db.newsSeen
        wipe(db)
        for k, v in pairs(fresh) do db[k] = v end
        db.welcomeSeen, db.newsSeen = seen, news  -- these windows stay a one-time thing
        return
    end
    for k, v in pairs(fresh) do
        local owner = OWN[k]
        if owner == nil and type(k) == "string" and k:find("Version$") then owner = false end
        if (owner or "Quick Buff") == tab and owner ~= false then db[k] = v end
    end
    if tab == "Quick Buff" then db.order = nil end   -- not in fresh: no order saved is the default one
    -- keep: reagents belong to Reminder, water / food / gems to Quick Buff.
    db.keep = db.keep or {}
    for k, v in pairs(fresh.keep) do
        if (REAGENTS[k] and "Reminder" or "Quick Buff") == tab then db.keep[k] = v end
    end
end

-- Throttled refresh: many events fire at once (UNIT_AURA in groups).
local pending = false
-- Open windows show where you are and what your level allows: redraw them when that changes.
local shownFor
function ns.PlaceChanged()
    local now = ns.Context() .. (ns.XP.Maxed() and " max" or "")
    if now == shownFor then return end
    shownFor = now
    ns.Options:Refresh()
    ns.FoodList:Refresh()
end
local function RequestRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.15, function()
        pending = false
        QB:Refresh()
        ns.PlaceChanged()
    end)
end
ns.RequestRefresh = RequestRefresh

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")

f:SetScript("OnEvent", function(self, event, arg1, arg2, spellID)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        MageKitDB = MageKitDB or {}
        for k, v in pairs(ns.Supplies.DEFAULT_KEEP) do DEFAULTS.keep[k] = v end
        ApplyDefaults(MageKitDB, DEFAULTS)
        if (MageKitDB.layoutVersion or 0) < 1 then
            MageKitDB.layoutVersion = 1
        end
        MageKitDB.size, MageKitDB.anchorX, MageKitDB.anchorY = nil, nil, nil  -- 0.10.0: fixed size and offset
        MageKitDB.customWidth = nil  -- 0.11.0: always as wide as the party frame
        MageKitDB.locked = nil                                                 -- 0.10.0: Shift+drag always moves
        if (MageKitDB.suppliesVersion or 0) < 1 then
            MageKitDB.keep.powder = 0  -- Arcane Powder reminder starts off (0.7.0 test builds had 20)
            MageKitDB.suppliesVersion = 1
        end
        ns.MigrateWhen(MageKitDB)  -- 0.7.0: per-buff table of where each one runs
        ns.Supplies.MigrateGems(MageKitDB)
        -- 2.0.0: "Buff my target" is its own button, no longer a step of Quick Buff
        MageKitDB.buffTarget, MageKitDB.targetBuffs, MageKitDB.targetWhen = nil, nil, nil
        -- 2.0.0: fixed: buffs renew at 5 minutes, no Intellect for warriors and rogues
        MageKitDB.expireMinutes, MageKitDB.skipManaless = nil, nil
        -- 2.0.0: the curse button is on or off, nothing in between
        MageKitDB.curses.alone, MageKitDB.curses.raid = true, true
        ns.Supplies.MigrateWhen(MageKitDB)  -- 1.8.1: where to conjure water and food
        ns.XP.Migrate(MageKitDB)  -- 0.9.0: XP bonus table
        ns.Decurse.Migrate(MageKitDB)  -- 0.15.0: Remove Lesser Curse step
        if (MageKitDB.range.novaVersion or 0) < 1 then
            MageKitDB.range.novaCount = true  -- 1.0.0: Frost Nova count on for everyone, once
            MageKitDB.range.novaVersion = 1
        end
        ns.MigrateColumns(MageKitDB)  -- 1.8.1: PvE raid / PvP raid, group with / without healer
        ns.db = MageKitDB
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        if class ~= "MAGE" then
            Util.Print("You are not a mage, so Quick Buff stays off on this character.")
            return
        end
        ns.RebuildBuffLookup()
        QB:Create()
        ns.Options:Init()
        ns.Consumables:Init()
        ns.Supplies:Init()
        ns.Portals:Init()
        ns.Range:Create()
        ns.Barrier:Create()
        ns.Blast:Create()
        ns.Scrolls:Create()
        ns.Trade:Create()
        ns.Overlay:Create()
        ns.Curses:Create()
        ns.Minimap:Create()
        ns.Theme:Apply()
        for _, e in ipairs({
            "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
            "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "UNIT_CONNECTION", "UNIT_FLAGS",
            "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELL_DATA_LOAD_RESULT",
            "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "UI_ERROR_MESSAGE",
        }) do
            pcall(self.RegisterEvent, self, e)
        end
        pcall(self.RegisterUnitEvent, self, "UNIT_SPELLCAST_SUCCEEDED", "player")
        -- Range and "running out" change without events; check again every second.
        C_Timer.NewTicker(1, function()
            if not InCombatLockdown() then RequestRefresh() end
        end)
        QB:Refresh()
        -- First login with MageKit: the welcome; after an update: what's new. Once the screen has settled.
        C_Timer.After(3, function()
            ns.News:MaybeShow(ns.db, not ns.db.welcomeSeen)
            ns.Welcome:MaybeShow(ns.db)
        end)
        Util.Print("Quick Buff is ready under your party frames. /magekit for options, /magekit help for commands.")
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.TargetBuff:HideForCombat()
        QB:SetCombat(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        QB:SetCombat(false)
        -- Settings changed in combat (size, pin, show) apply now.
        QB:ApplyLayout()
        if ns.afterCombat then
            local fn = ns.afterCombat
            ns.afterCombat = nil
            fn()
        end
        RequestRefresh()
    elseif event == "PLAYER_TARGET_CHANGED" then
        ns.TargetBuff:Refresh(true)   -- at once, so the button never shows the last target
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" then
            ns.TargetBuff:Landed(spellID)
            if QB.Remember(spellID) then RequestRefresh() end
        end
    elseif event == "UI_ERROR_MESSAGE" then
        if QB.Error(arg2) then RequestRefresh() end      -- (type, text)
    elseif event == "SPELLS_CHANGED" or event == "SPELL_DATA_LOAD_RESULT" then
        ns.RebuildBuffLookup()
        ns.Range:SpellsChanged()
        RequestRefresh()
    else
        RequestRefresh()
    end
end)

-- The macros the options tabs show as icons to drag. on = the tab whose Enable switch they follow.
ns.MACRO_LIST = {
    { key = "portals", name = "MK Portals", desc = "Opens a wheel of every teleport and portal you know, Hearthstone in the middle. Click one to cast it.",
      icon = function() return ns.Portals:Icon() end },
    { key = "health", name = "MK Health", desc = "Uses your Healthstone, then your biggest healing potion. Always the best one that is ready.",
      icon = function() return ns.Consumables:Icon("health") end },
    { key = "mana", name = "MK Mana", desc = "Uses your biggest mana gem, then your biggest mana potion. Back to the gem when its cooldown ends.",
      icon = function() return ns.Consumables:Icon("mana") end },
}

function ns.MacrosOn() return not (ns.db and ns.db.macrosOn == false) end

-- Puts a MageKit macro on the cursor, making it first if it doesn't exist.
function ns.PickupMacro(key)
    local name
    for _, m in ipairs(ns.MACRO_LIST) do if m.key == key then name = m.name end end
    if not ns.MacrosOn() then
        Util.Print("Macros are off. Turn them on in /magekit > Macros.")
        return
    end
    local index = GetMacroIndexByName(name)
    if (not index or index == 0) and InCombatLockdown() then
        -- The game can't make macros in combat: make it as soon as combat ends.
        ns.afterCombat = function() ns.CreateMacros() end
        Util.Print(name .. " will be made when combat ends.")
        return
    end
    if not index or index == 0 then
        if key == "portals" then ns.Portals:CreateMacro() else ns.Consumables:CreateMacros(key) end
        index = GetMacroIndexByName(name)
    end
    if not index or index == 0 then
        Util.Print("No room for " .. name .. ". Delete a character macro and try again.")
        return
    end
    ns.Consumables:Update()
    PickupMacro(index)
end

-- Creates the MK Portals, MK Health and MK Mana character macros, then opens the macro window.
function ns.CreateMacros()
    if InCombatLockdown() then
        ns.afterCombat = function() ns.CreateMacros() end
        Util.Print("Macros will be made when combat ends.")
        return
    end
    if not ns.MacrosOn() then
        Util.Print("Macros are off. Turn them on in /magekit > Macros.")
        return
    end
    local made, full = ns.Consumables:CreateMacros()
    local portal = ns.Portals:CreateMacro()
    if portal then table.insert(made, 1, ns.Portals.MACRO) elseif portal == false then table.insert(full, 1, ns.Portals.MACRO) end
    if #made > 0 then
        Util.Print("Made " .. table.concat(made, ", ") .. ". Drag them from the macro window (Character Macros) to your bars.")
    end
    if #full > 0 then
        Util.Print("No room for " .. table.concat(full, ", ") .. ". Delete a character macro and try again.")
    end
    if #made == 0 and #full == 0 then
        Util.Print("The macros already exist. Find them under Character Macros in the macro window.")
    end
    ns.Consumables:Update()
    if ShowMacroFrame then pcall(ShowMacroFrame) end
end

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff5555off|r" end

local function Help()
    local db = ns.db
    Util.Print("/magekit opens the options page. Commands:")
    print("  /magekit minimap on | off  - the MageKit button on the minimap")
    print("  /magekit theme <name>  - default, christmas: how Quick Buff looks (now " .. ns.Theme.Choice() .. ")")
    print("  /magekit welcome  - the welcome window: every feature, its switch and its tab")
    print("  /magekit news  - what the last update brought")
    print("  /magekit show | hide  - turn Quick Buff on or off")
    print("  /magekit anchor party | free  - pin under your bottom party frame, or move it yourself (now " .. db.anchor .. ")")
    print("  /magekit brilliance <n>  - Arcane Brilliance when n people need it, 0 = never (now " .. db.groupThreshold .. ")")
    print("  /magekit armor mage | ice | frost | off  - armor to keep up everywhere")
    print("  /magekit magic amplify | dampen | off  - Amplify/Dampen Magic everywhere")
    print("  /magekit intellect on | off  - Arcane Intellect everywhere")
    print("  Pick per Solo / Group / Dungeon / PvE raid / PvP raid on the Quick Buff options page.")
    print("  /magekit buffs  - what the game lets Quick Buff see on your group")
    print("  /magekit target on | off  - Quick Buff slides out a button that casts Arcane Intellect on your target (now " .. OnOff(db.targetButton) .. ")")
    print("  /magekit target  - what the game lets MageKit see on your target")
    print("  /magekit raid on | off  - in raids, cover everyone, not just your party (now " .. OnOff(db.scanRaid) .. ")")
    print("  /magekit keep <water|food|powder|teleport|portal> <n>  - conjure / buy below n, 0 = off")
    print("  /magekit foods  - every buff food MageKit knows")
    print("  /magekit xp on | off  - remind you of XP food, sleeping bag and camp tent while leveling")
    print("  /magekit city on | off  - remind to buy low reagents in a capital (now " .. OnOff(db.cityReminder) .. ")")
    print("  /magekit macros on | off  - MK Portals, MK Health and MK Mana (now " .. OnOff(db.macrosOn) .. ")")
    print("  /magekit range on | off  - show how far your enemy target is (now " .. OnOff(db.range.enabled) .. ")")
    print("  /magekit range move  - drag the range label or ring on screen (right-click when done)")
    print("  /magekit barrier on | off  - the barrier bar for Ice Barrier, Mana Shield and wards (now " .. OnOff(db.barrier.enabled) .. ")")
    print("  /magekit barrier move  - drag the barrier bar on screen (right-click when done)")
    print("  /magekit barrier  - what the game tells the barrier bar")
    print("  /magekit blast on | off  - the Arcane Blast stacks bar (now " .. OnOff(db.blast.enabled) .. ")")
    print("  /magekit blast move | test  - drag the Arcane Blast bar on screen, or play a test run")
    print("  /magekit blast  - what the game tells the Arcane Blast bar")
    print("  /magekit scrolls on | off  - right-click an untranslated scroll to comprehend it (now " .. OnOff(db.scrolls.enabled) .. ")")
    print("  /magekit trade on | off  - a water button on the trade window: conjure, put in, accept (now " .. OnOff(db.trade.enabled) .. ")")
    print("  /magekit overlay on | off  - proc art around you with a countdown (now " .. OnOff(db.overlay.enabled) .. ")")
    print("  /magekit overlay test  - show each proc's art for a moment")
    print("  /magekit overlay  - what the game tells the spell overlay")
    print("  /magekit curses on | off  - Quick Buff's button for cursed people in combat (now " .. OnOff(db.curses.enabled) .. ")")
    print("  /magekit curses  - what the game gives the curse buttons")
    print("  /magekit scrolls  - list your untranslated scrolls and what the game tells MageKit")
    print("  /magekit macros  - create the MK Portals, MK Health and MK Mana macros to drag to your bars")
    print("  /magekit portals  - open the teleport and portal ring (what MK Portals does)")
    print("  /magekit reset  - reset position and settings")
    print("  Keybind: Esc > Options > Keybindings > MageKit > Quick Buff")
end

local function Flag(arg)
    if arg == "on" then return true elseif arg == "off" then return false end
end

SLASH_MAGEKIT1 = "/magekit"
SlashCmdList.MAGEKIT = function(msg)
    local db = ns.db
    if not db or not QB.button then
        Util.Print("Quick Buff only runs on mages.")
        return
    end
    local cmd, arg = strsplit(" ", (msg or ""):lower():trim(), 2)
    arg = arg and arg:trim()
    if cmd == "portals" then
        ns.Portals:Toggle()
        return
    end
    if cmd == "minimap" and Flag(arg) ~= nil then
        db.minimap.hide = not Flag(arg)
        ns.Minimap:Apply()
        ns.Options:Refresh()
        return
    end
    if cmd == "theme" then
        local names, ok = {}, false
        for _, c in ipairs(ns.Theme.Choices()) do
            names[#names + 1] = c.value
            if c.value == arg then ok = true end
        end
        if not ok then
            Util.Print("Themes: " .. table.concat(names, ", ") .. ". Now: " .. ns.Theme.Choice() .. ".")
            return
        end
        db.theme = arg
        ns.Theme:Apply()
        ns.Options:Refresh()
        return
    end
    if cmd == "news" then
        ns.News:Show()
        return
    end
    if cmd == "welcome" then
        ns.Welcome:Show()
        return
    end
    if cmd == "macros" and Flag(arg) == nil then
        ns.CreateMacros()
        return
    end

    if cmd == "anchor" and (arg == "party" or arg == "free") then
        db.anchor = arg
        if arg == "free" then Util.Print("Button unpinned. Shift+drag it to move.") end
    elseif cmd == "show" then db.shown = true
    elseif cmd == "hide" then db.shown = false
    elseif cmd == "brilliance" and tonumber(arg) then
        local n = math.floor(tonumber(arg))
        ns.SetWhenAll(db, "brilliance", n > 0)
        if n > 0 then db.groupThreshold = math.min(5, n) end
    elseif cmd == "armor" and arg then
        if arg == "off" then
            for _, k in ipairs({ "mage", "ice", "frost" }) do ns.SetWhenAll(db, k, false) end
        elseif arg == "mage" or arg == "ice" or arg == "frost" then ns.SetWhenAll(db, arg, true)
        else Help() return end
    elseif cmd == "magic" and arg then
        if arg == "off" then
            for _, k in ipairs({ "amplify", "dampen" }) do ns.SetWhenAll(db, k, false) end
        elseif arg == "amplify" or arg == "dampen" then ns.SetWhenAll(db, arg, true)
        else Help() return end
    elseif cmd == "intellect" and Flag(arg) ~= nil then ns.SetWhenAll(db, "intellect", Flag(arg))
    elseif cmd == "target" and Flag(arg) ~= nil then db.targetButton = Flag(arg)
    elseif cmd == "target" then ns.TargetBuff.Report() return
    elseif cmd == "raid" and Flag(arg) ~= nil then db.scanRaid = Flag(arg)
    elseif cmd == "city" and Flag(arg) ~= nil then db.cityReminder = Flag(arg)
    elseif cmd == "range" and arg == "move" then ns.Range:SetUnlocked(not ns.Range.unlocked) return
    elseif cmd == "range" and Flag(arg) ~= nil then db.range.enabled = Flag(arg)
    elseif cmd == "barrier" and arg == "debug" then
        ns.Barrier.debug = not ns.Barrier.debug
        Util.Print("Barrier debug " .. (ns.Barrier.debug and "on: each hit on you prints here." or "off."))
        return
    elseif cmd == "barrier" and arg == "move" then ns.Barrier:SetUnlocked(not ns.Barrier.unlocked) return
    elseif cmd == "barrier" and Flag(arg) ~= nil then db.barrier.enabled = Flag(arg)
    elseif cmd == "barrier" then ns.Barrier.Report() return
    elseif cmd == "blast" and arg == "move" then ns.Blast:SetUnlocked(not ns.Blast.unlocked) return
    elseif cmd == "blast" and arg == "test" then ns.Blast:Test() return
    elseif cmd == "blast" and Flag(arg) ~= nil then db.blast.enabled = Flag(arg)
    elseif cmd == "blast" then ns.Blast.Report() return
    elseif cmd == "scrolls" and Flag(arg) ~= nil then db.scrolls.enabled = Flag(arg)
    elseif cmd == "scrolls" then ns.Scrolls.Report() return
    elseif cmd == "trade" and Flag(arg) ~= nil then db.trade.enabled = Flag(arg)
    elseif cmd == "overlay" and arg == "test" then ns.Overlay:Test() return
    elseif cmd == "overlay" and Flag(arg) ~= nil then db.overlay.enabled = Flag(arg)
    elseif cmd == "overlay" then ns.Overlay.Report() return
    elseif cmd == "curses" and Flag(arg) ~= nil then db.curses.enabled = Flag(arg)
    elseif cmd == "curses" then ns.Curses.Report() return
    elseif cmd == "buffs" then QB.Report() return
    elseif cmd == "foods" then ns.FoodList:Toggle()
    elseif cmd == "xp" and Flag(arg) ~= nil then ns.XP.SetAll(db, Flag(arg))
    elseif cmd == "macros" and Flag(arg) ~= nil then db.macrosOn = Flag(arg) ns.Consumables:Update()
    elseif cmd == "keep" and arg then
        local key, n = strsplit(" ", arg)
        local max = ns.Supplies.MAX_KEEP[key or ""]
        if not max or not tonumber(n) then Help() return end
        db.keep[key] = math.max(0, math.min(max, math.floor(tonumber(n))))
    elseif cmd == "reset" then
        ns.ResetSettings()
        Util.Print("Settings reset.")
    elseif cmd == "" or cmd == "options" or cmd == "config" then
        ns.Options:Open()
        return
    else
        Help()
        return
    end
    QB:ApplyLayout()
    ns.Range:Apply()
    ns.Barrier:Apply()
    ns.Blast:Apply()
    ns.Scrolls:Apply()
    ns.Trade:Apply()
    ns.Overlay:Apply()
    ns.Curses:Apply()
    ns.Theme:Apply()
    ns.Options:Refresh()
    ns.FoodList:Refresh()
end
