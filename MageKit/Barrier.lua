-- MageKit Barrier: a curved bar beside your character while Ice Barrier, Mana Shield,
-- Fire Ward or Frost Ward is up. The thin outer line is the time left; the
-- segments are how much damage the barrier can still take.
-- Classic has no "absorb left" for addons, and Forever adds more limits (no
-- combat log, buffs hidden in combat, secret numbers). So the bar uses:
--   out of combat: the amount on the buff itself (exact);
--   in combat: the game's total absorb, a secret the bars can still draw;
--   Mana Shield (not in that total, no number on its buff): its full absorb
--   minus a learned "damage per soaked hit" for each hit UNIT_COMBAT flags
--   as absorbed, relearned after each fight from the damage meter.
-- A break in combat is seen when the game's buff bar loses a button next to a hit.
local _, ns = ...
local Util = ns.Util
local Readable = Util.Readable

local Barrier = {}
ns.Barrier = Barrier

Barrier.DEFAULTS = {
    enabled = true,
    showNumber = true,    -- absorb left under the bar, with the spell icon
    side = "right",       -- "right": curves like ) right of you; "left": curves like ( left of you
    scale = 1,
    point = { "CENTER", "UIParent", "CENTER", 130, -40 },  -- (for the right side)
    colors = {
        default = { .62, .90, .66 },  -- Ice Barrier, Mana Shield
        fire = { 1, .55, .25 },       -- Fire Ward
        frost = { .45, .75, 1 },      -- Frost Ward
    },
}

-- Each barrier: its ranks { spell id, absorb }, how long it lasts, the school it
-- stops (nil = all damage) and its spell power share.
Barrier.SPELLS = {
    { key = "ice", color = "default", duration = 60, coef = 0.1, sp = 5,
      ranks = { { 11426, 438 }, { 13031, 549 }, { 13032, 678 }, { 13033, 818 } } },
    -- Mana Shield isn't in the game's absorb total on Forever (it showed 0):
    -- it counts down only from the hits it soaks.
    { key = "mana", color = "default", duration = 60, noTotal = true,
      ranks = { { 1463, 120 }, { 8494, 210 }, { 8495, 300 }, { 10191, 390 }, { 10192, 480 }, { 10193, 570 } } },
    { key = "fire", color = "fire", duration = 30, school = 4,
      ranks = { { 543, 165 }, { 8457, 290 }, { 8458, 470 }, { 10223, 675 }, { 10225, 875 } } },
    { key = "frost", color = "frost", duration = 30, school = 16,
      ranks = { { 6143, 165 }, { 8461, 290 }, { 8462, 470 }, { 10177, 675 }, { 28609, 875 } } },
}
local BY_ID, BY_KEY = {}, {}
for _, s in ipairs(Barrier.SPELLS) do
    BY_KEY[s.key] = s
    for _, r in ipairs(s.ranks) do BY_ID[r[1]] = { spell = s, absorb = r[2] } end
end
Barrier.BY_ID = BY_ID

local function db() return ns.db and ns.db.barrier end

-- shields[key] = { key, id, start, expires, max, absorbed }: barriers up now.
local shields = {}
Barrier.shields = shields

local function Now() return GetTime() end

-- Most a rank can take, with your spell power where the spell gets it.
function Barrier.MaxAbsorb(id)
    local r = BY_ID[id]
    if not r then return 0 end
    local amount = r.absorb
    if r.spell.coef and GetSpellBonusDamage then
        local ok, sp = pcall(GetSpellBonusDamage, r.spell.sp)
        if ok and Readable(sp) and type(sp) == "number" and sp > 0 then
            amount = amount + math.floor(sp * r.spell.coef)
        end
    end
    return amount
end

local function Start(id, expires)
    local r = BY_ID[id]
    local now = Now()
    expires = expires or (now + r.spell.duration)
    shields[r.spell.key] = {
        key = r.spell.key, id = id, start = expires - r.spell.duration, expires = expires,
        max = Barrier.MaxAbsorb(id), absorbed = 0, made = now,
    }
end

-- You cast a barrier: start its bar.
function Barrier:OnCast(spellId)
    self.castAt = Now()  -- a cast can use up a buff (see CheckBreak)
    if not Readable(spellId) or not BY_ID[spellId] then return end
    Barrier.ClearPoints()
    Start(spellId)
    -- (for the damage meter check after the fight: what Mana Shield could take)
    if BY_ID[spellId].spell.key == "mana" and InCombatLockdown() then
        self.fight.capacity = (self.fight.capacity or 0) + shields.mana.max
    end
    self:Update()
end

