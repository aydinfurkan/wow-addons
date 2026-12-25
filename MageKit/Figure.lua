-- MageKit: a theme's small character (the Christmas snowman). It is drawn in
-- parts so it can move:
--   hover          waves                       left click   the head rolls off and back
--   right click    throws a snowball           five quick   dizzy, falls apart, builds itself up
--   All set        throws the hat and catches  AFK          sleeps
--   mouse nearby   looks at it                  all lights off  is scared
-- Does nothing in combat, and clicks go through it then.
local _, ns = ...
local Util = ns.Util

local Figure = {}
ns.Figure = Figure

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local PX = 128                 -- the figure is drawn in a 128 x 128 square; positions below are in its pixels, y down
local sin, cos, pi, min, max = math.sin, math.cos, math.pi, math.min, math.max
local EASE_IN = .18            -- seconds for the arm to go up or down
local NEAR, TURN = 170, 5      -- looks at the mouse within this many units; how far the face turns
local QUICK, CLICKS = 3, 5     -- this many clicks within this many seconds make it dizzy

local function Clamp(v) return max(0, min(1, v)) end
local function Smooth(p) p = Clamp(p) return p * p * (3 - 2 * p) end

-- ---------------------------------------------------------------------------
-- The acts: each changes the pose `p` for `t` seconds into it
-- ---------------------------------------------------------------------------

-- The head's trip in seconds: falls off, rolls away, rolls back, jumps on.
local FALL, AWAY, BACK, JUMP = .35, .75, .85, .50
local TRIP = FALL + AWAY + BACK + JUMP

-- Where the head is `t` seconds into its trip: x, y from its place on the neck.
function Figure.Trip(t, def)
    local side, drop, far = -def.fall[1], def.fall[2], -def.roll
    if t <= 0 or t >= TRIP then return 0, 0 end
    if t < FALL then
        local p = t / FALL
        return side * p, drop * p * p - 10 * sin(p * pi)
    end
    t = t - FALL
    if t < AWAY then
        local p = 1 - t / AWAY
        return side + (far - side) * (1 - p * p), drop          -- slows down
    end
    t = t - AWAY
    if t < BACK then return far + (side - far) * Smooth(t / BACK), drop end
    local p = (t - BACK) / JUMP
    return side * (1 - p), drop * (1 - p) - 26 * sin(p * pi)
end

-- Dizzy, falls apart, lies there, builds itself up.
local DIZZY, CRASH, LIE, BUILD = 1.3, .45, 1.3, .8

local ACTS = {}
Figure.ACTS = ACTS

ACTS.roll = { time = TRIP, pose = function(p, t, def)
    p.x, p.y = Figure.Trip(t, def.head)
    p.turn = -p.x / def.head.r                                  -- it rolls, it doesn't slide
    -- The hat drops onto the scarf while the head is away.
    local down, up = Clamp((t - .08) / .22), Clamp((t - (TRIP - .28)) / .20)
    p.hatY = def.head.hatDrop * (down * down - up)
end }

ACTS.toss = { time = 1.2, pose = function(p, t)
    local k = Clamp((t - .12) / .9)
    p.hatY, p.hatTurn = -300 * k * (1 - k), 2 * pi * k          -- up, one full turn, down
    p.y = -4 * sin(Clamp(t / .25) * pi) + 4 * sin(Clamp((t - 1) / .2) * pi)   -- a nod to throw and to catch
    p.arm = .9 * sin(Clamp(t / 1.2) * pi)
end }

