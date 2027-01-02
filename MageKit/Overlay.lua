-- MageKit Spell Overlay: the big proc art around your character, shrinking
-- toward its middle as the proc runs out, like the retail spell activation
-- overlay with Spell Activation Overlay's visual countdown. Covers the mage procs WoW Forever has: Clearcasting, Missile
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
--   buff: the proc's buff id; talent: what grants it, an id or a list (for the options' "you have it")
--   art, sides: the art and where it goes ("sides" = left + right flipped, "top", "left")
--   glow: spells the game glows for the proc (read only, to tell the proc is up);
--   spend: casts that use the proc up ("cast" = any spell with a cast time);
--   time: how long the proc lasts (for the countdown when the buff is hidden);
--   color: tint of the art
--   outer: how far out the art sits (in short sides; - = inward), level: which art
--   is on top. All as Spell Activation Overlay sets them
--   up for Forever, so procs that are up together don't sit on top of each other.
Overlay.PROCS = {
    { key = "clearcasting", name = "Clearcasting", buff = 12536, talent = 11213,
      art = "genericarc_05", sides = "sides", outer = .75, level = 7,
      spend = "damage", time = 15, color = { 1, 1, 1 },
      desc = "Arcane Concentration: your next damage spell costs no mana." },
    { key = "witsend", name = "Wit's End", buff = 1300140, talent = 1300141,
      art = "genericarc_05", sides = "sides", outer = .6, level = 8,
      spend = "damage", time = 15, color = { 100 / 255, 170 / 255, 1 },
      desc = "Your next damage spell costs no mana (level 57)." },
    { key = "barrage", name = "Missile Barrage", buff = 400589, talent = 400588,
      art = "arcane_missiles", sides = "sides", outer = .32, level = 5,
      glow = { ARCANE_MISSILES }, spend = { ARCANE_MISSILES }, time = 15,
      color = { 1, 1, 1 }, desc = "Your next Arcane Missiles is free and fires faster." },
    { key = "pom", name = "Presence of Mind", buff = 12043, talent = 12043,
      art = "generictop_01", sides = "top", level = 6, spend = "cast", color = { .75, .6, 1 },
      desc = "Your next spell with a cast time is instant." },
    { key = "heating", name = "Heating Up", buff = 400625, talent = 400624, stacks = 3,
      art = "hot_streak", sides = "sides", glow = { PYROBLAST }, glowAt = 3, spend = { PYROBLAST }, time = 20,
      color = { 1, 1, 1 }, desc = "Each stack makes your next Pyroblast 25% faster (up to 3)." },
    { key = "fingers", name = "Fingers of Frost", buff = 400670, talent = 400647, stacks = 2,
      art = "frozen_fingers", sides = "left", level = 1, glow = { ICE_LANCE }, spend = { ICE_LANCE }, time = 15,
      color = { 1, 1, 1 }, desc = "Your next spells treat the target as frozen: Ice Lance hits hard." },
    { key = "frozen", name = "Frozen target", target = true,
      talent = { 122, 865, 6131, 10230, 12494, 33395, 11170 },   -- (Frost Nova is enough; Frostbite, Freeze, Shatter too)
      art = "frozen_fingers", sides = "topcw", level = 3, glow = { ICE_LANCE }, time = 8,
      color = { 1, 1, 1 }, desc = "Your target is frozen (Frost Nova, Frostbite, Freeze): time for Shatter and Ice Lance." },
}

-- Heating Up: a ring per stack, spread apart (Furkan: the rings sat too close),
-- inner rings smaller and greyer (brightness as before: Furkan).
Overlay.HEAT = {
    { outer = -.52, size = .55, tint = 200 / 255, level = 2 },
    { outer = -.12, size = .62, tint = 222 / 255, level = 3 },
    { outer = .18, size = .70, tint = 1, level = 4, long = 1.2 },   -- (the outer ring a little longer: Furkan)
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
              frozen = true },
    heatingFrom = 1,     -- Heating Up art from this many stacks (a ring per stack)
    art = true,          -- the art around your character
    timer = true,        -- countdown: the art shrinks toward its middle as the proc runs out
    combatOnly = false,  -- art only in combat
    leaveGame = true,    -- when the game shows its own art for a proc, don't draw it twice
    scale = .8,          -- size of the art (Furkan: 80% by default)
    alpha = .6,          -- opacity of the art (Furkan: 60%; .8 was too bright)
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
                out[sid] = { (Readable(c) and type(c) == "number" and c > 0) and c or 1, (Readable(e) and type(e) == "number" and e > 0) and e or nil }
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
    if k == nil then k = Util.KnowsAny(type(id) == "table" and id or { id }) known[id] = k end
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
        if read >= 2 and free >= 2 then return nil end   -- Clearcasting makes Missiles free too: can't tell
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