-- What your buffs say: start bars for barriers already up (login, reload) and
-- drop the ones that are gone. Forever hides buffs in combat: then the bars
-- run on their own timers.
function Barrier:ScanAuras()
    local found, expiries = {}, {}
    local complete = Util.ForEachBuff("player", function(_, spellId, expires)
        if expires and expires > 0 then expiries[#expiries + 1] = expires end
        local r = spellId and BY_ID[spellId]
        if not r then return end
        local key = r.spell.key
        found[key] = true
        local s = shields[key]
        if not s or s.id ~= spellId then
            Start(spellId, expires)
        elseif expires and math.abs(expires - s.expires) > 1 then
            -- cast again: a fresh barrier
            Start(spellId, expires)
        end
    end)
    if complete then
        self.buffExpiries = expiries  -- (for CheckBreak: a buff running out is not a break)
        for key, s in pairs(shields) do
            -- (a barrier cast this moment may not be on you yet)
            if not found[key] and Now() - s.made > 1 then
                -- gone before its time: it broke
                Barrier:Remove(key, s.expires - Now() > 1 and "break" or "fade")
            end
        end
    end
end

-- A soaked hit with a readable amount.
local function Soak(key, amount)
    local s = shields[key]
    if not s or type(amount) ~= "number" or amount <= 0 then return end
    s.exact = true  -- a readable amount: reaching the full absorb means it broke
    s.absorbed = math.min(s.max, s.absorbed + amount)
end

local function HasSchool(mask, school)
    if not mask or not school then return false end
    if bit and bit.band then return bit.band(mask, school) ~= 0 end
    return mask == school
end

-- Old clients give only "absorbed N" on the hit: the ward of that school takes
-- it first, then the newest Ice Barrier or Mana Shield.
local function SoakBySchool(school, amount)
    for _, key in ipairs({ "fire", "frost" }) do
        if shields[key] and HasSchool(school, BY_KEY[key].school) then return Soak(key, amount) end
    end
    local best
    for _, key in ipairs({ "ice", "mana" }) do
        local s = shields[key]
        if s and (not best or s.start > best.start) then best = s end
    end
    if best then Soak(best.key, amount) end
end

-- How much the barrier `s` can still take: a number (maybe one Forever keeps
-- secret, which the bars can still show) and where it came from.
function Barrier.Left(s)
    -- 1. Out of combat the buff itself says what is left (its first reading is
    --    the real full size, talents and spell power included).
    local pts = Barrier.AuraPoints(s.id)
    if pts and pts > 0 then
        -- the real full size: read right after the cast (a later first
        -- reading, e.g. after a cast in combat, is what is left, not the size)
        if not s.sized and (Now() - s.made < 1.5 or pts > s.max) then s.max, s.sized = pts, true end
        if pts > s.max then s.max = pts end
        return math.min(pts, s.max), "buff"
    end
    -- 2. In combat Forever hides buffs, but gives the game's total absorb as a
    --    secret number: the segment bars and the text can still show it.
    if UnitGetTotalAbsorbs and not BY_KEY[s.key].noTotal then
        local ok, v = pcall(UnitGetTotalAbsorbs, "player")
        if ok and v ~= nil then
            -- (secret: only trusted in combat, where buffs are hidden; out of
            -- combat Forever may hand a secret 0 for Classic barriers)
            if not Readable(v) then
                if InCombatLockdown() then return v, "game" end
                v = nil
            end
            if v ~= nil and type(v) == "number" and (v > 0 or s.gameSeen) then
                s.gameSeen = true
                return math.min(v, s.max), "game"
            end
        end
    end
    -- 3. Its full absorb minus the hits UNIT_COMBAT saw it soak (exact, or learned per hit).
    return math.max(0, s.max - s.absorbed), "hits"
end

-- The amount on your barrier buff (the game's tooltip number), if this client
-- gives it: the biggest readable number in its points (some spells keep a 0
-- or a dummy value in the first one).
local function Biggest(a)
    if not Readable(a) or type(a) ~= "table" then return nil end
    local p = a.points
    if not Readable(p) or type(p) ~= "table" then return nil end
    local best
    for i = 1, 4 do
        local v = p[i]
        if Readable(v) and type(v) == "number" and v > 0 and (not best or v > best) then best = v end
    end
    return best
end

-- Read once per buff change (UNIT_AURA / UNIT_ABSORB_AMOUNT_CHANGED clear it).
local pointsCache = {}
function Barrier.ClearPoints() wipe(pointsCache) end

local function ReadPoints(id)
    if not C_UnitAuras then return nil end
    -- Forever hides your buffs in combat: nothing to read there
    if InCombatLockdown() and type(issecretvalue) == "function" then return nil end
    if C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        return ok and Biggest(a) or nil
    end
    -- older clients: look through your buffs for it
    if C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a or not Readable(a) then break end
            if Readable(a.spellId) and a.spellId == id then return Biggest(a) end
        end
    end
    return nil
end

function Barrier.AuraPoints(id)
    local v = pointsCache[id]
    if v == nil then
        v = ReadPoints(id) or false
        pointsCache[id] = v
    end
    return v or nil
end

-- What the buff holds, for /magekit barrier.
function Barrier.AuraDump(id)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return "no aura API" end
    local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if not ok then return "error" end
    if a == nil then return "not found" end
    if not Readable(a) then return "secret" end
    local p = a.points
    if p == nil then return "no points" end
    if not Readable(p) then return "points secret" end
    local out = {}
    for i = 1, 4 do
        local v = p[i]
        if v == nil then break end
        out[#out + 1] = Readable(v) and tostring(v) or "secret"
    end
    return "points {" .. table.concat(out, ", ") .. "}"
end

-- UNIT_COMBAT on you: the same event the game uses for the numbers on your
-- portrait. "ABSORB" = a hit your barrier soaked.
local function Show(v) if v == nil then return "nil" end return Readable(v) and tostring(v) or "secret" end

-- Forever keeps the amount of a hit secret, but flags hits a shield soaked
-- ("ABSORB"). Mana Shield is not in the game's absorb total and its buff has
-- no number, so each soaked hit takes a learned "damage per hit" off it
-- (24 at first); after each fight the damage meter tells the real amount
-- Mana Shield soaked and that value is learned again.
Barrier.PER_HIT = 24
Barrier.fight = { hits = 0 }

-- The enemy a hit is put on: your hostile target, as "Name (level)".
function Barrier.EnemyKey()
    local ok, hostile = pcall(UnitCanAttack, "player", "target")
    if not ok or not Readable(hostile) or not hostile then return nil end
    local okN, name = pcall(UnitName, "target")
    local okL, level = pcall(UnitLevel, "target")
    if not (okN and okL and Readable(name) and Readable(level)) then return nil end
    if type(name) ~= "string" or name == "" or type(level) ~= "number" then return nil end
    return name .. " (" .. level .. ")"
end

local function LevelOf(key) return key and tonumber(key:match("%((%-?%d+)%)$")) end

-- Damage per soaked hit: learned for this enemy; else the average of enemies
-- within 2 levels of it; else over all fights; else 24.
function Barrier.PerHit(key)
    local d = db()
    local by = d and d.hitBy
    if key and by and type(by[key]) == "number" and by[key] > 0 then return by[key] end
    local level = LevelOf(key)
    if level and by then
        local sum, n = 0, 0
        for k, v in pairs(by) do
            local l = LevelOf(k)
            if l and math.abs(l - level) <= 2 and type(v) == "number" and v > 0 then sum, n = sum + v, n + 1 end
        end
        if n > 0 then return sum / n end
    end
    local v = d and d.perHit
    if type(v) == "number" and v > 0 then return v end
    return Barrier.PER_HIT
end

-- Learn a damage-per-hit sample: overall, and for the enemy when every hit came from one.
function Barrier.Learn(sample, keys)
    local d = db()
    if not d or not sample or sample <= 0 then return end
    local function mix(old) return (type(old) == "number" and old > 0) and (old * 0.5 + sample * 0.5) or sample end
    d.perHit = mix(d.perHit)
    local only, n = nil, 0
    for k in pairs(keys or {}) do only, n = k, n + 1 end
    if n == 1 and only ~= "?" then
        d.hitBy = d.hitBy or {}
        if not d.hitBy[only] then
            -- keep it small (saved, and looked through on each soaked hit)
            local count = 0
            for _ in pairs(d.hitBy) do count = count + 1 end
            if count >= 200 then d.hitBy[next(d.hitBy)] = nil end
        end
        d.hitBy[only] = mix(d.hitBy[only])
    end
end

function Barrier:OnUnitCombat(action, amount, school, flag)
    if self.debug then
        Util.Print(("hit: %s %s amount %s school %s"):format(Show(action), Show(flag), Show(amount), Show(school)))
    end
    if not Readable(action) then return end
    self.combatReadable = true
    local soaked = action == "ABSORB" or (Readable(flag) and flag == "ABSORB")
    if soaked then self.soakAt = Now() elseif action == "WOUND" then self.woundAt = Now() end
    if soaked then self:Unbreak() elseif action == "WOUND" then self:Wounded() end
    if not soaked or not next(shields) then return end
    if not Readable(school) or type(school) ~= "number" then school = nil end
    self.sawCombatAbsorb = true
    if Readable(amount) and type(amount) == "number" and amount > 0 then
        return SoakBySchool(school or 1, amount)
    end
    -- secret amount: only Mana Shield needs it (the others use the game's total)
    local mana = shields.mana
    if not mana then return end
    for key in pairs(shields) do
        if key ~= "mana" and (not school or not BY_KEY[key].school or HasSchool(school, BY_KEY[key].school)) then
            self.fight.unsure = true  -- another shield may have taken it
            return
        end
    end
    mana.lastSoak = Now()
    local key = Barrier.EnemyKey()
    -- an estimate never empties it fully: only a real break removes it
    mana.absorbed = math.min(mana.max - 1, mana.absorbed + Barrier.PerHit(key))
    key = key or "?"
    self.fight.hits = self.fight.hits + 1
    self.fight.keys = self.fight.keys or {}
    self.fight.keys[key] = true
end

-- Mana Shield takes every school, so while it is up (and no Ice Barrier in
-- front of it) a hit that isn't fully soaked means it is gone: the hit that
-- breaks it comes only partly soaked (no ABSORB flag). If that was wrong, the
-- next soaked hit brings it back (Unbreak).
function Barrier:Wounded()
    local mana = shields.mana
    if not mana or shields.ice or not InCombatLockdown() then return end
    if self.debug then Util.Print("mana: a hit not soaked, broke") end
    self:Broke("mana")
end

-- A barrier removed in combat on a guess (no buff to check): remember it, and
-- bring it back if a soaked hit shows it was still up.
function Barrier:Broke(key)
    local s = shields[key]
    if not s then return end
    self.guessed = s
    self:Remove(key, "break")
    self:Update()
end

function Barrier:Unbreak()
    local s = self.guessed
    if not s then return end
    if s.expires <= Now() or shields[s.key] or next(shields) then self.guessed = nil return end
    if self.debug then Util.Print(s.key .. ": soaked a hit, still up") end
    self.guessed = nil
    shields[s.key] = s
    self:Update()
end

-- What the damage meter says Mana Shield soaked this session (readable after combat).
function Barrier.MeterManaShield()
    local dm, E = C_DamageMeter, Enum
    if not (dm and dm.GetCombatSessionSourceFromType and E and E.DamageMeterSessionType and E.DamageMeterType) then return nil end
    local ok, src = pcall(dm.GetCombatSessionSourceFromType, E.DamageMeterSessionType.Current,
        E.DamageMeterType.Absorbs, Barrier.guid)
    if not ok or not Readable(src) or type(src) ~= "table" then return nil end
    local spells = src.combatSpells
    if not Readable(spells) or type(spells) ~= "table" then return nil end
    local total = 0
    for _, sp in ipairs(spells) do
        local id, amount = sp.spellID, sp.totalAmount
        if Readable(id) and BY_ID[id] and BY_ID[id].spell.key == "mana" then
            if not Readable(amount) or type(amount) ~= "number" then return nil end
            total = total + amount
        end
    end
    return total
end

function Barrier:FightStart()
    local mana = shields.mana
    self.fight = { hits = 0, keys = {}, base = Barrier.MeterManaShield(), manaBefore = mana and mana.absorbed,
        manaId = mana and mana.made, capacity = mana and (mana.max - mana.absorbed) or 0 }
    self.buttons, self.lostAt, self.guessed = Barrier.BuffButtons(), nil, nil
    Barrier.ClearPoints()  -- a value read before the fight would freeze
end

function Barrier:FightEnd()
    local fight = self.fight
    local total = Barrier.MeterManaShield()
    if not total or fight.unsure then return end
    -- The meter's session may span several fights (then take off what was
    -- before) or start fresh (then it is this fight alone).
    local soaked = total
    if fight.base and total >= fight.base then soaked = total - fight.base end
    if fight.capacity and fight.capacity > 0 and soaked > fight.capacity + 1 then
        if total <= fight.capacity + 1 then soaked = total else return end  -- more than it could hold: something else
    end
    if soaked <= 0 or fight.hits <= 0 then return end
    Barrier.Learn(soaked / fight.hits, fight.keys)
    local mana = shields.mana
    if mana and fight.manaId == mana.made then
        mana.absorbed = math.min(mana.max, (fight.manaBefore or 0) + soaked)
    end
    self:Update()
end

-- In combat a broken barrier can't be seen in your buffs. But the game's own
-- buff bar loses a button right then: when that happens next to a hit (or an
-- absorb change), with no cast and no timer running out, the barrier broke.
function Barrier.BuffButtons()
    local frames = BuffFrame and BuffFrame.auraFrames
    if type(frames) ~= "table" or not Readable(frames) then return nil end
    local n = 0
    for _, b in ipairs(frames) do
        local ok, shown = pcall(b.IsShown, b)
        if not ok or not Readable(shown) then return nil end
        if shown then n = n + 1 end
    end
    return n
end

local function Near(t, now, within) return t and math.abs(now - t) <= (within or 0.4) end

-- Counted when your buffs change (UNIT_AURA still fires in combat).
function Barrier:CountButtons()
    local c = Barrier.BuffButtons()
    if c and self.buttons and c < self.buttons then self.lostAt = Now() end
    self.buttons = c
end

function Barrier:CheckBreak()
    local now = Now()
    local t = self.lostAt
    if not t or now - t < 0.3 then return end   -- wait: the hit may come right after
    self.lostAt = nil
    if not InCombatLockdown() or not next(shields) then return end
    -- something else went: your own cast used up a buff (unless a hit landed
    -- right then too), or a buff ran out
    local hit = Near(self.soakAt, t, 1) or Near(self.woundAt, t, 1)
    if Near(self.castAt, t, 0.5) and not (Near(self.soakAt, t, 0.5) or Near(self.woundAt, t, 0.5)) then return end
    for _, e in ipairs(self.buffExpiries or {}) do if Near(e, t, 1.5) then return end end
    if not hit and not Near(self.absorbAt, t, 1) then return end
    local pick, n = nil, 0
    for key, sh in pairs(shields) do
        if sh.made < t and not Near(sh.expires, t, 1.5) then
            local fits
            if key == "mana" then
                -- the hit that breaks it comes partly absorbed (no ABSORB flag)
                fits = Near(sh.lastSoak, t, 1) or Near(self.woundAt, t, 1)
            else
                fits = Near(self.absorbAt, t, 1) or hit
            end
            if fits then pick, n = sh, n + 1 end
        end
    end
    if n ~= 1 then
        if self.debug then Util.Print("buff gone: " .. n .. " barriers fit, none removed") end
        return
    end
    -- No damage meter on this client: learn from the break instead (a shield
    -- that was full when the fight began, size / hits; the last hit only
    -- partly went into it, hence the half).
    local f = self.fight
    if pick.key == "mana" and not f.base and not Barrier.MeterManaShield() and f.hits > 0 and not f.unsure
        and f.manaId == pick.made and (f.manaBefore or 0) == 0 then
        Barrier.Learn(pick.max / (f.hits + 0.5), f.keys)
    end
    if self.debug then Util.Print(pick.key .. " broke") end
    self:Broke(pick.key)
end

-- The barrier the bar shows: the newest one up.
function Barrier.Current()
    local best
    for _, s in pairs(shields) do
        if not best or s.start > best.start then best = s end
    end
    return best
end

function Barrier.ColorOf(key)
    local d = db()
    local spell = BY_KEY[key]
    local which = spell and spell.color or "default"
    local c = d and d.colors and d.colors[which] or Barrier.DEFAULTS.colors[which]
    return c
end

-- ---------------------------------------------------------------------------
-- The bar: one box per PER absorb (up to MAXSEG) along an arc, always
-- filling the whole height; a thin time line on the outside.
-- ---------------------------------------------------------------------------

local WHITE = "Interface\\Buttons\\WHITE8x8"
Barrier.H, Barrier.PER, Barrier.MAXSEG, Barrier.PIECES = 150, 100, 30, 60
local H, PER, MAXSEG, PIECES = Barrier.H, Barrier.PER, Barrier.MAXSEG, Barrier.PIECES

-- How many boxes a barrier of `max` gets, and how much one box holds.
function Barrier.Boxes(max)
    local n = math.max(1, math.ceil((max or 0) / PER - 0.001))
    if n > MAXSEG then return MAXSEG, max / MAXSEG end
    return n, PER
end
-- The curve is part of a circle (an arc of 2 x ARC), drawn from thin slices.
local ARC, SEG_W, GAP, LINE_GAP, LINE_W, SLICE = math.rad(50), 11, 3, 4, 2.5, 2.5
local R = H / (2 * math.sin(ARC))                 -- radius that makes it H tall
local CX = R * (1 + math.cos(ARC)) / 2            -- circle centre: arc middle at x = 0
local BULGE = R * (1 - math.cos(ARC))
local W = SEG_W + BULGE + 2 * (LINE_GAP + LINE_W) + 8
Barrier.R = R

-- Point on the arc at height t (0 bottom .. 1 top), `out` pixels outside the
-- bar's middle line. Side "left" bows out to the left, like (.
function Barrier.CurvePoint(t, side, out)
    local th = (2 * t - 1) * ARC
    local r = R + (out or 0)
    local x, y = CX - r * math.cos(th), r * math.sin(th)
    if side == "right" then x = -x end
    return x, y
end
function Barrier.CurveX(t, side) return (Barrier.CurvePoint(t, side)) end

local function Mix(c, t) return c[1] + (1 - c[1]) * t, c[2] + (1 - c[2]) * t, c[3] + (1 - c[3]) * t end

function Barrier:Create()
    if self.frame then return end
    local f = CreateFrame("Frame", "MageKitBarrier", UIParent)
    f:SetSize(W, H + 22)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(fr) if Barrier.unlocked or IsShiftKeyDown() then fr:StartMoving() end end)
    f:SetScript("OnDragStop", function(fr)
        fr:StopMovingOrSizing()
        local d = db()
        if d then d.point = Barrier.PointOf(fr) end
        Barrier:Apply()
        if ns.Options then ns.Options:Refresh() end
    end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and Barrier.unlocked then Barrier:SetUnlocked(false) end
    end)
    f.segs, f.pieces = {}, {}
    for i = 1, MAXSEG do f.segs[i] = Barrier.NewBox(f) end
    for j = 1, PIECES do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetTexture(WHITE)
        t:SetSize(LINE_W, H / PIECES + 0.8)
        f.pieces[j] = t
    end
    -- icon and number in one row under the bar's bottom end
    f.info = CreateFrame("Frame", nil, f)
    f.info:SetSize(16 + 3 + 30, 16)
    f.icon = f.info:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(16, 16)
    f.icon:SetPoint("LEFT", f.info, "LEFT", 0, 0)
    if ns.Glass then ns.Glass.RoundIcon(f.info, f.icon) end
    f.number = f.info:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.number:SetPoint("LEFT", f.icon, "RIGHT", 3, 0)
    f.moveHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.moveHint:SetPoint("TOP", f, "BOTTOM", 0, -4)
    f.moveHint:SetText("Drag to move. Right-click when done.")
    f.moveHint:Hide()
    f:Hide()
    self.frame = f

    local ev = CreateFrame("Frame")
    if ev.RegisterUnitEvent then
        pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
        pcall(ev.RegisterUnitEvent, ev, "UNIT_COMBAT", "player")
    else
        pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
        pcall(ev.RegisterEvent, ev, "UNIT_AURA")
        pcall(ev.RegisterEvent, ev, "UNIT_COMBAT")
    end
    -- (Never the combat log: on Forever even asking for it pops
    -- "MageKit has been blocked from an action".)
    pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
    pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_DISABLED")
    pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
    if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_ABSORB_AMOUNT_CHANGED", "player") end
    ev:SetScript("OnEvent", function(_, event, unit, a2, a3, a4, a5)
        local spellId = a3
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if unit == "player" then Barrier:OnCast(spellId) end
        elseif event == "PLAYER_REGEN_DISABLED" then
            Barrier:FightStart()
        elseif event == "PLAYER_REGEN_ENABLED" then
            Barrier.ClearPoints()
            -- let the meter finish the fight
            C_Timer.After(0.5, function() Barrier:FightEnd() end)
            Barrier:ScanAuras()
            Barrier:Update()
        elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            Barrier.ClearPoints()
            if InCombatLockdown() then Barrier.absorbAt = Now() end
            Barrier:ScanAuras()
            Barrier:Update()
        elseif event == "UNIT_COMBAT" then
            if unit == "player" then Barrier:OnUnitCombat(a2, a4, a5, a3) end
        elseif event == "UNIT_AURA" then
            if unit == "player" then
                Barrier.ClearPoints()
                if InCombatLockdown() then Barrier:CountButtons() end
                Barrier:ScanAuras()
                Barrier:Update()
            end
        else
            Barrier.guid = UnitGUID and UnitGUID("player")
            Barrier:ScanAuras()
            Barrier:Update()
        end
    end)
    self.guid = UnitGUID and UnitGUID("player")
    local wait = 0
    ev:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = 0.05
        local d = db()
        if next(shields) and d and d.enabled and InCombatLockdown() then
            -- (the game's buff bar may redraw after UNIT_AURA reached us: count
            -- every tick, also while the bar animates)
            Barrier:CountButtons()
            if Barrier.lostAt then Barrier:CheckBreak() end
        end
        if Barrier.preview or Barrier.unlocked or Barrier.ending or Barrier.busy then return Barrier:Update() end
        if not next(shields) then return end
        if not (d and d.enabled) then return end  -- off: nothing to draw
        Barrier:Update()
    end)
    self.events = ev
    self:Apply()
end

-- Where the bar sits, as an offset from the middle of the screen.
function Barrier.PointOf(f)
    local def = Barrier.DEFAULTS.point
    local fs = f:GetEffectiveScale() or 1
    local us = UIParent:GetEffectiveScale() or 1
    local ux, uy = UIParent:GetCenter()
    local x, y = f:GetCenter()
    if not (x and y and ux and uy) then return { def[1], def[2], def[3], def[4], def[5] } end
    ux, uy = ux * us / fs, uy * us / fs
    return { "CENTER", "UIParent", "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5) }
end

-- Where the bar starts: left of your character, or right of it on the right side.
function Barrier.DefaultPoint(side)
    local p = Barrier.DEFAULTS.point
    local x = side == "left" and -p[4] or p[4]
    return { p[1], p[2], p[3], x, p[5] }
end

-- Bar on the other side: it moves across to the other side of your character
-- too (its spot mirrored round the middle of the screen).
function Barrier.SetSide(side)
    local d = db()
    if not d then return end
    side = side == "left" and "left" or "right"
    if (d.side == "left" and "left" or "right") == side then return end
    d.side = side
    local p = d.point or Barrier.DEFAULTS.point
    if p[1] == "CENTER" and p[3] == "CENTER" then
        d.point = { p[1], p[2], p[3], -(p[4] or 0), p[5] }
    end
end

-- Settings changed: position, size, side.
function Barrier:Apply()
    local d, f = db(), self.frame
    if not f or not d then return end
    f:SetScale(d.scale or 1)
    f.pKey, f.pMax, f.pOn, f.pId, f.pNum = nil, nil, nil, nil, nil  -- repaint everything (colors may have changed)
    f:ClearAllPoints()
    local p = d.point or Barrier.DEFAULTS.point
    f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    f:EnableMouse((self.preview or self.unlocked) and true or false)
    local side = d.side == "left" and "left" or "right"
    local outer = side == "right" and 1 or -1
    self.outer = outer
    self.side = side
    self:Layout(f.nSegs or 10)
    for j, piece in ipairs(f.pieces) do
        local t = (j - 0.5) / PIECES
        piece:ClearAllPoints()
        local x, y = Barrier.CurvePoint(t, side, SEG_W / 2 + LINE_GAP + LINE_W / 2)
        piece:SetPoint("CENTER", f, "CENTER", x, y + 11)
    end
    -- under the bottom end of the arc, centred on it
    local bx, by = Barrier.CurvePoint(0, side)
    f.info:ClearAllPoints()
    f.info:SetPoint("TOP", f, "CENTER", bx, by + 11 - 14)
    self:Update()
end

-- A box: a frame of thin slices along the arc. It acts like one status bar
-- (SetMinMaxValues / SetValue / SetStatusBarColor reach every slice), so a
-- secret absorb still fills it, slice by slice from the bottom.
local Box = {}
function Box:SetMinMaxValues(lo, hi)
    local k = self.k or 0
    for j = 1, k do
        self.slices[j]:SetMinMaxValues(lo + (hi - lo) * (j - 1) / k, lo + (hi - lo) * j / k)
    end
end
function Box:SetValue(v) for j = 1, self.k or 0 do self.slices[j]:SetValue(v) end end
function Box:SetStatusBarColor(r, g, b, a)
    for j = 1, self.k or 0 do self.slices[j]:SetStatusBarColor(r, g, b, a) end
end
local BoxFlash = {}
function BoxFlash:SetAlpha(a) for j = 1, self.box.k or 0 do self.box.slices[j].flash:SetAlpha(a) end end

function Barrier.NewBox(f)
    local b = CreateFrame("Frame", nil, f)
    b:SetSize(1, 1)
    for k, fn in pairs(Box) do b[k] = fn end
    b.slices = {}
    b.flash = setmetatable({ box = b }, { __index = BoxFlash })
    return b
end

local function Slice(b, j)
    local s = b.slices[j]
    if s then return s end
    s = CreateFrame("StatusBar", nil, b)
    s:SetStatusBarTexture(WHITE)
    s.bg = s:CreateTexture(nil, "BACKGROUND")
    s.bg:SetAllPoints()
    s.bg:SetTexture(WHITE)
    s.bg:SetVertexColor(0, 0, 0, .45)
    -- white flash when the box loses absorb, and when it shatters
    s.flash = s:CreateTexture(nil, "OVERLAY")
    s.flash:SetAllPoints()
    s.flash:SetTexture(WHITE)
    s.flash:SetBlendMode("ADD")
    s.flash:SetAlpha(0)
    b.slices[j] = s
    return s
end

-- Spreads `n` boxes over the whole height of the arc.
function Barrier:Layout(n)
    local f, side = self.frame, self.side or "right"
    f.nSegs = n
    local gap = H / n >= 10 and GAP or 1
    for i, b in ipairs(f.segs) do
        if i <= n then
            local t0, t1 = (i - 1) / n, i / n
            -- the gap is taken off the top of each box (not the very top)
            local g = (i < n) and gap / H or 0
            local x, y = Barrier.CurvePoint((t0 + t1) / 2, side)
            b.bx, b.by = x, y + 11
            b:ClearAllPoints()
            b:SetPoint("CENTER", f, "CENTER", b.bx, b.by)
            b:SetAlpha(1)
            local span = (t1 - g) - t0
            local k = math.max(1, math.floor(span * H / SLICE + 0.5))
            for j = 1, k do
                local s = Slice(b, j)
                local ta, tb = t0 + span * (j - 1) / k, t0 + span * j / k
                local xa, ya = Barrier.CurvePoint(ta, side)
                local xb, yb = Barrier.CurvePoint(tb, side)
                s:SetSize(SEG_W, (yb - ya) + 0.6)
                s:ClearAllPoints()
                s:SetPoint("CENTER", b, "CENTER", (xa + xb) / 2 - x, (ya + yb) / 2 - y)
                s:Show()
            end
            for j = k + 1, #b.slices do b.slices[j]:Hide() end
            b.k = k
            b:Show()
        else
            b:Hide()
        end
    end
end

-- While the Barrier options page is open, a sample shows so you can see it.
function Barrier:SetPreview(on)
    self.preview = on and true or false
    if self.preview and self.ending then self:StopEnding() end
    if self.frame then self.frame:EnableMouse(self.preview or self.unlocked) end
    self:Update()
end

function Barrier:SetUnlocked(on)
    self.unlocked = on and true or false
    if self.frame then
        self.frame:EnableMouse(self.preview or self.unlocked)
        self.frame.moveHint:SetShown(self.unlocked)
    end
    if not self.unlocked then Util.Print("Barrier position saved.") end
    self:Update()
end

Barrier.SAMPLE = { key = "ice", id = 13033, time = .7, left = .6 }

-- ---------------------------------------------------------------------------
-- Animations: absorb going down eases and flashes the segments it leaves;
-- a barrier that breaks flashes white and its segments fly apart; one that
-- runs out fades.
-- ---------------------------------------------------------------------------

local EASE, FLASH, BREAK = 12, 0.45, 0.7

function Barrier:Remove(key, how)
    local s = shields[key]
    if not s then return end
    shields[key] = nil
    -- (Barrier.instant: set by the tests to skip animations)
    if s == self.showing and self.frame and self.frame:IsShown() and not self.instant then
        self.ending = { how = how, t = Now(), key = s.key, id = s.id, max = s.max,
            left = self.shownLeft or s.max, timeFrac = self.shownTime or 0 }
    end
    if self.showing == s then self.showing = nil end
end

-- The number shown eases toward the real one (readable values only).
local function Ease(self, s, left, now)
    if not Readable(left) or self.instant then self.disp = nil return left end
    if self.dispFor ~= s or not self.disp then
        self.dispFor, self.disp = s, left
    else
        local dt = math.min(0.2, now - (self.dispAt or now))
        self.disp = self.disp + (left - self.disp) * math.min(1, dt * EASE)
        if math.abs(self.disp - left) < 0.5 then self.disp = left end
    end
    self.dispAt = now
    return self.disp
end

-- Flash each segment whose fill just went down.
local function Flash(self, f, left, max, now)
    local _, per = Barrier.Boxes(max)
    local busy = false
    for i, seg in ipairs(f.segs) do
        if i > (f.nSegs or 0) then break end
        if Readable(left) then
            local lo = (i - 1) * per
            local fill = math.max(0, math.min(1, (left - lo) / (math.min(max, lo + per) - lo)))
            if seg.fill and fill < seg.fill - 0.01 then seg.flashAt = now end
            seg.fill = fill
        else
            seg.fill = nil
        end
        local a = seg.flashAt and (1 - (now - seg.flashAt) / FLASH) or 0
        if a > 0 then busy = true else seg.flashAt, a = nil, 0 end
        if a > 0 or seg.flashA ~= 0 then
            seg.flash:SetAlpha(a * .75)
            seg.flashA = a
        end
    end
    return busy
end

-- Puts the segments back after a break animation.
function Barrier:StopEnding()
    local f = self.frame
    self.ending = nil
    if not f then return end
    for _, seg in ipairs(f.segs) do
        seg:ClearAllPoints()
        seg:SetPoint("CENTER", f, "CENTER", seg.bx or 0, seg.by or 0)
        seg:SetAlpha(1)
        seg.flash:SetAlpha(0)
        seg.fill, seg.flashAt, seg.flashA = nil, nil, 0
    end
    f.pKey = nil  -- paint the real color again (the break turned it red)
    f:SetAlpha(1)
end

-- The break animation (also when the time runs out); false once it is over.
function Barrier:PlayEnding(now)
    local e, f = self.ending, self.frame
    local dur = BREAK  -- (breaking and running out look the same)
    local p = (now - e.t) / dur
    if p >= 1 then
        self:StopEnding()
        return false
    end
    self:Paint(e.key, e.id, e.timeFrac, e.how == "break" and e.max or e.left, e.max)
    do
        -- the whole bar turns red and shakes side to side, calming down, then fades
        local n = f.nSegs or 0
        if not e.red then
            for i = 1, n do f.segs[i]:SetStatusBarColor(.95, .15, .12, 1) end
            e.red = true
        end
        local shake = math.sin(p * 38) * 6 * (1 - p)
        local a = p < .6 and 1 or (1 - (p - .6) / .4)
        for i = 1, n do
            local seg = f.segs[i]
            seg:ClearAllPoints()
            seg:SetPoint("CENTER", f, "CENTER", (seg.bx or 0) + shake, seg.by or 0)
            seg:SetAlpha(a)
            seg.flash:SetAlpha(math.max(0, 1 - p * 3) * .5)
        end
        f:SetAlpha(1)
    end
    f:Show()
    return true
end

-- Paints the bar: `key` picks the color, `timeFrac` 0-1, `left`/`max` the absorb.
-- Runs 20 times a second, so it only touches what changed (Apply clears the cache).
function Barrier:Paint(key, id, timeFrac, left, max)
    local f = self.frame
    local d = db() or Barrier.DEFAULTS
    local c = Barrier.ColorOf(key)
    if f.pKey ~= key or f.pMax ~= max then
        local n, per = Barrier.Boxes(max)
        if f.nSegs ~= n then self:Layout(n) end
        for i, seg in ipairs(f.segs) do
            if i > n then break end
            -- (the top box holds what is over the last full 100)
            seg:SetMinMaxValues((i - 1) * per, math.min(max, i * per))
            seg:SetStatusBarColor(c[1], c[2], c[3], .92)
        end
        local lr, lg, lb = Mix(c, .45)
        for _, piece in ipairs(f.pieces) do piece:SetVertexColor(lr, lg, lb, .9) end
        f.number:SetTextColor(c[1], c[2], c[3])
        f.pKey, f.pMax, f.pOn, f.pNum = key, max, nil, nil
    end
    for i = 1, f.nSegs do f.segs[i]:SetValue(left) end  -- secret or not, the bar draws it
    -- time line: piece j shows while (j - 0.5) / PIECES <= timeFrac
    local on = math.max(0, math.min(PIECES, math.floor(timeFrac * PIECES + 0.5)))
    if f.pOn ~= on then
        for j, piece in ipairs(f.pieces) do piece:SetShown(j <= on) end
        f.pOn = on
    end
    if f.pId ~= id then
        local _, icon = Util.SpellNameIcon(id)
        f.icon:SetTexture(icon)
        f.pId = id
    end
    local show = d.showNumber ~= false
    f.icon:SetShown(show)
    f.number:SetShown(show)
    if show then
        if Readable(left) then
            local n = math.floor(left + 0.5)
            if f.pNum ~= n then f.number:SetFormattedText("%d", n) f.pNum = n end
        else
            -- a secret number: the game can still draw it
            f.pNum = nil
            if not pcall(f.number.SetText, f.number, left) then f.number:SetText("") end
        end
    end
end

function Barrier:Update()
    local f, d = self.frame, db()
    if not f or not d then return end
    local now = Now()
    for key, s in pairs(shields) do
        if s.expires <= now then self:Remove(key, "fade") end
    end
    local s = Barrier.Current()
    if s and d.enabled then
        local left, source = Barrier.Left(s)
        self.source = source
        -- Used up by readable hits: gone. (An estimate only empties the bar;
        -- CheckBreak or the buff scan removes it.)
        if (source == "hits" and s.exact and s.absorbed >= s.max)
            or (source == "game" and Readable(left) and s.gameSeen and left <= 0) then
            self:Remove(s.key, "break")
            return self:Update()
        end
        if self.ending then self:StopEnding() end  -- a new barrier while the old one still breaks
        local timeFrac = (s.expires - now) / BY_ID[s.id].spell.duration
        local shown = Ease(self, s, left, now)
        self.showing, self.shownTime = s, timeFrac
        self.shownLeft = Readable(left) and left or nil
        self:Paint(s.key, s.id, timeFrac, shown, s.max)
        self.busy = Flash(self, f, left, s.max, now) or (self.disp ~= nil and self.disp ~= left)
        -- a secret total: the bar's alpha is the total itself, so it fades out at 0
        if not Readable(left) then
            if not pcall(f.SetAlpha, f, left) then f:SetAlpha(1) end
        else
            f:SetAlpha(1)
        end
        f:Show()
    elseif self.preview or self.unlocked then
        local smp = Barrier.SAMPLE
        local max = Barrier.MaxAbsorb(smp.id)
        f:SetAlpha(1)
        self:Paint(smp.key, smp.id, smp.time, max * smp.left, max)
        f:Show()
    elseif self.ending and self:PlayEnding(now) then
        self.busy = true
    else
        self.busy = false
        f:Hide()
    end
end

-- /magekit barrier: what this client tells the bar (for checking in game).
function Barrier.Report()
    local game = "missing"
    if UnitGetTotalAbsorbs then
        local ok, v = pcall(UnitGetTotalAbsorbs, "player")
        if not ok then game = "error"
        elseif v == nil then game = "nil"
        elseif not Readable(v) then game = "secret"
        else game = tostring(v) end
    end
    local s = Barrier.Current()
    Util.Print(("Barrier: game absorb %s, buff %s, hits %s (%d per Mana Shield hit)."):format(game,
        s and Barrier.AuraDump(s.id) or "-",
        Barrier.sawCombatAbsorb and "seen" or Barrier.combatReadable and "readable" or "not seen",
        math.floor(Barrier.PerHit(Barrier.EnemyKey()) + 0.5)))
    if not s then Util.Print("Now: no barrier up.") return end
    local left, from = Barrier.Left(s)
    Util.Print(("Now: %s, %ds left, %s of %d left (from %s)."):format(s.key, math.floor(s.expires - Now()),
        Readable(left) and tostring(math.floor(left)) or "secret", s.max, from))
end
