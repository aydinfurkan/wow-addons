-- MageKit curse drawer: part of Quick Buff, glued under its box, a small square per
-- person, to remove curses in combat. The thin handle at the bottom of the box turns
-- purple when someone is cursed; click it to slide the drawer open or closed. Only cursed
-- people show (everyone else's button is there, but draws nothing):
-- click the lit square to cast Remove Lesser Curse on that person. In a raid the
-- drawer has two raid groups in a row.
-- Works in combat:
--   * each square is a secure button with a fixed unit (player, party1-4, raid1-40),
--     so the click needs no change mid-fight, and the handle is a secure button too;
--   * the game's own aura frame (Blizzard_AuraContainer) draws the curse, because
--     in combat Forever hides debuffs from addons. MageKit never knows who is cursed,
--     so the drawer can't open by itself when a curse lands;
--   * what slides is only paint (the skin): the squares themselves never move, they
--     fade in as the skin passes them.
-- The Quick Buff step (Decurse.lua) stays as it is, out of combat only.
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass
local Readable = Util.Readable

local Curses = {}
ns.Curses = Curses

Curses.DEFAULTS = {
    enabled = true,
    alone = true,     -- also there when you're not in a group
    raid = true,      -- in a raid: squares for everyone (off: only your own party)
    open = false,     -- the drawer, as you left it
}
Curses.UNITS = { "player", "party1", "party2", "party3", "party4" }
Curses.RAID_UNITS = {}
for i = 1, 40 do Curses.RAID_UNITS[i] = "raid" .. i end
Curses.COLOR = { .72, .30, 1 }           -- the game's purple for curses
Curses.FAR = .35                         -- how faint an out-of-range or dead member is
local BASE, RAID = 16, 13                -- a square's size, and at most in a raid
local PAD, EDGE, GAP, SPLIT = 5, 3, 2, 4 -- sides, top and bottom, between squares, between two raid groups
local HANDLE_H = 9                       -- the handle
local SPEED = 16                         -- how fast the drawer slides
local QUEUE_H = 22                       -- Quick Buff's waiting row
local SAMPLE_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

local function db() return ns.db and ns.db.curses end

local function Num(f, method)
    if not (f and f[method]) then return end
    local ok, v = pcall(f[method], f)
    if ok and Readable(v) and type(v) == "number" then return v end
end

-- ---------------------------------------------------------------------------
-- What a cursed square looks like
-- ---------------------------------------------------------------------------

-- The curse's icon in a purple outline with a glow. Used on the game's aura
-- button and on MageKit's own sample. Returns the icon texture.
local function Dress(f)
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(.08, .92, .08, .92)
    local c = Curses.COLOR
    local edge = Glass.Outline(f)
    edge:SetColor(c[1], c[2], c[3], 1)
    edge:SetShown(true)
    local glow = f:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize(BASE * 1.85, BASE * 1.85)
    glow:SetVertexColor(c[1], c[2], c[3])
    return icon
end

-- The first letter of who it is, over the curse's icon and its time left.
local function Letter(f)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f)
    top:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
    top:EnableMouse(false)
    local t = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local font, size = t:GetFont()
    if font then t:SetFont(font, size, "OUTLINE") end
    t:SetPoint("CENTER")
    t:SetWidth(BASE + 4)
    t:SetWordWrap(false)
    return t
end

-- The game calls this once, when it makes the aura button of a square.
local function InitAura(a, container)
    a:EnableMouse(false)            -- clicks go to the secure square under it
    a:ClearAllPoints()
    a:SetAllPoints(container)
    a:SetIcon(Dress(a))
    -- Time left, as the usual cooldown sweep. Nice to have: the square works without.
    pcall(function()
        local cd = CreateFrame("Cooldown", nil, a, "CooldownFrameTemplate")
        cd:SetPoint("TOPLEFT", 1, -1)
        cd:SetPoint("BOTTOMRIGHT", -1, 1)
        cd:EnableMouse(false)
        cd:SetReverse(true)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        a:SetDurationCooldown(cd)
    end)
    pcall(function() container.letter = Letter(a) end)
end

