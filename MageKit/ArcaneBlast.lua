-- MageKit Arcane Blast: a slim Glass bar for your Arcane Blast stacks.
-- Four segments light up, one per stack (up to 4). A thin line under them
-- drains over the 18 seconds the stacks last: the timer starts with the first
-- cast, later casts add a stack but don't reset it. The line turns orange,
-- then red and blinks a few seconds before the stacks drop. A soft glow at 4
-- stacks, a small mark on the line
-- for your Arcane Blast cast time, and (off by default) an Arcane Wrath icon.
-- Style "arc" draws the same as a curve beside you, like the barrier bar.
-- Forever hides buffs in combat and may hand out secret numbers, so the bar
-- counts your own casts and reads the real buff whenever the game lets it
-- (out of combat) to put the count and time right.
local _, ns = ...
local Util = ns.Util
local Readable = Util.Readable

local Blast = {}
ns.Blast = Blast

Blast.SPELL = 400574          -- Arcane Blast (the talent you cast)
Blast.BUFF = 400573           -- its stacking buff
Blast.WRATH = 1326079         -- Arcane Wrath
Blast.MAX = 4
Blast.DURATION = 18

-- Colors: each theme's deep (1 stack) and light (4 stacks) color.
Blast.THEMES = {
    { key = "arcane", name = "Arcane", deep = { .45, .22, .85 }, light = { 1, .45, .85 } },
    { key = "frost", name = "Frost", deep = { .20, .45, .95 }, light = { .55, .90, 1 } },
    { key = "fire", name = "Fire", deep = { .85, .25, .10 }, light = { 1, .75, .25 } },
    { key = "fel", name = "Fel", deep = { .20, .60, .15 }, light = { .65, 1, .35 } },
    { key = "gold", name = "Gold", deep = { .70, .50, .15 }, light = { 1, .88, .45 } },
    { key = "mono", name = "Mono", deep = { .45, .45, .50 }, light = { .95, .95, 1 } },
}
local THEME = {}
for _, t in ipairs(Blast.THEMES) do THEME[t.key] = t end

Blast.DEFAULTS = {
    enabled = true,
    show = "stacks",       -- "stacks": only with stacks; "combat": with stacks or in combat; "always"
    instancesOnly = false, -- only in dungeons and raids
    number = false,        -- big stack number on the left (Furkan: off by default)
    seconds = true,        -- seconds left on the right
    decimals = true,       -- 7.4 under 10 seconds
    castMark = true,       -- mark on the line for your Arcane Blast cast time
    linePos = "below",     -- time line "below" or "above" the segments
    glow = true,           -- soft glow at 4 stacks
    warn = 3,              -- seconds before the stacks drop: line turns orange, then red
    wrath = false,         -- Arcane Wrath icon
    wrathAlways = false,   -- false: only when ready; true: always, with its cooldown
    sound4 = false, soundWarn = false, soundWrath = false,
    theme = "arcane",
    custom = nil,          -- { r, g, b }: your own color (overrides the theme)
    style = "bar",         -- "bar": straight; "arc": curved beside you, like the barrier bar
    side = "right",        -- curved: "left" or "right" of you
    arcPoint = { "CENTER", "UIParent", "CENTER", 175, 0 },   -- curved: just outside the barrier's spot
    width = 160,
    scale = 1,
    castBar = true,        -- sit above the game's cast bar instead of `point` (Furkan's default)
    gap = 8,
    point = { "CENTER", "UIParent", "CENTER", 0, -150 },
}

local function db() return ns.db and ns.db.blast end
local function Now() return GetTime() end

-- state.stacks / state.start / state.expires: the stacks as we know them.
local state = { stacks = 0, start = 0, expires = 0 }
Blast.state = state
Blast.wrath = { castAt = nil, cd = nil, ready = nil }


local function NameOf(id) return (Util.SpellNameIcon(id)) end

-- Do you have Arcane Blast?
function Blast.Known() return Util.KnowsAny({ Blast.SPELL }) end

-- Stacks now (0 once the timer ran out).
function Blast.Stacks(now)
    now = now or Now()
    if state.stacks > 0 and state.expires <= now then state.stacks = 0 end
    return state.stacks
