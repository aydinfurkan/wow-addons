-- MageKit winter theme: snow on top of the Glass boxes, a string of lights under
-- Quick Buff, a few falling flakes, icy panel colors and a Santa hat on the logo.
-- Only looks: nothing here changes what a button does. By default it shows in
-- season (December 1 to January 6); db.winter = "season", "on" or "off".
-- Textures: Media/Winter*.tga (made by docs/media/magekit_winter.py).
local _, ns = ...
local Glass = ns.Glass
local Util = ns.Util

local Theme = { DEFAULT = "season", on = false }
ns.Theme = Theme

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
Theme.LOGO = MEDIA .. "WinterLogo"

-- Sizes in game units; they match the texture script.
local TILE, CAP, EDGE, OVER = 48, 12, 6, 1.5   -- snow tile, end piece, box edge inside it, reach past the side
local SWAG, SAG, WIRE_TOP = 24, 3, 1           -- one swag of the light string, how deep it hangs
local BULB_W = 6.5
local BULBS = { { .95, .22, .20 }, { .25, .80, .36 }, { 1, .78, .25 }, { .36, .66, 1 } }   -- red, green, gold, blue

-- ---------------------------------------------------------------------------
-- On or off
-- ---------------------------------------------------------------------------

function Theme.InSeason(month, day)
    if not month then
        local now = date and date("*t")
        if type(now) ~= "table" then return false end
        month, day = now.month, now.day
    end
    return month == 12 or (month == 1 and day <= 6)
end

function Theme.Mode()
    local m = ns.db and ns.db.winter
    return (m == "on" or m == "off") and m or "season"
end

function Theme.Wanted()
    local m = Theme.Mode()
    return m == "on" or (m == "season" and Theme.InSeason())
end

-- ---------------------------------------------------------------------------
-- Colors: the icy versions of Glass.colors. In combat stays grey.
-- ---------------------------------------------------------------------------

local function C(r, g, b, a) return { r / 255, g / 255, b / 255, a } end
local WINTER = {
    normal = { C(46, 74, 104, .78), C(15, 27, 46, .80) },
    hover  = { C(74, 108, 142, .80), C(28, 46, 72, .80) },
    under  = C(15, 27, 46, .80),
    outlineSet = { .62, .76, .90, .75 },
}
local CLASSIC = {}
for k in pairs(WINTER) do CLASSIC[k] = Glass.colors[k] end

-- ---------------------------------------------------------------------------
-- Decorations
-- ---------------------------------------------------------------------------

local decos, logos = {}, {}

-- A frame's size, or nil while the game keeps it secret.
local function Size(f, method)
    local v = f[method](f)
    if type(v) == "number" and Util.Readable(v) and v > 0 then return v end
end

local function Snow(d, scale)
    local function tex(file)
        local t = d:CreateTexture(nil, "OVERLAY")
        t:SetTexture(MEDIA .. file, "REPEAT", "CLAMP")
        return t
    end
    local cap, up, over = CAP * scale, EDGE * scale, OVER * scale
    d.left, d.right, d.snow = tex("WinterSnowEnd"), tex("WinterSnowEnd"), tex("WinterSnow")
    d.left:SetSize(cap, cap)
    d.left:SetPoint("TOPLEFT", -over, up)
    d.right:SetSize(cap, cap)
    d.right:SetPoint("TOPRIGHT", over, up)
    d.right:SetTexCoord(1, 0, 0, 1)
    d.snow:SetPoint("TOPLEFT", cap - over, up)
    d.snow:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT", over - cap, up - cap)
end

local function Lights(d)
    local l = CreateFrame("Frame", nil, d)
    l:SetHeight(CAP)
    l.wire = l:CreateTexture(nil, "ARTWORK")
    l.wire:SetTexture(MEDIA .. "WinterWire", "REPEAT", "CLAMP")
    l.wire:SetAllPoints()
    l.bulbs = {}
    d.lights = l
end

