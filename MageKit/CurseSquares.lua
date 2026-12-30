-- MageKit curse button: part of Quick Buff. In a fight, one button as big as the target
-- button slides out at the end of the box when someone is cursed (the target button is
-- away in combat). It looks and moves like the target button, in purple. Click it to cast Remove Lesser Curse on that person; "+2" in its
-- corner: two more are cursed, they come up next.
--
-- In combat Forever hides debuffs from addons, and an addon can't show, move or aim a
-- secure button. So MageKit never knows who is cursed; the game's own parts do it all:
--   * each person has an aura container of the game (Blizzard_AuraContainer) that shows
--     their curse. It sizes itself: one button wide with a curse, 1 px without;
--   * the containers hang on each other in a row, so the cursed ones close up by
--     themselves, the first one at the box. Only that first place is in view;
--   * each person has a secure button with a fixed unit, pinned to both sides of their
--     container: it lies under the icon, and has no width without a curse;
--   * the slide is an animation handed to the game, which plays it as a curse comes up
--     (it has none for a curse that goes: that button is gone at once);
--   * the row's end is as many buttons away as people are cursed. A strip of numbers
--     hangs on it, with a small window over the strip: the right number is in view.
-- Out of combat the box itself removes curses (Decurse.lua).
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass
local Readable = Util.Readable

local Curses = {}
ns.Curses = Curses

Curses.DEFAULTS = {
    enabled = true,
    alone = true,     -- also when you're not in a group
    raid = true,      -- in a raid: everyone (off: only your own party)
}
Curses.UNITS = { "player", "party1", "party2", "party3", "party4" }
Curses.RAID_UNITS = {}
for i = 1, 40 do Curses.RAID_UNITS[i] = "raid" .. i end
-- Like the target button: as high as the box, 2 wider. Set by Curses:Fit; never scaled,
-- that would blur it.
local H, W = 36, 38
-- What hangs on a container may not run layout scripts (they would give curses away).
local PINNED = "DisableUntrustedLayoutScriptsTemplate"
local SAMPLE_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

local function db() return ns.db and ns.db.curses end

local function Num(f, method)
    if not (f and f[method]) then return end
    local ok, v = pcall(f[method], f)
    if ok and Readable(v) and type(v) == "number" then return v end
end

-- ---------------------------------------------------------------------------
-- What it looks like
-- ---------------------------------------------------------------------------

local function Icon(f)
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetSize(H - 10, H - 10)
    icon:SetTexCoord(.08, .92, .08, .92)
    Glass.RoundIcon(f, icon)
    return icon
end

-- The purple of the button, top and bottom.
local TOP, BOTTOM = { .34, .16, .50, .90 }, { .18, .08, .29, .90 }
local OPEN, CLOSE = .24, .16             -- seconds to slide out and back (as the target button)

-- The button without its icon: a part of the box in purple, with the thin line where it
-- joins the box.
local function Back(f, side)
    local near = side == "LEFT" and "RIGHT" or "LEFT"
    local panel = Glass.Panel(f)
    panel:SetColors(TOP, BOTTOM, H)
    panel:SetRound(true, true, nil, near)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetWidth(1)
    line:SetColorTexture(1, 1, 1, .12)
    line:SetPoint("TOP" .. near, 0, -4)
    line:SetPoint("BOTTOM" .. near, 0, 4)
    return line
end

-- The box's own corners are round: purple behind them, so the button joins it squarely.
-- `f` is the box's last R units.
local R = Glass.RADIUS
local function Joint(f)
    for _, c in ipairs({ { "TOP", TOP }, { "BOTTOM", BOTTOM } }) do
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(c[2][1], c[2][2], c[2][3], c[2][4])
        t:SetPoint(c[1])
        t:SetSize(R, R)
    end
end

local function Text(f, template, point, x, y)
    local t = f:CreateFontString(nil, "OVERLAY", template)
    local font, size = t:GetFont()
    if font then t:SetFont(font, size, "OUTLINE") end
    t:SetPoint(point, x, y)
    return t
end

-- "+n" on a dark rounded background.
local COUNT_H = 14
local function Count(parent, n, template)
    local f = CreateFrame("Frame", nil, parent, template)
    f:SetSize(n > 9 and 26 or 19, COUNT_H)
    f:EnableMouse(false)
    Glass.Panel(f):SetColors({ .05, .03, .08, .92 }, { .05, .03, .08, .92 }, COUNT_H)
    f.text = Text(f, "NumberFontNormalSmall", "CENTER", 0, 0)
    f.text:SetText("+" .. n)
    return f
