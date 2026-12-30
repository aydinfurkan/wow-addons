-- MageKit Glass: the soft, rounded, see-through look of the Quick Buff box.
-- A panel is 7 textures (4 rounded corners, a top band, the middle, a bottom
-- band) so the corners stay round at any width. A halo is the same idea for
-- the soft shadow / glow around it. Textures in Media/ are white, tinted here
-- (made by docs/media/magekit_glass.py).
local _, ns = ...

local Glass = {}
ns.Glass = Glass

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
Glass.RADIUS = 7   -- corner rounding, in game units (matches the texture script)
Glass.GLOW = 10    -- how far the shadow / glow reaches outside the box
Glass.OUTLINE = 1.5 -- thickness of the rounded outline (All set)

local R = Glass.RADIUS

-- Vertical gradient that works on old (r,g,b,a,...) and new (CreateColor) clients.
local function Gradient(tex, top, bottom)
    if CreateColor and pcall(tex.SetGradient, tex, "VERTICAL",
        CreateColor(bottom[1], bottom[2], bottom[3], bottom[4]),
        CreateColor(top[1], top[2], top[3], top[4])) then return end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, "VERTICAL",
        bottom[1], bottom[2], bottom[3], bottom[4], top[1], top[2], top[3], top[4]) then return end
    tex:SetVertexColor((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2,
        (top[3] + bottom[3]) / 2, (top[4] + bottom[4]) / 2)
end

local function Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t,
             a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t }
end

-- Texture coordinates that turn the top-left corner image into each corner.
local FLIP = {
    TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 },
    BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 },
}

-- A rounded panel filling `frame`. layer: "BACKGROUND" or "HIGHLIGHT".
function Glass.Panel(frame, layer)
    local p = { frame = frame, pieces = {}, corners = {} }
    local function tex(sub)
        local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        p.pieces[#p.pieces + 1] = t
        return t
    end
    for point, c in pairs(FLIP) do
        local t = tex()
        t:SetSize(R, R)
        t.flip = c
        p.corners[point] = t
    end
    p.top, p.mid, p.bottom = tex(), tex(), tex()
    for _, t in ipairs({ p.top, p.mid, p.bottom }) do t:SetTexture(WHITE) end
    setmetatable(p, { __index = Glass.PanelMethods })
    p:Stretch(frame, frame)
    p:SetRound(true, true)
    return p
end

Glass.PanelMethods = {}
local PM = Glass.PanelMethods

-- Runs the panel from the left edge of one box to the right edge of another (same
-- height, side by side), so the two look like one.
function PM:Stretch(left, right)
    for point, t in pairs(self.corners) do
        t:ClearAllPoints()
        t:SetPoint(point, point:find("LEFT$") and left or right, point)
    end
    for _, t in ipairs({ self.top, self.mid, self.bottom }) do t:ClearAllPoints() end
    self.top:SetPoint("TOPLEFT", left, "TOPLEFT", R, 0)
    self.top:SetPoint("BOTTOMRIGHT", right, "TOPRIGHT", -R, -R)
    self.mid:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -R)
    self.mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, R)
    self.bottom:SetPoint("TOPLEFT", left, "BOTTOMLEFT", R, R)
    self.bottom:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -R, 0)
end

-- Round the top corners, the bottom corners, or both (a square corner joins
-- the panel to the box above or below it). keep / square: "LEFT" or "RIGHT", a
-- side whose corners are always round / square.
function PM:SetRound(top, bottom, keep, square)
    for point, t in pairs(self.corners) do
        local side = point:find("LEFT$") and "LEFT" or "RIGHT"
        local round = side ~= square and (side == keep
            or point:find("^TOP") and top or point:find("^BOTTOM") and bottom) and true or false
        t.round = round
        if round then
            t:SetTexture(MEDIA .. "Corner")
            t:SetTexCoord(t.flip[1], t.flip[2], t.flip[3], t.flip[4])
        else
            t:SetTexture(WHITE)
            t:SetTexCoord(0, 1, 0, 1)
        end
    end
end

-- Colors {r,g,b,a} at the top and bottom of a panel `h` units high.
function PM:SetColors(top, bottom, h)
    bottom = bottom or top
    local f = math.min(R / (h or 36), 0.5)
    local upper, lower = Mix(top, bottom, f), Mix(top, bottom, 1 - f)
    for point, t in pairs(self.corners) do
        if point:find("^TOP") then Gradient(t, top, upper) else Gradient(t, lower, bottom) end
    end
    Gradient(self.top, top, upper)
    Gradient(self.mid, upper, lower)
    Gradient(self.bottom, lower, bottom)