-- Can this client draw auras for us?
local function AuraFrameReady()
    local load = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
    if not load then return false end
    local ok, loaded, why = pcall(load, "Blizzard_AuraContainer")
    return ok and (loaded or why == "ALREADY_LOADED") and true or false
end

-- The handle's lit look: all purple.
local function DressHandle(f)
    Glass.Skirt(f):SetColor(.62, .26, .95, 1)
end

local function InitLight(a, container)
    a:EnableMouse(false)            -- clicks go to the handle under it
    a:ClearAllPoints()
    a:SetAllPoints(container)
    DressHandle(a)
end

-- The game's aura frame on `parent` (a square or the handle): shows something while
-- `unit` has a curse, nothing else. init draws it.
local function NewAura(parent, unit, init)
    local failed
    local c
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
        c:SetAllPoints(parent)
        c:AddAuraSlot("curse", "HARMFUL", {
            candidateFilters = { includeDispelTypes = { Curse = true } },
            -- (the game swallows errors in here, so note them)
            initializeFrame = function(a)
                local fine, e = pcall(init, a, c)
                if not fine then failed = e end
            end,
        })
        c:SetUnit(unit)
        c:SetEnabled(true)
    end)
    if ok and not failed then return c end
    Curses.err = tostring(failed or err)
    if c then pcall(c.SetEnabled, c, false) pcall(c.Hide, c) end
end

-- ---------------------------------------------------------------------------
-- The handle, the drawer and the squares
-- ---------------------------------------------------------------------------

-- Shift+drag moves the Quick Buff box, and the drawer with it.
local function PassDrag(f)
    f:RegisterForDrag("LeftButton")
    for _, name in ipairs({ "OnDragStart", "OnDragStop" }) do
        f:SetScript(name, function()
            local box = ns.QuickBuff.button
            local fn = box and box:GetScript(name)
            if fn then fn(box) end
        end)
    end
end