end

-- The slide: out of the box's end, the icon growing with it.
local function SlideIn(a, part, face, side)
    local g = a:CreateAnimationGroup()
    local function Grow(f, x, y, origin)
        local s = g:CreateAnimation("Scale")
        s:SetTarget(f)
        s:SetDuration(OPEN)
        s:SetSmoothing("OUT")
        s:SetOrigin(origin, 0, 0)
        s:SetScaleFrom(x, y)
        s:SetScaleTo(1, 1)
    end
    Grow(part, .03, 1, side == "LEFT" and "RIGHT" or "LEFT")
    Grow(face, 1, .03, "CENTER")         -- (it is in `part`, so its width grows already)
    a:AddAuraShownAnimation(g)
end

-- The game calls this for each aura button it makes; afterwards it is off limits.
local function InitAura(a, side)
    a:SetSize(W + 2, H)             -- (starts 1 px early: this centers it)
    a:EnableMouse(false)            -- clicks go to the secure button
    local part = CreateFrame("Frame", nil, a)
    part:SetSize(W, H)
    part:SetPoint("CENTER")
    part:EnableMouse(false)
    Back(part, side)
    local face = CreateFrame("Frame", nil, part)
    face:SetAllPoints(part)
    face:EnableMouse(false)
    a:SetIcon(Icon(face))
    -- Nice to have: without it the button just appears.
    local ok, err = pcall(SlideIn, a, part, face, side)
    if not ok then Curses.slideErr = tostring(err) end
end

-- The game's aura container for one person: one curse, or nothing.
-- An empty one is still 1 px wide, so each one starts 1 px back (Chain) and its button
-- is 1 px wider.
local function NewContainer(row, unit)
    local failed
    local c
    local h, w, side = H, W, Curses.side
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, row.view, "CustomAuraContainerTemplate")
        c:AddAuraGroup("curse", "HARMFUL", {
            maxFrameCount = 1,
            layout = { elementWidth = W + 1, elementHeight = H },
            candidateFilters = { includeDispelTypes = { Curse = true } },
            -- (the game swallows errors in here, so note them)
            initializeFrame = function(a)
                local nowH, nowW = H, W                 -- (it may make more later)
                H, W = h, w
                local fine, e = pcall(InitAura, a, side)
                H, W = nowH, nowW
                if not fine then failed = e end
            end,
        })
        c:SetUnit(unit)
        c:SetEnabled(false)              -- Paint turns it on
    end)
    if ok and not failed then return c end
    Curses.err = tostring(failed or err)
    if c then pcall(c.SetEnabled, c, false) pcall(c.Hide, c) end
end

-- ---------------------------------------------------------------------------
-- The buttons
-- ---------------------------------------------------------------------------

-- Shift+drag moves the Quick Buff box, and this button with it.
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

-- One person: their container and the secure button.
local function NewPerson(row, name, i, unit, level)
    local c = NewContainer(row, unit)
    if not c then return end
    c:SetFrameLevel(level + 3)
    local b = CreateFrame("Button", name .. i, row.view,
        "SecureActionButtonTemplate, " .. PINNED)
    b.unit, b.aura = unit, c
    b:SetFrameLevel(level + 20)
    b:SetHeight(H)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("unit", unit)
    PassDrag(b)
    Glass.Panel(b, "HIGHLIGHT"):SetColors({ 1, 1, 1, .10 }, { 1, 1, 1, .10 }, H)
    return b
end

-- Hangs f at the end of the box.
local function Hang(f, side)
    f:ClearAllPoints()
    f:SetPoint("TOP" .. (side == "LEFT" and "RIGHT" or "LEFT"), ns.QuickBuff.button, "TOP" .. side)
end

