-- MageKit: the mage buffs Quick Buff knows about.
local _, ns = ...
local Util = ns.Util

-- Order here is the order Quick Buff works through them.
--   scope  "group": you and your party (and your target, if allowed)
--          "self" : only you
--   ranks       spell ids of the single-target spell, lowest rank first
--   groupRanks  spell ids of the group version (optional)
--   reagent     item id the group version needs (optional)
--   levels      level each rank is learned at (same order as ranks): used to pick a
--               rank a low-level target can take (target level >= rank level - 10)
--   family      every spell id that counts as "has this buff"
--   choices     for buffs where you pick one of several (armors, magic)
ns.BUFFS = {
    {
        key = "intellect",
        label = "Arcane Intellect",
        scope = "group",
        ranks = { 1459, 1460, 1461, 10156, 10157 },
        levels = { 1, 14, 28, 42, 56 },
        groupRanks = { 23028 },          -- Arcane Brilliance
        reagent = 17020,                 -- Arcane Powder
        family = { 1459, 1460, 1461, 10156, 10157, 23028 },
        skippableForMelee = true,        -- /magekit melee off skips warriors and rogues
        defaultOn = true,
    },
    {
        key = "armor",
        label = "Armor",
        scope = "self",
        choices = {
            mage = { label = "Mage Armor", ranks = { 6117, 22782, 22783 } },
            ice  = { label = "Ice Armor",  ranks = { 7302, 7320, 10219, 10220 } },
            frost = { label = "Frost Armor", ranks = { 168, 7300, 7301 } },
        },
        -- If the chosen armor is not learned yet, use the best one you have.
        fallbackOrder = { "mage", "ice", "frost" },
        defaultOn = true,
    },
    {
        key = "magic",
        label = "Amplify / Dampen Magic",
        scope = "group",
        choices = {
            amplify = { label = "Amplify Magic", ranks = { 1008, 8455, 10169, 10170 }, levels = { 18, 30, 42, 54 } },
            dampen  = { label = "Dampen Magic",  ranks = { 604, 8450, 8451, 10173, 10174 }, levels = { 12, 24, 36, 48, 60 } },
        },
        defaultOn = false,
    },
}

-- Name lookups are filled at login (names are localized), and refreshed on SPELLS_CHANGED.
local idSet = {}     -- [spellId] = buffKey..":"..choice
local nameSet = {}   -- [spellName] = same

local function addFamily(tag, ids)
    for _, id in ipairs(ids) do
        idSet[id] = tag
        local name = Util.SpellNameIcon(id)
        if name then nameSet[name] = tag end
    end
end

function ns.RebuildBuffLookup()
    wipe(idSet); wipe(nameSet)
    for _, b in ipairs(ns.BUFFS) do
        if b.family then addFamily(b.key, b.family) end
        if b.choices then
            for c, def in pairs(b.choices) do addFamily(b.key .. ":" .. c, def.ranks) end
        end
    end
end

-- Returns the tag matching an aura, or nil.
function ns.AuraTag(name, spellId)
    if spellId and idSet[spellId] then return idSet[spellId] end
    if name and nameSet[name] then return nameSet[name] end
end

