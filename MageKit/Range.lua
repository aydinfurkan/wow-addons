-- MageKit Range: shows how far your enemy target is, as one of your yard ranges
-- (db.range.bands: 0-8 blue, 8-30 green, 30-35 red, 35+ grey by default), each with its color.
-- The game only tells addons "in range or not" for a spell, an interact check or
-- an item, so distance is known at those edges: 8 and 28 yd, each mage spell's
-- range, and the ranges of some items (5 to 45 yd; you don't need to carry them).
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass

local Range = {}
ns.Range = Range

Range.DEFAULTS = {
    enabled = true,
    combatOnly = false,   -- only show in combat
    showText = true,      -- the yards (text label, or under the half ring)
    glow = true,          -- the soft colored glow
    style = "top",        -- "text", "ring" (under your feet) or "top" (over your head; Furkan's default)
    scale = 1,
    point = { "CENTER", "UIParent", "CENTER", 0, -120 },   -- text
    arcPoint = { "TOP", "UIParent", "CENTER", 0, -82 },    -- half ring under your feet
    topPoint = { "BOTTOM", "UIParent", "CENTER", 0, 100 },  -- upside-down half ring over your head
    novaCount = true,     -- close range counts, each on its own (from enemy nameplates):
    aeCount = true,       --   Frost Nova (8 yd), Arcane Explosion (10 yd), Cone of Cold (8 yd)
    coneCount = false,
    novaPoint = { "CENTER", "UIParent", "CENTER", 0, -65 },   -- (Furkan's spot)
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
    { id = 10,   yards = 30 },  -- Blizzard
    { id = 2120, yards = 30 },  -- Flamestrike
    { id = 2855, yards = 30 },  -- Detect Magic
}
-- Spells that hit around you (no target): shown on the Range page ruler only.
Range.AROUND = {
    { id = 122,   yards = 8, frost = true },  -- Frost Nova (frost: Arctic Reach)
    { id = 1449,  yards = 10 },  -- Arcane Explosion
    { id = 120,   yards = 8, frost = true },  -- Cone of Cold
    { id = 11113, yards = 10 },  -- Blast Wave
}
Range.CLOSE = 8  -- CheckInteractDistance(unit, 2): trade range, 8 yards (allowed on enemies in combat)
Range.FOLLOW = 28 -- CheckInteractDistance(unit, 4): follow range, 28 yards
Range.INTERACT = { [Range.CLOSE] = 2, [Range.FOLLOW] = 4 }

-- Items whose use range the game will check on an enemy, by yards (the same
-- list LibRangeCheck uses for Classic). Any one of a range whose data the
-- client has loaded will do; the player doesn't need to own it.
Range.ITEMS = {
    [5]  = { 8149, 15826, 16308, 17117, 22259, 22432 },
    [10] = { 9606, 9618, 9619, 9620, 9621, 10699, 17626, 17689 },
    [15] = { 4559 },
    [20] = { 1191, 4388, 10645, 13892, 17757, 18209, 22048 },
    [25] = { 13289 },
    [30] = { 835, 1404, 1434, 2091, 3434, 4479, 4941, 17202, 21038, 22206 },
    [35] = { 1399, 1402, 18904 },
    [40] = { 4945, 8348 },
    [45] = { 221316 },
}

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

-- One-click tables for each spec (Range page). 10 yd needs the item check.
local PURPLE, ORANGE, YELLOW = { .75, .55, .95 }, { .95, .62, .30 }, { .95, .80, .40 }
Range.PRESETS = {
    { key = "arcane", text = "Arcane", tip = "Purple to 10 yd (Arcane Explosion), green to 30 (Arcane Missiles), red to 35, grey beyond. Close range: Frost Nova and Arcane Explosion counts.",
      counts = { novaCount = true, aeCount = true },
      bands = { { to = 10, color = PURPLE }, { to = 30, color = GREEN }, { to = 35, color = RED }, { color = GREY } } },
    { key = "fire", text = "Fire", tip = "Orange to 10 yd (Blast Wave), yellow to 20 (Fire Blast), green to 30 (Scorch), red to 35 (Fireball), grey beyond. Close range: Frost Nova count.",
      counts = { novaCount = true },
      bands = { { to = 10, color = ORANGE }, { to = 20, color = YELLOW }, { to = 30, color = GREEN }, { to = 35, color = RED }, { color = GREY } } },
    { key = "frost", text = "Frost", tip = "Blue to 8 yd (Frost Nova, Cone of Cold), green to 30 (Frostbolt), red to 35, grey beyond. Close range: Frost Nova and Cone of Cold counts.",
      counts = { novaCount = true, coneCount = true },
      bands = { { to = 8, color = BLUE }, { to = 30, color = GREEN }, { to = 35, color = RED }, { color = GREY } } },
}

function Range.ApplyPreset(key)
    local d = db()
    if not d then return end
    for _, pr in ipairs(Range.PRESETS) do
        if pr.key == key then
            d.bands = Copy(pr.bands)
            d.bandsVersion = 1
            -- The profile also picks its close range counts.
            for _, c in ipairs(Range.COUNTS or {}) do d[c.key] = pr.counts and pr.counts[c.key] or false end
            return true
        end
    end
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

-- An item of `yards` the client knows, so it can check range with it. Asks
-- for the data of unknown ones and re-reads the edges a moment later.
local asked = {}
function Range.ItemFor(yards)
    local list = Range.ITEMS[yards]
    if not (list and C_Item and C_Item.IsItemInRange) then return nil end
    for _, id in ipairs(list) do
        local cached = (C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id)) or (C_Item.GetItemInfo and C_Item.GetItemInfo(id))
        if cached then return id end
    end
    if not asked[yards] and C_Item.RequestLoadItemDataByID then
        asked[yards] = true
        for _, id in ipairs(list) do C_Item.RequestLoadItemDataByID(id) end
        if C_Timer then C_Timer.After(2, function() Range.edges = nil end) end
    end
    return nil
end

-- The yards where distance can be told: 8 and 28 (interact checks), the
-- range of every mage spell you know and the item ranges.
-- Sorted, each once: { { yards, spell or item } }.
function Range.Edges()
    local edges, seen = {}, {}
    local function add(yards, spell, item)
        if seen[yards] then return end
        seen[yards] = true
        edges[#edges + 1] = { yards = yards, spell = spell, item = item }
    end
    if CheckInteractDistance then add(Range.CLOSE) add(Range.FOLLOW) end
    for _, s in ipairs(Range.SPELLS) do
        if Known(s.id) then
            local name, yards = SpellRange(s.id, s.yards)
            if name then add(yards, name) end
        end
    end
    for yards in pairs(Range.ITEMS) do
        local id = Range.ItemFor(yards)
        if id then add(yards, nil, id) end
    end
    table.sort(edges, function(a, b) return a.yards < b.yards end)
    return edges
end

local function ItemInRange(item, unit)
    local ok, v = pcall(C_Item.IsItemInRange, item, unit)
    if not ok or not Util.Readable(v) or v == nil then return nil end
    return v and true or false
end

local function Check(unit, e)
    if e.spell then return Util.InRange(e.spell, unit) end
    if e.item then return ItemInRange(e.item, unit) end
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
-- Three looks (db.range.style): "text" a glass label with the yard band under
-- your character, "ring" a soft half ring under your feet, "top" the same half
-- ring upside down over your head. Each is its own frame with its own saved position.
-- ---------------------------------------------------------------------------

Range.STYLES = {
    { value = "text", text = "Range text" },
    { value = "ring", text = "Half ring" },
    { value = "top", text = "Half ring above" },
}

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local H, PAD = 26, 12
local views = { text = {}, ring = {}, top = {} }
Range.views = views

-- Where a frame sits as its default anchor (text: its center, ring: its top,
-- top ring: its bottom)
-- from the middle of the screen.
function Range.PointOf(f)
    local key = f.pointKey
    local def = Range.DEFAULTS[key]
    local fs = f:GetEffectiveScale() or 1
    local us = UIParent:GetEffectiveScale() or 1
    local ux, uy = UIParent:GetCenter()
    local x, y = f:GetCenter()
    if def[1] == "TOP" then y = f:GetTop() elseif def[1] == "BOTTOM" then y = f:GetBottom() end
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
    if key == "topPoint" then
        f.moveHint:SetPoint("BOTTOM", f, "TOP", 0, 18)
    else
        f.moveHint:SetPoint("TOP", f, "BOTTOM", 0, key == "arcPoint" and -18 or -6)
    end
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
    ns.Theme.Decorate(f, { scale = .8 })   -- (Paint colors the panel)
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

-- (`up`: the top half instead, an upside-down U over your head, yards above it)
local function RingCreate(name, up)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(ARC_W, ARC_H)
    f:SetFrameStrata("LOW")
    f.up = up
    f.ring = f:CreateTexture(nil, "ARTWORK")
    f.ring:SetAllPoints()
    f.ring:SetTexture(MEDIA .. "Circle")
    f.ring:SetTexCoord(0, 1, up and 0 or 0.5, up and 0.5 or 1)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if up then
        f.label:SetPoint("BOTTOM", f, "TOP", 0, -4)
    else
        f.label:SetPoint("TOP", f, "BOTTOM", 0, 4)
    end
    Movable(f, up and "topPoint" or "arcPoint")
    -- Pulses while the target is too close.
    f:SetScript("OnUpdate", function(self, elapsed)
        if not self.pulse then return end
        self.t = (self.t or 0) + (elapsed or 0)
        self.ring:SetAlpha(.35 + .3 * (0.5 + 0.5 * math.sin(self.t * 3)))
    end)
    return f
end
function views.ring.Create() return RingCreate("MageKitRangeRing") end
function views.top.Create() return RingCreate("MageKitRangeRingTop", true) end

function views.ring.Paint(f, b, d)
    local c = b.color
    local a = b.hi and .6 or .35
    f.ring:SetTexture(MEDIA .. (d.glow ~= false and "Circle" or "CircleLine"))
    f.ring:SetTexCoord(0, 1, f.up and 0 or 0.5, f.up and 0.5 or 1)
    f.ring:SetVertexColor(c[1], c[2], c[3])
    f.pulse = b.close
    if not f.pulse then f.ring:SetAlpha(a) end
    f.label:SetText((Range.YardText(b):gsub(" yd", "")))
    f.label:SetShown(d.showText ~= false)
    f.label:SetTextColor(c[1], c[2], c[3])
end
views.top.Paint = views.ring.Paint

-- Close range count -----------------------------------------------------------------
-- How many enemies are within Frost Nova and Cone of Cold range, read from
-- their nameplates: the game only gives addons enemies it shows a nameplate for.
Range.NAMEPLATES = 40

-- Arctic Reach (Frost talent): Frost Nova and Cone of Cold reach 10% / 20% further.
-- Rank 1 = 8.8 yd, rank 2 = 9.6 yd. Addons can only test 8 or 10 yd, so rank 2
-- uses the 10 yd check, rank 1 stays on 8.
Range.ARCTIC_REACH = { 16757, 16758 }  -- rank 1, rank 2

function Range.ArcticReachRank()
    if Known(Range.ARCTIC_REACH[2]) then return 2 end
    if Known(Range.ARCTIC_REACH[1]) then return 1 end
    -- Talent passives aren't always "known" spells: look in the talent tree by name.
    if GetTalentInfo and GetNumTalentTabs and GetNumTalents then
        local want = Util.SpellNameIcon(Range.ARCTIC_REACH[1]) or "Arctic Reach"
        for tab = 1, GetNumTalentTabs() or 0 do
            for i = 1, GetNumTalents(tab) or 0 do
                local ok, name, _, _, _, rank = pcall(GetTalentInfo, tab, i)
                if ok and name == want then return tonumber(rank) or 0 end
            end
        end
    end
    return 0
end

-- Frost Nova / Cone of Cold reach in measurable yards: 8, or 10 with Arctic Reach 2/2.
-- Read at most every 5 s (talents rarely change).
function Range.FrostReach()
    local now = GetTime and GetTime() or 0
    if not Range.reachAt or now - Range.reachAt > 5 or now < Range.reachAt then
        Range.reachAt = now
        Range.reach = Range.ArcticReachRank() >= 2 and 10 or 8
    end
    return Range.reach
end

-- Living enemy nameplates within 8 yd (the trade-range check) and 10 yd (an item
-- check). ten is nil when the game gives no 10 yd check. Cone of Cold is a cone in
-- front of you: this counts all around.
function Range.CountClose()
    local eight, ten = 0, nil
    local tenItem = Range.ItemFor(10)
    if tenItem then ten = 0 end
    for i = 1, Range.NAMEPLATES do
        local u = "nameplate" .. i
        if UnitExists(u) and UnitCanAttack("player", u) and not UnitIsDeadOrGhost(u) then
            if CheckInteractDistance then
                local ok, near = pcall(CheckInteractDistance, u, Range.INTERACT[Range.CLOSE])
                if ok and Util.Readable(near) and near then eight = eight + 1 end
            end
            if tenItem and ItemInRange(tenItem, u) then ten = ten + 1 end
        end
    end
    return eight, ten
end

local FROST_NOVA, ARCANE_EXPLOSION, CONE_OF_COLD = 122, 1449, 120
-- The parts of the count label, in order: spell, its setting, which count it shows.
Range.COUNTS = {
    { spell = FROST_NOVA, key = "novaCount", yards = 8, frost = true },  -- frost: Arctic Reach
    { spell = ARCANE_EXPLOSION, key = "aeCount", yards = 10 },
    { spell = CONE_OF_COLD, key = "coneCount", yards = 8, frost = true },
}

function Range.AnyCount(d)
    for _, c in ipairs(Range.COUNTS) do if d[c.key] then return true end end
    return false
end

-- One glass label, one part per switched-on spell: [icon] N  [icon] N ...
function Range.CreateCount()
    local f = CreateFrame("Frame", "MageKitNovaCount", UIParent)
    f:SetSize(100, H)
    f:SetFrameStrata("MEDIUM")
    f.panel = Glass.Panel(f)
    f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    f.halo = Glass.Halo(f)
    f.halo:SetAllPoints(f)
    f.parts = {}
    for i, c in ipairs(Range.COUNTS) do
        local part = { spell = c.spell }
        part.icon = f:CreateTexture(nil, "ARTWORK")
        part.icon:SetSize(H - 8, H - 8)
        part.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Glass.RoundIcon(f, part.icon)
        part.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        part.label:SetPoint("LEFT", part.icon, "RIGHT", 4, 0)
        f.parts[i] = part
    end
    Movable(f, "novaPoint")
    ns.Theme.Decorate(f, { scale = .8, paint = function()
        f.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], H)
    end })
    return f
end

local FALLBACK_ICON = { [FROST_NOVA] = "Interface\\Icons\\Spell_Frost_FrostNova", [CONE_OF_COLD] = "Interface\\Icons\\Spell_Frost_Glacier",
    [ARCANE_EXPLOSION] = "Interface\\Icons\\Spell_Nature_WispSplode" }

-- counts[i]: the number for Range.COUNTS[i], or nil to leave that part out.
function Range.PaintCount(f, counts, d)
    local c = Range.Bands()[1].color
    local x = 6
    for i, part in ipairs(f.parts) do
        local n = counts[i]
        local show = n ~= nil and n > 0
        part.icon:SetShown(show)
        part.label:SetShown(show)
        if show then
            local _, icon = Util.SpellNameIcon(part.spell)
            part.icon:SetTexture(icon or FALLBACK_ICON[part.spell])
            part.icon:ClearAllPoints()
            part.icon:SetPoint("LEFT", f, "LEFT", x, 0)
            part.label:SetText(tostring(n))
            part.label:SetTextColor(c[1], c[2], c[3])
            x = x + (H - 8) + 4 + (part.label:GetStringWidth() or 10) + 10
        end
    end
    f:SetWidth(math.floor(x - 10 + PAD - 6 + 6 + 0.5))
    f.halo:SetColor(c[1], c[2], c[3], .45)
    f.halo:SetShown(d.glow ~= false)
    f.counts = counts
    f.nova, f.ae, f.cone = counts[1], counts[2], counts[3]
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
        self.counter.moveHint:SetShown(self.unlocked and db() and Range.AnyCount(db()) and true or false)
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
        local counts, any = {}, false
        if Range.AnyCount(d) then
            local eight, ten = Range.CountClose()
            local sample = (self.preview or self.unlocked) and eight == 0 and (ten or 0) == 0
            local reach = Range.FrostReach()
            for i, c in ipairs(Range.COUNTS) do
                if d[c.key] then
                    local yards = c.frost and reach or c.yards
                    -- No 10 yd check in this game: Arctic Reach falls back to 8.
                    if yards == 10 and c.frost and ten == nil then yards = 8 end
                    local n
                    if sample then n = yards == 8 and 2 or 3
                    elseif yards == 8 then n = eight
                    else n = ten end
                    if n and n > 0 then counts[i] = n any = true end
                end
            end
        end
        if any then
            Range.PaintCount(cf, counts, d)
            cf:Show()
        else
            cf:Hide()
        end
    end
end