end

-- A soft shadow or glow around whatever it is pointed at. It is its own frame
-- one level under `parent`, so it sits behind the box and the strip under it.
function Glass.Halo(parent)
    local h = CreateFrame("Frame", nil, parent)
    local level = parent.GetFrameLevel and parent:GetFrameLevel() or 1
    if level < 1 and parent.SetFrameLevel then parent:SetFrameLevel(1) level = 1 end
    if h.SetFrameLevel then h:SetFrameLevel(level - 1) end
    if h.EnableMouse then h:EnableMouse(false) end
    local G, S = Glass.GLOW, Glass.GLOW + R
    h.pieces = {}
    local function tex(file)
        local t = h:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(file)
        h.pieces[#h.pieces + 1] = t
        return t
    end
    local spots = { TOPLEFT = { -G, G }, TOPRIGHT = { G, G }, BOTTOMLEFT = { -G, -G }, BOTTOMRIGHT = { G, -G } }
    for point, xy in pairs(spots) do
        local t = tex(MEDIA .. "GlowCorner")
        t:SetSize(S, S)
        t:SetPoint(point, xy[1], xy[2])
        local c = FLIP[point]
        t:SetTexCoord(c[1], c[2], c[3], c[4])
    end
    -- Edges: the edge image fades along y; the side edges turn it a quarter.
    local top = tex(MEDIA .. "GlowEdge")
    top:SetPoint("TOPLEFT", R, G)
    top:SetPoint("BOTTOMRIGHT", h, "TOPRIGHT", -R, -R)
    local bottom = tex(MEDIA .. "GlowEdge")
    bottom:SetTexCoord(0, 1, 1, 0)
    bottom:SetPoint("TOPLEFT", h, "BOTTOMLEFT", R, R)
    bottom:SetPoint("BOTTOMRIGHT", -R, -G)
    local left = tex(MEDIA .. "GlowEdge")
    -- (ULx,ULy, LLx,LLy, URx,URy, LRx,LRy): the image's top row runs down the left side.
    left:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
    left:SetPoint("TOPLEFT", -G, -R)
    left:SetPoint("BOTTOMRIGHT", h, "BOTTOMLEFT", R, R)
    local right = tex(MEDIA .. "GlowEdge")
    right:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    right:SetPoint("TOPLEFT", h, "TOPRIGHT", -R, -R)
    right:SetPoint("BOTTOMRIGHT", G, R)
    local mid = tex(WHITE)
    mid:SetPoint("TOPLEFT", R, -R)
    mid:SetPoint("BOTTOMRIGHT", -R, R)
    function h:SetColor(r, g, b, a)
        for _, t in ipairs(self.pieces) do t:SetVertexColor(r, g, b, a) end
    end
    return h
end

-- A thin rounded outline around `frame` (no fill): 4 ring corners + 4 lines.
function Glass.Outline(frame)
    local o = { pieces = {} }
    local T, corners = Glass.OUTLINE, {}
    local function tex(file)
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetTexture(file)
        o.pieces[#o.pieces + 1] = t
        return t
    end
    for point, c in pairs(FLIP) do
        local t = tex(MEDIA .. "Ring")
        t:SetSize(R, R)
        t:SetTexCoord(c[1], c[2], c[3], c[4])
        corners[point] = t
    end
    local top, bottom, left, right = tex(WHITE), tex(WHITE), tex(WHITE), tex(WHITE)
    top:SetHeight(T) bottom:SetHeight(T) left:SetWidth(T) right:SetWidth(T)
    -- Like a panel's: from the left edge of one box to the right edge of another.
    -- square: { BOTTOMLEFT = true, ... }, corners that join what hangs there.
    function o:Stretch(l, r, square)
        square = square or {}
        self.square = square
        for _, t in ipairs(self.pieces) do t:ClearAllPoints() end
        for point, t in pairs(corners) do
            t:SetPoint(point, point:find("LEFT$") and l or r, point)
            t:SetShown(self.shown and not square[point] or false)
        end
        local function In(point) return square[point] and 0 or R end
        top:SetPoint("TOPLEFT", l, "TOPLEFT", In("TOPLEFT"), 0)
        top:SetPoint("TOPRIGHT", r, "TOPRIGHT", -In("TOPRIGHT"), 0)
        bottom:SetPoint("BOTTOMLEFT", l, "BOTTOMLEFT", In("BOTTOMLEFT"), 0)
        bottom:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -In("BOTTOMRIGHT"), 0)
        left:SetPoint("TOPLEFT", l, "TOPLEFT", 0, -In("TOPLEFT"))
        left:SetPoint("BOTTOMLEFT", l, "BOTTOMLEFT", 0, In("BOTTOMLEFT"))
        right:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -In("TOPRIGHT"))
        right:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, In("BOTTOMRIGHT"))
    end
    o:Stretch(frame, frame)
    function o:SetColor(r, g, b, a)
        for _, t in ipairs(self.pieces) do t:SetVertexColor(r, g, b, a) end
    end
    function o:SetShown(v)
        self.shown = v and true or false
        for _, t in ipairs(self.pieces) do t:SetShown(self.shown) end
        for point in pairs(self.square) do corners[point]:Hide() end
    end
    o:SetShown(false)
    return o
