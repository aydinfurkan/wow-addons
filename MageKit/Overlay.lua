-- MageKit Spell Overlay: the big proc art around your character and a glow on
-- the action buttons that spend the proc, like the retail spell activation
-- overlay. Covers the mage procs WoW Forever has: Clearcasting, Missile
-- Barrage, Presence of Mind, Heating Up (1 to 3 stacks) and Fingers of Frost.
--
-- The art is the game's own (Forever ships the spell activation textures, so
-- they are used by file id). Forever hides buffs from addons in combat, so a
-- proc is read from the buff whenever the game lets us, and otherwise from
-- what the proc changes: the game's own spell alert and button glow events,
-- a free Arcane Missiles, a faster Pyroblast, an instant Fireball. A cast that
-- spends the proc clears it at once. Never the combat log (Forever blocks it).
local _, ns = ...
local Util = ns.Util
local Readable = Util.Readable

local Overlay = {}
ns.Overlay = Overlay

-- The game's spell activation art (file data ids, in Forever's game files).
Overlay.ART = {
    arcane_missiles = 449486,
    hot_streak = 449490,
    frozen_fingers = 449489,
    brain_freeze = 449488,
    genericarc_02 = 450918,
    genericarc_05 = 450921,
    generictop_01 = 450923,
    impact = 457658,
}

-- Spells the procs talk about (any rank; matched by name in game).
local ARCANE_MISSILES, PYROBLAST, FIREBALL, FROSTBOLT = 5143, 11366, 133, 116
local ICE_LANCE, ARCANE_EXPLOSION, FIRE_BLAST, ARCANE_BLAST = 400640, 1449, 2136, 400574
Overlay.SPELLS = {
    missiles = ARCANE_MISSILES, pyroblast = PYROBLAST, fireball = FIREBALL,
    frostbolt = FROSTBOLT, iceLance = ICE_LANCE,
}

-- The procs, in options order.
--   buff: the proc's buff id; talent: what grants it (for the options' "you have it")
--   art, sides: the art and where it goes ("sides" = left + right flipped, "top", "left")
--   glow: spells whose buttons glow; spend: casts that use the proc up ("cast" = any
--   spell with a cast time); color: tint of the art
--   outer: how far out the art sits (in short sides; - = inward), level: which art
--   is on top, pulse: false = no breathing. All as Spell Activation Overlay sets them
--   up for Forever, so procs that are up together don't sit on top of each other.
--   glowOnly: no art, only the button glow (combat only).
Overlay.PROCS = {
    { key = "clearcasting", name = "Clearcasting", buff = 12536, talent = 11213,
      art = "genericarc_05", sides = "sides", outer = .75, level = 7, pulse = false,
      spend = "damage", color = { 1, 1, 1 },
      desc = "Arcane Concentration: your next damage spell costs no mana." },
    { key = "witsend", name = "Wit's End", buff = 1300140, talent = 1300141,
      art = "genericarc_05", sides = "sides", outer = .6, level = 8, pulse = false,
      spend = "damage", color = { 100 / 255, 170 / 255, 1 },
      desc = "Your next damage spell costs no mana (level 57)." },
    { key = "barrage", name = "Missile Barrage", buff = 400589, talent = 400588,
      art = "arcane_missiles", sides = "sides", outer = .32, level = 5,
      glow = { ARCANE_MISSILES }, spend = { ARCANE_MISSILES },
      color = { 1, 1, 1 }, desc = "Your next Arcane Missiles is free and fires faster." },
    { key = "pom", name = "Presence of Mind", buff = 12043, talent = 12043,
      art = "generictop_01", sides = "top", level = 6, spend = "cast", color = { .75, .6, 1 },
      desc = "Your next spell with a cast time is instant." },
    { key = "heating", name = "Heating Up", buff = 400625, talent = 400624, stacks = 3,
      art = "hot_streak", sides = "sides", glow = { PYROBLAST }, glowAt = 3, spend = { PYROBLAST },
      color = { 1, 1, 1 }, desc = "Each stack makes your next Pyroblast 25% faster (up to 3)." },
    { key = "fingers", name = "Fingers of Frost", buff = 400670, talent = 400647, stacks = 2,
      art = "frozen_fingers", sides = "left", level = 1, glow = { ICE_LANCE }, spend = { ICE_LANCE },
      color = { 1, 1, 1 }, desc = "Your next spells treat the target as frozen: Ice Lance hits hard." },
    { key = "frozen", name = "Frozen target", target = true, talent = 11170,
      art = "frozen_fingers", sides = "topcw", level = 3, pulse = false, glow = { ICE_LANCE },
      color = { 1, 1, 1 }, desc = "Your target is frozen (Frost Nova, Frostbite, Freeze): time for Shatter and Ice Lance." },
    { key = "barrier", name = "Ice Barrier ready", counter = true, glowOnly = true, talent = 11426,
      glow = { 11426 }, desc = "In combat, the Ice Barrier button glows while it's ready to cast." },
}