-- Which spell to cast for a buff right now: returns spellName, icon, tag, or nil if not learned.
function ns.ResolveSpell(b, db)
    if b.choices then
        local want = db.choice[b.key]
        local order = { want }
        if b.fallbackOrder then
            for _, c in ipairs(b.fallbackOrder) do if c ~= want then order[#order + 1] = c end end
        end
        for _, c in ipairs(order) do
            local def = b.choices[c]
            if def and Util.KnowsAny(def.ranks) then
                local name, icon = Util.SpellNameIcon(def.ranks[1])
                return name or def.label, icon, b.key .. ":" .. c, def
            end
            if not b.fallbackOrder then break end
        end
        return nil
    end
    if Util.KnowsAny(b.ranks) then
        local name, icon = Util.SpellNameIcon(b.ranks[1])
        return name or b.label, icon, b.key, b
    end
end

-- The spell to cast on a unit: the highest rank you know that the unit's level
-- can take. The game refuses a buff whose rank is more than 10 levels above
-- the target, so a level 20 gets Arcane Intellect rank 3, not rank 5.
-- Returns "Name(Rank N)" (what the cast button understands), or the plain name
-- when every rank fits or the level can't be read.
function ns.SpellForUnit(name, def, unit)
    if not (name and def and def.levels and unit) then return name end
    local level = UnitLevel(unit)
    if not Util.Readable(level) or not level or level <= 0 then return name end
    local best, highestKnown
    for i, id in ipairs(def.ranks) do
        if Util.KnowsAny({ id }) then
            highestKnown = i
            if (def.levels[i] or 0) - 10 <= level then best = i end
        end
    end
    if not best or best == highestKnown then return name end
    -- The cast goes by spell id: the "Name(Rank N)" form doesn't cast on newer
    -- clients (the click did nothing on low-level party members).
    return name .. "(" .. Util.RankText(def.ranks[best], best) .. ")", def.ranks[best]
end

function ns.ResolveGroupSpell(b)
    if not b.groupRanks or not Util.KnowsAny(b.groupRanks) then return nil end
    if b.reagent and Util.ItemCount(b.reagent) < 1 then return nil end
    local name, icon = Util.SpellNameIcon(b.groupRanks[1])
    return name, icon
end

-- ---------------------------------------------------------------------------
-- When each buff is on: a table of rows (buffs) and columns (where you are).
-- db.when[row][context] = true. Rows that share a buff (the armors, Amplify and
-- Dampen) are "pick one" per column.
-- ---------------------------------------------------------------------------

-- "raid" is a PvE raid, "pvp" a battleground.
ns.CONTEXTS = { "solo", "group", "dungeon", "raid", "pvp" }
ns.CONTEXT_LABELS = { solo = "Solo", group = "Group", dungeon = "Dungeon", raid = "PvE raid", pvp = "PvP raid" }

ns.ROWS = {
    { key = "intellect",  buff = "intellect", spell = 10157, label = "Arcane Intellect" },
    { key = "brilliance", buff = "intellect", spell = 23028, label = "Arcane Brilliance" },
    { key = "mage",    buff = "armor", choice = "mage",    spell = 22783, label = "Mage Armor" },
    { key = "ice",     buff = "armor", choice = "ice",     spell = 10220, label = "Ice Armor" },
    { key = "frost",   buff = "armor", choice = "frost",   spell = 7301,  label = "Frost Armor" },
    { key = "amplify", buff = "magic", choice = "amplify", spell = 10170, label = "Amplify Magic" },
    { key = "dampen",  buff = "magic", choice = "dampen",  spell = 10174, label = "Dampen Magic" },
}

local function RowByKey(key)
    for _, r in ipairs(ns.ROWS) do if r.key == key then return r end end
end
ns.RowByKey = RowByKey

-- Where you are now: a battleground, raid, dungeon (a party instance), group, or solo.
function ns.Context()
    local inInstance, kind
    if IsInInstance then inInstance, kind = IsInInstance() end
    if inInstance and (kind == "pvp" or kind == "arena") then return "pvp" end
    if IsInRaid and IsInRaid() then return "raid" end
    if inInstance and kind == "raid" then return "raid" end
    if inInstance and kind == "party" then return "dungeon" end
    if (IsInGroup and IsInGroup()) or UnitExists("party1") then return "group" end
    return "solo"
end

-- Is there a healer in your group? A member's role decides; one without a role
-- counts when their class can heal.
local HEAL_CLASS = { PRIEST = true, DRUID = true, PALADIN = true, SHAMAN = true }
function ns.HasHealer()
    for i = 1, 4 do
        local u = "party" .. i
        if UnitExists(u) then
            local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(u)
            if not Util.Readable(role) or role == "NONE" then role = nil end
            if role == "HEALER" then return true end
            if not role then
                local _, class = UnitClass(u)
                if Util.Readable(class) and class and HEAL_CLASS[class] then return true end
            end
        end
    end
    return false
end

-- Amplify / Dampen Magic have two ticks for a group: "group" with a healer in it,
-- "nohealer" without.
function ns.BuffColumn(row, ctx)
    if row.buff == "magic" and ctx == "group" and not ns.HasHealer() then return "nohealer" end
    return ctx
end

-- 1.8.1: the Raid column became PvE raid and PvP raid, and the group tick of Amplify /
-- Dampen Magic split by healer. The new ticks start as copies of the old ones, once.
function ns.MigrateColumns(db)
    if db.columnsVersion then return end
    db.columnsVersion = 1
    for _, name in ipairs({ "when", "gemWhen", "supplyWhen", "foodWhen", "xpWhen" }) do
        for _, cols in pairs(type(db[name]) == "table" and db[name] or {}) do
            if type(cols) == "table" and cols.pvp == nil then cols.pvp = cols.raid end
        end
    end
    if type(db.decurseWhen) == "table" and db.decurseWhen.pvp == nil then db.decurseWhen.pvp = db.decurseWhen.raid end
    for _, key in ipairs({ "amplify", "dampen" }) do
        local cols = db.when and db.when[key]
        if cols and cols.nohealer == nil then cols.nohealer = cols.group end
    end
end

-- Turns a row on or off in one column; turning on a "pick one" row clears its siblings there.
function ns.SetWhen(db, key, ctx, on)
    local row = RowByKey(key)
    if not row then return end
    db.when[key] = db.when[key] or {}
    if on and row.choice then
        for _, r in ipairs(ns.ROWS) do
            if r.buff == row.buff and r.choice and r.key ~= key and db.when[r.key] then db.when[r.key][ctx] = nil end
        end
    end
    db.when[key][ctx] = on or nil
end

-- The same in every column.
function ns.SetWhenAll(db, key, on)
    for _, ctx in ipairs(ns.CONTEXTS) do ns.SetWhen(db, key, ctx, on) end
    local row = RowByKey(key)
    if row and row.buff == "magic" then ns.SetWhen(db, key, "nohealer", on) end
end

-- Builds db.when the first time, from the old on/off settings (so upgrades keep your picks).
-- A fresh install's table (Furkan's set-up): Arcane Intellect everywhere,
-- Arcane Brilliance in raids, Ice Armor solo, in groups and in PvP raids, Mage Armor in
-- dungeons and PvE raids, Dampen Magic solo and in a group without a healer.
-- A missing pvp is a copy of raid (MigrateColumns), so off there is an explicit false.
ns.DEFAULT_WHEN = {
    intellect = { solo = true, group = true, dungeon = true, raid = true },
    brilliance = { raid = true },
    ice = { solo = true, group = true, pvp = true },
    mage = { dungeon = true, raid = true, pvp = false },
    dampen = { solo = true, nohealer = true },
}

