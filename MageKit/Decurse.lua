-- MageKit Remove Curse: a Quick Buff step that takes curses off you and your party.
-- Where it runs is a row of ticks like the buffs: db.decurseWhen[context].
-- In combat the game locks the button, so it decurses between pulls.
local _, ns = ...
local Util = ns.Util

local D = {}
ns.Decurse = D

D.SPELL = 475                      -- Remove Lesser Curse (Remove Curse on newer clients)
D.LABEL = "Remove Lesser Curse"
D.ICON = 136082                    -- Spell_Nature_RemoveCurse
D.DEFAULT_WHEN = { solo = true, group = true, dungeon = true, raid = true }

function D.Migrate(db)
    if type(db.decurseWhen) == "table" then return end
    db.decurseWhen = {}
    for ctx, on in pairs(D.DEFAULT_WHEN) do db.decurseWhen[ctx] = on end
end

function D.Wanted(ctx)
    local w = ns.db and ns.db.decurseWhen
    return w and w[ctx or ns.Context()] or false
end

function D.Set(db, ctx, on)
    db.decurseWhen = db.decurseWhen or {}
    db.decurseWhen[ctx] = on or nil
end

-- The Remove Curse tab's Enable switch.
function D.On() return not (ns.db and ns.db.decurseOn == false) end

function D.Known() return Util.KnowsAny({ D.SPELL }) end

-- The game's name and icon for the spell (localized), with English fallbacks.
function D.Spell()
    local name, icon = Util.SpellNameIcon(D.SPELL)
    return name or D.LABEL, icon or D.ICON
end

-- The name of the first curse on a unit, or nil. Unreadable debuffs are skipped.
function D.CurseOn(unit)
    local found
    pcall(function()
        for i = 1, 40 do
            local name, kind
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local a = C_UnitAuras.GetAuraDataByIndex(unit, i, "HARMFUL")
                if not a then return end
                name, kind = a.name, a.dispelName
            elseif UnitAura then
                local n, _, _, t = UnitAura(unit, i, "HARMFUL")
                if not n then return end
                name, kind = n, t
            else
                return
            end
            if Util.Readable(kind) and kind == "Curse" then
                found = Util.Readable(name) and name or "Curse"
                return
            end
        end
    end)
    return found
end
