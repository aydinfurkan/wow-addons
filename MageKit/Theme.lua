-- MageKit themes: the engine. A theme is a table in Themes.lua (colors, a strip
-- along the top of the Glass boxes, lights, falling bits, a logo...);
-- this file puts the chosen one on every box. Only looks: nothing here changes
-- what a button does. db.theme = "default" (MageKit's own look) or a theme's key,
-- nil until the player picks one: then it is Theme.DEFAULT.
local _, ns = ...
local Glass = ns.Glass
local Util = ns.Util
local Effects = ns.Effects

-- DEFAULT: what everyone sees who hasn't picked. Set it to "default" when the season is over.
local Theme = { DEFAULT = "christmas", LIST = {}, BY_KEY = {} }   -- Theme.current: the theme showing, nil = the default look
ns.Theme = Theme

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"

-- Sizes in game units; every theme's textures use them (see Themes.lua).
local TILE, CAP, EDGE, OVER = 48, 12, 6, 1.5   -- top strip's tile, end piece, box edge inside it, reach past the side
local SWAG, SAG, WIRE_TOP = 24, 3, 1           -- one swag of the light string, how deep it hangs
local BULB_W = 6.5
local WHITE, GREY, GOLD, GOLD_SNOW = { 1, 1, 1 }, { .8, .8, .85 }, { 1, .76, .20 }, { 1, .86, .48 }
local max = math.max

-- ---------------------------------------------------------------------------
-- Which theme
-- ---------------------------------------------------------------------------

-- Adds a theme (see Themes.lua for the fields).
function Theme.Register(t)
    Theme.LIST[#Theme.LIST + 1] = t
    Theme.BY_KEY[t.key] = t
end

-- The saved choice; a theme that no longer exists counts as the default look.
function Theme.Choice()
    local c = ns.db and ns.db.theme or Theme.DEFAULT
    return Theme.BY_KEY[c or ""] and c or "default"
end

-- What the picker offers: { { value, text }, ... }
function Theme.Choices()
    local out = { { value = "default", text = "Default" } }
    for _, t in ipairs(Theme.LIST) do out[#out + 1] = { value = t.key, text = t.name } end
    return out
end

-- MageKit's own colors, for whatever a theme leaves alone.
local OWN = {}
for k, v in pairs(Glass.colors) do OWN[k] = v end

-- ---------------------------------------------------------------------------
-- Decorations
-- ---------------------------------------------------------------------------

local decos, logos = {}, {}
local ShowLook   -- below

-- A frame's size, or nil while the game keeps it secret.
local function Size(f, method)
    local v = f[method](f)
    if type(v) == "number" and Util.Readable(v) and v > 0 then return v end
end

local function Top(d, scale)
    local function tex()
        return d:CreateTexture(nil, "OVERLAY")
    end
    local cap, up, over = CAP * scale, EDGE * scale, OVER * scale
    d.left, d.right, d.top = tex(), tex(), tex()
    d.left:SetSize(cap, cap)
    d.left:SetPoint("TOPLEFT", -over, up)
    d.right:SetSize(cap, cap)
    d.right:SetPoint("TOPRIGHT", over, up)
    d.right:SetTexCoord(1, 0, 0, 1)
    d.top:SetPoint("TOPLEFT", cap - over, up)
    d.top:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT", over - cap, up - cap)
end

local function Lights(d)
    local l = CreateFrame("Frame", nil, d)
    l:SetHeight(CAP)
    l.wire = l:CreateTexture(nil, "ARTWORK")
    l.wire:SetAllPoints()
    l.deco, l.bulbs, l.picked, l.before = d, {}, {}, {}
    -- In combat clicks go through the bulbs.
    l:SetScript("OnEvent", function(self, event)
        for _, b in ipairs(self.bulbs) do b.hit:EnableMouse(event == "PLAYER_REGEN_ENABLED") end
    end)
    l:RegisterEvent("PLAYER_REGEN_DISABLED")
    l:RegisterEvent("PLAYER_REGEN_ENABLED")
    d.lights = l
end

-- Bulb i's color: its number, or 0 for off. l.picked holds the ones you clicked;
-- l.all is set while they all have one color, so new bulbs of a wider box join in.
local function BulbColor(l, i)
    return l.picked[i] or l.all or (i - 1) % #Theme.current.lights.colors + 1
end

local function PaintBulb(l, i, combat)
    local b, look = l.bulbs[i], Theme.current.lights
    local pick = BulbColor(l, i)
    local c = look.colors[max(1, pick)]
    b.off = pick == 0
    local dim = (b.off and .3) or (combat and .45) or 1
    if b.off then c = GREY elseif l.deco.golden then c = GOLD end
    b.tex:SetVertexColor(c[1] * dim, c[2] * dim, c[3] * dim)
    b.glow:SetVertexColor(c[1], c[2], c[3])
    if b.off or combat then b.glow:SetAlpha(0) end
end

-- The color all lights have (0 = all off), or nil.
local function OneColor(l)
    local first = l.count and l.count > 0 and BulbColor(l, 1)
    for i = 2, l.count or 0 do
        if BulbColor(l, i) ~= first then return nil end
    end
    return first or nil
end

-- Click a bulb: the next color. Right click: off, or on again.
local function ClickBulb(hit, button)
    local l, i = hit.lights, hit.i
    local look = Theme.current and Theme.current.lights
    if not look or InCombatLockdown() then return end
    local pick = BulbColor(l, i)
    if button == "RightButton" then
        if pick == 0 then pick = l.before[i] or (i - 1) % #look.colors + 1 else l.before[i] = pick pick = 0 end
    else
        pick = pick % #look.colors + 1
    end
    for n = 1, l.count do l.picked[n] = n == i and pick or BulbColor(l, n) end
    l.all = OneColor(l)
    l.bulbs[i].glow:SetAlpha(.9)
    PaintBulb(l, i)
    local d = l.deco
    local dark = Effects.Fright(d.effect)
    ShowLook(d)
    -- The figure likes a new effect, and light after the dark.
    if d.effect and d.figure and not Effects.Fright(d.effect) and (d.effect.new or dark) then d.figure:Cheer() end
end

local function BulbHit(l, i, tex)
    local hit = CreateFrame("Button", nil, l)
    hit.lights, hit.i = l, i
    hit:SetSize(SWAG / 2, 11)
    hit:SetPoint("CENTER", tex, "CENTER")
    hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hit:SetScript("OnClick", ClickBulb)
    hit:EnableMouse(not InCombatLockdown())
    return hit
end

-- `count` bulbs, half a swag apart: at the low points and where the string is tied up.
local function LayBulbs(l, width, look)
    l.wire:SetTexture(MEDIA .. look.wire, "REPEAT", "CLAMP")
    local swags = math.max(1, math.floor(width / SWAG + .5))
    l.wire:SetTexCoord(0, swags, 0, 1)
    local count, step = swags * 2 - 1, width / (swags * 2)
    l.count = count
    for i = 1, math.max(count, #l.bulbs) do
        local b = l.bulbs[i]
        if not b and i <= count then
            b = {}
            b.glow = l:CreateTexture(nil, "ARTWORK", nil, 1)
            b.glow:SetSize(20, 20)
            b.glow:SetBlendMode("ADD")
            b.tex = l:CreateTexture(nil, "ARTWORK", nil, 2)
            b.tex:SetSize(BULB_W, BULB_W)
            b.glow:SetPoint("CENTER", b.tex, "CENTER", 0, -1)
            b.hit = BulbHit(l, i, b.tex)
            l.bulbs[i] = b
        end
        local show = i <= count
        b.tex:SetShown(show)
        b.glow:SetShown(show)
        b.hit:SetShown(show)
        if show then
            b.tex:SetTexture(MEDIA .. look.bulb)
            b.glow:SetTexture(MEDIA .. look.glow)
            PaintBulb(l, i)
            b.tex:ClearAllPoints()
            b.tex:SetPoint("TOP", l, "TOPLEFT", i * step, -(WIRE_TOP + (i % 2 == 1 and SAG or 0)) + .3)
        end
    end
end

-- What falls (snowflakes, leaves...) belongs to the box itself, under its icon and text.
local function Flakes(d, frame, count)
    d.flakes = {}
    local function scatter(n) return (math.sin(n) * 9973) % 1 end   -- looks random, the same every login
    for i = 1, count do
        local big = i % 3 == 0
        local t = frame:CreateTexture(nil, "BORDER", nil, 1)
        local size = big and 6 or 3 + i % 2
        t:SetSize(size, size)
        t:Hide()
        d.flakes[i] = { tex = t, big = big, x = scatter(i * 12.99), y = (i - scatter(i * 78.23)) / count, speed = 5 + (i * 2.7) % 4, sway = 2 + i % 3,
                        phase = i * 1.9, alpha = big and .45 or .6 }
    end
end

local function MoveFlakes(d, elapsed)
    local w, h = d.w - 8, d.h - 4
    for _, k in ipairs(d.flakes) do
        k.y = k.y + k.speed * elapsed / h
        if k.y > 1 then k.y = k.y % 1 k.x = (k.x + .618) % 1 end
        local sway = math.sin(d.time * .8 + k.phase) * k.sway
        local x = math.max(0, math.min(w, k.x * w + sway))
        k.tex:SetPoint("CENTER", d, "TOPLEFT", 4 + x, -2 - k.y * h)
        k.tex:SetAlpha(k.alpha * math.min(1, k.y * 5, (1 - k.y) * 5))   -- fades in and out at the edges
    end
end

local function Animate(d, elapsed)
    if InCombatLockdown() or d.look == "combat" then return end   -- nothing moves in a fight
    d.wait = (d.wait or 0) + (elapsed or 0)
    if d.wait < .033 then return end
    local dt = math.min(d.wait, .2)
    d.wait, d.time = 0, d.time + dt
    if d.flakes and d.falling then MoveFlakes(d, dt) end
    if d.effect then Effects.Move(d.effect, dt) end
    if d.figure then
        d.figure:Scare(Effects.Fright(d.effect))
        d.figure:Watch(dt)
    end
    if d.lights and Theme.current and Theme.current.lights then
        for i, b in ipairs(d.lights.bulbs) do
            if not b.off then b.glow:SetAlpha(d.effect and Effects.Bulb(d.effect, i) or .55 + .35 * math.sin(d.time * 1.7 + i * 2.1)) end
        end
    end
end

-- The theme's small character, standing on the strip near the top right corner,
-- its feet sunk a little into the snow.
-- It moves when you touch it (Figure.lua).
-- A golden snowball hit the box: all of it is gold until the splat melts.
local function Gild(d, on)
    d.golden = on
    if d.paint then d.paint() end
    local t = Theme.current
    local snow = on and GOLD_SNOW or WHITE
    for _, p in ipairs({ d.left, d.right, d.top }) do p:SetVertexColor(snow[1], snow[2], snow[3]) end
    local c = on and GOLD or t and t.falling and t.falling.color or WHITE
    for _, k in ipairs(d.flakes or {}) do k.tex:SetVertexColor(c[1], c[2], c[3]) end
    ShowLook(d)
end

local function Figure(d, size)
    d.figure = ns.Figure.New(d, size)
    d.figure.gild = function(on) Gild(d, on) end
    d.figure:SetPoint("BOTTOM", d, "TOPRIGHT", -size * .55, .5 * d.topScale)
end

-- Fits the strip and the lights to the box's width.
local function Fit(d)
    local t = Theme.current
    if not t then return end
    local w = Size(d, "GetWidth") or d.hint or 160
    d.w, d.h = w, Size(d, "GetHeight") or 36
    local middle = math.max(1, w - 2 * (CAP - OVER) * d.topScale)
    d.top:SetTexCoord(0, math.max(1, math.floor(middle / (TILE * d.topScale) + .5)), 0, 1)
    if d.lights and t.lights then LayBulbs(d.lights, w - 2 * Glass.RADIUS, t.lights) end
end

function ShowLook(d)
    local t = Theme.current
    local combat, normal = d.look == "combat", (d.look or "normal") == "normal"
    -- All lights in one color, or all off: its effect, also with All set.
    local lights = d.lights and t and t.lights
    local effect = lights and lights.effects and not combat and d:IsShown() and lights.effects[OneColor(d.lights) or -1] or nil
    if d.effect then d.effect.new = Effects.Set(d.effect, effect) end
    d.falling = (t and t.falling and normal and not (effect and not Effects.KINDS[effect.kind].flakes)) and true or false
    for _, k in ipairs(d.flakes or {}) do k.tex:SetShown(d.falling) end
    if d.lights and t and t.lights then
        -- In combat the lights go out, like the rest of the box.
        for i in ipairs(d.lights.bulbs) do PaintBulb(d.lights, i, combat) end
    end
end

-- Puts the current theme's textures on a box, or takes everything off.
local function ApplyDeco(d)
    local t = Theme.current
    if d.paint then d.paint() end
    d:SetShown(t ~= nil and not (d.hidden and d.hidden()))
    if t then
        for _, p in ipairs({ d.left, d.right, d.top }) do
            p:SetShown(t.top ~= nil)
            if t.top then p:SetTexture(MEDIA .. (p == d.top and t.top.tile or t.top.cap), "REPEAT", "CLAMP") end
        end
        if d.lights then d.lights:SetShown(t.lights ~= nil) end
        if d.figure and d.figure.worn ~= t then
            d.figure.worn = t
            d.figure:Wear(t.figure)
        end
        if d.lights and d.lights.worn ~= t then d.lights.worn, d.lights.picked, d.lights.before, d.lights.all = t, {}, {}, nil end
        if t.falling then
            local c = d.golden and GOLD or t.falling.color or WHITE
            for _, k in ipairs(d.flakes or {}) do
                k.tex:SetTexture(MEDIA .. (k.big and t.falling.big or t.falling.small))
                k.tex:SetVertexColor(c[1], c[2], c[3])
            end
        end
        Fit(d)
    elseif d.figure then
        d.figure:Rest()
    end
    ShowLook(d)
end

-- Puts the theme on a Glass box. opts:
--   scale   size of the strip along the top (1)
--   lights  a string of lights along the bottom
--   flakes  how many bits fall behind the content
--   figure  size of the small character on the top right corner
--   paint   colors the box again (called when the theme changes)
--   hidden  returns true while this box should have no decorations
function Theme.Decorate(frame, opts)
    local d = CreateFrame("Frame", nil, frame)
    d:SetAllPoints(frame)
    if d.EnableMouse then d:EnableMouse(false) end
    d.topScale, d.paint, d.hidden, d.time = opts.scale or 1, opts.paint, opts.hidden, 0
    Top(d, d.topScale)
    if opts.lights then Lights(d) Theme.Below(d, frame) end
    if opts.figure then Figure(d, opts.figure) end
    if opts.flakes then Flakes(d, frame, opts.flakes) end
    if opts.lights and opts.flakes then d.effect = Effects.New(d, frame, opts.flakes) end
    d:SetScript("OnSizeChanged", function(self) if Theme.current then Fit(self) ShowLook(self) end end)
    if opts.lights or opts.flakes then d:SetScript("OnUpdate", Animate) end
    decos[#decos + 1] = d
    frame.deco = d
    ApplyDeco(d)
    return d
end

-- Hangs the lights under `bottom` (the box, or the row joined to it).
function Theme.Below(d, bottom)
    if not (d and d.lights) then return end
    d.lights:ClearAllPoints()
    d.lights:SetPoint("TOPLEFT", bottom, "BOTTOMLEFT", Glass.RADIUS, WIRE_TOP)
    d.lights:SetPoint("TOPRIGHT", bottom, "BOTTOMRIGHT", -Glass.RADIUS, WIRE_TOP)
end

-- The box's look: "normal", "set" (All set: no flakes) or "combat" (lights out).
function Theme.SetLook(d, look)
    if not d or d.look == look then return end
    local was = d.look
    d.look = look
    ShowLook(d)
    if look == "set" and was == "normal" and d.figure and Theme.current then d.figure:Cheer() end
end

local function LogoFile()
    local t = Theme.current
    return t and t.logo and MEDIA .. t.logo or ns.Welcome.LOGO
end

-- A texture that shows the MageKit logo.
function Theme.Logo(tex)
    logos[#logos + 1] = tex
    tex:SetTexture(LogoFile())
end

-- Puts the wanted theme on everything.
function Theme:Apply()
    local t = Theme.BY_KEY[Theme.Choice()]
    if t == nil and Theme.current == nil then return end
    Theme.current = t
    for k, v in pairs(OWN) do Glass.colors[k] = t and t.colors and t.colors[k] or v end
    for _, d in ipairs(decos) do ApplyDeco(d) end
    for _, l in ipairs(logos) do l:SetTexture(LogoFile()) end
end