end

-- What hangs glued under a box: square on top, round at the bottom, one color. Works
-- from Glass.RADIUS high; follows the frame's height by itself.
function Glass.Skirt(frame, layer)
    local s = { pieces = {} }
    local function tex(file)
        local t = frame:CreateTexture(nil, layer or "BACKGROUND")
        t:SetTexture(file)
        s.pieces[#s.pieces + 1] = t
        return t
    end
    local body, foot = tex(WHITE), tex(WHITE)
    body:SetPoint("TOPLEFT")
    body:SetPoint("BOTTOMRIGHT", 0, R)
    foot:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", R, R)
    foot:SetPoint("BOTTOMRIGHT", -R, 0)
    for _, point in ipairs({ "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local t, c = tex(MEDIA .. "Corner"), FLIP[point]
        t:SetSize(R, R)
        t:SetPoint(point)
        t:SetTexCoord(c[1], c[2], c[3], c[4])
    end
    function s:SetColor(r, g, b, a)
        for _, t in ipairs(self.pieces) do t:SetVertexColor(r, g, b, a) end
    end
    return s
end

-- Rounds a square icon texture (needs a client with mask textures).
function Glass.RoundIcon(frame, icon)
    if not (frame.CreateMaskTexture and icon.AddMaskTexture) then return end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(MEDIA .. "IconMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    icon.mask = mask
end

-- The colors, {r,g,b,a}.
local function C(r, g, b, a) return { r / 255, g / 255, b / 255, a } end
Glass.colors = {
    normal = { C(52, 46, 66, .74), C(20, 18, 28, .74) },
    hover  = { C(74, 66, 90, .80), C(32, 28, 42, .80) },
    set    = { C(40, 72, 52, .74), C(18, 34, 24, .76) },
    combat = { C(64, 64, 68, .80), C(30, 30, 33, .82) },   -- In combat: grey, locked
    under  = C(20, 18, 28, .74),          -- the waiting row under the box
    clear  = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 } },   -- All set: no fill, only a grey outline
    outlineSet = { .46, .44, .52, .75 },   -- soft grey, the panel's own tone
    shadow = { 0, 0, 0, .45 },
    sheen = { 1, 1, 1, .14 },              -- the light along the top edge
}
-- A box turned to gold (a golden snowball hit it); the rest as in Glass.colors.
local GOLD = { C(208, 150, 38, .90), C(122, 76, 14, .90) }
Glass.gold = setmetatable({
    normal = GOLD, clear = GOLD,
    hover = { C(236, 186, 72, .90), C(150, 98, 24, .90) },
    under = C(104, 64, 12, .90),
    outlineSet = { 1, .84, .36, .95 },
    shadow = { 1, .74, .18, .60 },
    sheen = { 1, .97, .75, .45 },
}, { __index = function(_, k) return Glass.colors[k] end })
-- The colors a box has now.
function Glass.Colors(frame) return frame.deco and frame.deco.golden and Glass.gold or Glass.colors end

-- Softer text colors.
Glass.text = {
    main = { .95, .94, .97 }, sub = { .71, .69, .77 }, queue = { .67, .64, .72 },
    set = { .65, .91, .69 }, combat = { .78, .78, .80 }, low = { .94, .63, .58 },
    gold = "|cfff2d27a", grey = "|cff9c96aa", far = "|cffe8968a",
}