ACTS.crash = { time = DIZZY + CRASH + LIE + BUILD, pose = function(p, t)
    local wobble = Clamp(t / .3) * Clamp((DIZZY + .2 - t) / .2)
    p.face = t < DIZZY + CRASH + LIE + BUILD * .6 and "dizzy" or "awake"
    p.x, p.turn = 4 * sin(t * 9) * wobble, .22 * sin(t * 9) * wobble
    p.hatX, p.hatTurn = p.x * 1.5, p.turn
    p.stars = Clamp(t / .2) * Clamp((DIZZY + CRASH + LIE - t) / .3)
    local down = Clamp((t - DIZZY) / CRASH)
    down = down * down
    local b = Clamp((t - DIZZY - CRASH - LIE) / BUILD)
    -- comes up a little too far, then settles
    local up = b < .7 and Smooth(b / .7) * 1.12 or 1 + .12 * (1 - Smooth((b - .7) / .3))
    local k = b > 0 and 1 - up or down
    p.fallen = k
    p.y = 36 * k
    p.x, p.turn = p.x - 5 * k, p.turn + .2 * k
    local hop = (t > DIZZY and t < DIZZY + CRASH) and 16 * sin(down * pi) or 0   -- the hat falls later
    p.hatX, p.hatY, p.hatTurn = p.hatX + 5 * k, 35 * k - hop, p.hatTurn - .2 * k
    p.scarfY, p.armY, p.arm = 36 * k, 32 * k, -.8 * k
end }

-- ---------------------------------------------------------------------------
-- Drawing the pose
-- ---------------------------------------------------------------------------

local M = {}

local function Turn(tex, angle) if tex.SetRotation then tex:SetRotation(angle) end end

