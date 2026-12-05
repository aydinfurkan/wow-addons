-- MageKit Supplies: water, food and mana gems you conjure, and reagents you buy.
-- Quick Buff conjures what is below its threshold once the buffs are done, shows
-- the counts when everything is set, and reminds you once per city visit to buy
-- reagents that are running low.
local _, ns = ...
local Util = ns.Util

local S = {}
ns.Supplies = S

-- Conjured items: spells lowest rank first, items biggest first.
S.CONJURE = {
    {
        key = "gem", label = "Mana gem",
        -- Each gem is its own spell and you can carry one of each: biggest first.
        gems = {
            { spell = 10054, item = 8008 },   -- Mana Ruby
            { spell = 10053, item = 8007 },   -- Mana Citrine
            { spell = 3552,  item = 5513 },   -- Mana Jade
            { spell = 759,   item = 5514 },   -- Mana Agate
        },
    },
    {
        key = "water", label = "Water",
        spells = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 },
        items = { 8079, 8078, 8077, 3772, 2136, 2288, 5350 },
    },
    {
        key = "food", label = "Food",
        spells = { 587, 597, 990, 6129, 10144, 10145, 28612 },
        items = { 22895, 8076, 8075, 1487, 1114, 1113, 5349 },
    },
}

-- Reagents you buy. needs: spells that use it (only counted once you know one).
S.REAGENTS = {
    { key = "powder", label = "Arcane Powder", item = 17020, needs = { 23028 } },
    { key = "teleport", label = "Rune of Teleportation", item = 17031,
      needs = { 3567, 3563, 3566, 3561, 3562, 3565 } },
    { key = "portal", label = "Rune of Portals", item = 17032,
      needs = { 11417, 11418, 11420, 10059, 11416, 11419 } },
}

S.DEFAULT_KEEP = { gem = 1, water = 20, food = 20, powder = 20, teleport = 5, portal = 5 }
S.MAX_KEEP = { gem = 4, water = 100, food = 100, powder = 100, teleport = 20, portal = 20 }

local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    if GetItemIcon then return GetItemIcon(id) end
end
S.ItemIcon = ItemIcon

local function SumItems(items)
    local n = 0
    for _, id in ipairs(items) do n = n + Util.ItemCount(id) end
    return n
end

local function HighestKnown(spells)
    for i = #spells, 1, -1 do
        if Util.KnowsAny({ spells[i] }) then return spells[i], i end
    end
end

local function Keep(key)
    local keep = ns.db.keep and ns.db.keep[key]
    return keep or S.DEFAULT_KEEP[key] or 0
end
S.Keep = Keep