end

-- ---------------------------------------------------------------------------
-- Reading the game
-- ---------------------------------------------------------------------------

-- The aura `id` (or one named `name`) on you: found (true / false / nil when the
-- game hides it), stacks, expires.
function Blast.ReadAura(id, name)
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if ok and a then
            local n, e = a.applications, a.expirationTime
            if Readable(n) and Readable(e) then return true, math.max(1, n or 1), e end
            return nil
        end
    end
    local hidden, found, count, exp = false, false, nil, nil
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        pcall(function()
            for i = 1, 40 do
                local n, sid, c, e
                if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                    local a = C_UnitAuras.GetAuraDataByIndex("player", i, filter)
                    if not a then return end
                    n, sid, c, e = a.name, a.spellId, a.applications, a.expirationTime
                elseif UnitAura then
                    local an, _, ac, _, _, ae, _, _, _, aid = UnitAura("player", i, filter)
                    if not an then return end
                    n, sid, c, e = an, aid, ac, ae
                else
                    return
                end
                if not Readable(n) then n = nil end
                if not Readable(sid) then sid = nil end
                if not n and not sid then
                    hidden = true
                elseif sid == id or (name and n == name) then
                    found = true
                    count = Readable(c) and c or nil
                    exp = Readable(e) and e or nil
                    return
                end
            end
        end)
        if found then break end
    end
    if found then return true, math.max(1, count or 1), exp end
    if hidden then return nil end
    return false
end

-- What the buff says: put the stacks and their time right.
-- In combat (buffs hidden) nothing changes.
function Blast:ScanAuras()
    local now = Now()
    local found, n, e = Blast.ReadAura(Blast.BUFF, nil)
    if found == nil and InCombatLockdown() then
        -- (unknown: keep counting casts)
    elseif found then
        state.stacks = math.min(Blast.MAX, n or 1)
        if e and e > 0 then
            state.expires = e
            state.start = e - Blast.DURATION
        elseif state.expires <= now then
            state.start, state.expires = now, now + Blast.DURATION
        end
    elseif found == false and not InCombatLockdown() then
        -- (only out of combat: in combat a missing buff may just be hidden)
        state.stacks = 0
    end
end

-- Arcane Blast cast time in seconds (with haste), if the game says.
function Blast.CastTime()
    local ms
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, Blast.SPELL)
        if ok and info then ms = info.castTime end
    elseif GetSpellInfo then
        local ok, _, _, _, ct = pcall(GetSpellInfo, Blast.SPELL)
        if ok then ms = ct end
    end
    if Readable(ms) and type(ms) == "number" and ms > 0 then return ms / 1000 end
    return 1.5
end

-- Arcane Wrath: start, duration (may be secret), and ready (true / false / nil).
function Blast.WrathCooldown()
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, Blast.WRATH)
        if ok and info then start, dur = info.startTime, info.duration end
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, Blast.WRATH)
        if ok then start, dur = s, d end
    end
    local w = Blast.wrath
    if Readable(start) and Readable(dur) and start and dur then
        -- (a global cooldown of 1.5 s or less still counts as ready)
        if dur > 1.5 and not InCombatLockdown() then w.cd = dur end
        return start, dur, dur <= 1.5 or start + dur <= Now()
    end
    -- Secret: our own clock from the last cast.
    if w.castAt then
        local cd = w.cd
        if not cd and GetSpellBaseCooldown then
            local ok, ms = pcall(GetSpellBaseCooldown, Blast.WRATH)
            if ok and Readable(ms) and type(ms) == "number" and ms > 0 then cd = ms / 1000 end
        end
        if cd then return start, dur, Now() >= w.castAt + cd end
    end
    return start, dur, nil
end

-- ---------------------------------------------------------------------------
-- Casts
-- ---------------------------------------------------------------------------

local function Sound(kind)
    local d = db()
    if not (d and PlaySound) then return end
    local S = SOUNDKIT or {}
    local id
    if kind == "four" and d.sound4 then id = S.ALARM_CLOCK_WARNING_3 or 12889
    elseif kind == "warn" and d.soundWarn then id = S.ALARM_CLOCK_WARNING_2 or 12867
    elseif kind == "wrath" and d.soundWrath then id = S.MAP_PING or 3175 end
    if id then pcall(PlaySound, id, "Master") end