-- Puts every part where it belongs now.
function M:Pose()
    local def, k = self.def, self.size / PX
    if not def or not def.head then return end
    local time = self.time
    local p = { x = 0, y = 0, turn = 0, hatX = 0, hatY = 0, hatTurn = 0, scarfY = 0, arm = 0, armY = 0, stars = 0, fallen = 0, face = "awake" }
    if self.act then
        ACTS[self.act].pose(p, self.t, def)
    elseif self.nap > 0 then
        local n = self.nap
        p.face = n > .5 and "sleep" or "awake"
        p.y, p.turn = n * (2 + 1.2 * sin(time * 1.6)), .13 * n     -- nods off, breathes
        p.x, p.hatX, p.hatY, p.hatTurn = -3 * n, -6 * n, p.y + n, p.turn
        p.arm = -.5 * n
    end
    if self.scared and not self.act then
        local f = self.fright                                      -- 1 while something looks at him
        p.face = "scared"
        p.x = (.7 + 1.3 * f) * sin(time * 47)
        p.y = 2 + 2 * f
        p.hatX, p.hatY, p.hatTurn = p.x, p.y - 15 * f, .06 * sin(time * 39)
        p.arm = .25 + .75 * f + .10 * sin(time * 43)
    end
    p.arm = p.arm + self.wave * (.45 + .42 * sin(time * 11))
    local last = self.balls[#self.balls]
    if last then p.arm = p.arm + 1.3 * sin(Clamp(last.t / .3) * pi) end

    local function at(tex, part, x, y, turn)
        tex:SetPoint("CENTER", self, "TOPLEFT", (part.x + x) * k, -(part.y + y) * k)
        Turn(tex, turn)
    end
    at(self.arm, def.arm, 0, p.armY, p.arm)
    at(self.head, def.head, p.x, p.y, p.turn)
    at(self.hat, def.hat, p.hatX, p.hatY, p.hatTurn)
    self.scarf:SetPoint("TOPLEFT", 0, -p.scarfY * k)
    self.body:SetSize(self.size, self.size * max(.05, 1 - .75 * p.fallen))
    self.body:SetAlpha(Clamp(2.5 - 2.5 * p.fallen))
    self.pile:SetAlpha(Clamp(p.fallen * 2))

    -- The face turns a little on the head: that is how it looks at something.
    local still = self.act and 0 or 1
    self.face:SetPoint("CENTER", self.head, "CENTER", self.lookX * still * k, -self.lookY * still * k)
    Turn(self.face, p.turn)
    if self.shownFace ~= p.face then
        self.shownFace = p.face
        self.face:SetTexture(MEDIA .. def.face[p.face])
    end

    for i, star in ipairs(self.stars) do
        local a = time * 5 + i * 2 * pi / #self.stars
        star:SetPoint("CENTER", self.head, "CENTER", 34 * cos(a) * k, (8 - 9 * sin(a)) * k)
        star:SetAlpha(p.stars * (sin(a) > -.2 and 1 or .35))    -- fainter behind the head
    end
    for i, z in ipairs(self.zs) do
        local q = (time * .4 + i / #self.zs) % 1
        local size = (14 + 16 * q) * k
        z:SetSize(size, size)
        z:SetPoint("CENTER", self, "TOPLEFT", (92 + 24 * q + 3 * sin(q * 9)) * k, -(34 - 44 * q) * k)
        z:SetAlpha(self.act and 0 or self.nap * Clamp(q * 5) * Clamp((1 - q) * 3))
    end
    self:PoseBalls(k)
end

-- A snowball flies in an arc onto the box, splats, slides down and melts. Every
-- throw has its own textures, size and times, so the ones before it stay until
-- they are gone. One in GOLD is golden: big, stays long, and he cheers.
local GOLD = 100
function M:PoseBalls(k)
    for _, b in ipairs(self.balls) do
        b.ball:SetShown(b.t < b.fly)
        b.splat:SetShown(b.t >= b.fly)
        if b.t < b.fly then
            local q = b.t / b.fly
            local x, y = 104 * k, 44 * k                        -- from the hand
            b.ball:SetPoint("CENTER", self, "TOPLEFT", x + (b.x - x) * q, -(y + (b.y - y) * q - b.arc * sin(q * pi)))
        else
            local q = (b.t - b.fly) / b.melt
            local w = b.size * min(1, .5 + (b.t - b.fly) * 6)
            b.splat:SetSize(w, w * (1 + .25 * q))
            b.splat:SetPoint("CENTER", self, "TOPLEFT", b.x, -(b.y + b.slide * q * q))
            b.splat:SetAlpha(.95 * Clamp((1 - q) * 3))
        end
    end
end

-- Tells the box when a golden ball sticks to it, and when the last one is gone.
function M:Gild()
    local on = false
    for _, b in ipairs(self.balls) do on = on or b.gold and b.t >= b.fly end
    if on == (self.golden or false) then return end
    self.golden = on
    if self.gild then self.gild(on) end
end

-- Takes ball i away and keeps its textures for the next throw.
function M:Melt(i)
    local b = table.remove(self.balls, i)
    b.ball:Hide()
    b.splat:Hide()
    self.spare[#self.spare + 1] = b
end

-- ---------------------------------------------------------------------------
-- Moving
-- ---------------------------------------------------------------------------

local function Toward(v, goal, step) return v < goal and min(goal, v + step) or max(goal, v - step) end

local function Moving(self, elapsed)
    elapsed = min(elapsed or 0, .1)
    self.time = self.time + elapsed
    self.wave = Toward(self.wave, self.hover and 1 or 0, elapsed / EASE_IN)
    self.nap = Toward(self.nap, self.asleep and not self.hover and not self.scared and 1 or 0, elapsed / .6)
    self.fright = Toward(self.fright, self.scared or 0, elapsed / .12)
    if self.act then
        self.t = self.t + elapsed * (self.dizzy and 2.5 or 1)   -- the head hurries back to get dizzy
        if self.t >= ACTS[self.act].time then
            self.act = nil
            if self.dizzy then self.dizzy = nil self:Play("crash") end
        end
    end
    for i = #self.balls, 1, -1 do
        local b = self.balls[i]
        if b.gold and b.t < b.fly and b.t + elapsed >= b.fly then self:Play("toss") end
        b.t = b.t + elapsed
        if b.t >= b.fly + b.melt then self:Melt(i) end
    end
    self:Gild()
    self:Pose()
    if not (self.act or self.balls[1] or self.hover or self.asleep or self.scared) and self.wave == 0 and self.nap == 0 then
        self:SetScript("OnUpdate", nil)
    end
end

function M:Start() self:SetScript("OnUpdate", Moving) end

-- Can it move now? A figure that is one texture never does.
function M:Awake() return self.def ~= nil and self.def.head ~= nil and not InCombatLockdown() end

-- Starts an act: "roll", "toss" or "crash".
function M:Play(act)
    if self.act or not self:Awake() then return end
    self.act, self.t = act, 0
    self:Start()
end

-- Quick Buff just became All set.
function M:Cheer()
    if self:IsVisible() and not self.asleep then self:Play("toss") end
end

function M:Throw()
    if self.act == "crash" or not self:Awake() then return end
    local box = self.box
    local w, h = box.w or 160, box.h or 36
    -- The figure stands on the box's top right corner; the ball lands anywhere from
    -- just beside him to the far left end.
    local corner = self.size * 1.05                             -- the box's right side, from the figure's left
    local gold = math.random(GOLD) == 1
    local big = gold and 1.6 or .55 + 1.05 * math.random()                      -- small ones to big ones
    local size = 62 * big * self.size / PX
    local y = self.size + max(size * .4, h * (.25 + .15 * math.random()))
    local b = table.remove(self.spare) or { ball = self.Bit(4, 20), splat = self.Bit(3) }
    b.gold = gold
    b.ball:SetTexture(MEDIA .. (gold and self.def.gold.ball or self.def.ball))
    -- A random splat, half of them mirrored, never the same twice in a row.
    local looks = self.def.splat
    local pick = math.random(#looks)
    if pick == self.lastSplat then pick = pick % #looks + 1 end
    self.lastSplat = pick
    b.splat:SetTexture(MEDIA .. (gold and self.def.gold.splat or looks[pick]))
    if math.random() < .5 then b.splat:SetTexCoord(1, 0, 0, 1) else b.splat:SetTexCoord(0, 1, 0, 1) end
    b.ball:SetSize(20 * big * self.size / PX, 20 * big * self.size / PX)
    local far = math.random()
    b.fly, b.melt = .3 + .3 * far + .2 * math.random(), gold and 12 or 3 + 6 * math.random()   -- far throws take longer
    b.t, b.x, b.y, b.size = 0, corner - max(self.size, size / 2) - far * max(0, w - self.size - size / 2), y, size
    b.arc = 60 * self.size / PX + .08 * far * w                 -- and fly higher
    b.slide = max(0, min(self.size, self.size + h - size * .5 - y))
    self.balls[#self.balls + 1] = b
    self:Start()
end

-- Five quick clicks are too many.
function M:Click()
    if self.act == "crash" or self.dizzy or not self:Awake() then return end
    local now = GetTime()
    if not self.first or now - self.first > QUICK then self.first, self.clicks = now, 0 end
    self.clicks = self.clicks + 1
    if self.clicks >= CLICKS then
        self.first = nil
        if self.act then self.dizzy = true else self:Play("crash") end
    else
        self:Play("roll")
    end
end

-- Turns the face to the mouse when it is close. Called from the box's own
-- animation (Theme.lua), so it costs nothing extra and stops in combat.
function M:Watch(elapsed)
    if not self:Awake() then return end
    local x, y = 0, 0
    if self.scared then
        x = TURN * max(-1, min(1, 2.5 * sin(self.time * 1.9)))    -- looks left, right, left...
    elseif not self.act and not self.asleep then
        local cx, cy = self:GetCenter()
        local mx, my = GetCursorPosition()
        local s = self:GetEffectiveScale()
        if Util.Readable(cx) and Util.Readable(cy) and Util.Readable(mx) and Util.Readable(my) and Util.Readable(s)
            and type(cx) == "number" and type(s) == "number" and s > 0 then
            local dx, dy = mx / s - cx, cy - my / s
            local far = math.sqrt(dx * dx + dy * dy)
            if far < NEAR and far > 0 then
                local turn = TURN * min(1, far / (self.size * .5)) / far
                x, y = dx * turn, dy * turn * .7
            end
        end
    end
    local q = min(1, elapsed * 9)
    local nx, ny = self.lookX + (x - self.lookX) * q, self.lookY + (y - self.lookY) * q
    if math.abs(nx - self.lookX) + math.abs(ny - self.lookY) < .01 then return end
    self.lookX, self.lookY = nx, ny
    if not self:GetScript("OnUpdate") then self:Pose() end     -- else it is drawn anyway
end

-- Afraid of the dark: nil = no, 0 = yes, 1 = something is looking at him.
function M:Scare(fright)
    if self.scared == fright or not self:Awake() then return end
    self.scared = fright
    self:Start()
end

-- Sleeps while you are away.
function M:CheckAFK()
    local away = UnitIsAFK and UnitIsAFK("player")
    self.asleep = Util.Readable(away) and away and self:Awake() and true or false
    if self.asleep then self:Start() end
end

-- Everything back in its place, nothing moving.
function M:Rest()
    self.act, self.t, self.dizzy, self.first = nil, 0, nil, nil
    for i = #self.balls, 1, -1 do self:Melt(i) end
    self:Gild()
    self.hover, self.asleep, self.scared, self.fright = false, false, nil, 0
    self.wave, self.nap, self.time, self.lookX, self.lookY = 0, 0, 0, 0, 0
    self:SetScript("OnUpdate", nil)
    self:Pose()
end

-- ---------------------------------------------------------------------------
-- Making one
-- ---------------------------------------------------------------------------

local PARTS = { "arm", "body", "head", "face", "pile", "scarf", "hat" }   -- back to front

-- Puts on a theme's figure: a texture name (stands still), a table of parts
-- (Themes.lua), or nil for none.
function M:Wear(def)
    self:SetShown(def ~= nil)
    if type(def) == "string" then def = { body = def } end
    self.def, self.shownFace = def, nil
    if def then
        local k = self.size / PX
        for _, name in ipairs(PARTS) do
            local part, t = def[name], self[name]
            t:SetShown(part ~= nil)
            if type(part) == "string" then
                t:SetTexture(MEDIA .. part)
            elseif part and part.file then
                t:SetTexture(MEDIA .. part.file)
                t:SetSize(part.size * k, part.size * k)
            end
        end
        self.body:SetSize(self.size, self.size)
        self.body:SetAlpha(1)
        local moves = def.head ~= nil
        if moves then self.face:SetSize(def.head.size * k, def.head.size * k) end
        for _, s in ipairs(self.stars) do s:SetShown(moves) if moves then s:SetTexture(MEDIA .. def.star) end end
        for _, z in ipairs(self.zs) do z:SetShown(moves) if moves then z:SetTexture(MEDIA .. def.zzz) end end
    end
    self:Rest()
    self:Touch(true)
    self:CheckAFK()
end

-- Hover and click on or off.
function M:Touch(on) self:EnableMouse(on and self:Awake()) end

function Figure.New(parent, size)
    local f = CreateFrame("Button", nil, parent)
    f.size, f.box = size, parent
    f:SetSize(size, size)
    f:SetHitRectInsets(size * .22, size * .18, 0, size * .12)   -- the snowman, not the air around him
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    for k, v in pairs(M) do f[k] = v end
    local function tex(layer, sub, s)
        local t = f:CreateTexture(nil, layer, nil, sub)
        if s then t:SetSize(s * size / PX, s * size / PX) end
        return t
    end
    for i, name in ipairs(PARTS) do f[name] = tex("ARTWORK", i, PX) end
    f.body:SetPoint("BOTTOM")
    f.pile:SetAllPoints()
    f.stars, f.zs = {}, {}
    for i = 1, 4 do f.stars[i] = tex("OVERLAY", 1, 17) end
    for i = 1, 3 do f.zs[i] = tex("OVERLAY", 2) end
    f.balls, f.spare = {}, {}
    f.Bit = function(sub, s) return tex("OVERLAY", sub, s) end

    f:SetScript("OnEnter", function(self) if self:Awake() then self.hover = true self:Start() end end)
    f:SetScript("OnLeave", function(self) self.hover = false end)
    f:SetScript("OnClick", function(self, button)
        if self.scared then return end                            -- too scared to play
        if button == "RightButton" then self:Throw() else self:Click() end
    end)
    f:SetScript("OnHide", function(self) self:Rest() end)
    f:SetScript("OnShow", function(self) self:CheckAFK() end)
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            self:Rest()
            self:EnableMouse(false)
        else
            if event == "PLAYER_REGEN_ENABLED" then self:Touch(true) end
            self:CheckAFK()
        end
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_FLAGS_CHANGED")
    return f
end