-- `count` bulbs, half a swag apart: at the low points and where the string is tied up.
local function LayBulbs(l, width)
    local swags = math.max(1, math.floor(width / SWAG + .5))
    l.wire:SetTexCoord(0, swags, 0, 1)
    local count, step = swags * 2 - 1, width / (swags * 2)
    for i = 1, math.max(count, #l.bulbs) do
        local b = l.bulbs[i]
        if not b and i <= count then
            b = { color = BULBS[(i - 1) % #BULBS + 1] }
            local c = b.color
            b.glow = l:CreateTexture(nil, "ARTWORK", nil, 1)
            b.glow:SetTexture(MEDIA .. "WinterGlow")
            b.glow:SetSize(20, 20)
            b.glow:SetBlendMode("ADD")
            b.glow:SetVertexColor(c[1], c[2], c[3])
            b.tex = l:CreateTexture(nil, "ARTWORK", nil, 2)
            b.tex:SetTexture(MEDIA .. "WinterBulb")
            b.tex:SetSize(BULB_W, BULB_W)
            b.tex:SetVertexColor(c[1], c[2], c[3])
            b.glow:SetPoint("CENTER", b.tex, "CENTER", 0, -1)
            l.bulbs[i] = b
        end
        local show = i <= count
        b.tex:SetShown(show)
        b.glow:SetShown(show)
        if show then
            b.tex:ClearAllPoints()
            b.tex:SetPoint("TOP", l, "TOPLEFT", i * step, -(WIRE_TOP + (i % 2 == 1 and SAG or 0)) + .3)
        end
    end
end

-- Flakes belong to the box itself, under its icon and text.
local function Flakes(d, frame, count)
    d.flakes = {}
    local function scatter(n) return (math.sin(n) * 9973) % 1 end   -- looks random, the same every login
    for i = 1, count do
        local big = i % 3 == 0
        local t = frame:CreateTexture(nil, "BORDER", nil, 1)
        t:SetTexture(MEDIA .. (big and "WinterFlake" or "WinterGlow"))
        local size = big and 6 or 3 + i % 2
        t:SetSize(size, size)
        t:Hide()
        d.flakes[i] = { tex = t, x = scatter(i * 12.99), y = (i - scatter(i * 78.23)) / count, speed = 5 + (i * 2.7) % 4, sway = 2 + i % 3,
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
    if d.lights then
        for i, b in ipairs(d.lights.bulbs) do
            b.glow:SetAlpha(.55 + .35 * math.sin(d.time * 1.7 + i * 2.1))
        end
    end
end

-- Fits the snow and the lights to the box's width.
local function Fit(d)
    local w = Size(d, "GetWidth") or d.hint or 160
    d.w, d.h = w, Size(d, "GetHeight") or 36
    local middle = math.max(1, w - 2 * (CAP - OVER) * d.snowScale)
    d.snow:SetTexCoord(0, math.max(1, math.floor(middle / (TILE * d.snowScale) + .5)), 0, 1)
    if d.lights then LayBulbs(d.lights, w - 2 * Glass.RADIUS) end
end

local function ShowLook(d)
    local combat, normal = d.look == "combat", (d.look or "normal") == "normal"
    d.falling = Theme.on and normal
    for _, k in ipairs(d.flakes or {}) do k.tex:SetShown(d.falling) end
    if d.lights then
        -- In combat the lights go out, like the rest of the box.
        for _, b in ipairs(d.lights.bulbs) do
            local c = combat and .45 or 1
            b.tex:SetVertexColor(b.color[1] * c, b.color[2] * c, b.color[3] * c)
            if combat then b.glow:SetAlpha(0) end
        end
    end
end

local function ApplyDeco(d)
    if d.paint then d.paint() end
    d:SetShown(Theme.on and not (d.hidden and d.hidden()))
    if Theme.on then Fit(d) end
    ShowLook(d)
end

-- Puts the theme on a Glass box. opts:
--   scale   size of the snow (1)
--   lights  a string of lights along the bottom
--   flakes  how many flakes fall behind the content
--   paint   colors the box again (called when the theme turns on or off)
--   hidden  returns true while this box should have no snow
function Theme.Decorate(frame, opts)
    local d = CreateFrame("Frame", nil, frame)
    d:SetAllPoints(frame)
    if d.EnableMouse then d:EnableMouse(false) end
    d.snowScale, d.paint, d.hidden, d.time = opts.scale or 1, opts.paint, opts.hidden, 0
    Snow(d, d.snowScale)
    if opts.lights then Lights(d) Theme.Below(d, frame) end
    if opts.flakes then Flakes(d, frame, opts.flakes) end
    d:SetScript("OnSizeChanged", function(self) if Theme.on then Fit(self) ShowLook(self) end end)
    if opts.lights or opts.flakes then d:SetScript("OnUpdate", Animate) end
    decos[#decos + 1] = d
    frame.winter = d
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

-- A texture that shows the MageKit logo.
function Theme.Logo(tex)
    logos[#logos + 1] = tex
    tex:SetTexture(Theme.on and Theme.LOGO or ns.Welcome.LOGO)
end

-- Turns everything on or off to match the setting and the date.
function Theme:Apply()
    local on = Theme.Wanted()
    if on == Theme.on and not on then return end
    Theme.on = on
    for k in pairs(WINTER) do Glass.colors[k] = (on and WINTER or CLASSIC)[k] end
    for _, d in ipairs(decos) do ApplyDeco(d) end
    for _, t in ipairs(logos) do t:SetTexture(on and Theme.LOGO or ns.Welcome.LOGO) end
end