end
Blast.Sound = Sound

function Blast:OnCast(spellId)
    if not Readable(spellId) or not spellId then return end
    local now = Now()
    if spellId == Blast.SPELL or (spellId ~= Blast.BUFF and NameOf(spellId) ~= nil and NameOf(spellId) == NameOf(Blast.SPELL)) then
        if Blast.Stacks(now) == 0 then
            state.stacks, state.start, state.expires = 1, now, now + Blast.DURATION
        else
            state.stacks = math.min(Blast.MAX, state.stacks + 1)
        end
        state.gainAt = now
        state.warned = nil
        if state.stacks == Blast.MAX and not state.full then
            state.full = true
            Sound("four")
        end
        if state.stacks < Blast.MAX then state.full = nil end
    elseif spellId == Blast.WRATH then
        Blast.wrath.castAt = now
    end
    self:Update()
end

-- ---------------------------------------------------------------------------
-- The bar
-- ---------------------------------------------------------------------------

local SEG_H, PAD, GAP, LINE_H = 14, 3, 3, 3
local WRATH_SIZE = 24

local function Mix(a, b, t) return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t end

-- The deep and light colors in use.
function Blast.Colors()
    local d = db() or Blast.DEFAULTS
    if type(d.custom) == "table" then
        local c = d.custom
        return { c[1] * .55, c[2] * .55, c[3] * .55 }, { c[1], c[2], c[3] }
    end
    local t = THEME[d.theme or "arcane"] or THEME.arcane
    return t.deep, t.light
end

-- Stack i's color: deep at 1, light at 4.
function Blast.StackColor(i)
    local deep, light = Blast.Colors()
    return Mix(deep, light, (i - 1) / (Blast.MAX - 1))
end

-- The time line's color with `left` seconds to go: theme, then orange, then red.
function Blast.LineColor(left, warn)
    local _, light = Blast.Colors()
    if not warn or warn <= 0 or left > warn then return light[1], light[2], light[3], false end
    local t = 1 - left / warn
    return 1, .62 - .40 * t, .22 - .05 * t, true
end

-- Is the curved style on?
function Blast.Curved()
    local d = db()
    return d ~= nil and d.style == "arc"
end

-- Each style keeps its own spot.
local function PointKey() return Blast.Curved() and "arcPoint" or "point" end

-- Puts the bar back where it starts.
function Blast.ResetPoint()
    local d = db()
    if not d then return end
    local key = PointKey()
    d[key] = { unpack(Blast.DEFAULTS[key]) }
    if key == "point" then d.castBar = false
    elseif d.side == "left" then d.arcPoint[4] = -d.arcPoint[4] end
end

-- Curved bar on the other side: its spot is mirrored round the middle of the
-- screen (you), like the barrier bar's.
function Blast.SetSide(side)
    local d = db()
    side = side == "left" and "left" or "right"
    if not d or d.side == side then return end
    d.side = side
    local p = d.arcPoint or Blast.DEFAULTS.arcPoint
    d.arcPoint = { p[1], p[2], p[3], -(p[4] or 0), p[5] }
end

