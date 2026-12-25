-- MageKit: a theme's small character (the Christmas snowman). It is drawn in
-- parts so it can move: hover and it waves, click and its head rolls along the
-- box and jumps back on. Does nothing in combat, and clicks go through it then.
local _, ns = ...

local Figure = {}
ns.Figure = Figure

local MEDIA = "Interface\\AddOns\\MageKit\\Media\\"
local PX = 128                 -- the figure is drawn in a 128 x 128 square; positions below are in its pixels
local WAVE_IN = .18            -- seconds for the arm to go up or down
-- The head's trip in seconds: falls off, rolls away, rolls back, jumps on.
local FALL, AWAY, BACK, JUMP = .35, .75, .85, .50
local TRIP = FALL + AWAY + BACK + JUMP

-- Where the head is `t` seconds into its trip: x, y from its place on the neck (y down).
function Figure.Trip(t, def)
    local side, drop, far = -def.fall[1], def.fall[2], -def.roll
    if t <= 0 or t >= TRIP then return 0, 0 end
    if t < FALL then
        local p = t / FALL
        return side * p, drop * p * p - 10 * math.sin(p * math.pi)
    end
    t = t - FALL
    if t < AWAY then
        local p = 1 - t / AWAY
        return side + (far - side) * (1 - p * p), drop          -- slows down
    end
    t = t - AWAY
    if t < BACK then
        local p = t / BACK
        return far + (side - far) * p * p * (3 - 2 * p), drop   -- speeds up, then slows down
    end
    local p = (t - BACK) / JUMP
    return side * (1 - p), drop * (1 - p) - 26 * math.sin(p * math.pi)
end

-- How far the hat has dropped onto the scarf while the head is away.
function Figure.HatDrop(t, def)
    local down = math.min(1, math.max(0, (t - .08) / .22))
    local up = math.min(1, math.max(0, (t - (TRIP - .28)) / .20))
    return def.hatDrop * (down * down - up)
end

local M = {}

-- Puts every part where it belongs now.
function M:Pose()
    local def, k = self.def, self.size / PX
    if not def or not def.head then return end
    local h = def.head
    local x, y = 0, 0
    if self.trip then x, y = Figure.Trip(self.trip, h) end
    self.head:SetPoint("CENTER", self, "TOPLEFT", (h.x + x) * k, -(h.y + y) * k)
    if self.head.SetRotation then self.head:SetRotation(-x / h.r) end      -- it rolls, it doesn't slide
    self.hat:SetPoint("TOPLEFT", 0, -(self.trip and Figure.HatDrop(self.trip, h) or 0) * k)
    local up = self.wave or 0
    if self.arm.SetRotation then
        self.arm:SetRotation(up * (.45 + .42 * math.sin((self.time or 0) * 11)))
    end
end

local function Moving(self, elapsed)
    elapsed = math.min(elapsed or 0, .1)
    self.time = (self.time or 0) + elapsed
    local step = elapsed / WAVE_IN
    self.wave = self.hover and math.min(1, (self.wave or 0) + step) or math.max(0, (self.wave or 0) - step)
    if self.trip then
        self.trip = self.trip + elapsed
        if self.trip >= TRIP then self.trip = nil end
    end
    self:Pose()
    if not self.trip and not self.hover and self.wave == 0 then self:SetScript("OnUpdate", nil) end
end

function M:Start() self:SetScript("OnUpdate", Moving) end

function M:Rest()
    self.trip, self.hover, self.wave, self.time = nil, false, 0, 0
    self:SetScript("OnUpdate", nil)
    self:Pose()
end

-- Puts on a theme's figure: a texture name (stands still), a table of parts
-- (Themes.lua), or nil for none.
function M:Wear(def)
    self:SetShown(def ~= nil)
    if not def then self.def = nil return end
    if type(def) == "string" then def = { body = def } end
    self.def = def
    self.body:SetTexture(MEDIA .. def.body)
    local k = self.size / PX
    for _, name in ipairs({ "arm", "head", "scarf", "hat" }) do
        local part = def[name]
        local t = self[name]
        t:SetShown(part ~= nil and def.head ~= nil)
        if part then
            t:SetTexture(MEDIA .. (type(part) == "table" and part.file or part))
            if type(part) == "table" then
                t:SetSize(part.size * k, part.size * k)
                t:SetPoint("CENTER", self, "TOPLEFT", part.x * k, -part.y * k)
            end
        end
    end
    self:Rest()
    self:Touch(not InCombatLockdown())
end

-- Hover and click on or off.
function M:Touch(on) self:EnableMouse(on and self.def ~= nil and self.def.head ~= nil) end

function Figure.New(parent, size)
    local f = CreateFrame("Button", nil, parent)
    f.size = size
    f:SetSize(size, size)
    f:SetHitRectInsets(size * .22, size * .18, 0, size * .12)   -- the snowman, not the air around him
    for i, name in ipairs({ "arm", "body", "head", "scarf", "hat" }) do
        f[name] = f:CreateTexture(nil, "OVERLAY", nil, i)
    end
    f.body:SetAllPoints()
    f.scarf:SetAllPoints()
    f.hat:SetSize(size, size)
    for k, v in pairs(M) do f[k] = v end
    f:SetScript("OnEnter", function(self) self.hover = true self:Start() end)
    f:SetScript("OnLeave", function(self) self.hover = false end)
    f:SetScript("OnClick", function(self)
        if self.trip or InCombatLockdown() then return end
        self.trip = 0
        self:Start()
    end)
    f:SetScript("OnHide", function(self) self:Rest() end)
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Rest() self:Touch(false) else self:Touch(true) end
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    return f
end
