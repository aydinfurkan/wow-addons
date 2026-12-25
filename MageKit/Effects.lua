-- MageKit: what happens on a Glass box when all its lights have the same color,
-- or when all of them are off.
-- A theme names one effect per light color (Themes.lua); Theme.lua starts and
-- moves them. Bits are drawn on the box itself, under its icon and text.
local _, ns = ...

local Effects = {}
ns.Effects = Effects

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local sin, pi, min, max = math.sin, math.pi, math.min, math.max

-- Looks random, but is the same for the same n.
local function Scatter(n) return (sin(n) * 9973) % 1 end
-- 0 at both ends of 0..1, 1 between; `k` = how fast it gets there.
local function Fade(p, k) return max(0, min(1, p * k, (1 - p) * k)) end

-- Each kind: count = how many bits per falling flake of the box, bulb(t, i) = how
-- bright light i glows (0..1), move(tex, i, t, w, h) = places bit i and returns its
-- x, y (from the box's top left, y down), size and alpha.
local KINDS = {}
Effects.KINDS = KINDS

-- Rise from the lights like sparks from a fire.
KINDS.embers = {
    count = 4,
    bulb = function(t, i) return .6 + .25 * sin(t * 13 + i * 5) + .15 * sin(t * 23 + i * 9) end,
    move = function(_, i, t, w, h)
        local life = 1.6 + 1.4 * Scatter(i * 3.7)
        local turns = t / life + Scatter(i * 7.3)
        local p, n = turns % 1, math.floor(turns)
        local x = Scatter(i * 12.9 + n * 4.1) * w + 4 * sin(t * 2.6 + i * 1.9) * p
        return x, h * (1 - p), (3.5 + 4 * Scatter(i * 5.1)) * (1.3 - .7 * p), Fade(p, 6) * (1 - .4 * p)
    end,
}

-- Soft curtains of light that drift from side to side.
KINDS.aurora = {
    count = 0, least = 5, wide = true, flakes = true,
    bulb = function(t, i) return .5 + .45 * sin(t * 2.2 - i * .6) end,
    move = function(_, i, t, w, h)
        local cw = w * (.34 + .16 * Scatter(i * 2.3))
        local x = (w - cw) * (.5 + .5 * sin(t * (.22 + .07 * i) + i * 2.1)) + cw / 2
        return x, h / 2, cw, .30 + .22 * sin(t * (.7 + .13 * i) + i * 1.7), h
    end,
}

-- Little stars that light up, turn and go out again.
KINDS.stars = {
    count = 1.6,
    bulb = function(t, i) return .3 + .7 * max(0, sin(t * 3.4 + i * 2.4)) ^ 4 end,
    move = function(tex, i, t, w, h)
        local life = 1.1 + 1.1 * Scatter(i * 3.1)
        local turns = t / life + Scatter(i * 9.7)
        local p, n = turns % 1, math.floor(turns)
        if tex.SetRotation then tex:SetRotation(p * 1.6 + i) end
        local grow = sin(p * pi)
        return Scatter(i * 6.7 + n * 3.3) * w, (.1 + .8 * Scatter(i * 4.9 + n * 5.7)) * h + 3 * p, (4 + 5 * Scatter(i * 8.3)) * (.35 + .65 * grow), grow
    end,
}

-- Snow blown across the box.
KINDS.blizzard = {
    count = 4,
    bulb = function(t, i) return 1 - .85 * ((i / 6 + t * 1.5) % 1) end,       -- light runs along with the wind
    move = function(_, i, t, w, h)
        local gust = t + .25 * sin(t * 1.3)
        local x = 1 - (gust * (70 + 60 * Scatter(i * 3.3)) / w + Scatter(i * 12.9)) % 1
        local y = (gust * (9 + 9 * Scatter(i * 5.9)) / h + Scatter(i * 7.7)) % 1
        return x * w, y * h, i % 4 == 0 and 6 or 2.5 + 2 * Scatter(i * 2.9), .85 * Fade(x, 10) * Fade(y, 6)
    end,
}

-- All lights off: dark, a moon and stars, and now and then something looks at you.
-- Bit 1 is the dark, 2 the moon, 3 the eyes, the rest are stars.
local FIRST, EVERY, LOOK = 4, 10, 2.8                -- the eyes: first after, then every, for so long (seconds)
local function Eyes(t)
    if t < FIRST then return nil end
    local c = (t - FIRST) % EVERY
    return c < LOOK and c or nil, math.floor((t - FIRST) / EVERY)
end
KINDS.night = {
    count = 1.2, least = 12, fromStart = true,
    bulb = function() return 0 end,
    fright = function(t) return Eyes(t) and 1 or 0 end,
    move = function(_, i, t, w, h)
        if i == 1 then return w / 2, h / 2, w, .8, h end
        local moon = min(34, h * .42)
        if i == 2 then
            local up = min(1, t / 1.6)
            up = 1 - (1 - up) * (1 - up)
            return w * .70, h * (.75 - .42 * up), moon, up
        elseif i == 3 then
            local c, n = Eyes(t)
            if not c then return w / 2, h / 2, 1, 0 end
            local blink = (c > 1 and c < 1.14 or c > 1.9 and c < 2.04) and .12 or 1
            return w * (.42 + .5 * Scatter(n * 5.3 + 2)), h * .72, moon * 1.25, Fade(c / LOOK, 7), moon * .62 * blink
        end
        return Scatter(i * 6.7) * w, h * (.08 + .62 * Scatter(i * 4.9)), 2 + 2.5 * Scatter(i * 8.3), .55 + .4 * sin(t * (1 + Scatter(i)) + i * 2.4)
    end,
}

-- For a box that shows `flakes` falling bits.
function Effects.New(d, frame, flakes)
    return { deco = d, frame = frame, flakes = flakes, tex = {}, shown = 0 }
end

-- Shows an effect of the theme ({ kind, tex, big, bits, colors, add }), or nothing. True if it is a new one.
function Effects.Set(e, def)
    if e.def == def then return false end
    e.def, e.time = def, 0
    local kind = def and KINDS[def.kind]
    local n = kind and max(kind.least or 1, math.floor(kind.count * e.flakes)) or 0
    for i = 1, max(n, #e.tex) do
        local t = e.tex[i]
        if not t and i <= n then
            t = e.frame:CreateTexture(nil, "BORDER", nil, 2)
            e.tex[i] = t
        end
        t:SetShown(i <= n)
        if i <= n then
            t:SetTexture(MEDIA .. (def.bits and def.bits[i] or def.big and i % 4 == 0 and def.big or def.tex))
            t:SetBlendMode(def.add and "ADD" or "BLEND")
            local c = def.colors[(i - 1) % #def.colors + 1]
            t:SetVertexColor(c[1], c[2], c[3])
            if t.SetRotation then t:SetRotation(0) end
            t:SetAlpha(0)
        end
    end
    e.shown = n
    return def ~= nil
end

function Effects.Move(e, dt)
    if not e.def then return end
    e.time = e.time + dt
    local d, kind = e.deco, KINDS[e.def.kind]
    local w, h = d.w - 8, d.h - 4
    local come = min(1, e.time * 1.5)                -- fades in
    for i = 1, e.shown do
        local tex = e.tex[i]
        local x, y, size, alpha, high = kind.move(tex, i, e.time + (kind.fromStart and 0 or 50), w, h)
        tex:SetSize(size, high or size)
        -- Nothing sticks out of the box.
        local rx, ry = min(w, size) / 2, min(h, high or size) / 2
        tex:SetPoint("CENTER", d, "TOPLEFT", 4 + max(rx, min(w - rx, x)), -2 - max(ry, min(h - ry, y)))
        tex:SetAlpha(max(0, min(1, alpha * come)))
    end
end

-- Is it scary? nil = no, 0 = dark, 1 = something is looking.
function Effects.Fright(e)
    local kind = e and e.def and KINDS[e.def.kind]
    return kind and kind.fright and kind.fright(e.time) or nil
end

-- How bright light i is now, or nil without an effect.
function Effects.Bulb(e, i)
    return e.def and max(0, min(1, KINDS[e.def.kind].bulb(e.time, i)))
end