-- Everything Quick Buff needs to know about one conjured supply:
--   { key, label, count, keep, known (bool), spell (name to cast), icon }
-- spell is set only when count is below keep and there is something to conjure.
function S.Conjured(def)
    local keep = Keep(def.key)
    local r = { key = def.key, label = def.label, keep = keep }
    if def.gems then
        r.count = 0
        local known, nextGem = 0, nil
        for _, g in ipairs(def.gems) do
            local held = Util.ItemCount(g.item) > 0
            if held then r.count = r.count + 1 end
            if Util.KnowsAny({ g.spell }) then
                known = known + 1
                if not held and not nextGem then nextGem = g end
            end
        end
        r.known = known > 0
        r.icon = ItemIcon((nextGem or def.gems[1]).item)
        -- You can't carry more gems than you know how to make.
        if r.known and r.count < math.min(keep, known) and nextGem then
            r.spell = Util.SpellNameIcon(nextGem.spell)
        end
        return r
    end
    r.count = SumItems(def.items)
    local spell, rank = HighestKnown(def.spells)
    r.known = spell ~= nil
    -- The icon of the item your best rank makes (items are listed biggest first).
    r.icon = ItemIcon(def.items[#def.items - (rank or 1) + 1] or def.items[1])
    if spell and r.count < keep then
        r.spell = Util.SpellNameIcon(spell)
    end
    return r
end

-- All three, in the order Quick Buff conjures them.
function S.ConjuredAll()
    local out = {}
    for _, def in ipairs(S.CONJURE) do out[#out + 1] = S.Conjured(def) end
    return out
end

-- What Quick Buff should conjure next, or nil: { spell, icon, supply }.
function S.NextConjure()
    for _, r in ipairs(S.ConjuredAll()) do
        if r.spell and r.keep > 0 then
            return { spell = r.spell, icon = r.icon, supply = r }
        end
    end
end

-- Reagents you use: { key, label, count, keep, low (bool), icon }.
function S.Reagents()
    local out = {}
    for _, def in ipairs(S.REAGENTS) do
        if Util.KnowsAny(def.needs) then
            local keep = Keep(def.key)
            local count = Util.ItemCount(def.item)
            out[#out + 1] = { key = def.key, label = def.label, count = count, keep = keep,
                              low = keep > 0 and count < keep, icon = ItemIcon(def.item) }
        end
    end
    return out
end

-- One line for the button when everything is set: icon and count of each supply.
function S.InfoLine()
    local parts = {}
    for _, r in ipairs(S.ConjuredAll()) do
        if r.known or r.count > 0 then
            local color = (r.keep > 0 and r.count < r.keep) and "|cffff5555" or "|cffffffff"
            parts[#parts + 1] = "|T" .. (r.icon or 134400) .. ":0|t" .. color .. r.count .. "|r"
        end
    end
    return table.concat(parts, "  ")
end

-- Tooltip lines: "Water 34 / 20" and so on, red when below.
function S.AddTooltip(tt)
    local lines = {}
    for _, r in ipairs(S.ConjuredAll()) do
        if r.known or r.count > 0 then lines[#lines + 1] = r end
    end
    for _, r in ipairs(S.Reagents()) do lines[#lines + 1] = r end
    if #lines == 0 then return end
    tt:AddLine(" ")
    tt:AddLine("Supplies (have / keep):", 1, 0.82, 0)
    for _, r in ipairs(lines) do
        local low = r.keep > 0 and r.count < r.keep
        local keep = r.keep > 0 and (" / " .. r.keep) or " |cff999999(off)|r"
        tt:AddLine("  |T" .. (r.icon or 134400) .. ":0|t " .. r.label .. ": "
            .. (low and "|cffff5555" or "|cffffffff") .. r.count .. "|r" .. keep)
    end
end

-- ---------------------------------------------------------------------------
-- City reminder: once each time you enter a capital, if a reagent is low.
-- ---------------------------------------------------------------------------

-- uiMapIDs of the six capitals, with their English names as a fallback.
S.CAPITAL_MAPS = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
S.CAPITAL_NAMES = {
    ["Stormwind City"] = true, ["Orgrimmar"] = true, ["Ironforge"] = true,
    ["Thunder Bluff"] = true, ["Darnassus"] = true, ["Undercity"] = true,
}

function S.InCapital()
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and Util.Readable(id) and id and S.CAPITAL_MAPS[id] then return true end
    end
    local zone = GetRealZoneText and GetRealZoneText()
    return Util.Readable(zone) and zone and S.CAPITAL_NAMES[zone] or false
end

local reminded = false

-- The reminder text, or nil when nothing is low.
function S.ReminderText()
    local low = {}
    for _, r in ipairs(S.Reagents()) do
        if r.low then low[#low + 1] = r.label .. " " .. r.count .. "/" .. r.keep end
    end
    if #low == 0 then return nil end
    return "Buy reagents: " .. table.concat(low, ", ")
end

function S:CheckCity()
    if not ns.db then return end
    if not S.InCapital() then
        reminded = false
        return
    end
    if reminded or not ns.db.cityReminder then return end
    local text = S.ReminderText()
    if not text then return end
    reminded = true
    Util.Print(text)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
    end
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end

function S:Init()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, e)
    end
    -- A moment after the zone change, so the map and zone name are up to date.
    f:SetScript("OnEvent", function() C_Timer.After(2, function() S:CheckCity() end) end)
    self.events = f
end