local function Tip(f, title, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title())
        GameTooltip:AddLine(text(), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- The game runs this itself on a click, so it also works in combat.
local TOGGLE = [[
    if button ~= "LeftButton" then return end
    local drawer = self:GetFrameRef("drawer")
    if drawer:IsShown() then drawer:Hide() else drawer:Show() end
]]

function Curses:NewHandle()
    local h = CreateFrame("Button", "MageKitCurseHandle", UIParent, "SecureHandlerClickTemplate")
    h:SetFrameStrata("MEDIUM")
    -- above the box, so the skin (one level lower) lies over the shadow around both
    local box = ns.QuickBuff.button
    h:SetFrameLevel((box and box:GetFrameLevel() or 1) + 2)
    h:SetHeight(HANDLE_H)
    h:RegisterForClicks("AnyUp")
    h:Hide()
    local drawer = CreateFrame("Frame", "MageKitCurseDrawer", h, "SecureFrameTemplate")
    drawer:SetPoint("TOPLEFT", h, "BOTTOMLEFT")
    drawer:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT")
    drawer:SetHeight(1)
    drawer:Hide()
    h:SetFrameRef("drawer", drawer)
    h:SetAttribute("_onclick", TOGGLE)
    h:SetScript("PostClick", function(_, mouse)
        if mouse == "RightButton" then
            if not InCombatLockdown() then ns.Options:Open("Quick Buff") end
            return
        end
        local d = db()
        if d and not self.preview then d.open = drawer:IsShown() and true or false end
        self:Paint()
    end)
    PassDrag(h)
    Tip(h, function() return "Curse drawer" end,
        function() return "Purple: someone is cursed. Click to open or close, also in combat." end)

    -- The skin: one piece behind the handle and the drawer, the same glass as the
    -- box. It is not locked in combat, so it can slide then too.
    local skin = CreateFrame("Frame", nil, h)
    skin:SetPoint("TOPLEFT")
    skin:SetPoint("TOPRIGHT")
    skin:SetHeight(HANDLE_H)
    skin:SetFrameLevel((h:GetFrameLevel() or 3) - 1)
    skin:EnableMouse(false)
    skin.glass = Glass.Skirt(skin)
    skin.outline = Glass.Outline(skin)      -- All set: the box has no fill, only this line
    skin.outline:Stretch(skin, skin, { TOPLEFT = true, TOPRIGHT = true })
    skin.line = skin:CreateTexture(nil, "BORDER")
    skin.line:SetPoint("TOPLEFT")
    skin.line:SetPoint("TOPRIGHT")
    skin.line:SetHeight(1)
    skin.line:SetColorTexture(1, 1, 1, .08)
    self.skin, self.slid = skin, 0
    skin.anim = CreateFrame("Frame", nil, skin)
    skin.anim:Hide()
    skin.anim:SetScript("OnUpdate", function(_, elapsed) self:Slide(elapsed or 0) end)

    Glass.Skirt(h, "HIGHLIGHT"):SetColor(1, 1, 1, .12)
    -- the arrow stays readable over the purple
    local top = CreateFrame("Frame", nil, h)
    top:SetAllPoints(h)
    top:SetFrameLevel((h:GetFrameLevel() or 1) + 20)
    top:EnableMouse(false)
    h.arrow = top:CreateTexture(nil, "OVERLAY")
    h.arrow:SetSize(9, 9)
    h.arrow:SetPoint("CENTER")
    -- MageKit's own lit look: the options sample, and the fallback without the game's aura frame
    h.sample = CreateFrame("Frame", nil, h)
    h.sample:SetAllPoints(h)
    h.sample:EnableMouse(false)
    DressHandle(h.sample)
    h.sample:Hide()
    h.lights = {}
    return h, drawer
end

local function NewSquare(row, i, unit)
    local b = CreateFrame("Button", (row.raid and "MageKitCurseRaid" or "MageKitCurseSquare") .. i, row, "SecureActionButtonTemplate")
    b.unit, b.row = unit, row
    b:SetSize(BASE, BASE)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("unit", unit)
    b:SetScript("PostClick", function(_, mouse)
        if mouse == "RightButton" and not InCombatLockdown() then ns.Options:Open("Quick Buff") end
    end)
    PassDrag(b)
    Tip(b, function() return Util.UnitLabel(unit) end,
        function() return "Lights up when cursed. Click: " .. ns.Decurse.Spell() .. "." end)

    -- Not cursed: nothing to see. The button itself stays: in combat the game doesn't
    -- let an addon show, hide or move it, or know who is cursed.

    -- MageKit's own copy of the cursed look, as on the handle.
    b.sample = CreateFrame("Frame", nil, b)
    b.sample:SetAllPoints(b)
    b.sample:EnableMouse(false)
    Dress(b.sample):SetTexture(SAMPLE_ICON)
    b.sample.letter = Letter(b.sample)
    b.sample:Hide()
    return b
end

-- One page of the drawer: the squares of your party, or of the raid.
function Curses:NewRow(name, units, raid)
    local row = CreateFrame("Frame", name, self.drawer, "SecureFrameTemplate")
    row.raid = raid
    row:SetPoint("TOPLEFT")
    row:SetPoint("TOPRIGHT")
    row:SetHeight(BASE)
    row:Hide()
    local squares, lights = {}, self.handle.lights
    for i, unit in ipairs(units) do
        local b = NewSquare(row, i, unit)
        squares[i] = b
        if self.native then
            b.aura = NewAura(b, unit, InitAura)
            b.light = b.aura and NewAura(self.handle, unit, InitLight)
            if not b.light then self.native = false else lights[#lights + 1] = b.light end
        end
    end
    return row, squares
end

function Curses:Create()
    if self.handle then return end
    -- Secure buttons can't be set up mid-fight (a /reload in combat): wait.
    if InCombatLockdown() then self.waiting = true return self:Listen() end
    self.waiting = nil
    self.native = AuraFrameReady()
    self.handle, self.drawer = self:NewHandle()
    self.frame, self.squares = self:NewRow("MageKitCurseSquares", Curses.UNITS, false)
    self:Listen()
    self:Apply()
end

function Curses:Listen()
    if self.events then return end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "UNIT_NAME_UPDATE", "SPELLS_CHANGED",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event) Curses:OnEvent(event) end)
    -- Distance changes without an event.
    local wait = 0
    ev:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 0)
        if wait > 0 then return end
        wait = .4
        Curses:Place()
        Curses:Paint()
    end)
    self.events = ev