-- Is your target frozen? true / false, or nil when the game hides its debuffs;
-- and when it thaws (if the game says).
function Overlay.ReadFrozen()
    if not UnitExists("target") then return false end
    local hidden, found, until_ = false, false, nil
    local names
    pcall(function()
        for i = 1, 40 do
            local n, sid, e
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local a = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL")
                if not a then return end
                n, sid, e = a.name, a.spellId, a.expirationTime
            elseif UnitAura then
                local an, _, _, _, _, ae, _, _, _, aid = UnitAura("target", i, "HARMFUL")
                if not an then return end
                n, sid, e = an, aid, ae
            else
                return
            end
            if not Readable(n) then n = nil end
            if not Readable(sid) then sid = nil end
            if not (Readable(e) and type(e) == "number" and e > 0) then e = nil end
            if not n and not sid then
                hidden = true
            elseif (sid and FROZEN_ID[sid]) then
                found, until_ = true, e
                return
            elseif n then
                if not names then
                    names = {}
                    for _, id in ipairs(Overlay.FROZEN) do local nm = NameOf(id) if nm then names[nm] = true end end
                end
                if names[n] then found, until_ = true, e return end
            end
        end
    end)
    if found then return true, until_ end
    if hidden then return nil end
    -- (in combat Forever may leave hidden debuffs out of the list altogether, so
    -- "none found" there can't say the target isn't frozen)
    if InCombatLockdown() then return nil end
    return false
end

-- Your last Frost Nova: until when it holds and which enemies it caught (by
-- GUID: your target and the nameplates within 8 yards when you cast it).
Overlay.nova = { guids = {} }

-- Is an enemy inside Frost Nova (8 yards)? The game only answers the 8-yard
-- check on enemies in combat (the 10-yard one is blocked); nil when it won't say.
local function Near(unit)
    if not CheckInteractDistance then return nil end
    local ok, v = pcall(CheckInteractDistance, unit, 2)
    if ok and Readable(v) and v ~= nil then return v and true or false end
    return nil
end

local function GuidOf(unit)
    if not UnitGUID then return nil end
    local ok, g = pcall(UnitGUID, unit)
    if ok and Readable(g) and type(g) == "string" then return g end
    return nil
end

-- Your Frost Nova landed: remember everyone it caught.
function Overlay.NovaCast(now)
    local n = Overlay.nova
    wipe(n.guids)
    local units = { "target" }
    for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
    for _, u in ipairs(units) do
        if UnitExists(u) and Near(u) ~= false then
            local g = GuidOf(u)
            if g then n.guids[g] = true end
        end
    end
    Overlay.novaUntil = now + Overlay.NOVA_TIME
end

