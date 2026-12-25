-- MageKit themes: the engine. A theme is a table in Themes.lua (colors, a strip
-- along the top of the Glass boxes, lights, icicles, falling bits, a logo...);
-- this file puts the chosen one on every box. Only looks: nothing here changes
-- what a button does. db.theme = "default" (MageKit's own look) or a theme's key.
local _, ns = ...
local Glass = ns.Glass
local Util = ns.Util

local Theme = { DEFAULT = "default", LIST = {}, BY_KEY = {} }   -- Theme.current: the theme showing, nil = the default look
ns.Theme = Theme

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"

-- Sizes in game units; every theme's textures use them (see Themes.lua).
local TILE, CAP, EDGE, OVER = 48, 12, 6, 1.5   -- top strip's tile, end piece, box edge inside it, reach past the side
local SWAG, SAG, WIRE_TOP = 24, 3, 1           -- one swag of the light string, how deep it hangs
local BULB_W = 6.5
local WHITE = { 1, 1, 1 }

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
    local c = ns.db and ns.db.theme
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
    l.hang = l:CreateTexture(nil, "ARTWORK")
    l.hang:SetAllPoints()
    l.bulbs = {}
    d.lights = l
end

-- Icicles share the lights' frame: both hang from the bottom edge.
local function LayHang(l, width, look)
    l.hang:SetTexture(MEDIA .. look.tile, "REPEAT", "CLAMP")
    l.hang:SetTexCoord(0, math.max(1, math.floor(width / TILE + .5)), 0, 1)
end

-- Frost in the top right corner, on the box itself, under its text.
local function Corner(d, frame, size)
    d.corner = frame:CreateTexture(nil, "BORDER")
    d.corner:SetSize(size, size)
    d.corner:SetPoint("TOPRIGHT")
    d.corner:Hide()
end

-- `count` bulbs, half a swag apart: at the low points and where the string is tied up.
local function LayBulbs(l, width, look)
    l.wire:SetTexture(MEDIA .. look.wire, "REPEAT", "CLAMP")
    local swags = math.max(1, math.floor(width / SWAG + .5))
    l.wire:SetTexCoord(0, swags, 0, 1)
    local count, step = swags * 2 - 1, width / (swags * 2)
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
            l.bulbs[i] = b
        end
        local show = i <= count
        b.tex:SetShown(show)
        b.glow:SetShown(show)
        if show then
            local c = look.colors[(i - 1) % #look.colors + 1]
            b.color = c
            b.tex:SetTexture(MEDIA .. look.bulb)
            b.tex:SetVertexColor(c[1], c[2], c[3])
            b.glow:SetTexture(MEDIA .. look.glow)
            b.glow:SetVertexColor(c[1], c[2], c[3])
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
    if d.lights and Theme.current and Theme.current.lights then
        for i, b in ipairs(d.lights.bulbs) do
            b.glow:SetAlpha(.55 + .35 * math.sin(d.time * 1.7 + i * 2.1))
        end
    end
end

-- The theme's small character: "side" stands right of the box, feet level with
-- its bottom; "top" stands on the strip, near the right corner.
local function Figure(d, place, size)
    local t = d:CreateTexture(nil, "OVERLAY", nil, 1)
    t:SetSize(size, size)
    if place == "side" then
        t:SetPoint("BOTTOMLEFT", d, "BOTTOMRIGHT", -1, -2)
    else
        t:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT", -24, 0)
    end
    d.figure = t
end

-- Fits the strip and the lights to the box's width.
local function Fit(d)
    local t = Theme.current
    if not t then return end
    local w = Size(d, "GetWidth") or d.hint or 160
    d.w, d.h = w, Size(d, "GetHeight") or 36
    local middle = math.max(1, w - 2 * (CAP - OVER) * d.topScale)
    d.top:SetTexCoord(0, math.max(1, math.floor(middle / (TILE * d.topScale) + .5)), 0, 1)
    if d.lights then
        if t.lights then LayBulbs(d.lights, w - 2 * Glass.RADIUS, t.lights) end
        if t.hang then LayHang(d.lights, w - 2 * Glass.RADIUS, t.hang) end
    end
end

local function ShowLook(d)
    local t = Theme.current
    local combat, normal = d.look == "combat", (d.look or "normal") == "normal"
    d.falling = (t and t.falling and normal) and true or false
    for _, k in ipairs(d.flakes or {}) do k.tex:SetShown(d.falling) end
    -- (All set has no panel to freeze over, and its counts reach the corner)
    if d.corner then d.corner:SetShown(t and t.corner and d.look ~= "set" and true or false) end
    if d.lights and t and t.lights then
        -- In combat the lights go out, like the rest of the box.
        for _, b in ipairs(d.lights.bulbs) do
            local c = combat and .45 or 1
            b.tex:SetVertexColor(b.color[1] * c, b.color[2] * c, b.color[3] * c)
            if combat then b.glow:SetAlpha(0) end
        end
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
        if d.lights then
            d.lights.wire:SetShown(t.lights ~= nil)
            d.lights.hang:SetShown(t.hang ~= nil)
            if not t.lights then
                for _, b in ipairs(d.lights.bulbs) do b.tex:Hide() b.glow:Hide() end
            end
        end
        if d.corner and t.corner then d.corner:SetTexture(MEDIA .. t.corner) end
        if d.figure then
            d.figure:SetShown(t.figure ~= nil)
            if t.figure then d.figure:SetTexture(MEDIA .. t.figure) end
        end
        if t.falling then
            local c = t.falling.color or WHITE
            for _, k in ipairs(d.flakes or {}) do
                k.tex:SetTexture(MEDIA .. (k.big and t.falling.big or t.falling.small))
                k.tex:SetVertexColor(c[1], c[2], c[3])
            end
        end
        Fit(d)
    end
    ShowLook(d)
end

-- Puts the theme on a Glass box. opts:
--   scale   size of the strip along the top (1)
--   lights  room for lights or icicles along the bottom
--   corner  size of the frost in the top right corner
--   flakes  how many bits fall behind the content
--   figure  where the small character stands, "side" or "top"; figureSize = its size
--   paint   colors the box again (called when the theme changes)
--   hidden  returns true while this box should have no decorations
function Theme.Decorate(frame, opts)
    local d = CreateFrame("Frame", nil, frame)
    d:SetAllPoints(frame)
    if d.EnableMouse then d:EnableMouse(false) end
    d.topScale, d.paint, d.hidden, d.time = opts.scale or 1, opts.paint, opts.hidden, 0
    Top(d, d.topScale)
    if opts.lights then Lights(d) Theme.Below(d, frame) end
    if opts.corner then Corner(d, frame, opts.corner) end
    if opts.figure then Figure(d, opts.figure, opts.figureSize) end
    if opts.flakes then Flakes(d, frame, opts.flakes) end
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
    d.look = look
    ShowLook(d)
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