-- Hangs everything on the containers, growing away from the box. `side`: the end of the
-- box it is at.
local function Chain(row, side)
    local left = side == "LEFT"
    local near, far, out = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT", left and -1 or 1
    local flow = AnchorUtil.FlowDirection
    local function Pin(f, c)
        f:ClearAllPoints()
        f:SetPoint("TOP" .. near, c, "TOP" .. near, out, 0)
        f:SetPoint("TOP" .. far, c, "TOP" .. far, 0, 0)
    end
    local last
    for _, b in ipairs(row.people) do
        local c = b.aura
        c:SetFlowLayoutAnchorPoint("TOP" .. near)
        c:SetFlowLayoutGrowthDirection(left and flow.Left or flow.Right, flow.Down)
        c:ClearAllPoints()
        c:SetPoint("TOP" .. near, last or row, "TOP" .. (last and far or near), -out, 0)
        Pin(b, c)
        last = c
    end
    -- The end of the last one is n buttons from the box.
    row.gate:ClearAllPoints()
    row.gate:SetPoint("TOP" .. near, row, "TOP" .. near, -out * (R + 1), 0)   -- (+1: never 0 wide)
    row.gate:SetPoint("TOP" .. far, last, "TOP" .. far, -out * R, 0)
    row.joint:ClearAllPoints()
    row.joint:SetPoint("TOP" .. far, row, "TOP" .. near)
    row.strip:ClearAllPoints()
    row.strip:SetPoint("TOPLEFT", last, "TOP" .. far, 0, -(H - COUNT_H - 2))
    for n, t in pairs(row.counts) do
        t:ClearAllPoints()
        t:SetPoint("RIGHT", row.strip, "LEFT", (left and n * W or -(n - 1) * W) - 2, 0)
    end
end

-- One set: for your party, or for the raid. The row is the one place in view.
function Curses:NewRow(name, units, raid)
    local box = ns.QuickBuff.button
    local level = (box:GetFrameLevel() or 1) + 1
    local row = CreateFrame("Frame", name, box, "SecureFrameTemplate")
    row.raid = raid
    row:SetSize(W, H)
    row:Hide()
    row.view = CreateFrame("Frame", nil, row)
    row.view:SetAllPoints(row)
    row.view:SetClipsChildren(true)
    row.view:EnableMouse(false)
    -- Where it joins the box, behind both. The gate around it is only open with a curse.
    row.gate = CreateFrame("Frame", nil, row, PINNED)
    row.gate:SetHeight(H)
    row.gate:SetClipsChildren(true)
    row.gate:SetFrameLevel(math.max(0, level - 2))
    row.gate:EnableMouse(false)
    row.joint = CreateFrame("Frame", nil, row.gate)
    row.joint:SetSize(R, H)
    row.joint:EnableMouse(false)
    Joint(row.joint)
    -- "+n", bottom right: a window over the strip of numbers.
    local window = CreateFrame("Frame", nil, row.view)
    window:SetSize(W - 4, COUNT_H)
    window:SetPoint("BOTTOM", 0, 2)
    window:SetClipsChildren(true)
    window:SetFrameLevel(level + 14)
    window:EnableMouse(false)
    row.strip = CreateFrame("Frame", nil, window, PINNED)
    row.strip:SetSize(1, COUNT_H)
    row.strip:EnableMouse(false)
    row.counts = {}
    for n = 2, #units do row.counts[n] = Count(row.strip, n - 1, PINNED) end
    row.people = {}
    for i, unit in ipairs(units) do
        local b = NewPerson(row, name .. "_", i, unit, level)
        if not b then self.native = false break end
        row.people[i] = b
    end
    if self.native then
        Hang(row, self.side)
        Chain(row, self.side)
    end
    return row
end

-- The sample for the options tab: slides out and back exactly like the target button.
function Curses:NewSample()
    local s = CreateFrame("Frame", nil, ns.QuickBuff.button)
    s:SetSize(W, H)
    s:EnableMouse(false)
    s:Hide()
    s.joint = CreateFrame("Frame", nil, s)
    s.joint:SetSize(R, H)
    s.joint:SetFrameLevel(math.max(0, (ns.QuickBuff.button:GetFrameLevel() or 1) - 1))
    s.joint:EnableMouse(false)
    Joint(s.joint)
    s.view = CreateFrame("Frame", nil, s)                        -- what is out so far
    s.view:SetHeight(H)
    s.view:SetClipsChildren(true)
    s.view:EnableMouse(false)
    s.part = CreateFrame("Frame", nil, s.view)                   -- comes out from behind the box
    s.part:SetSize(W, H)
    s.part:EnableMouse(false)
    Back(s.part, self.side)
    s.face = CreateFrame("Frame", nil, s.part)                   -- in front of the panel
    s.face:SetAllPoints(s.view)
    s.face:EnableMouse(false)
    s.icon = Icon(s.face)
    s.icon:SetTexture(SAMPLE_ICON)
    s.count = Count(s.face, 1)
    s.count:SetPoint("BOTTOMRIGHT", s.part, "BOTTOMRIGHT", -2, 2)
    local side = self.side
    local near = side == "LEFT" and "RIGHT" or "LEFT"
    Hang(s, side)
    s.joint:SetPoint("TOP" .. side, s, "TOP" .. near)
    s.view:SetPoint("TOP" .. near)
    s.part:SetPoint("TOP" .. side, s.view, "TOP" .. side)
    s.p, s.want = 0, 0
    s:SetScript("OnUpdate", function(_, elapsed) Curses:Animate(elapsed or 0) end)
    return s