local function NewSeg(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetHeight(SEG_H)
    s.bg = ns.Glass.Panel(s, "BORDER")
    s.bg:SetColors({ 1, 1, 1, .08 }, { 1, 1, 1, .04 }, SEG_H)
    -- the lit part: its own frame, so it can sweep in from the left
    s.lit = CreateFrame("Frame", nil, s)
    s.lit:SetPoint("TOPLEFT")
    s.lit:SetPoint("BOTTOMLEFT")
    s.lit:SetWidth(1)
    s.litPanel = ns.Glass.Panel(s.lit, "ARTWORK")
    s.lit:Hide()
    return s
end

function Blast:Create()
    if self.frame then return end
    local f = CreateFrame("Frame", "MageKitArcaneBlast", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(fr) if Blast.unlocked or IsShiftKeyDown() then fr:StartMoving() end end)
    f:SetScript("OnDragStop", function(fr)
        fr:StopMovingOrSizing()
        local d = db()
        if d then
            d[PointKey()] = Blast.PointOf(fr)
            if not Blast.Curved() then d.castBar = false end
        end
        Blast:Apply()
        if ns.Options then ns.Options:Refresh() end
    end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and Blast.unlocked then Blast:SetUnlocked(false) end
    end)

    -- the Glass box round the segments
    f.box = CreateFrame("Frame", nil, f)
    f.box:SetFrameLevel((f:GetFrameLevel() or 1) + 2)
    f.halo = ns.Glass.Halo(f.box)
    f.halo:SetAllPoints(f.box)   -- (a halo has no size of its own)
    f.halo:Hide()
    f.panel = ns.Glass.Panel(f.box)
    f.panel:SetColors(ns.Glass.colors.normal[1], ns.Glass.colors.normal[2], SEG_H + PAD * 2)
    f.segs = {}
    for i = 1, Blast.MAX do f.segs[i] = NewSeg(f.box) end
    -- (no theme while the time line sits on top of the box)
    ns.Theme.Decorate(f.box, { scale = .8, hidden = function() local d = db() return d and d.linePos == "above" end,
        paint = function() f.panel:SetColors(ns.Glass.colors.normal[1], ns.Glass.colors.normal[2], SEG_H + PAD * 2) end })

    -- time line: faint track, the time left bright over it, the cast time mark
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetHeight(LINE_H)
    f.track:SetColorTexture(1, 1, 1, .12)
    f.time = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.time:SetHeight(LINE_H)
    f.time:SetColorTexture(1, 1, 1, 1)
    f.mark = f:CreateTexture(nil, "OVERLAY")
    f.mark:SetSize(1.5, LINE_H + 4)
    f.mark:SetColorTexture(1, 1, 1, .8)

    -- the curved style: the barrier bar's boxes and time line, on their own
    -- frame so they shake together
    local arc = CreateFrame("Frame", nil, f)
    arc:SetSize(ns.Barrier.W, ns.Barrier.H + 22)
    arc:SetPoint("CENTER")
    arc.segs = {}
    for i = 1, Blast.MAX do
        arc.segs[i] = ns.Barrier.NewBox(arc)
        arc.segs[i]:SetMinMaxValues(0, 1)
    end
    ns.Barrier.NewLine(arc)
    if arc.CreateLine then
        arc.mark = arc:CreateLine(nil, "OVERLAY")
        arc.mark:SetThickness(1.5)
        arc.mark:SetColorTexture(1, 1, 1, .8)
    end
    arc:Hide()
    f.arc = arc

    local font = GameFontNormalLarge and GameFontNormalLarge.GetFont and GameFontNormalLarge:GetFont()
    f.number = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    if font then f.number:SetFont(font, 22, "OUTLINE") end
    f.secs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if font then f.secs:SetFont(font, 12, "OUTLINE") end

    -- Arcane Wrath: icon, cooldown swipe, soft glow when ready
    local w = CreateFrame("Frame", nil, f)
    w:SetSize(WRATH_SIZE, WRATH_SIZE)
    w:SetFrameLevel((f:GetFrameLevel() or 1) + 3)
    w.halo = ns.Glass.Halo(w)
    w.halo:SetAllPoints(w)
    w.halo:SetColor(1, .85, .35, .7)
    w.icon = w:CreateTexture(nil, "ARTWORK")
    w.icon:SetAllPoints()
    w.icon:SetTexCoord(.07, .93, .07, .93)
    local _, tex = Util.SpellNameIcon(Blast.WRATH)
    w.icon:SetTexture(tex or 136096)
    ns.Glass.RoundIcon(w, w.icon)
    w.cd = CreateFrame("Cooldown", nil, w, "CooldownFrameTemplate")
    if w.cd and w.cd.SetAllPoints then w.cd:SetAllPoints() end
    if w.cd and w.cd.SetHideCountdownNumbers then w.cd:SetHideCountdownNumbers(true) end
    w:Hide()
    f.wrath = w

    f.moveHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.moveHint:SetText("Drag to move. Right-click when done.")
    f.moveHint:Hide()
    f:Hide()
    self.frame = f

    local ev = CreateFrame("Frame")
    if ev.RegisterUnitEvent then
        pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
    else
        pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED")
        pcall(ev.RegisterEvent, ev, "UNIT_AURA")
    end
    -- (never the combat log: Forever blocks addons that ask for it)
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "SPELLS_CHANGED",
        "SPELL_UPDATE_COOLDOWN" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, unit, _, spellId)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if unit == "player" then Blast:OnCast(spellId) end
        elseif event == "UNIT_AURA" and unit ~= "player" then
            return
        else
            if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then Blast:Apply() end
            Blast:ScanAuras()
            Blast:Update()
        end
    end)
    local wait = 0
    ev:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = 0.033
        local d = db()
        if Blast.frame:IsShown() or Blast.Stacks() > 0 or Blast.test or (d and d.enabled and d.wrath) then
            Blast:Update()
        end
    end)
    self.events = ev
    self:Apply()
