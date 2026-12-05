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
    return name .. "(" .. Util.RankText(def.ranks[best], best) .. ")"
end

function ns.ResolveGroupSpell(b)
    if not b.groupRanks or not Util.KnowsAny(b.groupRanks) then return nil end
    if b.reagent and Util.ItemCount(b.reagent) < 1 then return nil end
    local name, icon = Util.SpellNameIcon(b.groupRanks[1])
    return name, icon
end