end

local function DrawSample(s)
    local out = 1 - (1 - s.p) ^ 3                                -- quick start, soft end
    s.view:SetWidth(math.max(1, W * out))
    s.icon:SetSize(math.max(1, (H - 10) * out), math.max(1, (H - 10) * out))
    s.icon:SetAlpha(s.p)
end

function Curses:Animate(elapsed)
    local s = self.sample
    if s.p == s.want and (s.p > 0 or not s:IsShown()) then return end
    if s.p < s.want then s.p = math.min(1, s.p + elapsed / OPEN)
    else s.p = math.max(0, s.p - elapsed / CLOSE) end
    DrawSample(s)
    if s.p > 0 then return end
    s:Hide()
    ns.TargetBuff:Refresh()                                      -- its place is free again
end

-- now: no slide (a fight starts).
function Curses:ShowSample(on, now)
    local s = self.sample
    s.want = on and 1 or 0
    if now then s.p = s.want DrawSample(s) s:SetShown(on)
    elseif on and not s:IsShown() then DrawSample(s) s:Show() end
end

function Curses:Create()
    if self.sets or not ns.QuickBuff.button then return end
    -- Secure buttons can't be set up mid-fight (a /reload in combat): wait.
    if InCombatLockdown() then self.waiting = true return self:Listen() end
    self.waiting = nil
    self.native = Util.AuraFrameReady()
    self.sets = {}
    self:Listen()
    self:Apply()
end

function Curses:Listen()
    if self.events then return end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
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