end

-- Both pages; the raid one only once it exists.
function Curses:Pages() return ipairs({ self.squares, self.raidSquares }) end

function Curses:OnEvent(event)
    if self.waiting then
        if event == "PLAYER_REGEN_ENABLED" then self:Create() end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- (fires just before the lockdown) samples end; real squares are back
        if self.preview then self:SetPreview(false) end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, squares in self:Pages() do
            for _, b in ipairs(squares) do
                if b.aura then pcall(b.aura.UpdateAllAuras, b.aura) end
                if b.light then pcall(b.light.UpdateAllAuras, b.light) end
            end
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and not self.dirty then return end
    if event == "UNIT_NAME_UPDATE" then self:Paint() else self:Apply() end
end

-- Every raid square's spot in the grid: a row per raid group, five across. Seats
-- nobody has yet go to the raid units without a person, so someone who joins
-- mid-fight has a place too. Returns unit index -> row, column
-- (from 0), and how many rows are in use.
function Curses.RaidSeats()
    local groups, seats, taken, rows = {}, {}, {}, 1
    for i = 1, #Curses.RAID_UNITS do
        local g
        if IsInRaid() and UnitExists(Curses.RAID_UNITS[i]) then
            local _, _, sub = GetRaidRosterInfo(i)
            g = Readable(sub) and tonumber(sub) or nil
        end
        if g and g >= 1 and g <= 8 and (groups[g] or 0) < 5 then
            local col = groups[g] or 0
            groups[g] = col + 1
            rows = math.max(rows, g)
            seats[i] = { g - 1, col }
            taken[(g - 1) * 5 + col] = true
        end
    end
    local free = 0
    for i = 1, #Curses.RAID_UNITS do
        if not seats[i] then
            while taken[free] do free = free + 1 end
            taken[free] = true
            seats[i] = { math.floor(free / 5), free % 5 }
        end
    end
    return seats, rows
end

-- Shows or hides a row through the game, so it also changes mid-fight.
local function Drive(row, driver, shown)
    if driver ~= row.driver then
        row.driver = driver
        if driver then RegisterStateDriver(row, "visibility", driver)
        else UnregisterStateDriver(row, "visibility") end
    end
    if not driver then row:SetShown(shown) end
end

-- What a page's squares do: the click, the game's aura frames, who has a square.
local function SetUp(squares, on, sample)
    local spell = ns.Decurse.Spell()
    for _, b in ipairs(squares) do
        b:SetAttribute("type1", not sample and "spell" or nil)
        b:SetAttribute("spell1", not sample and spell or nil)
        for _, aura in pairs({ b.aura, b.light }) do pcall(aura.SetEnabled, aura, on and not sample) end
        if b.unit ~= "player" then
            local watch = on and not sample
            if watch ~= b.watched then
                b.watched = watch
                if watch then RegisterUnitWatch(b) else UnregisterUnitWatch(b) end
            end
            if not watch then b:SetShown(sample) end
        end
    end
end

-- One page's squares, centered: your party in a row, a raid ten in a row (two groups).
local function LayPage(row, squares, width, seats, rows)
    local s = BASE
    if seats then
        s = math.min(RAID, (width - 2 * PAD - 8 * GAP - SPLIT) / 10)
        rows = math.ceil(rows / 2)
    end
    local scale = s / BASE
    local wide = seats and 10 * s + 8 * GAP + SPLIT or #squares * (s + GAP) - GAP
    local from = math.max(PAD, (width - wide) / 2)
    for i, b in ipairs(squares) do
        local line, col, x = 0, i - 1, 0
        if seats then
            line, col = seats[i][1], seats[i][2]
            if line % 2 == 1 then col, x = col + 5, SPLIT - GAP end
            line = math.floor(line / 2)
        end
        b.top = EDGE + line * (s + GAP)
        b.size = s
        b:SetScale(scale)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", row, "TOPLEFT", (from + x + col * (s + GAP)) / scale, -b.top / scale)
    end
    row.h = 2 * EDGE + rows * (s + GAP) - GAP
    row:SetHeight(row.h)
