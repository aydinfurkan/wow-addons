-- MageKit Range: a small Glass label that says how far your enemy target is,
-- as the shortest-range mage spell that reaches it plus a yard band:
-- "Too close 0-8 yd", "Fire Blast 10-20 yd", "Frostbolt 20-30 yd", "Out of range 35+ yd".
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass

local Range = {}
ns.Range = Range

Range.DEFAULTS = {
    enabled = true,
    combatOnly = false,   -- only show in combat
    yards = true,         -- show the yard band next to the spell
    close = true,         -- "Too close" under 8 yards (inside Frost Nova)
    scale = 1,
    point = { "CENTER", "UIParent", "CENTER", 0, -120 },
}

-- Spells that measure range, shortest first. Same range: the first one names the band.
-- (rank 1 id, its usual range in yards; the game's own range wins when it has one)
Range.SPELLS = {
    { id = 2136, yards = 20 },  -- Fire Blast
    { id = 116,  yards = 30 },  -- Frostbolt
    { id = 5143, yards = 30 },  -- Arcane Missiles
    { id = 2948, yards = 30 },  -- Scorch
    { id = 118,  yards = 30 },  -- Polymorph
    { id = 133,  yards = 35 },  -- Fireball
}
Range.CLOSE = 8  -- CheckInteractDistance(unit, 2): trade range, 8 yards (allowed on enemies in combat)

local COLORS = {
    close = { text = { .94, .63, .58 }, glow = { .86, .35, .31, .45 } },
    near  = { text = { .65, .91, .69 }, glow = { .35, .80, .47, .40 } },
    far   = { text = { .95, .82, .48 }, glow = { .92, .76, .33, .40 } },
    out   = { text = { .94, .63, .58 }, glow = { .86, .35, .31, .45 } },
}
Range.COLORS = COLORS

local function db() return ns.db and ns.db.range end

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

-- The range steps you have: { { name, yards }, ... } shortest first, one per range.
function Range.Steps()
    local steps, seen = {}, {}
    for _, s in ipairs(Range.SPELLS) do
        if Known(s.id) then
            local name, yards = SpellRange(s.id, s.yards)
            if name and not seen[yards] then
                seen[yards] = true
                steps[#steps + 1] = { name = name, yards = yards }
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
    local warn = opts.close ~= false
    local close
    if warn then close = Close(unit) end
    if close then
        return { state = "close", label = "Too close", lo = 0, hi = Range.CLOSE }
    end
    local known, lo = false, (close == false) and Range.CLOSE or 0
    for i, s in ipairs(steps) do
        local r = Util.InRange(s.name, unit)
        if r ~= nil then known = true end
        if r then
            return { state = i == 1 and "near" or "far", label = s.name, lo = lo, hi = s.yards }
        end
        if r == false then lo = s.yards end
    end
    if not known then return nil end
    return { state = "out", label = "Out of range", lo = steps[#steps].yards }
end

function Range.YardText(b)
    if not b.hi then return b.lo .. "+ yd" end
    return b.lo .. "-" .. b.hi .. " yd"
end

-- ---------------------------------------------------------------------------
-- The label
-- ---------------------------------------------------------------------------

local H, PAD, GAP = 26, 12, 7

function Range:Create()
    if self.frame then return end
    local f = CreateFrame("Frame", "MageKitRange", UIParent)
    f:SetSize(120, H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f.panel = Glass.Panel(f)
    f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    f.halo = Glass.Halo(f)
    f.halo:SetAllPoints(f)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("LEFT", PAD, 0)
    f.yards = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.yards:SetPoint("LEFT", f.label, "RIGHT", GAP, 0)
    local sub = Glass.text.sub
    f.yards:SetTextColor(sub[1], sub[2], sub[3])
    -- Shift+drag moves it.
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        local d = db()
        if d then d.point = { p, "UIParent", rp, x, y } end
    end)
    f:Hide()
    self.frame = f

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

-- Settings changed: position, size, on/off.
function Range:Apply()
    local f, d = self.frame, db()
    if not f or not d then return end
    f:SetScale(d.scale or 1)
    f:ClearAllPoints()
    local p = d.point or Range.DEFAULTS.point
    f:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    -- Movable with the mouse only while the options page shows it.
    f:EnableMouse(self.preview and true or false)
    self.steps = nil
    self:Update()
end

function Range:SpellsChanged() self.steps = nil end

-- While the Range options page is open, show a sample so you can see and move it.
function Range:SetPreview(on)
    self.preview = on and true or false
    if self.frame then self.frame:EnableMouse(self.preview) end
    self:Update()
end

function Range:Paint(b)
    local f, d = self.frame, db()
    local c = COLORS[b.state]
    f.label:SetText(b.label)
    f.label:SetTextColor(c.text[1], c.text[2], c.text[3])
    local showYards = d.yards ~= false
    f.yards:SetText(showYards and Range.YardText(b) or "")
    f.yards:SetShown(showYards)
    local w = PAD * 2 + (f.label:GetStringWidth() or 60)
    if showYards then w = w + GAP + (f.yards:GetStringWidth() or 40) end
    f:SetWidth(math.floor(w + 0.5))
    f.halo:SetColor(c.glow[1], c.glow[2], c.glow[3], c.glow[4])
    f:Show()
end

function Range:Update()
    local f, d = self.frame, db()
    if not f or not d then return end
    local b
    if d.enabled and (not d.combatOnly or InCombatLockdown() or self.preview) then
        self.steps = self.steps or Range.Steps()
        b = Range.Band("target", { steps = self.steps, close = d.close })
    end
    if not b and self.preview and d.enabled then
        local s = self.steps or Range.Steps()
        local mid = s[2] or s[1] or { name = "Frostbolt", yards = 30 }
        local first = (d.close ~= false) and Range.CLOSE or 0
        b = { state = s[2] and "far" or "near", label = mid.name, lo = s[2] and s[1].yards or first, hi = mid.yards }
    end
    self.band = b
    if b then self:Paint(b) else f:Hide() end
end