-- Does your last Frost Nova hold your (new) target? Caught by it, or (when the
-- game won't say who) within its 8 yards now.
function Overlay.NovaHolds(now)
    if not (Overlay.novaUntil and Overlay.novaUntil > now and UnitExists("target")) then return false end
    local g = GuidOf("target")
    if g and Overlay.nova.guids[g] then return true end
    return Near("target") ~= false
end

-- Frozen target: its debuffs when readable, else the game's own alert, else a
-- Frost Nova of yours that caught it a moment ago (also after you switch targets).
local function ScanFrozen(st, now)
    local f, e = Overlay.ReadFrozen()
    local on, src = false, nil
    if f then on, src = true, "debuff" st.expires = e
    elseif f == nil then
        for _, id in ipairs(Overlay.FROZEN) do
            if gameArt[id] then on, src = true, "game art" end
        end
        if not on and Overlay.NovaHolds(now) then
            on, src = true, "your Frost Nova"
            st.expires = Overlay.novaUntil
        end
    end
    st.active, st.stacks, st.src = on, on and 1 or 0, src
    if not on or src == "game art" then st.expires = nil end
end

-- The time a proc has left when its buff is hidden: what the buff said last, or
-- our own clock from when the proc came up (again when it gains a stack) at its
-- usual length.
local function Clock(p, st, was, wasStacks, now)
    if not st.active or not p.time then
        if not st.active or st.src ~= "buff" then st.expires = nil end
        return
    end
    if st.src == "buff" then
        if not st.expires and not was then st.expires = now + p.time end   -- (the buff gave no time)
        return
    end
    if not was or (st.stacks or 0) > (wasStacks or 0) or not st.expires then st.expires = now + p.time end
end
Overlay.Clock = Clock

-- Read everything again and decide which procs are up.
-- Are you casting or channeling a spell right now?
function Overlay.Casting()
    for _, f in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if f then
            local ok, name = pcall(f, "player")
            if ok and name ~= nil then return true end
        end
    end
    return false
end

function Overlay:Scan()
    local now = Now()
    local casting = Overlay.Casting()
    local auras = Overlay.ReadAll()
    for _, p in ipairs(Overlay.PROCS) do
        local st = state[p.key]
        local was, wasStacks = st.active, st.stacks
        local found, n, e
        if p.target then
            ScanFrozen(st, now)
            found = "skip"
        elseif auras then
            local a = auras[p.buff]
            -- (in combat Forever leaves hidden buffs out of the list altogether, as
            -- GetPlayerAuraBySpellID finds nothing there: not found = can't tell)
            if a then found, n, e = true, a[1], a[2] elseif not InCombatLockdown() then found = false end
        end
        if found == "skip" then
            -- (done above)
        elseif found then
            st.active, st.stacks, st.expires, st.src = true, math.min(p.stacks or 1, n or 1), e, "buff"
        elseif found == false and gameArt[p.buff] and InCombatLockdown() then
            -- (in combat the game's own alert beats a buff list that may leave it out)
            local k = math.max(1, st.stacks or 0)
            if p.key == "fingers" then k = Overlay.FingersStacks(was, wasStacks) end
            st.active, st.stacks, st.src = true, k, "game art"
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
            -- (the game's aura frame draws this one: no need to guess, saves work)
            if self:Native(p) then probe = nil end
            local unsure = false   -- (the guess can't tell right now)
            -- While you cast or channel, the game's spell costs and cast times don't
            -- hold still (Furkan saw Clearcasting show and hide over and over):
            -- guesses wait until the cast is done.
            if probe and casting then
                unsure, probe = true, nil
            end
            if probe then
                local ok, v, k = pcall(probe)
                if ok and v then on, src = true, src or "guess" stacks = math.max(stacks, k or 1)
                elseif not ok or v == nil then unsure = true end
            end
            if on and p.key == "fingers" then stacks = Overlay.FingersStacks(was, wasStacks) end
            -- (just spent: the game may take a while to show the spell's real cost
            -- again, and a guess from the old cost would bring the art back for a
            -- moment: a blink)
            local spent = st.spentAt and now - st.spentAt < Overlay.SPENT_WAIT
            if on then
                st.offSince = nil
            elseif was and not spent and not (st.expires and st.expires <= now) then
                -- Up a moment ago and not spent: a guess that can't tell keeps it
                -- (Missile Barrage while Clearcasting makes every spell free), and a
                -- guess that flips off for a moment doesn't make the art blink: it has
                -- to stay off half a second first.
                st.offSince = st.offSince or now
                -- (unsure keeps what a guess or the buff said; the game's own alert
                -- going away only gets the short wait)
                local kept = unsure and st.src ~= "game art" and st.src ~= "game glow"
                if kept or now - st.offSince < Overlay.OFF_WAIT then
                    on, stacks, src = true, wasStacks, st.src
                    if not unsure then Overlay.dirty = true end   -- (look again soon)
                end
            end
            -- (just spent: the game may take a moment to catch up)
            if spent and src ~= "game art" then on = false end
            if not on then st.offSince = nil end
            st.active, st.stacks, st.src = on, on and math.max(1, stacks) or 0, on and src or nil
        end
        if not p.target then Clock(p, st, was, wasStacks, now) end
    end
    Overlay.fingersBump = nil
end

Overlay.SPENT_WAIT = 1.5   -- after a spending cast, guesses don't bring the proc back for this long
Overlay.OFF_WAIT = 0.5     -- a proc that looks gone (not spent) must stay gone this long before the art goes

-- Fingers of Frost stacks when the game hides the buff (as Spell Activation
-- Overlay shows them on Forever: left at 1 stack, left + right at 2): a new proc
-- is 1 stack, the game's alert again while it's up adds one (up to 2), and each
-- Ice Lance takes one (OnCast: the right side goes first).
function Overlay.FingersStacks(was, wasStacks)
    local n = (was and wasStacks or 0)
    if n <= 0 then return 1 end
    if Overlay.fingersBump then return math.min(BY_KEY.fingers.stacks, n + 1) end
    return n
end

-- A spell you cast: procs it spends go away at once (the buff may stay hidden).
function Overlay:OnCast(spellId)
    if not Readable(spellId) or not spellId then return end
    if InList(spellId, FROST_NOVA) then
        Overlay.NovaCast(Now())
        Overlay.dirty = true
    end
    for _, p in ipairs(Overlay.PROCS) do
        local st = state[p.key]
        if st.active then
            local spent = false
            if p.spend == "cast" then
                spent = (Overlay.CastTime(spellId) or 0) > 0 or InList(spellId, { FIREBALL, FROSTBOLT, PYROBLAST, ARCANE_BLAST })
            elseif p.spend == "damage" then
                spent = InList(spellId, DAMAGE) or InList(spellId, { ARCANE_MISSILES, PYROBLAST, ICE_LANCE })
                -- (Missiles under Missile Barrage are already free: Clearcasting stays)
                if spent and InList(spellId, { ARCANE_MISSILES }) and state.barrage.active and p.key ~= "barrage" then
                    spent = false
                end
            else
                spent = InList(spellId, p.spend)
            end
            if spent and not p.target and spellId ~= p.buff then
                if p.key == "fingers" and st.stacks > 1 then
                    st.stacks = st.stacks - 1
                    st.usedAt = Now()
                else
                    st.active, st.stacks, st.src, st.expires = false, 0, nil, nil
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
Overlay.CD_ALPHA = .3   -- how bright the countdown layer is over the art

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

-- How a proc looks at `stacks`: size, outer, tint, level. (No breathing: Furkan.)
function Overlay.Look(p, stacks)
    if p.key == "heating" then
        local h = Overlay.HEAT[math.max(1, math.min(3, stacks or 1))]
        return h.size, h.outer, h.tint, h.level, h.long or 1
    end
    return 1, p.outer or 0, 1, p.level or 3, 1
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
        -- the countdown layer: the same art again on top, brighter where time is
        -- left; the art under it stays whole (Furkan)
        local c = f:CreateTexture(nil, "OVERLAY")
        c:SetSize(pc[3], pc[4])
        c:SetPoint("CENTER", t, "CENTER")
        c:SetBlendMode("ADD")
        c:SetAlpha(Overlay.CD_ALPHA)
        c:Hide()
        c.piece, c.cut = name, nil
        t.cd = c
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
    for _, p in ipairs(Overlay.PROCS) do f.art[p.key] = MakeArt(f, p.key) end
    -- (Heating Up: a ring per stack; the first is f.art.heating)
    f.art.heating2, f.art.heating3 = MakeArt(f, "heating"), MakeArt(f, "heating")
    self.frame = f
    self:InitNative()   -- (the game draws the buff procs where it can)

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
        "SPELLS_CHANGED", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN",
        "SPELL_ACTIVATION_OVERLAY_SHOW", "SPELL_ACTIVATION_OVERLAY_HIDE",
        "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, a1, _, a3)
        Overlay:OnEvent(event, a1, a3)
    end)
    -- Events only mark a rescan; it runs at most 5 times a second (and every
    -- half second in combat, for the guesses that have no event). Between scans
    -- only the shown art animates (fades, counts down).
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
    Overlay.Migrate(db())
    self:Apply()
end

-- Old saved looks moved to the new defaults once (only values you never changed).
function Overlay.Migrate(d)
    -- 1.6.0 test builds started at 100%, then 90%: down to the new 80% once
    if d and (d.sizeVersion or 0) < 2 then
        if d.scale == 1 or d.scale == .9 then d.scale = Overlay.DEFAULTS.scale end
        d.sizeVersion = 2
    end
    -- 1.6.3: the art was too bright at 80% (then 50% for a moment): to the new 60%
    -- once (unless you changed it)
    if d and (d.alphaVersion or 0) < 2 then
        if d.alpha == nil or d.alpha == .8 or d.alpha == .5 then d.alpha = Overlay.DEFAULTS.alpha end
        d.alphaVersion = 2
    end
end

function Overlay:OnEvent(event, a1, a3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then self:OnCast(a3) end
        return
    elseif event == "UNIT_AURA" and a1 ~= "player" and a1 ~= "target" then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        -- (your Frost Nova stays: the new target may be one it caught. Checked at
        -- once, so the art never shows a frame for the wrong target, and it isn't
        -- faded in again: no flicker)
        self:Scan()
        self:Update()
        return
    elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
        if Readable(a1) and a1 then gameArt[a1] = event == "SPELL_ACTIVATION_OVERLAY_SHOW" or nil end
    elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        if Readable(a1) and a1 then gameGlow[a1] = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or nil end
    elseif event == "SPELLS_CHANGED" then
        wipe(names) wipe(known)
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        wipe(gameArt) wipe(gameGlow)
    end
    -- The game's alert for Fingers of Frost again while it's up: one more stack.
    -- (not right after an Ice Lance took one: that may be the game updating its alert)
    if event == "SPELL_ACTIVATION_OVERLAY_SHOW" and a1 == BY_KEY.fingers.buff then
        local used = state.fingers.usedAt
        if not (used and Now() - used < 1) then Overlay.fingersBump = true end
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
    f:SetScale(d.scale or .8)
    f:SetAlpha(d.alpha or Overlay.DEFAULTS.alpha)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, (d.y or 0) / (d.scale or .8))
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
        -- every proc at once (Furkan), for TEST_TIME; stacking procs step
        -- through their stacks (Heating Up 1, 2, 3 rings; Fingers of Frost 1, 2)
        local t = (now or Now()) - self.test
        if t >= Overlay.TEST_TIME then self.test = nil
        else
            local step = math.floor(t / Overlay.TEST_STEP)
            for _, p in ipairs(Overlay.PROCS) do
                local n = p.stacks or 1
                out[p.key] = (step % n) + 1
            end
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
        -- (its time ran out: gone, as Spell Activation Overlay ends it)
        local over = st.expires and st.expires <= (now or Now())
        if st.active and not over and d.procs[p.key] ~= false then
            local need = p.key == "heating" and (d.heatingFrom or 1) or 1
            if st.stacks >= need then out[p.key] = st.stacks end
        end
    end
    return out, false
end

-- Draw (or take away) one art: `look` stacks say which pieces and look.
-- true while it is on screen or leaving.
function Overlay:DrawArt(a, p, want, look, sample, d, now)
    if not a then return false end
    local f = self.frame
    local stacks = look
    local busy = false
    if want then
        busy = true
        local size, outer, tint, level, long = Overlay.Look(p, stacks)
        local key = table.concat(Overlay.Pieces(p, stacks), "+") .. tint .. long
        if a.pieces ~= key then
            a.pieces = key
            for _, t in pairs(a.tex) do t:Hide() t.cd:Hide() end
            for _, name in ipairs(Overlay.Pieces(p, stacks)) do
                local t = a.tex[name]
                -- (longer along the long side: side pieces taller)
                local pc = PIECES[name]
                if name == "left" or name == "right" then
                    t:SetSize(pc[3], pc[4] * long) t.cd.long, t.cd.cut = long, nil
                end
                t:SetTexture(Overlay.ART[p.art])
                t:SetVertexColor(p.color[1] * tint, p.color[2] * tint, p.color[3] * tint)
                t:Show()
                t.cd:SetTexture(Overlay.ART[p.art])
                t.cd:SetVertexColor(p.color[1] * tint, p.color[2] * tint, p.color[3] * tint)
            end
            a.cut = nil   -- (new pieces: cut them all again)
        end
        -- the countdown (a sample runs over the proc's usual length, again and again)
        local e
        if not (d.timer or sample) then
            e = nil
        elseif sample then
            e = (a.sample and a:IsShown() and not a.leaving) and a.expires or now + (p.time or Overlay.NOVA_TIME)
        else
            e = state[p.key].expires
        end
        -- (a new end time starts the shrink over from full size, as in Spell Activation Overlay)
        -- (as far along as the time says: a target caught by the same Nova, or a
        -- buff read late, doesn't jump back to full)
        if e ~= a.expires then
            a.expires = e
            a.started = (e and p.time) and math.min(now, e - p.time) or now
        end
        a.sample = sample
        Place(a, outer)
        if a.level ~= level then a.level = level pcall(a.SetFrameLevel, a, (f:GetFrameLevel() or 0) + level) end
        a.size = size
        if not a:IsShown() or a.leaving then a.since = now a.leaving = nil a:Show() end
    elseif a and a:IsShown() and not a.leaving then
        a.leaving = now   -- (fades out over a tenth of a second, in Animate)
        busy = true
    elseif a and a.leaving then
        busy = true
    end
    return busy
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
        local gameDraws = d.leaveGame and Overlay.GameDraws(p)
        local native = self:Native(p)
        if native then
            -- (the game's aura frame draws it; not while a sample shows)
            self:NativeAllow(p, (not sample and d.enabled and d.art and d.procs[p.key] ~= false
                and (not d.combatOnly or InCombatLockdown()) and not gameDraws) and true or false, d.timer ~= false)
        end
        local want = a and artOn and stacks ~= nil and (sample or not (native or gameDraws))
        -- (Heating Up: one ring per stack, each with its own look; others one art)
        local rings = p.key == "heating" and 3 or 1
        for k = 1, rings do
            local ak = k == 1 and a or f.art[p.key .. k]
            local wk = want and (p.key ~= "heating" or stacks >= k)
            if self:DrawArt(ak, p, wk, p.key == "heating" and k or stacks, sample, d, now) then any = true end
        end
    end
    if any or self.native then f:Show() end   -- (the game's aura frame lives in it)
    self:Animate()
end

-- Visual countdown (as Spell Activation Overlay draws it, but as a layer over
-- the art, which stays whole): the layer is cut toward its middle along its long
-- side, evenly from full length down to nothing when the time runs out.
local MIN_CUT = 0   -- (collapses fully: Furkan)
function Overlay.CutAt(started, expires, now)
    if not (started and expires) or expires <= started then return 1 end
    local t = math.max(0, math.min(1, (now - started) / (expires - started)))
    return 1 - (1 - MIN_CUT) * t   -- (evenly, so you can see it go)
end

-- Show `k` (0..1) of a piece's long side, centered; its texture cut to match.
local function Cut(t, k)
    if t.cut == k then return end
    t.cut = k
    local pc = PIECES[t.piece]
    local lo, hi = (1 - k) / 2, (1 + k) / 2
    if t.piece == "left" or t.piece == "right" then
        t:SetSize(pc[3], pc[4] * k * (t.long or 1))
        if pc[5] then t:SetTexCoord(1, 0, lo, hi) else t:SetTexCoord(0, 1, lo, hi) end
    elseif t.piece == "top" then
        t:SetSize(pc[3] * k, pc[4])
        t:SetTexCoord(lo, hi, 0, 1)
    else   -- topcw: the side art turned, its long side runs along the texture's height
        t:SetSize(pc[3] * k, pc[4])
        t:SetTexCoord(0, hi, 1, hi, 0, lo, 1, lo)
    end
end
Overlay.Cut = Cut

-- Cut an art's countdown layer for now; true while it still counts down.
local function Countdown(a, now)
    if a.sample and a.expires and a.expires <= now then
        a.started, a.expires = now, now + (a.expires - (a.started or now))   -- (samples start over)
    end
    local k = Overlay.CutAt(a.started, a.expires, now)
    if a.expires and a.expires <= now then
        k = MIN_CUT
        if not a.leaving then Overlay.dirty = true end   -- (time's up: the next scan takes it away)
    end
    -- (only real changes: a hundredth of the length)
    k = math.floor(k * 100 + 0.5) / 100
    local on = a.expires ~= nil
    if k ~= a.cut or on ~= a.cdOn then
        a.cut, a.cdOn = k, on
        for _, t in pairs(a.tex) do
            local show = on and t:IsShown() and k > 0
            if show then Cut(t.cd, k) t.cd:Show() else t.cd:Hide() end
        end
    end
    return on and a.expires > now
end
Overlay.Countdown = Countdown

-- Every frame while something shows: the art fades in, counts down (shrinks
-- toward its middle) and fades out. No breathing (Furkan).
function Overlay:Animate()
    local f = self.frame
    local d = db()
    if not (f and d) then return end
    local now = Now()
    local busy, any = false, false
    for _, a in pairs(f.art) do
        if a:IsShown() then
            if a.leaving and now - a.leaving >= .1 then
                a:Hide()
                a.leaving, a.pieces, a.expires, a.started = nil, nil, nil, nil
                for _, t in pairs(a.tex) do t:Hide() t.cd:Hide() end
                a.cut, a.cdOn = nil, nil
            else
                any = true
                local age = now - (a.since or now)
                local s = a.size or 1
                if a.scaled ~= s then a.scaled = s a:SetScale(s) end
                local alpha = math.min(1, age / .2)
                if a.leaving then alpha = 1 - (now - a.leaving) / .1 end
                if age < .2 or a.leaving then busy = true end
                a:SetAlpha(math.max(0, alpha))   -- (same in and out of combat: Furkan)
                if Countdown(a, now) and not a.leaving then busy = true end
            end
        end
    end
    if not any and not self.native then f:Hide() end
    self.animating = busy
end

-- ---------------------------------------------------------------------------
-- The game's own aura frame (WoW Forever)
-- ---------------------------------------------------------------------------
-- In combat Forever hides buffs from addons, so a proc like Fingers of Frost
-- leaves nothing to read. The game's aura frame (Blizzard_AuraContainer) still
-- sees the buff: an addon tells it which buff to watch and what to draw, and the
-- game shows it with the real stacks and time left, in and out of combat. This
-- is how Spell Activation Overlay draws these procs on Forever. Where it works,
-- the buff procs are drawn this way only (MageKit's own art stays for the
-- Frozen target art and the samples).

-- Where a piece of art sits: as Place does for MageKit's own art.
local function NativePoint(b, parent, name, outer, size)
    local o = (outer or 0) * SHORT * (size or 1)
    b:ClearAllPoints()
    if name == "left" then b:SetPoint("RIGHT", parent, "LEFT", -o, 0)
    elseif name == "right" then b:SetPoint("LEFT", parent, "RIGHT", o, 0)
    else b:SetPoint("BOTTOM", parent, "TOP", 0, o) end
end

-- Which procs the game draws: the buff procs.
function Overlay.NativeProc(p)
    return p.buff ~= nil and not p.target
end

-- The pieces a proc's game art has, and from how many stacks each shows
-- (Fingers of Frost: left from 1, right from 2; others any, 0).
-- Heating Up: one ring per stack (Furkan: the size alone doesn't tell 2 from 3),
-- ring k with its own look; a piece shows from `apps` stacks, so "from N stacks"
-- has a copy of ring k for each N (only the one for the setting is let show).
function Overlay.NativePieces(p)
    if p.key == "fingers" then return { { "left", 1 }, { "right", 2 } } end
    if p.key == "heating" then
        local out = {}
        for k = 1, 3 do
            for from = k, 3 do
                for _, name in ipairs(SIDES.sides) do
                    out[#out + 1] = { name, from, ring = k, tag = "r" .. k .. "f" .. from }
                end
            end
        end
        return out
    end
    local out = {}
    for _, name in ipairs(SIDES[p.sides] or SIDES.sides) do out[#out + 1] = { name, 0 } end
    return out
end

-- Set up one piece (the game calls this once, when it makes the frame; afterwards
-- the piece and everything in it are off limits: touching them is an error).
local function InitButton(b, p, name, apps, parent, timer, ring)
    b:EnableMouse(false)
    local bar = b.applicationBar
    local pc = PIECES[name]
    local size, outer, tint, level, long = Overlay.Look(p, ring)
    for _, t in ipairs({ bar.art, bar.cd }) do
        t:SetTexture(Overlay.ART[p.art])
        if pc[5] then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
        t:SetVertexColor(p.color[1] * tint, p.color[2] * tint, p.color[3] * tint)
        t:SetBlendMode("ADD")
    end
    bar.cd:SetAlpha(Overlay.CD_ALPHA)
    if not timer then bar.cd:Hide() end
    -- from how many stacks it shows
    if apps > 0 then
        bar:SetFillStyle(Enum.StatusBarFillStyle.StandardNoRangeFill)
        b:SetApplicationBar(bar, { minApplications = apps, maxApplications = apps })
    else
        b:SetApplicationBar(bar, { minApplications = 0, maxApplications = 1 })
    end
    -- the countdown: the mask follows the duration bar, which shrinks toward its
    -- middle along the long side as the time runs out; the art under it stays whole
    b:SetDurationCooldown(bar.cooldown)
    local dur = bar.durationBar
    if name == "top" then dur:SetOrientation("HORIZONTAL") end
    -- (a game texture, plain white: a new file of ours would only load after the
    -- game restarts, and a mask without its file hides the whole layer)
    bar.mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    bar.mask:SetAllPoints(dur:GetStatusBarTexture())
    bar.cd:AddMaskTexture(bar.mask)
    b:SetDurationBar(dur, { direction = Enum.StatusBarTimerDirection.RemainingTime })
    if b.fadeIn and b.AddAuraShownAnimation then b:AddAuraShownAnimation(b.fadeIn) end
    if b.GetIcon and b:GetIcon() then b:GetIcon():Hide() end
    b:SetFrameLevel((parent:GetFrameLevel() or 0) + level)
    b:SetSize(pc[3] * size, pc[4] * size * ((name == "left" or name == "right") and long or 1))
    NativePoint(b, parent, name, outer, size)
end

-- Make the game's aura frame and one slot per piece. Anything missing or
-- refused: nil, and MageKit draws every proc itself as before.
function Overlay:InitNative()
    if self.native ~= nil then return self.native or nil end
    self.native = false
    if not (C_Secrets and C_Secrets.GetSpellAuraSecrecy) then return nil end
    local load = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
    if load then
        local ok, loaded, why = pcall(load, "Blizzard_AuraContainer")
        if not ok or (not loaded and why ~= "ALREADY_LOADED") then return nil end
    end
    if not (AuraContainerSortMethod and AuraContainerSortDirection and Enum and Enum.StatusBarTimerDirection) then
        return nil
    end
    local f = self.frame
    local n = { slots = {}, on = {} }
    local ok = pcall(function()
        local c = CreateFrame("AuraContainer", "MageKitOverlayAuras", f, "CustomAuraContainerTemplate")
        c:SetAllPoints()
        c:SetUnit("player")
        c:SetEnabled(true)
        n.container = c
        for _, p in ipairs(Overlay.PROCS) do
            if Overlay.NativeProc(p) then
                local keys = {}
                for _, piece in ipairs(Overlay.NativePieces(p)) do
                    local name, apps, ring = piece[1], piece[2], piece.ring
                    -- two copies, with and without the countdown: which one may show
                    -- is all that can change later
                    for _, timer in ipairs({ true, false }) do
                        local key = "magekit_" .. p.key .. "_" .. (piece.tag and piece.tag .. "_" or "")
                            .. name .. (timer and "" or "_plain")
                        c:AddAuraSlot(key, "HELPFUL", {
                            templateNames = { "MageKitAuraButtonTemplate" },
                            -- (the game calls this in its own safe call, which swallows
                            -- errors: a piece that fails marks the whole thing as not working)
                            initializeFrame = function(b)
                                if not pcall(InitButton, b, p, name, apps, c, timer, ring) then n.failed = true end
                            end,
                            sortMethod = AuraContainerSortMethod.ExpirationOnly,
                            sortDirection = AuraContainerSortDirection.Reverse,
                            candidateFilters = { includeSpellIDs = { [p.buff] = true } },
                        })
                        keys[#keys + 1] = { key = key, timer = timer, ring = ring, from = apps }
                        n.on[key] = true
                    end
                end
                n.slots[p.key] = keys
            end
        end
    end)
    if not ok or n.failed then
        if n.container then pcall(n.container.SetEnabled, n.container, false) pcall(n.container.Hide, n.container) end
        return nil
    end
    self.native = n
    return n
end

-- Is this proc drawn by the game's aura frame?
function Overlay:Native(p)
    local n = self.native
    return (n and n.slots[p.key]) and true or false
end

-- Settings say whether the game's art for a proc may show (it shows only while
-- the buff is up; this only lets it). timer: the copy with the countdown, or without.
function Overlay:NativeAllow(p, on, timer)
    local n = self.native
    local keys = n and n.slots[p.key]
    if not keys then return end
    -- (Heating Up: ring k's copy for "from N stacks" is the one showing from
    -- max(k, N) stacks, so the rings you see always count your stacks)
    local from = p.key == "heating" and ((db() and db().heatingFrom) or 1) or nil
    for _, slot in ipairs(keys) do
        local key, want = slot.key, on and slot.timer == timer
        if want and slot.ring then want = slot.from == math.max(slot.ring, from) end
        if n.on[key] ~= want then
            n.on[key] = want
            pcall(n.container.SetAuraSlotEnabled, n.container, key, want)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Test, preview, report
-- ---------------------------------------------------------------------------

-- Test: every proc at once for a few seconds (again to stop).
Overlay.TEST_TIME, Overlay.TEST_STEP = 12, 2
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
    Util.Print(("Game aura frame: %s."):format(Overlay.native and "yes, it draws the buff procs (also in combat)"
        or "no, MageKit reads and guesses the procs itself"))
    local cv = GetCVar and GetCVar("displaySpellActivationOverlays")
    local nf = _G.SpellActivationOverlayFrame
    Util.Print(("Game overlay frame: %s."):format(nf and (type(nf.overlaysInUse) == "table" and "yes" or "yes, no overlay list") or "none"))
    Util.Print(("Game spell alerts: %s. Missiles cost %s, Pyroblast %s s, Fireball %s s."):format(
        tostring(cv), tostring(Overlay.Cost(ARCANE_MISSILES)), tostring(Overlay.CastTime(PYROBLAST)),
        tostring(Overlay.CastTime(FIREBALL))))
end