end

-- Hangs the handle under the Quick Buff box (and its waiting row), as wide as the
-- box. Anchored to the box itself, never to the waiting row: whatever a secure
-- frame hangs on gets locked in combat too.
function Curses:Place(force)
    local h, box = self.handle, ns.QuickBuff.button
    if not h or not box or InCombatLockdown() then return end
    local y = box.queue:IsShown() and -QUEUE_H or 0
    if force or y ~= self.y then
        self.y = y
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, y)
        h:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, y)
    end
    local width = math.max(90, Num(box, "GetWidth") or 130)
    if force or width ~= self.width then
        self.width = width
        LayPage(self.frame, self.squares, width, nil, 1)
        if self.raidFrame then
            local seats, rows = Curses.RaidSeats()
            LayPage(self.raidFrame, self.raidSquares, width, seats, self.preview and 8 or rows)
        end
    end
end

-- The piece that hangs under the box, for its corners, its shadow and the theme's
-- lights; nil when there is no handle.
function Curses.Bottom()
    local h = Curses.handle
    return h and h:IsShown() and Curses.skin or nil
end

-- The skin looks like the box: glass, or with All set only an outline.
function Curses:Look(look, colors)
    local skin = self.skin
    if not (skin and self.handle) then return end
    local set, u, o = look == "set", colors.under, colors.outlineSet
    skin.glass:SetColor(u[1], u[2], u[3], set and 0 or u[4])
    skin.outline:SetColor(o[1], o[2], o[3], o[4])
    skin.outline:SetShown(set)
    skin.line:SetShown(not set)
end

-- How far the drawer should be out: the page the game shows now.
local function Goal(self)
    if not self.drawer:IsShown() then return 0 end
    local raid = self.raidFrame
    return (raid and raid:IsShown() and raid.h) or (self.frame:IsShown() and self.frame.h) or 0
end

-- One step of the slide: quick at first, then softer. Paint only, so also in combat.
function Curses:Slide(elapsed)
    local goal = Goal(self)
    self.slid = self.slid + (goal - self.slid) * math.min(1, elapsed * SPEED)
    if math.abs(goal - self.slid) < .4 then self.slid = goal self.skin.anim:Hide() end
    self.skin:SetHeight(HANDLE_H + self.slid)
    for _, squares in self:Pages() do
        if squares[1].row:IsShown() then
            for _, b in ipairs(squares) do self:Fade(b) end
        end
    end
end

-- A square shows as the skin passes it.
function Curses:Fade(b)
    local seen = math.max(0, math.min(1, (self.slid - (b.top or 0)) / (b.size or BASE)))
    b:SetAlpha((b.faint and Curses.FAR or 1) * seen)
end

-- Settings, group and spell -> the drawer. Out of combat only: the game locks
-- secure frames in combat, so changes made then wait for the end of the fight.
-- People who join or leave mid-fight still get or lose their square: the game's
-- unit watch does that.
function Curses:Apply()
    local d = db()
    if not self.handle or not d then return end
    if InCombatLockdown() then
        self.dirty = true
        self:Paint()
        return
    end
    self.dirty = nil
    local sample = self.preview and d.enabled and ns.db.shown and true or false
    -- part of Quick Buff: off with it
    local on = d.enabled and ns.db.shown and (sample or ns.Decurse.Known()) and true or false
    local inRaid = IsInRaid() and true or false

    -- The raid page is made the first time it is needed. From then on the game
    -- itself switches between the two pages, so that also works mid-fight.
    if on and d.raid and inRaid and not self.raidFrame then
        self.raidFrame, self.raidSquares = self:NewRow("MageKitCurseRaid", Curses.RAID_UNITS, true)
    end
    local raid = on and d.raid and self.raidFrame and true or false
    local both = raid and not sample

    SetUp(self.squares, on, sample)
    Drive(self.frame, both and "[group:raid] hide; show" or nil, on and not (raid and inRaid))
    if self.raidFrame then
        SetUp(self.raidSquares, raid, sample)
        Drive(self.raidFrame, both and "[group:raid] show; hide" or nil, raid and inRaid)
    end
    Drive(self.handle, on and not sample and not d.alone and "[group] show; hide" or nil, on)
    self.drawer:SetShown(sample or d.open and true or false)
    self:Place(true)
    self:Paint()
