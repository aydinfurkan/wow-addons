-- MageKit Range: shows how far your enemy target is, as one of your yard ranges
-- (db.range.bands: 0-8 blue, 8-30 green, 30-35 red, 35+ grey by default), each with its color.
-- The game only tells addons "in range or not" for a spell or an interact check,
-- so distance is known at those edges: 8 and 28 yd, and each mage spell's range.
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass

local Range = {}
ns.Range = Range

Range.DEFAULTS = {
    enabled = true,
    combatOnly = false,   -- only show in combat
    showText = true,      -- the yards (text label, or under the half ring)
    glow = true,          -- the soft colored glow
    style = "text",       -- "text" or "ring"
    scale = 1,
    point = { "CENTER", "UIParent", "CENTER", 0, -120 },   -- text
    arcPoint = { "TOP", "UIParent", "CENTER", 0, -60 },    -- half ring under your feet
    novaCount = false,    -- Nova count: how many enemies are within 8 yd (from their nameplates)
    novaPoint = { "CENTER", "UIParent", "CENTER", 0, -152 },
    -- bands: list of { to = yards, color = { r, g, b } }, nearest first; the last has
    -- no `to` (everything beyond). Kept out of these defaults (a list would be
    -- refilled row by row); Range.Bands() makes it.
}