-- Both sets; the raid one only once it exists.
function Curses:Rows()
    local rows = {}
    if self.party then rows[1] = self.party end
    if self.raid then rows[#rows + 1] = self.raid end
    return ipairs(rows)
end

function Curses:OnEvent(event)
    if self.waiting then
        if event == "PLAYER_REGEN_ENABLED" then self:Create() end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- (fires just before the lockdown) the sample ends
        if self.preview or self.sample:IsShown() then
            self:SetPreview(false)
            self:ShowSample(false, true)
            ns.TargetBuff:HideForCombat()
        end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, row in self:Rows() do
            for _, b in ipairs(row.people) do pcall(b.aura.UpdateAllAuras, b.aura) end
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and not self.dirty then return end
    self:Apply()
end

-- Shows a row through the game, so it also changes mid-fight. No driver: hidden.
local function Drive(row, driver)
    if driver ~= row.driver then
        row.driver = driver
        if driver then RegisterStateDriver(row, "visibility", driver)
        else UnregisterStateDriver(row, "visibility") end
    end
    if not driver then row:Hide() end
end

-- What a row's buttons cast, and whether the game watches for curses.
local function SetUp(row, on)
    local spell = ns.Decurse.Spell()
    for _, b in ipairs(row.people) do
        b:SetAttribute("*type1", on and "spell" or nil)      -- (*: also with Shift, Ctrl or Alt held)
        b:SetAttribute("*spell1", on and spell or nil)
        b.on = on
        if not on then b.watched = false pcall(b.aura.SetEnabled, b.aura, false) end
    end
end

-- Where the button goes and how high it is: at the right end of the box, the left end only
-- when it would leave the screen; the box is lower when you're alone.
local function Spot()
    local box = ns.QuickBuff.button
    local high = box.h or 36
    local right, edge = Num(box, "GetRight"), Num(UIParent, "GetRight")
    return high, right and edge and right + high + 2 > edge and "LEFT" or "RIGHT"
end

-- What the game made keeps its size, so there is a set of buttons per height and side,
-- made when it is first needed.
function Curses:Fit()
    local high, side = Spot()
    if self.sample and high == self.high and side == self.side then return end
    if self.sample then                                  -- put the old set away
        self:ShowSample(false, true)
        for _, row in self:Rows() do SetUp(row, false) Drive(row, nil) end
    end
    self.high, self.side = high, side
    H, W = high, high + 2
    Curses.W = W
    local key = side .. high
    local set = self.sets[key]
    if not set then
        set = { key = side == "RIGHT" and high == 36 and "" or key }
        self.sets[key] = set
        set.sample = self:NewSample()
        if self.native then set.party = self:NewRow("MageKitCurseParty" .. set.key, Curses.UNITS, false) end
        if not self.native then set.party = nil end
    end
    self.set, self.sample, self.party, self.raid = set, set.sample, set.party, set.raid
end

-- The box may have moved or changed its height.
function Curses:Place(force)
    if not self.sample or InCombatLockdown() then return end
    local high, side = Spot()
    if force or high ~= self.high or side ~= self.side then self:Apply() end
end

-- Settings, group and spell -> the button. Out of combat only: the game locks secure
-- frames in combat, so changes made then wait for the end of the fight.
function Curses:Apply()
    local d = db()
    if not self.sets or not d then return end
    if InCombatLockdown() then
        self.dirty = true
        self:Paint()
        return
    end
    self.dirty = nil
    self:Fit()
    self:ShowSample(self.preview and d.enabled and ns.db.shown and true or false)
    -- part of Quick Buff: off with it
    local on = self.native and d.enabled and ns.db.shown and ns.Decurse.Known() and true or false
    -- The raid set is made the first time it is needed. From then on the game itself
    -- picks the set, so that also works mid-fight. In combat only: before it, the box
    -- removes curses and the target button has this place.
    if on and d.raid and IsInRaid() and not self.raid then
        self.raid = self:NewRow("MageKitCurseRaid" .. self.set.key, Curses.RAID_UNITS, true)
        if not self.native then
            self.raid = nil              -- (the party one still works)
            self.native = true
        end
        self.set.raid = self.raid
    end
    local raid = on and d.raid and self.raid and true or false
    if self.party then
        SetUp(self.party, on)
        Drive(self.party, on and "[combat" .. (d.alone and "" or ",group") .. (raid and ",nogroup:raid" or "") .. "] show; hide" or nil)
    end
    if self.raid then
        SetUp(self.raid, raid)
        Drive(self.raid, raid and "[combat,group:raid] show; hide" or nil)
    end
    self:Paint()
end

-- Someone too far away or dead can't be cured: the game stops watching them, so the next
-- person comes up and "+n" counts only who you can help. This also works in combat (their
-- container just closes up). Unknown range counts as near.
function Curses:Paint()
    local spell = ns.Decurse.Spell()
    for _, row in self:Rows() do
        for _, b in ipairs(row.people) do
            local on = b.on or false
            if on and UnitExists(b.unit) then
                local dead = UnitIsDeadOrGhost(b.unit)
                if Readable(dead) and dead or Util.InRange(spell, b.unit) == false then on = false end
            end
            if on ~= b.watched then
                b.watched = on
                pcall(b.aura.SetEnabled, b.aura, on)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Preview, report
-- ---------------------------------------------------------------------------

-- The options: a sample. The target button makes room.
function Curses:SetPreview(on)
    self.preview = on and not InCombatLockdown() and true or false
    if self.preview then ns.TargetBuff:HideForCombat() else ns.TargetBuff:Refresh() end
    self:Apply()
end

-- /magekit curses: what the game gives the button (for checking in game).
function Curses.Report()
    local self = Curses
    if not self.sample then Util.Print("Curse button: waiting for combat to end.") return end
    Util.Print(("Curse button: %s, spell known %s, game aura frame %s."):format(
        db().enabled and "on" or "off", tostring(ns.Decurse.Known()),
        self.native and "yes" or "no, so it can't work" .. (self.err and ": " .. self.err or "")))
    if self.slideErr then Util.Print("No slide: " .. self.slideErr) end
    for _, row in self:Rows() do
        Util.Print(("%s: %s, at the %s."):format(row.raid and "Raid" or "Party", row:IsShown() and "on" or "waiting for a fight",
            (self.side or "?"):lower()))
        for _, b in ipairs(row.people) do
            if UnitExists(b.unit) then
                local r = Util.InRange((ns.Decurse.Spell()), b.unit)
                print(("  %s: %s, in range %s, %s"):format(b.unit, Util.UnitLabel(b.unit), r == nil and "unknown" or tostring(r),
                    b.watched and "watched" or "not watched"))
            end
        end
    end
end