-- Heating Up per stack: further in, smaller and greyer at 1 and 2, breathing at 3.
Overlay.HEAT = {
    { outer = -.25, size = .5, tint = 200 / 255, pulse = false, level = 2 },
    { outer = -.20, size = .7, tint = 222 / 255, pulse = false, level = 3 },
    { outer = -.15, size = .9, tint = 1, pulse = true, level = 4 },
}

-- What freezes a target (any rank, matched by id or name).
local FROST_NOVA = { 122, 865, 6131, 10230 }
Overlay.FROZEN = { 122, 865, 6131, 10230, 12494, 33395 }   -- Frost Nova ranks, Frostbite, Freeze
local FROZEN_ID = {}
for _, id in ipairs(Overlay.FROZEN) do FROZEN_ID[id] = true end
Overlay.NOVA_TIME = 8   -- a Frost Nova we saw land holds this long (unless damage breaks it)
local BY_KEY = {}
for _, p in ipairs(Overlay.PROCS) do BY_KEY[p.key] = p end
Overlay.BY_KEY = BY_KEY

Overlay.DEFAULTS = {
    enabled = true,
    procs = { clearcasting = true, witsend = true, barrage = true, pom = true, heating = true, fingers = true,
              frozen = true, barrier = true },
    heatingFrom = 1,     -- Heating Up art from this many stacks (it grows with each)
    art = true,          -- the art around your character
    glow = true,         -- glow on the action buttons that spend the proc
    pulse = true,        -- the art breathes while the proc is up
    combatOnly = false,  -- art only in combat
    leaveGame = true,    -- when the game shows its own art for a proc, don't draw it twice
    scale = .9,          -- size of the art (Furkan: 10% under the game's size)
    alpha = .8,          -- opacity of the art
    y = 0,               -- height of the art (from the middle of the screen)
}

local function db() return ns.db and ns.db.overlay end
local function Now() return GetTime() end

-- What we know of each proc: { active, stacks, expires, src }.
-- game: procs / spells the game itself lit up (its own events).
local state = {}
for _, p in ipairs(Overlay.PROCS) do state[p.key] = { active = false, stacks = 0 } end
Overlay.state = state
local gameArt, gameGlow = {}, {}   -- spell id -> true (the game's own overlay / button glow)
Overlay.gameArt, Overlay.gameGlow = gameArt, gameGlow

-- Spell names, cached (looked up a lot; cleared when your spells change).
local names = {}
local function NameOf(id)
    if not id then return nil end
    local n = names[id]
    if n == nil then
        n = Util.SpellNameIcon(id) or false
        if n then names[id] = n end   -- (not cached while the game is still loading it)
    end
    return n or nil
end
Overlay.names = names

-- Is `id` one of `list` (by id or by spell name, so every rank counts)?
local function InList(id, list)
    if not (id and list) then return false end
    local name
    for _, want in ipairs(list) do
        if id == want then return true end
        name = name or NameOf(id) or false
        if name and name == NameOf(want) then return true end
    end
    return false
end
Overlay.InList = InList

-- ---------------------------------------------------------------------------
-- Reading the game
-- ---------------------------------------------------------------------------

-- Our procs' buffs on you, in one pass over your auras: { [buff id] = { stacks, expires } },
-- or nil when the game hides them (Forever, in combat).
local WANT = {}
for _, p in ipairs(Overlay.PROCS) do if p.buff then WANT[p.buff] = true end end
function Overlay.ReadAll()
    local out, hidden = {}, false
    local ok = pcall(function()
        for i = 1, 40 do
            local sid, c, e
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
                if not a then return end
                sid, c, e = a.spellId, a.applications, a.expirationTime
            elseif UnitAura then
                local n, _, ac, _, _, ae, _, _, _, aid = UnitAura("player", i, "HELPFUL")
                if not n then return end
                sid, c, e = aid, ac, ae
            else
                return
            end
            if not Readable(sid) then
                hidden = true
            elseif WANT[sid] then
                out[sid] = { (Readable(c) and type(c) == "number" and c > 0) and c or 1, Readable(e) and e or nil }
            end
        end
    end)
    if not ok or (hidden and not next(out)) then return nil end
    return out
end

-- The aura on you: true / false, or nil while the game hides it; stacks; expires.
local function ReadAura(id)
    -- (by id only: the talents that grant these procs carry the same names)
    if ns.Blast and ns.Blast.ReadAura then return ns.Blast.ReadAura(id, nil) end
    return nil
end
Overlay.ReadAura = ReadAura

-- Mana cost of a spell (by name: your best rank). nil when unknown or secret.
function Overlay.Cost(id)
    local name = NameOf(id)
    if not name then return nil end
    local list
    if C_Spell and C_Spell.GetSpellPowerCost then
        local ok, t = pcall(C_Spell.GetSpellPowerCost, name)
        if ok then list = t end
    elseif GetSpellPowerCost then
        local ok, t = pcall(GetSpellPowerCost, name)
        if ok then list = t end
    end
    if type(list) ~= "table" then return nil end
    local total = 0
    for _, c in ipairs(list) do
        local n = c.cost
        if not Readable(n) or type(n) ~= "number" then return nil end
        total = total + n
    end
    return total
end

-- Cast time in seconds (with haste and procs). nil when unknown or secret.
function Overlay.CastTime(id)
    local name = NameOf(id)
    if not name then return nil end
    local ms
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" then ms = info.castTime end
    elseif GetSpellInfo then
        local ok, _, _, _, ct = pcall(GetSpellInfo, name)
        if ok then ms = ct end
    end
    if Readable(ms) and type(ms) == "number" then return ms / 1000 end
    return nil
end

local known = {}   -- spell id -> true / false, cleared when your spells change
local function Knows(id)
    local k = known[id]
    if k == nil then k = Util.KnowsAny({ id }) known[id] = k end
    return k
end
Overlay.known = known

-- Does the game itself glow this spell's buttons right now?
function Overlay.GameGlows(id)
    if gameGlow[id] then return true end
    local name = NameOf(id)
    for gid in pairs(gameGlow) do
        if name and NameOf(gid) == name then return true end
    end
    local f = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    if f then
        local ok, on = pcall(f, id)
        if ok and Readable(on) and on then return true end
    end
    return false
end

-- Free damage spells you know: how many, out of how many we could read.
local DAMAGE = { FIREBALL, FROSTBOLT, ARCANE_EXPLOSION, FIRE_BLAST, ARCANE_BLAST }
local function FreeDamage()
    local free, read = 0, 0
    for _, id in ipairs(DAMAGE) do
        if Knows(id) then
            local c = Overlay.Cost(id)
            if c then
                read = read + 1
                if c == 0 then free = free + 1 end
            end
        end
    end
    return free, read
end

-- Guesses from what the proc changes, for when the buff is hidden.
-- Each returns true / false, or nil when the game won't say; Heating Up gives stacks.
Overlay.PROBES = {
    clearcasting = function()
        local free, read = FreeDamage()
        if read < 2 then return nil end
        return free >= 2
    end,
    barrage = function()
        if not Knows(ARCANE_MISSILES) then return nil end
        local c = Overlay.Cost(ARCANE_MISSILES)
        if c == nil then return nil end
        if c > 0 then return false end
        local free, read = FreeDamage()
        if read >= 2 and free >= 2 then return false end  -- that's Clearcasting
        return true
    end,
    pom = function()
        for _, id in ipairs({ FIREBALL, FROSTBOLT }) do
            if Knows(id) then
                local ct = Overlay.CastTime(id)
                if ct ~= nil then return ct == 0 end
            end
        end
        return nil
    end,
    heating = function()
        -- Pyroblast against Fireball, so haste doesn't count: each stack is 25% faster.
        if not (Knows(PYROBLAST) and Knows(FIREBALL)) then return nil end
        local pyro, fire = Overlay.CastTime(PYROBLAST), Overlay.CastTime(FIREBALL)
        local base = Overlay.heatBase
        if not (pyro and fire and base) or fire <= 0 then return nil end
        if pyro == 0 then return nil end   -- Presence of Mind
        local cut = 1 - (pyro / fire) / base
        local n = math.floor(cut / 0.25 + 0.5)
        n = math.max(0, math.min(3, n))
        return n > 0, n
    end,
}

-- Out of combat with no Heating Up: remember how Pyroblast and Fireball compare.
local function LearnHeatBase()
    local pyro, fire = Overlay.CastTime(PYROBLAST), Overlay.CastTime(FIREBALL)
    if pyro and fire and pyro > 0 and fire > 0 then Overlay.heatBase = pyro / fire end
end

-- Is your target frozen? true / false, or nil when the game hides its debuffs.
function Overlay.ReadFrozen()
    if not UnitExists("target") then return false end
    local hidden, found = false, false
    local names
    pcall(function()
        for i = 1, 40 do
            local n, sid
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local a = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL")
                if not a then return end
                n, sid = a.name, a.spellId
            elseif UnitAura then
                local an, _, _, _, _, _, _, _, _, aid = UnitAura("target", i, "HARMFUL")
                if not an then return end
                n, sid = an, aid
            else
                return
            end
            if not Readable(n) then n = nil end
            if not Readable(sid) then sid = nil end
            if not n and not sid then
                hidden = true
            elseif (sid and FROZEN_ID[sid]) then
                found = true
                return
            elseif n then
                if not names then
                    names = {}
                    for _, id in ipairs(Overlay.FROZEN) do local nm = NameOf(id) if nm then names[nm] = true end end
                end
                if names[n] then found = true return end
            end
        end
    end)
    if found then return true end
    if hidden then return nil end
    return false
end

-- Frozen target: its debuffs when readable, else the game's own alert, else a
-- Frost Nova of yours that landed on it (target within 10 yards) a moment ago.
local function ScanFrozen(st, now)
    local f = Overlay.ReadFrozen()
    local on, src = false, nil
    if f then on, src = true, "debuff"
    elseif f == nil then
        for _, id in ipairs(Overlay.FROZEN) do
            if gameArt[id] then on, src = true, "game art" end
        end
        if not on and Overlay.novaUntil and Overlay.novaUntil > now then on, src = true, "your Frost Nova" end
    else
        Overlay.novaUntil = nil
    end
    st.active, st.stacks, st.src = on, on and 1 or 0, src
end

-- Ice Barrier ready to cast: known, off cooldown (a global cooldown counts as
-- ready) and usable. nil when the game won't say.
local ICE_BARRIER = 11426
function Overlay.BarrierReady()
    local name = NameOf(ICE_BARRIER)
    if not name or not Knows(ICE_BARRIER) then return false end
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, name)
        if ok and type(info) == "table" then start, dur = info.startTime, info.duration end
    elseif GetSpellCooldown then
        local ok, st, du = pcall(GetSpellCooldown, name)
        if ok then start, dur = st, du end
    end
    if not (Readable(start) and Readable(dur) and type(start) == "number" and type(dur) == "number") then return nil end
    if dur > 1.5 and start + dur > Now() then return false end
    local usable = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
    if usable then
        local ok, u = pcall(usable, name)
        if ok and Readable(u) and not u then return false end
    end
    return true
end

-- Read everything again and decide which procs are up.
function Overlay:Scan()
    local now = Now()
    local auras = Overlay.ReadAll()
    for _, p in ipairs(Overlay.PROCS) do
        local st = state[p.key]
        local found, n, e
        if p.target then
            ScanFrozen(st, now)
            found = "skip"
        elseif p.counter then
            local on = InCombatLockdown() and Overlay.BarrierReady() and true or false
            st.active, st.stacks, st.src = on, on and 1 or 0, on and "ready" or nil
            found = "skip"
        elseif auras then
            local a = auras[p.buff]
            if a then found, n, e = true, a[1], a[2] else found = false end
        end
        if found == "skip" then
            -- (done above)
        elseif found then
            st.active, st.stacks, st.expires, st.src = true, math.min(p.stacks or 1, n or 1), e, "buff"
        elseif found == false and gameArt[p.buff] and InCombatLockdown() then
            -- (in combat the game's own alert beats a buff list that may leave it out)
            st.active, st.stacks, st.src = true, math.max(1, st.stacks or 0), "game art"
        elseif found == false then
            st.active, st.stacks, st.expires, st.src = false, 0, nil, nil
            if p.key == "heating" and not InCombatLockdown() then LearnHeatBase() end
        else
            -- Hidden: the game's own alerts, then what the proc changes.
            local on, stacks, src = false, 0, nil
            if gameArt[p.buff] then on, stacks, src = true, 1, "game art" end
            if p.glow and Overlay.GameGlows(p.glow[1]) then
                on, src = true, src or "game glow"
                stacks = math.max(stacks, p.glowAt or 1)
            end
            local probe = Overlay.PROBES[p.key]
            if probe then
                local ok, v, k = pcall(probe)
                if ok and v then on, src = true, src or "guess" stacks = math.max(stacks, k or 1) end
            end
            -- (just spent: the game may take a moment to catch up)
            if st.spentAt and now - st.spentAt < 0.6 and src ~= "game art" then on = false end
            st.active, st.stacks, st.src = on, on and math.max(1, stacks) or 0, on and src or nil
            st.expires = nil
        end
    end
end

-- A spell you cast: procs it spends go away at once (the buff may stay hidden).
function Overlay:OnCast(spellId)
    if not Readable(spellId) or not spellId then return end
    if InList(spellId, FROST_NOVA) and UnitExists("target") and CheckInteractDistance then
        local ok, near = pcall(CheckInteractDistance, "target", 3)   -- (10 yards: inside Frost Nova)
        if ok and Readable(near) and near then Overlay.novaUntil = Now() + Overlay.NOVA_TIME Overlay.dirty = true end
    end
    for _, p in ipairs(Overlay.PROCS) do
        local st = state[p.key]
        if st.active then
            local spent = false
            if p.spend == "cast" then
                spent = (Overlay.CastTime(spellId) or 0) > 0 or InList(spellId, { FIREBALL, FROSTBOLT, PYROBLAST, ARCANE_BLAST })
            elseif p.spend == "damage" then
                spent = InList(spellId, DAMAGE) or InList(spellId, { ARCANE_MISSILES, PYROBLAST, ICE_LANCE })
            else
                spent = InList(spellId, p.spend)
            end
            if spent and not p.target and not p.counter and spellId ~= p.buff then
                if p.key == "fingers" and st.stacks > 1 then
                    st.stacks = st.stacks - 1
                else
                    st.active, st.stacks, st.src = false, 0, nil
                    st.spentAt = Now()
                    if p.glow then for _, g in ipairs(p.glow) do gameGlow[g] = nil end end
                    gameArt[p.buff] = nil
                end
            end
        end
    end
    self:Update()
end

-- ---------------------------------------------------------------------------
-- The art around your character
-- ---------------------------------------------------------------------------

local LONG, SHORT = 256, 128

-- Where each piece of art goes: { point on the piece, point on the frame, w, h, flip }.
local PIECES = {
    left = { "RIGHT", "LEFT", SHORT, LONG, false },
    right = { "LEFT", "RIGHT", SHORT, LONG, true },
    top = { "BOTTOM", "TOP", LONG, SHORT, false },
    topcw = { "BOTTOM", "TOP", LONG, SHORT, "cw" },   -- side art turned a quarter clockwise
}
local SIDES = { sides = { "left", "right" }, left = { "left" }, top = { "top" }, topcw = { "topcw" } }

-- Which pieces a proc shows (Fingers of Frost: left at 1 stack, both at 2).
function Overlay.Pieces(p, stacks)
    if p.key == "fingers" and (stacks or 1) >= 2 then return SIDES.sides end
    return SIDES[p.sides] or SIDES.sides
end

-- How a proc looks at `stacks`: size, breathes?, outer, tint, level.
function Overlay.Look(p, stacks)
    if p.key == "heating" then
        local h = Overlay.HEAT[math.max(1, math.min(3, stacks or 1))]
        return h.size, h.pulse, h.outer, h.tint, h.level
    end
    return 1, p.pulse ~= false, p.outer or 0, 1, p.level or 3
end

-- Put the pieces of the art `outer` short sides away from the middle (Spell
-- Activation Overlay's "outer").
local function Place(a, outer)
    if a.outer == outer then return end
    a.outer = outer
    local o = outer * SHORT
    for name, pc in pairs(PIECES) do
        local t = a.tex[name]
        t:ClearAllPoints()
        if name == "left" then t:SetPoint("RIGHT", a, "LEFT", -o, 0)
        elseif name == "right" then t:SetPoint("LEFT", a, "RIGHT", o, 0)
        else t:SetPoint(pc[1], a, pc[2], 0, o) end
    end
end

local function MakeArt(parent, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(LONG, LONG)
    f:SetPoint("CENTER")
    f.tex = {}
    for name, pc in pairs(PIECES) do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetSize(pc[3], pc[4])
        t:SetPoint(pc[1], f, pc[2])
        if pc[5] == "cw" then t:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
        elseif pc[5] then t:SetTexCoord(1, 0, 0, 1) end
        t:SetBlendMode("ADD")
        t:Hide()
        f.tex[name] = t
    end
    f.key = key
    f:Hide()
    return f
end

function Overlay:Create()
    if self.frame then return end
    local f = CreateFrame("Frame", "MageKitOverlayFrame", UIParent)
    f:SetSize(LONG, LONG)
    f:SetFrameStrata("BACKGROUND")
    f:EnableMouse(false)
    f.art = {}
    for _, p in ipairs(Overlay.PROCS) do
        if not p.glowOnly then f.art[p.key] = MakeArt(f, p.key) end
    end
    self.frame = f
    self.glows = {}

    local ev = CreateFrame("Frame")
    if ev.RegisterUnitEvent then
        pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player", "target")
    else
        pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
        pcall(ev.RegisterEvent, ev, "UNIT_AURA")
    end
    -- (never the combat log: Forever blocks addons that ask for it)
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "SPELLS_CHANGED", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_SLOT_CHANGED",
        "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
        "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
        "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, a1, _, a3)
        Overlay:OnEvent(event, a1, a3)
    end)
    -- Events only mark a rescan; it runs at most 5 times a second (and every
    -- half second in combat, for the guesses that have no event). Between scans
    -- only the shown art and glows animate.
    local wait, poll = 0, 0
    ev:SetScript("OnUpdate", function(_, elapsed)
        elapsed = elapsed or 0
        local d = db()
        local on = (d and d.enabled) and true or false
        if not on and not Overlay.test and not Overlay.preview then return end
        wait, poll = wait - elapsed, poll - elapsed
        if InCombatLockdown() and poll <= 0 then Overlay.dirty = true end
        if Overlay.dirty and wait <= 0 and on then
            Overlay.dirty = nil
            wait, poll = 0.2, 0.5
            Overlay:Scan()
            Overlay:Update()
        elseif Overlay.test then
            Overlay:Update()   -- (the test steps through the procs)
        elseif Overlay.animating then
            Overlay:Animate()
        end
    end)
    self.events = ev
    -- 1.6.0 test builds started at 100%: down to the new 90% once
    local d = db()
    if d and (d.sizeVersion or 0) < 1 then
        if d.scale == 1 then d.scale = Overlay.DEFAULTS.scale end
        d.sizeVersion = 1
    end
    self:Apply()
end

function Overlay:OnEvent(event, a1, a3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then self:OnCast(a3) end
        return
    elseif event == "UNIT_AURA" and a1 ~= "player" and a1 ~= "target" then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        Overlay.novaUntil = nil
    elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
        if Readable(a1) and a1 then gameArt[a1] = event == "SPELL_ACTIVATION_OVERLAY_SHOW" or nil end
    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        if Readable(a1) and a1 then gameGlow[a1] = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or nil end
    elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" then
        self.buttonMap = nil
    elseif event == "SPELLS_CHANGED" then
        self.buttonMap = nil
        wipe(names) wipe(known)
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        wipe(gameArt) wipe(gameGlow)
        self.buttonMap = nil
    end
    -- (the game's own alerts show at once; everything else waits for the next scan)
    if event:find("^SPELL_ACTIVATION") then
        self:Scan()
        self:Update()
    else
        self.dirty = true
    end
end

-- Settings changed: size, place, opacity.
function Overlay:Apply()
    local f = self.frame
    local d = db()
    if not (f and d) then return end
    f:SetScale(d.scale or .9)
    f:SetAlpha(d.alpha or .8)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, (d.y or 0) / (d.scale or .9))
    self:Update()
end

-- Does the game itself draw this proc's art right now? Forever sends the spell
-- alert events for these procs but may draw nothing, so only when the game's own
-- overlay frame really holds this proc's art and is on screen.
function Overlay.GameDraws(p)
    if not p.buff or not gameArt[p.buff] then return false end
    local f = _G.SpellActivationOverlayFrame
    if not (f and type(f.overlaysInUse) == "table") then return false end
    local ok, vis = pcall(f.IsVisible, f)
    if not (ok and Readable(vis) and vis) then return false end
    return f.overlaysInUse[p.buff] ~= nil
end

-- The procs to show now: { [key] = stacks }. A test or the options page shows samples.
function Overlay:Shown(now)
    local out = {}
    if self.test then
        local t = (now or Now()) - self.test
        local i = math.floor(t / 2.5) + 1
        local list = {}
        for _, p in ipairs(Overlay.PROCS) do if not p.glowOnly then list[#list + 1] = p end end
        if i > #list then self.test = nil
        else
            local p = list[i]
            out[p.key] = p.stacks or 1
            return out, true
        end
    end
    if self.preview then
        out.barrage, out.fingers = 1, 2
        return out, true
    end
    local d = db()
    if not (d and d.enabled) then return out, false end
    for _, p in ipairs(Overlay.PROCS) do
        local st = state[p.key]
        if st.active and d.procs[p.key] ~= false then
            local need = p.key == "heating" and (d.heatingFrom or 1) or 1
            if st.stacks >= need then out[p.key] = st.stacks end
        end
    end
    return out, false
end

function Overlay:Update()
    local f = self.frame
    local d = db()
    if not (f and d) then return end
    local now = Now()
    local shown, sample = self:Shown(now)
    local artOn = (d.art or sample) and (sample or not d.combatOnly or InCombatLockdown())
    local any = false
    for _, p in ipairs(Overlay.PROCS) do
        local a = f.art[p.key]
        local stacks = shown[p.key]
        local want = a and artOn and stacks ~= nil and (sample or not (d.leaveGame and Overlay.GameDraws(p)))
        if want then
            any = true
            local size, pulse, outer, tint, level = Overlay.Look(p, stacks)
            local key = table.concat(Overlay.Pieces(p, stacks), "+") .. tint
            if a.pieces ~= key then
                a.pieces = key
                for _, t in pairs(a.tex) do t:Hide() end
                for _, name in ipairs(Overlay.Pieces(p, stacks)) do
                    local t = a.tex[name]
                    t:SetTexture(Overlay.ART[p.art])
                    t:SetVertexColor(p.color[1] * tint, p.color[2] * tint, p.color[3] * tint)
                    t:Show()
                end
            end
            Place(a, outer)
            if a.level ~= level then a.level = level pcall(a.SetFrameLevel, a, (f:GetFrameLevel() or 0) + level) end
            a.size, a.pulse = size, pulse
            if not a:IsShown() or a.leaving then a.since = now a.leaving = nil a:Show() end
        elseif a and a:IsShown() and not a.leaving then
            a.leaving = now   -- (fades out over a tenth of a second, in Animate)
            any = true
        elseif a and a.leaving then
            any = true
        end
    end
    -- Out of combat the art shows at half strength, like the game's own (not samples).
    self.half = not sample and not InCombatLockdown()
    if any then f:Show() end
    self:UpdateGlows(shown, sample)
    self:Animate()
end

-- Every frame while something shows: the art fades in, breathes (8% bigger and
-- back each second) and fades out; the glows pulse.
function Overlay:Animate()
    local f = self.frame
    local d = db()
    if not (f and d) then return end
    local now = Now()
    local busy, any = false, false
    local half = self.half and .5 or 1
    for _, a in pairs(f.art) do
        if a:IsShown() then
            if a.leaving and now - a.leaving >= .1 then
                a:Hide()
                a.leaving, a.pieces = nil, nil
                for _, t in pairs(a.tex) do t:Hide() end
            else
                any = true
                local age = now - (a.since or now)
                local s = a.size or 1
                if d.pulse and a.pulse then
                    s = s * (1 + .04 * (1 - math.cos(age * 2 * math.pi)))
                    busy = true
                end
                a:SetScale(s)
                local alpha = math.min(1, age / .2)
                if a.leaving then alpha = 1 - (now - a.leaving) / .1 end
                if age < .2 or a.leaving then busy = true end
                a:SetAlpha(math.max(0, alpha) * half)
            end
        end
    end
    if not any then f:Hide() end
    local alpha = .6 + .4 * math.abs(math.sin(now * 3))
    for _, g in pairs(self.glows or {}) do
        if g.on then g.tex:SetAlpha(alpha) busy = true end
    end
    self.animating = busy
end

-- ---------------------------------------------------------------------------
-- Button glow
-- ---------------------------------------------------------------------------

-- Action buttons we know: the game's bars, Bartender, Dominos, ElvUI.
local BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
function Overlay.Buttons()
    local out = {}
    for _, prefix in ipairs(BARS) do
        for i = 1, 12 do
            local b = _G[prefix .. i]
            if b then out[#out + 1] = b end
        end
    end
    for i = 1, 180 do
        local b = _G["BT4Button" .. i] or _G["DominosActionButton" .. i]
        if b then out[#out + 1] = b end
    end
    for bar = 1, 10 do
        for i = 1, 12 do
            local b = _G["ElvUI_Bar" .. bar .. "Button" .. i]
            if b then out[#out + 1] = b end
        end
    end
    return out
end

-- The spell on a button (spell or macro), or nil.
function Overlay.ButtonSpell(b)
    local action = b.action or b._state_action
    if not action and b.GetAttribute then
        local ok, a = pcall(b.GetAttribute, b, "action")
        if ok then action = a end
    end
    if not (Readable(action) and type(action) == "number" and GetActionInfo) then return nil end
    local ok, kind, id = pcall(GetActionInfo, action)
    if not ok or not Readable(kind) or not Readable(id) then return nil end
    if kind == "spell" then return id end
    if kind == "macro" and GetMacroSpell then
        local ok2, sid = pcall(GetMacroSpell, id)
        if ok2 and Readable(sid) then return sid end
    end
    return nil
end

-- One glow frame per button: a soft gold border that pulses, drawn over it.
local function GlowFor(self, b)
    local g = self.glows[b]
    if g then return g end
    g = CreateFrame("Frame", nil, UIParent)
    g:SetAllPoints(b)
    -- just above the button, so bags and menus still cover it
    local ok, strata = pcall(b.GetFrameStrata, b)
    g:SetFrameStrata(ok and Readable(strata) and strata or "MEDIUM")
    local ok2, level = pcall(b.GetFrameLevel, b)
    if ok2 and Readable(level) and type(level) == "number" then g:SetFrameLevel(level + 10) end
    g:EnableMouse(false)
    local t = g:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    t:SetBlendMode("ADD")
    t:SetPoint("CENTER")
    t:SetVertexColor(1, .85, .35)
    g.tex = t
    g.button = b
    g:Hide()
    self.glows[b] = g
    return g
end

-- Buttons by the spell name on them: { [name] = { button, ... } }. Built once,
-- again only when your bars or spells change.
function Overlay:ButtonMap()
    if self.buttonMap then return self.buttonMap end
    local map = {}
    for _, b in ipairs(Overlay.Buttons()) do
        local sid = Overlay.ButtonSpell(b)
        local n = sid and NameOf(sid)
        if n then
            map[n] = map[n] or {}
            table.insert(map[n], b)
        end
    end
    self.buttonMap = map
    return map
end

function Overlay:UpdateGlows(shown, sample)
    local d = db()
    local lit = {}   -- button -> true
    if d and (d.glow or sample) then
        for _, p in ipairs(Overlay.PROCS) do
            local stacks = shown[p.key]
            if stacks and p.glow and stacks >= (p.glowAt or 1) then
                for _, id in ipairs(p.glow) do
                    -- the game glows it already: leave it to the game
                    if sample or not Overlay.GameGlows(id) then
                        local n = NameOf(id)
                        for _, b in ipairs(n and self:ButtonMap()[n] or {}) do
                            if b:IsVisible() then lit[b] = true end
                        end
                    end
                end
            end
        end
    end
    for b in pairs(lit) do
        local g = GlowFor(self, b)
        if not g.on then
            local w = 64
            local ok, bw = pcall(b.GetWidth, b)
            if ok and Readable(bw) and type(bw) == "number" and bw > 0 then w = bw * 1.6 end   -- (10% tighter than the game's glow)
            g.tex:SetSize(w, w)
            g:Show()
            g.on = true
        end
    end
    for b, g in pairs(self.glows) do
        if g.on and not lit[b] then g:Hide() g.on = nil end
    end
end

-- How many buttons glow now (for the options page and tests).
function Overlay:GlowCount()
    local n = 0
    for _, g in pairs(self.glows or {}) do if g.on then n = n + 1 end end
    return n
end

-- ---------------------------------------------------------------------------
-- Test, preview, report
-- ---------------------------------------------------------------------------

-- Test: each proc for a couple of seconds (again to stop).
function Overlay:Test()
    if self.test then self.test = nil else self.test = Now() end
    self:Update()
    return self.test ~= nil
end

-- While the options page is open, a sample shows (Missile Barrage + Fingers of Frost).
function Overlay:SetPreview(on)
    self.preview = on and true or false
    self:Update()
end

-- /magekit overlay: what the game tells the overlay (for checking in game).
function Overlay.Report()
    Overlay:Scan()
    for _, p in ipairs(Overlay.PROCS) do
        local found, n
        if p.target then found = Overlay.ReadFrozen() else found, n = ReadAura(p.buff) end
        local buff = found == nil and "hidden" or found and (n or 1) .. " stack(s)" or "none"
        local probe = Overlay.PROBES[p.key]
        local guess = "-"
        if probe then
            local ok, v, k = pcall(probe)
            guess = ok and (v == nil and "can't tell" or tostring(v) .. (k and (" (" .. k .. ")") or "")) or "error"
        end
        local st = state[p.key]
        Util.Print(("%s: talent %s, buff %s, guess %s, game art %s, game glow %s -> %s"):format(
            p.name, tostring(Knows(p.talent)), buff, guess, tostring(p.buff and gameArt[p.buff] or false),
            tostring(p.glow and Overlay.GameGlows(p.glow[1]) or false),
            st.active and ("UP (" .. st.stacks .. ", " .. tostring(st.src) .. ")") or "down"))
    end
    local cv = GetCVar and GetCVar("displaySpellActivationOverlays")
    local nf = _G.SpellActivationOverlayFrame
    Util.Print(("Game overlay frame: %s."):format(nf and (type(nf.overlaysInUse) == "table" and "yes" or "yes, no overlay list") or "none"))
    Util.Print(("Game spell alerts: %s. Missiles cost %s, Pyroblast %s s, Fireball %s s."):format(
        tostring(cv), tostring(Overlay.Cost(ARCANE_MISSILES)), tostring(Overlay.CastTime(PYROBLAST)),
        tostring(Overlay.CastTime(FIREBALL))))
end