-- Spells that measure range, shortest first. Same range: the first one names the band.
-- (rank 1 id, its usual range in yards; the game's own range wins when it has one)
Range.SPELLS = {
    { id = 2136, yards = 20 },  -- Fire Blast
    { id = 116,  yards = 30 },  -- Frostbolt
    { id = 5143, yards = 30 },  -- Arcane Missiles
    { id = 2948, yards = 30 },  -- Scorch
    { id = 118,  yards = 30 },  -- Polymorph
    { id = 2139, yards = 30 },  -- Counterspell
    { id = 133,  yards = 35 },  -- Fireball
    { id = 11366, yards = 35 }, -- Pyroblast
}
Range.CLOSE = 8  -- CheckInteractDistance(unit, 2): trade range, 8 yards (allowed on enemies in combat)
Range.FOLLOW = 28 -- CheckInteractDistance(unit, 4): follow range, 28 yards
Range.INTERACT = { [Range.CLOSE] = 2, [Range.FOLLOW] = 4 }

local BLUE, GREEN, RED, GREY = { .45, .70, 1 }, { .55, .90, .60 }, { .94, .45, .40 }, { .62, .60, .66 }
Range.DEFAULT_BANDS = {
    { to = 8,  color = BLUE },   -- inside Frost Nova
    { to = 30, color = GREEN },  -- every main spell reaches
    { to = 35, color = RED },    -- only Fireball reaches
    { color = GREY },            -- out of range
}

local function db() return ns.db and ns.db.range end

local function Copy(bands)
    local out = {}
    for i, b in ipairs(bands) do out[i] = { to = b.to, color = { b.color[1], b.color[2], b.color[3] } } end
    return out
end

-- Your yard ranges (made from the defaults the first time).
function Range.Bands()
    local d = db()
    if not d then return Range.DEFAULT_BANDS end
    -- bandsVersion 1: the final defaults (earlier test builds had other ones).
    if type(d.bands) ~= "table" or #d.bands == 0 or (d.bandsVersion or 0) < 1 then
        d.bands = Copy(Range.DEFAULT_BANDS)
        d.bandsVersion = 1
    end
    return d.bands
end

function Range.ResetBands()
    local d = db()
    if d then d.bands = Copy(Range.DEFAULT_BANDS) end
end

Range.MAX_BANDS = 8
-- Colors a new row can take, first one not already used.
Range.SPARE_COLORS = {
    { .95, .80, .40 },  -- yellow
    { .75, .55, .95 },  -- purple
    { .95, .62, .30 },  -- orange
    { .40, .85, .85 },  -- teal
    { .95, .55, .80 },  -- pink
    { .85, .85, .85 },  -- white
}

-- Yards inside row `i` where it could be split (edges the game can tell).
function Range.SplitPoints(i, edges)
    local bands = Range.Bands()
    local b = bands[i]
    if not b then return {} end
    local lo = bands[i - 1] and bands[i - 1].to or 0
    local out = {}
    for _, e in ipairs(edges or Range.Edges()) do
        if e.yards > lo and (not b.to or e.yards < b.to) then out[#out + 1] = e.yards end
    end
    return out
end

-- Split row `i` in two: a new row ends at a yard inside it (the middle one it
-- can, or the nearest for the open last row) and gets a color of its own.
-- Returns the new row's index, or nil when it can't be split.
function Range.SplitBand(i, edges)
    local bands = Range.Bands()
    if #bands >= Range.MAX_BANDS then return nil end
    local pts = Range.SplitPoints(i, edges)
    if #pts == 0 then return nil end
    local at = bands[i].to and pts[math.ceil(#pts / 2)] or pts[1]
    local color
    for _, c in ipairs(Range.SPARE_COLORS) do
        local used = false
        for _, b in ipairs(bands) do
            if math.abs(b.color[1] - c[1]) + math.abs(b.color[2] - c[2]) + math.abs(b.color[3] - c[3]) < 0.15 then used = true break end
        end
        if not used then color = c break end
    end
    color = color or bands[i].color
    table.insert(bands, i, { to = at, color = { color[1], color[2], color[3] } })
    return i
end

local function Known(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    return false
end

-- Name and max range of a spell, as the game reports it for you (talents included).
local function SpellRange(id, fallback)
    local name, maxRange
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if info then
            name = info.name
            local full = name and C_Spell.GetSpellInfo(name)
            maxRange = (full and full.maxRange) or info.maxRange
        end
    elseif GetSpellInfo then
        local n, _, _, _, _, r = GetSpellInfo(id)
        name = n
        if n then
            local _, _, _, _, _, rFull = GetSpellInfo(n)
            maxRange = rFull or r
        end
    end
    if not Util.Readable(maxRange) or type(maxRange) ~= "number" or maxRange <= 0 then maxRange = fallback end
    return name, math.floor(maxRange + 0.5)
end

-- The yards where distance can be told: 8 and 28 (interact checks) and the
-- range of every mage spell you know. Sorted, each once: { { yards, spell } }.
function Range.Edges()
    local edges, seen = {}, {}
    local function add(yards, spell)
        if seen[yards] then return end
        seen[yards] = true
        edges[#edges + 1] = { yards = yards, spell = spell }
    end
    if CheckInteractDistance then add(Range.CLOSE) add(Range.FOLLOW) end
    for _, s in ipairs(Range.SPELLS) do
        if Known(s.id) then
            local name, yards = SpellRange(s.id, s.yards)
            if name then add(yards, name) end
        end
    end
    table.sort(edges, function(a, b) return a.yards < b.yards end)
    return edges
end

local function Check(unit, e)
    if e.spell then return Util.InRange(e.spell, unit) end
    local ok, v = pcall(CheckInteractDistance, unit, Range.INTERACT[e.yards])
    if not ok or not Util.Readable(v) then return nil end
    return v and true or false
end

-- How far `unit` is: lo, hi in yards (hi nil = past every edge), or nil when
-- there's nothing to tell (no enemy target, or the game hides the range).
function Range.Measure(unit, edges)
    if not UnitExists(unit) then return nil end
    local ok, enemy = pcall(UnitCanAttack, "player", unit)
    if not ok or not Util.Readable(enemy) or not enemy then return nil end
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    if okD and Util.Readable(dead) and dead then return nil end
    edges = edges or Range.Edges()
    local lo, hi, known = 0, nil, false
    for _, e in ipairs(edges) do
        local r = Check(unit, e)
        if r ~= nil then known = true end
        if r == true and (not hi or e.yards < hi) then hi = e.yards end
        if r == false and e.yards > lo then lo = e.yards end
    end
    if not known then return nil end
    return lo, hi
end

-- Which of your ranges a distance falls in: { lo, hi, color, index, close }.
function Range.Pick(hi, bands)
    bands = bands or Range.Bands()
    local from = 0
    for i, b in ipairs(bands) do
        if not b.to or (hi and hi <= b.to) then
            return { lo = from, hi = b.to, color = b.color, index = i, close = hi ~= nil and hi <= Range.CLOSE }
        end
        from = b.to
    end
end

-- What to show for `unit`, or nil to show nothing.
function Range.Band(unit, opts)
    opts = opts or {}
    local lo, hi = Range.Measure(unit, opts.edges)
    if not lo then return nil end
    return Range.Pick(hi, opts.bands)
end

function Range.YardText(b)
    if not b.hi then return b.lo .. "+ yd" end
    return b.lo .. "-" .. b.hi .. " yd"
end

-- ---------------------------------------------------------------------------
-- Two looks (db.range.style): "text" a glass label with the yard band under
-- your character, "ring" a soft half ring under your feet. Each is its own
-- frame with its own saved position.
-- ---------------------------------------------------------------------------

Range.STYLES = {
    { value = "text", text = "Range text" },
    { value = "ring", text = "Half ring" },
}

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local H, PAD = 26, 12
local views = { text = {}, ring = {} }
Range.views = views

-- Where a frame sits as its default anchor (text: its center, ring: its top)
-- from the middle of the screen.
function Range.PointOf(f)
    local key = f.pointKey
    local def = Range.DEFAULTS[key]
    local fs = f:GetEffectiveScale() or 1
    local us = UIParent:GetEffectiveScale() or 1
    local ux, uy = UIParent:GetCenter()
    local x, y = f:GetCenter()
    if def[1] == "TOP" then y = f:GetTop() end
    if not (x and y and ux and uy) then return { def[1], def[2], def[3], def[4], def[5] } end
    ux, uy = ux * us / fs, uy * us / fs
    return { def[1], "UIParent", "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5) }
end

local function Movable(f, key)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if Range.unlocked or IsShiftKeyDown() then self:StartMoving() end
    end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and Range.unlocked then Range:SetUnlocked(false) end
    end)
    -- Shown while unlocked: how to move it and how to finish.
    f.moveHint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.moveHint:SetPoint("TOP", f, "BOTTOM", 0, key == "arcPoint" and -18 or -6)
    f.moveHint:SetText("Drag to move. Right-click when done.")
    f.moveHint:Hide()
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local d = db()
        if d then d[key] = Range.PointOf(self) end
        Range:Apply()
        if ns.Options then ns.Options:Refresh() end
    end)
    f.pointKey = key
    f:Hide()
end

-- Range text ----------------------------------------------------------------------
function views.text.Create()
    local f = CreateFrame("Frame", "MageKitRange", UIParent)
    f:SetSize(80, H)
    f:SetFrameStrata("MEDIUM")
    f.panel = Glass.Panel(f)
    f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    f.halo = Glass.Halo(f)
    f.halo:SetAllPoints(f)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("CENTER")
    Movable(f, "point")
    return f
end

local DOT = 40  -- Show text off: a small box filled with the range's color

function views.text.Paint(f, b, d)
    local c = b.color
    local text = d.showText ~= false
    f.label:SetText(Range.YardText(b))
    f.label:SetTextColor(c[1], c[2], c[3])
    f.label:SetShown(text)
    if text then
        f:SetWidth(math.floor(PAD * 2 + (f.label:GetStringWidth() or 50) + 0.5))
        f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    else
        f:SetWidth(DOT)
        f.panel:SetColors({ c[1], c[2], c[3], .75 }, { c[1] * .6, c[2] * .6, c[3] * .6, .75 }, H)
    end
    f.halo:SetColor(c[1], c[2], c[3], .45)
    f.halo:SetShown(d.glow ~= false)
end

-- D: half ring under your feet ------------------------------------------------------
-- The bottom half of the Circle texture, squashed flat so it lies on the ground.
-- The frame's top edge is the ring's middle line; the yards sit under the arc.
local ARC_W, ARC_H = 170, 46

function views.ring.Create()
    local f = CreateFrame("Frame", "MageKitRangeRing", UIParent)
    f:SetSize(ARC_W, ARC_H)
    f:SetFrameStrata("LOW")
    f.ring = f:CreateTexture(nil, "ARTWORK")
    f.ring:SetAllPoints()
    f.ring:SetTexture(MEDIA .. "Circle")
    f.ring:SetTexCoord(0, 1, 0.5, 1)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, 4)
    Movable(f, "arcPoint")
    -- Pulses while the target is too close.
    f:SetScript("OnUpdate", function(self, elapsed)
        if not self.pulse then return end
        self.t = (self.t or 0) + (elapsed or 0)
        self.ring:SetAlpha(.35 + .3 * (0.5 + 0.5 * math.sin(self.t * 3)))
    end)
    return f
end

function views.ring.Paint(f, b, d)
    local c = b.color
    local a = b.hi and .6 or .35
    f.ring:SetTexture(MEDIA .. (d.glow ~= false and "Circle" or "CircleLine"))
    f.ring:SetTexCoord(0, 1, 0.5, 1)
    f.ring:SetVertexColor(c[1], c[2], c[3])
    f.pulse = b.close
    if not f.pulse then f.ring:SetAlpha(a) end
    f.label:SetText((Range.YardText(b):gsub(" yd", "")))
    f.label:SetShown(d.showText ~= false)
    f.label:SetTextColor(c[1], c[2], c[3])
end

-- Nova count ------------------------------------------------------------------------
-- How many enemies are within 8 yd (Frost Nova, Arcane Explosion), read from
-- their nameplates: the game only gives addons enemies it shows a nameplate for.
local FROST_NOVA = 122
Range.NAMEPLATES = 40

function Range.CountClose()
    if not CheckInteractDistance then return 0 end
    local n = 0
    for i = 1, Range.NAMEPLATES do
        local u = "nameplate" .. i
        if UnitExists(u) and UnitCanAttack("player", u) and not UnitIsDeadOrGhost(u) then
            local near = CheckInteractDistance(u, Range.INTERACT[Range.CLOSE])
            if Util.Readable(near) and near then n = n + 1 end
        end
    end
    return n
end

function Range.CreateCount()
    local f = CreateFrame("Frame", "MageKitNovaCount", UIParent)
    f:SetSize(100, H)
    f:SetFrameStrata("MEDIUM")
    f.panel = Glass.Panel(f)
    f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    f.halo = Glass.Halo(f)
    f.halo:SetAllPoints(f)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(H - 8, H - 8)
    f.icon:SetPoint("LEFT", 6, 0)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Glass.RoundIcon(f, f.icon)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    Movable(f, "novaPoint")
    return f
end

function Range.PaintCount(f, n, d)
    local c = Range.Bands()[1].color
    local _, icon = Util.SpellNameIcon(FROST_NOVA)
    f.icon:SetTexture(icon or "Interface\\Icons\\Spell_Frost_FrostNova")
    f.label:SetText(n .. " in Nova")
    f.label:SetTextColor(c[1], c[2], c[3])
    f:SetWidth(math.floor(6 + (H - 8) + 6 + (f.label:GetStringWidth() or 50) + PAD + 0.5))
    f.halo:SetColor(c[1], c[2], c[3], .45)
    f.halo:SetShown(d.glow ~= false)
    f.count = n
end

-- ---------------------------------------------------------------------------

function Range:Create()
    if self.frames then return end
    self.frames = {}
    for _, st in ipairs(Range.STYLES) do self.frames[st.value] = views[st.value].Create() end
    self.frame = self.frames.text
    self.counter = Range.CreateCount()
    local driver = CreateFrame("Frame")
    local wait = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = 0.1
        Range:Update()
    end)
    self.driver = driver
    self:Apply()
end

function Range.Style()
    local d = db()
    local s = d and d.style
    return views[s or ""] and s or "text"
end

-- Settings changed: position, size, style, on/off.
function Range:Apply()
    local d = db()
    if not self.frames or not d then return end
    for _, f in pairs(self.frames) do
        f:SetScale(d.scale or 1)
        f:ClearAllPoints()
        local p = d[f.pointKey] or Range.DEFAULTS[f.pointKey]
        f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
        f:EnableMouse((self.preview or self.unlocked) and true or false)
    end
    local cf = self.counter
    if cf then
        local p = d.novaPoint or Range.DEFAULTS.novaPoint
        cf:SetScale(d.scale or 1)
        cf:ClearAllPoints()
        cf:SetPoint(p[1], UIParent, p[3], p[4], p[5])
        cf:EnableMouse((self.preview or self.unlocked) and true or false)
    end
    Range.edges = nil
    self:Update()
end

function Range:SpellsChanged() Range.edges = nil end

-- While the Range options page is open, show a sample so you can see and move it.
function Range:SetPreview(on)
    self.preview = on and true or false
    if self.frames then
        for _, f in pairs(self.frames) do f:EnableMouse(self.preview or self.unlocked) end
        self.counter:EnableMouse(self.preview or self.unlocked)
    end
    self:Update()
end

-- Unlocked: a sample shows on screen and a plain drag moves it; right-click locks.
function Range:SetUnlocked(on)
    self.unlocked = on and true or false
    if self.frames then
        for _, f in pairs(self.frames) do
            f:EnableMouse(self.preview or self.unlocked)
            f.moveHint:SetShown(self.unlocked)
        end
        self.counter:EnableMouse(self.preview or self.unlocked)
        self.counter.moveHint:SetShown(self.unlocked and db() and db().novaCount and true or false)
    end
    if not self.unlocked then Util.Print("Range position saved.") end
    self:Update()
end

-- A sample for the options page: your middle range.
function Range.Sample(bands)
    bands = bands or Range.Bands()
    local i = math.min(#bands, math.max(1, math.ceil(#bands / 2)))
    local row = bands[i]
    return Range.Pick(row.to or (bands[i - 1] and bands[i - 1].to + 1), bands)
end

function Range:Update()
    local d = db()
    if not self.frames or not d then return end
    local b
    if (d.enabled and (not d.combatOnly or InCombatLockdown() or self.preview)) or self.unlocked then
        Range.edges = Range.edges or Range.Edges()
        b = Range.Band("target", { edges = Range.edges })
        if not b and (self.preview or self.unlocked) then b = Range.Sample() end
    end
    self.band = b
    local style = Range.Style()
    for key, f in pairs(self.frames) do
        if b and key == style then
            views[key].Paint(f, b, d)
            f:Show()
        else
            f:Hide()
        end
    end
    -- Nova count: its own switch; shows only when something is within 8 yd
    -- (a sample of 2 while the options page is open or you move it).
    local cf = self.counter
    if cf then
        local n = 0
        if d.novaCount then
            n = Range.CountClose()
            if n == 0 and (self.preview or self.unlocked) then n = 2 end
        end
        if n > 0 then
            Range.PaintCount(cf, n, d)
            cf:Show()
        else
            cf:Hide()
        end
    end
end
