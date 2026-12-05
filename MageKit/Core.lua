-- MageKit: saved settings, events and slash commands.
local addonName, ns = ...
local Util = ns.Util
local QB = ns.QuickBuff

BINDING_HEADER_MAGEKIT = "MageKit"
_G["BINDING_NAME_CLICK MageKitQuickBuff:LeftButton"] = "Quick Buff"

local DEFAULTS = {
    shown = true,
    locked = false,
    size = 30,              -- button height
    width = 130,            -- smallest button width when not pinned (pinned: the party frame width); grows to fit the text
    point = { "CENTER", "UIParent", "CENTER", 0, -180 },
    anchor = "party",       -- "party": pinned under the bottom party frame (player frame when solo); "free": drag it
    anchorX = 0,
    anchorY = -6,
    expireMinutes = 5,      -- a buff with less time than this counts as missing
    groupThreshold = 3,     -- Arcane Brilliance when this many party members need it
    buffTarget = false,     -- also buff your friendly target outside the group, once the group is done
    scanRaid = true,        -- in a raid, single-target buffs cover the whole raid
    skipManaless = false,   -- skip warriors and rogues for Arcane Intellect
    -- when = { row = { solo, group, dungeon, raid } }: built by ns.MigrateWhen (Buffs.lua)
    bindZones = {},         -- Hearthstone place -> its zone, learned in game
    keep = {},              -- supply -> conjure / buy below this many (0 = off); filled from Supplies
    cityReminder = true,    -- remind to buy low reagents when you enter a capital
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

function ns.ResetSettings()
    local db = ns.db
    wipe(db)
    ApplyDefaults(db, DEFAULTS)
    ns.MigrateWhen(db)
    ns.Supplies.MigrateGems(db)
    ns.XP.Migrate(db)
end

-- Throttled refresh: many events fire at once (UNIT_AURA in groups).
local pending = false
local function RequestRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.15, function()
        pending = false
        QB:Refresh()
    end)
end
ns.RequestRefresh = RequestRefresh

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")

f:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        MageKitDB = MageKitDB or {}
        for k, v in pairs(ns.Supplies.DEFAULT_KEEP) do DEFAULTS.keep[k] = v end
        ApplyDefaults(MageKitDB, DEFAULTS)
        if (MageKitDB.layoutVersion or 0) < 1 then
            MageKitDB.size = DEFAULTS.size  -- 0.3.1: square icon became a bar
            MageKitDB.layoutVersion = 1
        end
        if (MageKitDB.suppliesVersion or 0) < 1 then
            MageKitDB.keep.powder = 0  -- Arcane Powder reminder starts off (0.7.0 test builds had 20)
            MageKitDB.suppliesVersion = 1
        end
        ns.Supplies.MigrateGems(MageKitDB)
        ns.XP.Migrate(MageKitDB)  -- 0.9.0: XP bonus table
        ns.MigrateWhen(MageKitDB)  -- 0.7.0: per-buff Solo / Group / Dungeon / Raid table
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
        for _, e in ipairs({
            "UNIT_AURA", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
            "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "UNIT_CONNECTION", "UNIT_FLAGS",
            "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELL_DATA_LOAD_RESULT",
            "PLAYER_LEVEL_UP", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
        }) do
            pcall(self.RegisterEvent, self, e)
        end
        -- Range and "running out" change without events; check again every second.
        C_Timer.NewTicker(1, function()
            if not InCombatLockdown() then RequestRefresh() end
        end)
        QB:Refresh()
        Util.Print("Quick Buff is ready under your party frames. /magekit for options, /magekit help for commands.")
    elseif event == "PLAYER_REGEN_DISABLED" then
        QB:SetCombat(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        QB:SetCombat(false)
        RequestRefresh()
    elseif event == "SPELLS_CHANGED" or event == "SPELL_DATA_LOAD_RESULT" then
        ns.RebuildBuffLookup()
        RequestRefresh()
    else
        RequestRefresh()
    end
end)

-- The macros the options page shows as icons to drag.
ns.MACRO_LIST = {
    { key = "portals", name = "MK Portals", desc = "Opens a wheel of your teleports and portals.",
      icon = function() return ns.Portals:Icon() end },
    { key = "health", name = "MK Health", desc = "Uses your Healthstone, then your biggest healing potion.",
      icon = function() return ns.Consumables:Icon("health") end },
    { key = "mana", name = "MK Mana", desc = "Uses your biggest mana gem, then your biggest mana potion.",
      icon = function() return ns.Consumables:Icon("mana") end },
    { key = "sit", name = "MK Sit", desc = "Sits down and eats and drinks your best food and water in one click, conjured first. Skips water at full mana and food at full health.",
      icon = function() return ns.Consumables:Icon("sit") end },
}