end

-- Where the bar sits, as an offset from the middle of the screen.
function Blast.PointOf(f)
    local def = Blast.DEFAULTS[PointKey()]
    local fs = f:GetEffectiveScale()
    local us = UIParent:GetEffectiveScale()
    local ux, uy = UIParent:GetCenter()
    local x, y = f:GetCenter()
    for _, v in ipairs({ fs, us, ux, uy, x, y }) do
        if not Readable(v) then return { def[1], def[2], def[3], def[4], def[5] } end
    end
    ux, uy = ux * us / fs, uy * us / fs
    return { "CENTER", "UIParent", "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5) }
end

-- The game's cast bar, if it has one we know.
function Blast.CastBar()
    return _G.PlayerCastingBarFrame or _G.CastingBarFrame
end

-- The curved style's parts, on its side.
function Blast:LayoutArc(f, d)
    local Barrier, arc = ns.Barrier, f.arc
    arc.side = d.side == "left" and "left" or "right"
    f:SetSize(Barrier.W, Barrier.H + 22)
    arc:ClearAllPoints()
    arc:SetPoint("CENTER", f, "CENTER", 0, 0)
    Barrier:Layout(arc, Blast.MAX)
    Barrier.PlaceLine(arc)
    arc.markFrac = nil
    -- number over the top end, seconds and Arcane Wrath under the bottom end
    local x, y = Barrier.CurvePoint(1, arc.side)
    f.number:SetPoint("BOTTOM", f, "CENTER", x, y + Barrier.ARC_Y + 10)
    x, y = Barrier.CurvePoint(0, arc.side)
    f.secs:SetPoint("TOP", f, "CENTER", x, y + Barrier.ARC_Y - 11)
    f.wrath:SetPoint("TOP", f, "CENTER", x, y + Barrier.ARC_Y - 28)
    f.moveHint:SetPoint("TOP", f, "BOTTOM", 0, -30)
end

-- The straight style's parts.
function Blast:LayoutBar(f, d)
    local width = math.max(80, d.width or 160)
    local boxH = SEG_H + PAD * 2
    f:SetSize(width, boxH + GAP + LINE_H + 2)
    f.box:ClearAllPoints()
    f.box:SetSize(width, boxH)
    local above = d.linePos == "above"
    f.box:SetPoint(above and "BOTTOM" or "TOP", f, above and "BOTTOM" or "TOP", 0, 0)
    local segW = (width - PAD * 2 - GAP * (Blast.MAX - 1)) / Blast.MAX
    for i, s in ipairs(f.segs) do
        s:SetSize(segW, SEG_H)
        s:ClearAllPoints()
        s:SetPoint("LEFT", f.box, "LEFT", PAD + (i - 1) * (segW + GAP), 0)
        s.full = segW
        s.shownLit = nil
    end
    f.track:ClearAllPoints()
    f.track:SetWidth(width - PAD * 2)
    if above then
        f.track:SetPoint("BOTTOMLEFT", f.box, "TOPLEFT", PAD, GAP)
    else
        f.track:SetPoint("TOPLEFT", f.box, "BOTTOMLEFT", PAD, -GAP)
    end
    f.time:ClearAllPoints()
    f.time:SetPoint("LEFT", f.track, "LEFT", 0, 0)
    f.lineW = width - PAD * 2
    f.number:SetPoint("RIGHT", f.box, "LEFT", -6, 0)
    f.secs:SetPoint("LEFT", f.box, "RIGHT", 6, 0)
    f.wrath:SetPoint("LEFT", f.box, "RIGHT", 36, 0)
    f.moveHint:SetPoint("TOP", f, "BOTTOM", 0, -6)
end

-- Settings changed: style, size, place, colors.
function Blast:Apply()
    local d = db()
    local f = self.frame
    if not (f and d) then return end
    local curved = Blast.Curved()
    f:SetScale(d.scale or 1)
    for _, part in ipairs({ f.number, f.secs, f.wrath, f.moveHint }) do part:ClearAllPoints() end
    if curved then self:LayoutArc(f, d) else self:LayoutBar(f, d) end
    f.barOn = nil  -- (the style may have changed: show the right parts again)
    f:ClearAllPoints()
    local bar = Blast.CastBar()
    if d.castBar and bar and not curved then
        f:SetPoint("BOTTOM", bar, "TOP", 0, d.gap or 8)
    else
        local p = d[PointKey()] or Blast.DEFAULTS[PointKey()]
        f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    end
    f:EnableMouse((self.unlocked) and true or false)
    f.shakeX = 0
    self:Update()
end

-- Should the bar be up now (outside previews)?
function Blast.Wanted(stacks)
    local d = db()
    if not (d and d.enabled) then return false end
    if not Blast.Known() then return false end
    if d.instancesOnly then
        local inside, kind = IsInInstance()
        if not inside or (kind ~= "party" and kind ~= "raid") then return false end
    end
    if d.show == "always" then return true end
    if stacks > 0 then return true end
    return d.show == "combat" and InCombatLockdown() and true or false
end

-- What to draw: stacks, seconds left. The options page shows
-- a sample; Test plays four casts and the whole countdown.
function Blast:Sample(now)
    if self.test then
        local t = now - self.test
        if t > Blast.DURATION + 0.5 then self.test = nil return nil end
        local n = math.min(Blast.MAX, 1 + math.floor(t / 1.6))
        if n == Blast.MAX and not self.testFull then self.testFull = true Sound("four") end
        return n, math.max(0, Blast.DURATION - t), t < 1.6 * Blast.MAX and (t % 1.6) or nil
    end
    if self.preview or self.unlocked then return 3, 11.4 end
end

-- A new stack: the bar shakes side to side for a moment, fading out.
local SHAKE, SHAKE_PX = 0.3, 3
function Blast.ShakeX(age)
    if not age or age < 0 or age >= SHAKE then return 0 end
    return SHAKE_PX * (1 - age / SHAKE) * math.sin(age / SHAKE * math.pi * 6)
end

-- The time line's color and alpha now: theme, then the blinking warning.
local function LineLook(left, now, sample, d)
    local r, g, b, warning = Blast.LineColor(left, d.warn)
    if not warning then return r, g, b, 1 end
    if not sample and not state.warned then state.warned = true Sound("warn") end
    return r, g, b, .55 + .45 * math.abs(math.cos(now * 4))
end

-- The straight bar: segments, time line, cast time mark, shake, glow.
function Blast:DrawBar(f, d, now, stacks, left, gaining, sample)
    -- segments: lit up to `stacks`
    for i, s in ipairs(f.segs) do
        local lit = i <= stacks
        if lit then
            local r, g, b = Blast.StackColor(i)
            local key = i .. tostring(d.theme) .. (type(d.custom) == "table" and table.concat(d.custom, ",") or "")
            if s.color ~= key then
                s.color = key
                s.litPanel:SetColors({ math.min(1, r * 1.15), math.min(1, g * 1.15), math.min(1, b * 1.15), .95 },
                    { r * .8, g * .8, b * .8, .95 }, SEG_H)
            end
            -- (lit at once: a new stack shakes the bar instead)
            local w = s.full or 20
            if s.shownLit ~= w then s.lit:SetWidth(w) s.shownLit = w end
            s.lit:Show()
        else
            s.lit:Hide()
            s.shownLit = nil
        end
    end

    -- time line, warning colors and blink
    local frac = math.max(0, math.min(1, left / Blast.DURATION))
    local lw = f.lineW or 150
    if stacks > 0 and frac > 0 then
        f.time:SetWidth(math.max(1, lw * frac))
        f.time:SetVertexColor(LineLook(left, now, sample, d))
        f.time:Show()
    else
        f.time:Hide()
    end
    local ct = Blast.CastTime()
    f.mark:ClearAllPoints()
    f.mark:SetPoint("CENTER", f.track, "LEFT", lw * math.min(1, ct / Blast.DURATION), 0)
    f.mark:SetShown(d.castMark and true or false)

    -- shake on a new stack
    local dx = Blast.ShakeX(gaining)
    if f.shakeX ~= dx then
        f.shakeX = dx
        local above = d.linePos == "above"
        f.box:ClearAllPoints()
        f.box:SetPoint(above and "BOTTOM" or "TOP", f, above and "BOTTOM" or "TOP", dx, 0)
    end

    -- glow at 4 stacks
    if d.glow and stacks >= Blast.MAX then
        local _, light = Blast.Colors()
        f.halo:SetColor(light[1], light[2], light[3], .55 + .3 * math.abs(math.sin(now * 2)))
        f.halo:Show()
    else
        f.halo:Hide()
    end
end

-- The curved bar: the same on the barrier bar's boxes and line.
function Blast:DrawArc(f, d, now, stacks, left, gaining, sample)
    local Barrier, arc = ns.Barrier, f.arc
    -- (glow: a soft light over the full boxes, no halo, like the barrier bar)
    local glow = d.glow and stacks >= Blast.MAX and .08 + .17 * math.abs(math.sin(now * 2)) or 0
    for i, s in ipairs(arc.segs) do
        local r, g, b = Blast.StackColor(i)
        s:SetStatusBarColor(r, g, b, .95)
        s:SetValue(i <= stacks and 1 or 0)
        s.flash:SetAlpha(glow)
    end
    Barrier.DrawLine(arc, stacks > 0 and left / Blast.DURATION or 0)
    if stacks > 0 then
        local r, g, b, a = LineLook(left, now, sample, d)
        arc.time:SetVertexColor(r, g, b, a)
        arc.tip:SetVertexColor(r, g, b, a)
    end
    if arc.mark then
        local frac = math.min(1, Blast.CastTime() / Blast.DURATION)
        if arc.markFrac ~= frac then
            arc.markFrac = frac
            for i, out in ipairs({ -3.5, 3.5 }) do
                local x, y = Barrier.CurvePoint(frac, arc.side, Barrier.OUT_LINE + out)
                arc.mark[i == 1 and "SetStartPoint" or "SetEndPoint"](arc.mark, "CENTER", arc, x, y + Barrier.ARC_Y)
            end
        end
        arc.mark:SetShown(d.castMark and true or false)
    end
    local dx = Blast.ShakeX(gaining)
    if f.shakeX ~= dx then
        f.shakeX = dx
        arc:ClearAllPoints()
        arc:SetPoint("CENTER", f, "CENTER", dx, 0)
    end
end

function Blast:Update()
    local f = self.frame
    local d = db()
    if not (f and d) then return end
    local now = Now()
    local stacks, left, gaining
    local sn, sl, sg = self:Sample(now)
    local sample = sn ~= nil
    if sample then
        stacks, left, gaining = sn, sl, sg
    else
        stacks = Blast.Stacks(now)
        left = stacks > 0 and math.max(0, state.expires - now) or 0
        gaining = state.gainAt and now - state.gainAt
        if stacks == 0 then state.full, state.warned = nil, nil end
    end
    local wrathShown = self:UpdateWrath(now, sample)
    local barOn = sample or Blast.Wanted(stacks)
    if not barOn and not wrathShown then
        f:Hide()
        return
    end
    f:Show()
    f.moveHint:SetShown(self.unlocked and true or false)
    -- (Arcane Wrath ready with no stacks: only its icon shows)
    if f.barOn ~= barOn then
        f.barOn = barOn
        local curved = Blast.Curved()
        f.arc:SetShown(barOn and curved)
        f.box:SetShown(barOn and not curved)
        f.track:SetShown(barOn and not curved)
        f.time:Hide() f.mark:Hide() f.halo:Hide()
    end
    if not barOn then
        f.number:Hide() f.secs:Hide()
        return
    end
    self[Blast.Curved() and "DrawArc" or "DrawBar"](self, f, d, now, stacks, left, gaining, sample)

    -- texts
    if d.number and stacks > 0 then
        local r, g, b = Blast.StackColor(stacks)
        f.number:SetTextColor(math.min(1, r + .2), math.min(1, g + .2), math.min(1, b + .2))
        f.number:SetText(stacks)
        f.number:Show()
    else
        f.number:Hide()
    end
    if d.seconds and stacks > 0 and left > 0 then
        if d.decimals and left < 10 then f.secs:SetText(("%.1f"):format(left))
        else f.secs:SetText(("%d"):format(math.ceil(left))) end
        f.secs:Show()
    else
        f.secs:Hide()
    end
end

-- The Arcane Wrath icon. Returns true while it is showing.
function Blast:UpdateWrath(now, sample)
    local w = self.frame.wrath
    local d = db()
    local known = Util.KnowsAny({ Blast.WRATH })
    if not (d.wrath and (known or sample)) or not (d.enabled) then w:Hide() return false end
    local start, dur, ready = Blast.WrathCooldown()
    if sample then ready = true end
    local was = self.wrath.ready
    self.wrath.ready = ready
    if ready and was == false and not sample then Sound("wrath") end
    if not ready and not d.wrathAlways then w:Hide() return false end
    if d.instancesOnly and not sample then
        local inside, kind = IsInInstance()
        if not inside or (kind ~= "party" and kind ~= "raid") then w:Hide() return false end
    end
    w:Show()
    w.halo:SetShown(ready and true or false)
    w.icon:SetDesaturated(ready == false)
    if w.cd and w.cd.SetCooldown and start and dur then
        -- (secret numbers go straight to the game's swipe; it can draw them)
        pcall(w.cd.SetCooldown, w.cd, start, dur)
    end
    return true
end

-- While the Arcane Blast options page is open, a sample shows.
function Blast:SetPreview(on)
    self.preview = on and true or false
    self:Update()
end

-- Test: four casts and the full countdown (again to stop).
function Blast:Test()
    if self.test then self.test = nil
    else self.test, self.testFull = Now(), nil end
    self:Update()
    return self.test ~= nil
end

function Blast:SetUnlocked(on)
    self.unlocked = on and true or false
    local d = db()
    if self.unlocked and d and d.castBar and not Blast.Curved() then
        -- dragging frees it from the cast bar
        d.point = Blast.PointOf(self.frame)
    end
    if self.frame then self.frame:EnableMouse(self.unlocked) end
    if not self.unlocked then Util.Print("Arcane Blast bar position saved.") end
    self:Update()
end

-- /magekit blast: what the game tells the bar (for checking in game).
function Blast.Report()
    local found, n, e = Blast.ReadAura(Blast.BUFF, nil)
    local buff = found == nil and "hidden" or found and ("%d stacks, %s s left"):format(n or 0,
        e and ("%.1f"):format(e - Now()) or "?") or "none"
    local _, dur, ready = Blast.WrathCooldown()
    Util.Print(("Arcane Blast: known %s, buff %s, counted %d (%.1f s left), cast time %.2f s."):format(
        tostring(Blast.Known()), buff, Blast.Stacks(), math.max(0, state.expires - Now()), Blast.CastTime()))
    Util.Print(("Arcane Wrath: known %s, cooldown %s, ready %s."):format(
        tostring(Util.KnowsAny({ Blast.WRATH })),
        dur == nil and "nil" or Readable(dur) and tostring(dur) or "secret", tostring(ready)))
end
