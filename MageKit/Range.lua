-- MageKit Range: shows how far your enemy target is, as a yard band set by the
-- shortest-range mage spell that reaches it: 0-8 yd (too close), 8-20 (Fire Blast),
-- 20-30 (Frostbolt), 30-35 (Fireball), 35+ (out of range).
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass

local Range = {}
ns.Range = Range

Range.DEFAULTS = {
    enabled = true,
    combatOnly = false,   -- only show in combat
    close = true,         -- "Too close" under 8 yards (inside Frost Nova)
    style = "text",       -- "text" or "ring"
    scale = 1,
    point = { "CENTER", "UIParent", "CENTER", 0, -120 },   -- text
    arcPoint = { "TOP", "UIParent", "CENTER", 0, -60 },    -- half ring under your feet
    colors = {},          -- close / near / far / out -> { r, g, b }; missing = default
    skip = {},            -- spell id -> true: this spell doesn't set a yard band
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

local COLORS = {
    close = { text = { .94, .63, .58 }, glow = { .86, .35, .31, .45 } },
    near  = { text = { .65, .91, .69 }, glow = { .35, .80, .47, .40 } },
    far   = { text = { .95, .82, .48 }, glow = { .92, .76, .33, .40 } },
    out   = { text = { .94, .63, .58 }, glow = { .86, .35, .31, .45 } },
}
Range.COLORS = COLORS
-- The color pickers on the Range page, in order.
Range.COLOR_KEYS = {
    { key = "close", text = "Too close" },
    { key = "near",  text = "Every spell reaches" },
    { key = "far",   text = "Only long spells reach" },
    { key = "out",   text = "Out of range" },
}

local function db() return ns.db and ns.db.range end

-- Your color for a state ("close", "near", "far" or "out"): r, g, b.
function Range.Color(key)
    local d = db()
    local c = d and d.colors and d.colors[key]
    if type(c) == "table" and c[1] then return c[1], c[2], c[3] end
    local def = COLORS[key].text
    return def[1], def[2], def[3]
end

-- The soft glow behind a state: your color if you picked one, else the default glow.
function Range.Glow(key)
    local d = db()
    local c = d and d.colors and d.colors[key]
    if type(c) == "table" and c[1] then return c[1], c[2], c[3], .45 end
    local g = COLORS[key].glow
    return g[1], g[2], g[3], g[4]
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

-- Every range spell you know, with its real range, for the Range page.
function Range.KnownSpells()
    local out = {}
    for _, s in ipairs(Range.SPELLS) do
        if Known(s.id) then
            local name, yards = SpellRange(s.id, s.yards)
            if name then out[#out + 1] = { id = s.id, name = name, yards = yards } end
        end
    end
    return out
end

-- The range steps you have: { { name, yards }, ... } shortest first, one per range.
-- Spells you untick on the Range page are left out.
function Range.Steps()
    local steps, seen = {}, {}
    local d = db()
    local skip = d and d.skip or {}
    for _, s in ipairs(Range.SPELLS) do
        if Known(s.id) and not skip[s.id] then
            local name, yards = SpellRange(s.id, s.yards)
            if name and not seen[yards] then
                seen[yards] = true
                local _, icon = Util.SpellNameIcon(s.id)
                steps[#steps + 1] = { name = name, yards = yards, icon = icon }
            end
        end
    end
    table.sort(steps, function(a, b) return a.yards < b.yards end)
    return steps
end

local function Close(unit)
    if not CheckInteractDistance then return nil end
    local ok, v = pcall(CheckInteractDistance, unit, 2)
    if not ok or not Util.Readable(v) then return nil end
    return v and true or false
end

-- What to show for `unit`, or nil to show nothing:
-- { state = "close" | "near" | "far" | "out", label, lo, hi }
function Range.Band(unit, opts)
    opts = opts or {}
    if not UnitExists(unit) then return nil end
    local ok, enemy = pcall(UnitCanAttack, "player", unit)
    if not ok or not Util.Readable(enemy) or not enemy then return nil end
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    if okD and Util.Readable(dead) and dead then return nil end

    local steps = opts.steps or Range.Steps()
    if #steps == 0 then return nil end
    -- Every step's answer, and the close check.
    local reach, known = {}, false
    for i, st in ipairs(steps) do
        reach[i] = Util.InRange(st.name, unit)
        if reach[i] ~= nil then known = true end
    end
    local close = Close(unit)
    local warn = opts.close ~= false
    local b = { reach = reach, close = close }
    if close and warn then
        b.state, b.label, b.lo, b.hi = "close", "Too close", 0, Range.CLOSE
        return b
    end
    if not known then return nil end
    local lo = (warn and close == false) and Range.CLOSE or 0
    for i, st in ipairs(steps) do
        if reach[i] then
            b.state, b.label, b.lo, b.hi = i == 1 and "near" or "far", st.name, lo, st.yards
            return b
        end
        if reach[i] == false then lo = st.yards end
    end
    b.state, b.label, b.lo = "out", "Out of range", steps[#steps].yards
    return b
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

local function Movable(f, key)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        local d = db()
        if d then d[key] = { p, "UIParent", rp, x, y } end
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

function views.text.Paint(f, b, d)
    f.label:SetText(Range.YardText(b))
    f.label:SetTextColor(Range.Color(b.state))
    f:SetWidth(math.floor(PAD * 2 + (f.label:GetStringWidth() or 50) + 0.5))
    f.halo:SetColor(Range.Glow(b.state))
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
        self.ring:SetAlpha(.55 + .45 * math.abs(math.sin(self.t * 4)))
    end)
    return f
end

function views.ring.Paint(f, b, d)
    local a = b.state == "out" and .45 or .85
    f.ring:SetVertexColor(Range.Color(b.state))
    f.pulse = b.state == "close"
    if not f.pulse then f.ring:SetAlpha(a) end
    f.label:SetText((Range.YardText(b):gsub(" yd", "")))
    f.label:SetTextColor(Range.Color(b.state))
end

-- ---------------------------------------------------------------------------

function Range:Create()
    if self.frames then return end
    self.frames = {}
    for _, st in ipairs(Range.STYLES) do self.frames[st.value] = views[st.value].Create() end
    self.frame = self.frames.text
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
        f:EnableMouse(self.preview and true or false)
    end
    Range.steps = nil
    self:Update()
end

function Range:SpellsChanged() Range.steps = nil end

-- While the Range options page is open, show a sample so you can see and move it.
function Range:SetPreview(on)
    self.preview = on and true or false
    if self.frames then
        for _, f in pairs(self.frames) do f:EnableMouse(self.preview) end
    end
    self:Update()
end

-- A sample band, 20-30 yd: the second step reaches, the first doesn't.
function Range.Sample(steps, warn)
    local mid = steps[2] or steps[1] or { name = "Frostbolt", yards = 30 }
    local reach = {}
    for i = 1, #steps do reach[i] = i >= 2 or #steps == 1 end
    return { state = steps[2] and "far" or "near", label = mid.name, reach = reach, close = false,
        lo = steps[2] and steps[1].yards or (warn and Range.CLOSE or 0), hi = mid.yards }
end

function Range:Update()
    local d = db()
    if not self.frames or not d then return end
    local b
    if d.enabled and (not d.combatOnly or InCombatLockdown() or self.preview) then
        Range.steps = Range.steps or Range.Steps()
        b = Range.Band("target", { steps = Range.steps, close = d.close })
        if not b and self.preview then b = Range.Sample(Range.steps, d.close ~= false) end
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
end