-- Puts a MageKit macro on the cursor, making it first if it doesn't exist.
function ns.PickupMacro(key)
    if InCombatLockdown() then
        Util.Print("Macros can be picked up after combat.")
        return
    end
    local name
    for _, m in ipairs(ns.MACRO_LIST) do if m.key == key then name = m.name end end
    local index = GetMacroIndexByName(name)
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

-- Creates the MK Portals, MK Health, MK Mana and MK Sit character macros, then opens the macro window.
function ns.CreateMacros()
    if InCombatLockdown() then
        Util.Print("Macros can be made after combat.")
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
    print("  /magekit lock | unlock  - lock or move the button (now " .. (db.locked and "locked" or "unlocked") .. ")")
    print("  /magekit show | hide  - show or hide Quick Buff")
    print("  /magekit anchor party | free  - pin under your bottom party frame, or move it yourself (now " .. db.anchor .. ")")
    print("  /magekit offset <x> <y>  - nudge the pinned button (now " .. db.anchorX .. " " .. db.anchorY .. ")")
    print("  /magekit size <20-60>  - button height (now " .. db.size .. ")")
    print("  /magekit expire <minutes>  - count buffs with less than this left as missing (now " .. db.expireMinutes .. ")")
    print("  /magekit brilliance <n>  - Arcane Brilliance when n party members need it, 0 = never (now " .. db.groupThreshold .. ")")
    print("  /magekit armor mage | ice | frost | off  - armor to keep up everywhere")
    print("  /magekit magic amplify | dampen | off  - Amplify/Dampen Magic everywhere")
    print("  /magekit intellect on | off  - Arcane Intellect everywhere")
    print("  Pick per Solo / Group / Dungeon / Raid on the Buffs options page.")
    print("  /magekit target on | off  - also buff your target outside the group (now " .. OnOff(db.buffTarget) .. ")")
    print("  /magekit raid on | off  - in raids, cover everyone, not just your party (now " .. OnOff(db.scanRaid) .. ")")
    print("  /magekit melee on | off  - give Arcane Intellect to warriors and rogues (now " .. OnOff(not db.skipManaless) .. ")")
    print("  /magekit keep <water|food|powder|teleport|portal> <n>  - conjure / buy below n, 0 = off")
    print("  /magekit xp on | off  - remind you of XP food, sleeping bag and camp tent while leveling")
    print("  /magekit city on | off  - remind to buy low reagents in a capital (now " .. OnOff(db.cityReminder) .. ")")
    print("  /magekit macros  - create the MK Portals, MK Health, MK Mana and MK Sit macros to drag to your bars")
    print("  /magekit sit  - show what MK Sit reads for your mana and health, and its macro text")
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
    if InCombatLockdown() then
        Util.Print("Settings can't change in combat.")
        return
    end
    if cmd == "sit" then
        ns.Consumables:Debug()
        return
    end
    if cmd == "macros" then
        ns.CreateMacros()
        return
    end

    if cmd == "lock" then db.locked = true; Util.Print("Button locked.")
    elseif cmd == "unlock" then db.locked = false; Util.Print("Button unlocked. Drag it to move.")
    elseif cmd == "anchor" and (arg == "party" or arg == "free") then
        db.anchor = arg
        if arg == "free" then db.locked = false; Util.Print("Button unpinned. Drag it, then /magekit lock.") end
    elseif cmd == "offset" and arg then
        local x, y = strsplit(" ", arg)
        if tonumber(x) and tonumber(y) then db.anchorX, db.anchorY = tonumber(x), tonumber(y) else Help() return end
    elseif cmd == "show" then db.shown = true
    elseif cmd == "hide" then db.shown = false
    elseif cmd == "size" and tonumber(arg) then db.size = math.max(20, math.min(60, tonumber(arg)))
    elseif cmd == "expire" and tonumber(arg) then db.expireMinutes = math.max(0, tonumber(arg))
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
    elseif cmd == "target" and Flag(arg) ~= nil then db.buffTarget = Flag(arg)
    elseif cmd == "raid" and Flag(arg) ~= nil then db.scanRaid = Flag(arg)
    elseif cmd == "melee" and Flag(arg) ~= nil then db.skipManaless = not Flag(arg)
    elseif cmd == "city" and Flag(arg) ~= nil then db.cityReminder = Flag(arg)
    elseif cmd == "xp" and Flag(arg) ~= nil then ns.XP.SetAll(db, Flag(arg))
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
    ns.Options:Refresh()
end