end

-- The first letter of a name, a whole character.
local function Short(name)
    local out, n = "", 0
    for ch in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > 1 then break end
        out = out .. ch
    end
    return out
end

local function PaintName(b, there, sample)
    local name = there and UnitName(b.unit)
    local text, r, g, bl = sample and b.unit:match("%d+$") or "", 1, 1, 1
    if Readable(name) and type(name) == "string" then
        text = Short(name)
        local _, class = UnitClass(b.unit)
        local c = Readable(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then r, g, bl = c.r, c.g, c.b end
    end
    for _, t in pairs({ b.sample.letter, b.aura and b.aura.letter }) do
        t:SetText(text)
        t:SetTextColor(r, g, bl)
    end
end

-- Names, the arrow and how far everyone is. Touches nothing the game locks in combat.
function Curses:Paint()
    local h = self.handle
    local glued = h and h:IsShown() and true or false
    if glued ~= self.glued then             -- the box's corners and shadow follow
        self.glued = glued
        ns.QuickBuff:FitHalo()
    end
    if not glued then return end
    if self.slid ~= Goal(self) then self.skin.anim:Show() end
    local open = self.drawer:IsShown() and true or false
    if open ~= h.open then
        h.open = open
        h.arrow:SetTexture(open and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
    end
    local sample = self.preview and not InCombatLockdown() and true or false
    local spell = ns.Decurse.Spell()
    local any = false
    for _, squares in self:Pages() do
        if squares[1].row:IsShown() then
            for i, b in ipairs(squares) do any = self:PaintSquare(b, i, sample, spell) or any end
        end
    end
    h.sample:SetShown(any)
end

-- Returns true when MageKit itself shows this one as cursed (sample or fallback).
function Curses:PaintSquare(b, i, sample, spell)
    local unit = b.unit
    local there = UnitExists(unit)
    PaintName(b, there, sample)
    local faint = false
    if there and not sample then
        local dead = UnitIsDeadOrGhost(unit)
        faint = (Readable(dead) and dead) or Util.InRange(spell, unit) == false
    end
    b.faint = faint
    self:Fade(b)
    -- sample: the third square; no aura frame: what MageKit can read itself
    local cursed = false
    if sample then cursed = i == 3
    elseif not self.native and there then cursed = ns.Decurse.CurseOn(unit) ~= nil end
    b.sample:SetShown(cursed)
    return cursed
end

-- ---------------------------------------------------------------------------
-- Preview, report
-- ---------------------------------------------------------------------------

-- While the options tab is open: the drawer open, with samples, one of them "cursed".
function Curses:SetPreview(on)
    self.preview = on and not InCombatLockdown() and true or false
    self:Apply()
end

-- /magekit curses: what the game gives the squares (for checking in game).
function Curses.Report()
    local self = Curses
    if not self.handle then Util.Print("Curse drawer: waiting for combat to end.") return end
    Util.Print(("Curse drawer: %s, spell known %s, game aura frame %s."):format(
        db().enabled and "on" or "off", tostring(ns.Decurse.Known()),
        self.native and "yes (works in combat)" or "no, out of combat only" .. (self.err and ": " .. self.err or "")))
    Util.Print(("Handle %s, drawer %s."):format(self.handle:IsShown() and "shown" or "hidden",
        self.drawer:IsShown() and "open" or "closed"))
    local inRaid = self.raidFrame and self.raidFrame:IsShown()
    for _, b in ipairs(inRaid and self.raidSquares or self.squares) do
        if UnitExists(b.unit) then
            local r = Util.InRange((ns.Decurse.Spell()), b.unit)
            print(("  %s: %s, square %s, in range %s"):format(b.unit, Util.UnitLabel(b.unit),
                b:IsShown() and "ready" or "hidden", r == nil and "unknown" or tostring(r)))
        end
    end
end