function ns.MigrateWhen(db)
    if type(db.when) == "table" then return end
    db.when = {}
    if db.enabled == nil and db.choice == nil and db.useBrilliance == nil then
        for key, cols in pairs(ns.DEFAULT_WHEN) do
            db.when[key] = {}
            for ctx, on in pairs(cols) do db.when[key][ctx] = on end
        end
        return
    end
    local en, choice = db.enabled or {}, db.choice or {}
    if en.intellect ~= false then
        ns.SetWhenAll(db, "intellect", true)
        if db.useBrilliance ~= false then ns.SetWhenAll(db, "brilliance", true) end
    end
    if en.armor ~= false then ns.SetWhenAll(db, choice.armor or "mage", true) end
    if en.magic then ns.SetWhenAll(db, choice.magic or "amplify", true) end
end

-- "Buff my target": which buffs a friendly target outside your group gets, the same
-- everywhere: db.targetBuffs[row] = true. db.buffTarget is the whole thing on / off.
ns.TARGET_ROWS = {}
for _, r in ipairs(ns.ROWS) do
    if r.key == "intellect" or r.key == "amplify" or r.key == "dampen" then
        ns.TARGET_ROWS[#ns.TARGET_ROWS + 1] = r
    end
end

function ns.TargetBuffOn(db, key)
    return db.buffTarget and db.targetBuffs[key] or false
end

-- The first buff on turns it on, the last one off turns it off.
function ns.SetTargetBuff(db, key, on)
    if not db.buffTarget then db.targetBuffs = {} end
    local t = db.targetBuffs
    if on and key ~= "intellect" then t.amplify, t.dampen = nil, nil end   -- one or the other
    t[key] = on or nil
    db.buffTarget = next(t) ~= nil
end

-- /magekit target on | off: on without a buff picked starts with Arcane Intellect.
function ns.SetTargetOn(db, on)
    db.buffTarget = on
    if on and not next(db.targetBuffs) then db.targetBuffs.intellect = true end
end

-- 1.8.1: your target used to get the same buffs as your group. If that was on it
-- keeps the ones you had ticked anywhere.
function ns.MigrateTarget(db)
    if type(db.targetBuffs) == "table" then return end
    local from = type(db.targetWhen) == "table" and db.targetWhen or db.when or {}
    db.targetWhen = nil                      -- (1.8.1 test builds had ticks per place)
    db.targetBuffs = {}
    if not db.buffTarget then return end
    for _, r in ipairs(ns.TARGET_ROWS) do
        if from[r.key] and next(from[r.key]) and not (r.key == "dampen" and db.targetBuffs.amplify) then
            db.targetBuffs[r.key] = true
        end
    end
    ns.SetTargetOn(db, true)
end

-- The spell your target should get for a buff: like ns.ResolveSpell, or nil.
function ns.ResolveTargetSpell(b, db)
    for _, r in ipairs(ns.TARGET_ROWS) do
        if r.buff == b.key and db.targetBuffs[r.key] then
            return ns.ResolveSpell(b, { choice = { [b.key] = r.choice } })
        end
    end
end

-- What is on right now: { enabled = {buff=true}, choice = {buff=choice},
-- brilliance = bool, single = {buff=bool} }. single.intellect is false when
-- only Arcane Brilliance is ticked: then Quick Buff never casts the single version.
function ns.Active(db, ctx)
    ctx = ctx or ns.Context()
    local a = { context = ctx, enabled = {}, choice = {}, single = {}, brilliance = false }
    for _, r in ipairs(ns.ROWS) do
        if db.when[r.key] and db.when[r.key][ns.BuffColumn(r, ctx)] then
            a.enabled[r.buff] = true
            if r.choice then
                a.choice[r.buff] = a.choice[r.buff] or r.choice
            elseif r.key == "brilliance" then
                a.brilliance = true
            else
                a.single[r.buff] = true
            end
        end
    end
    if a.enabled.intellect and not a.single.intellect then a.single.intellect = false end
    return a
end
