-- MageKit curse button: part of Quick Buff. In a fight, one button as big as the target
-- button comes out at the end of the box when someone is cursed (the target button is
-- away in combat). Click it to cast Remove Lesser Curse on that person; "+2" in its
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
Curses.COLOR = { .72, .30, 1 }           -- the game's purple for curses
Curses.FAR = .35                         -- how faint an out-of-range or dead person is
local H, W = 36, 38                      -- like the target button; scaled to the box's height
Curses.W = W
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

-- The button behind the icon: a piece of the box in purple.
local function Back(f)
    local c = Curses.COLOR
    local panel = Glass.Panel(f)
    panel:SetColors({ .34, .16, .50, .90 }, { .18, .08, .29, .90 }, H)
    local edge = Glass.Outline(f)
    edge:SetColor(c[1], c[2], c[3], 1)
    edge:SetShown(true)
    local glow = f:CreateTexture(nil, "BORDER")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize((H - 10) * 1.85, (H - 10) * 1.85)
    glow:SetVertexColor(c[1], c[2], c[3])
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

-- The game calls this for each aura button it makes; afterwards it is off limits.
local function InitAura(a)
    a:SetSize(W + 2, H)             -- (starts 1 px early: this centers it)
    a:EnableMouse(false)            -- clicks go to the secure button
    a:SetIcon(Icon(a))
    -- Time left, as the usual cooldown sweep. Nice to have: it works without.
    pcall(function()
        local cd = CreateFrame("Cooldown", nil, a, "CooldownFrameTemplate")
        cd:SetPoint("CENTER")
        cd:SetSize(H - 10, H - 10)
        cd:EnableMouse(false)
        cd:SetReverse(true)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        a:SetDurationCooldown(cd)
    end)
end

-- Can this client draw auras for us?
local function AuraFrameReady()
    local load = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
    if not load then return false end
    local ok, loaded, why = pcall(load, "Blizzard_AuraContainer")
    return ok and (loaded or why == "ALREADY_LOADED") and true or false
end

-- The game's aura container for one person: one curse, or nothing.
-- An empty one is still 1 px wide, so each one starts 1 px back (Chain) and its button
-- is 1 px wider.
local function NewContainer(row, unit)
    local failed
    local c
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
        c:AddAuraGroup("curse", "HARMFUL", {
            maxFrameCount = 1,
            layout = { elementWidth = W + 1, elementHeight = H },
            candidateFilters = { includeDispelTypes = { Curse = true } },
            -- (the game swallows errors in here, so note them)
            initializeFrame = function(a)
                local fine, e = pcall(InitAura, a)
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

-- One person: their container, the secure button and their name over the icon.
local function NewPerson(row, i, unit, level)
    local c = NewContainer(row, unit)
    if not c then return end
    c:SetFrameLevel(level + 3)
    local b = CreateFrame("Button", (row.raid and "MageKitCurseRaid" or "MageKitCurseParty") .. i, row,
        "SecureActionButtonTemplate, " .. PINNED)
    b.unit, b.aura = unit, c
    b:SetFrameLevel(level + 20)
    b:SetHeight(H)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("unit", unit)
    PassDrag(b)
    -- as wide as the container, and cut off there: no curse, no name
    b.tag = CreateFrame("Frame", nil, row, PINNED)
    b.tag:SetHeight(H)
    b.tag:SetClipsChildren(true)
    b.tag:SetFrameLevel(level + 12)
    b.tag:EnableMouse(false)
    b.name = Text(b.tag, "GameFontHighlightSmall", "TOP", 0, -2)
    b.name:SetWidth(W - 4)
    b.name:SetWordWrap(false)
    return b
end

-- One set: for your party, or for the raid. The row is the one place in view.
function Curses:NewRow(name, units, raid)
    local box = ns.QuickBuff.button
    local level = (box:GetFrameLevel() or 1) + 1
    local row = CreateFrame("Frame", name, box, "SecureFrameTemplate")
    row.raid = raid
    row:SetSize(W, H)
    row:SetClipsChildren(true)
    row:Hide()
    -- The purple button behind the icon: always there, but the gate around it is only as
    -- wide as the row of curses.
    row.gate = CreateFrame("Frame", nil, row, PINNED)
    row.gate:SetHeight(H)
    row.gate:SetClipsChildren(true)
    row.gate:SetFrameLevel(level + 1)
    row.gate:EnableMouse(false)
    local back = CreateFrame("Frame", nil, row.gate)
    back:SetAllPoints(row)
    back:EnableMouse(false)
    Back(back)
    -- "+n", bottom right: a window over the strip of numbers.
    local window = CreateFrame("Frame", nil, row)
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
        local b = NewPerson(row, i, unit, level)
        if not b then self.native = false break end
        row.people[i] = b
    end
    return row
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
        Pin(b.tag, c)
        last = c
    end
    -- The end of the last one is n buttons from the box.
    row.gate:ClearAllPoints()
    row.gate:SetPoint("TOP" .. near, row, "TOP" .. near)
    row.gate:SetPoint("TOP" .. far, last, "TOP" .. far)
    row.strip:ClearAllPoints()
    row.strip:SetPoint("TOPLEFT", last, "TOP" .. far, 0, -(H - COUNT_H - 2))
    for n, t in pairs(row.counts) do
        t:ClearAllPoints()
        t:SetPoint("RIGHT", row.strip, "LEFT", (left and n * W or -(n - 1) * W) - 2, 0)
    end
end

function Curses:Create()
    if self.sample or not ns.QuickBuff.button then return end
    -- Secure buttons can't be set up mid-fight (a /reload in combat): wait.
    if InCombatLockdown() then self.waiting = true return self:Listen() end
    self.waiting = nil
    local s = CreateFrame("Frame", nil, ns.QuickBuff.button)     -- for the options tab
    s:SetSize(W, H)
    s:EnableMouse(false)
    s:Hide()
    Back(s)
    Icon(s):SetTexture(SAMPLE_ICON)
    Count(s, 1):SetPoint("BOTTOMRIGHT", -2, 2)
    self.sample = s
    self.native = AuraFrameReady()
    if self.native then self.party = self:NewRow("MageKitCurseParty", Curses.UNITS, false) end
    if not self.native then self.party = nil end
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
        if self.preview then self:SetPreview(false) ns.TargetBuff:HideForCombat() end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, row in self:Rows() do
            for _, b in ipairs(row.people) do pcall(b.aura.UpdateAllAuras, b.aura) end
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and not self.dirty then return end
    if event == "UNIT_NAME_UPDATE" then self:Paint() else self:Apply() end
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
        b:SetAttribute("type1", on and "spell" or nil)
        b:SetAttribute("spell1", on and spell or nil)
        pcall(b.aura.SetEnabled, b.aura, on)
    end
end

-- At the right end of the box; the left end only when it would leave the screen.
function Curses:Place(force)
    local box = ns.QuickBuff.button
    if not self.sample or not box or InCombatLockdown() then return end
    local high = box.h or H
    local right, edge = Num(box, "GetRight"), Num(UIParent, "GetRight")
    local side = right and edge and right + high + 2 > edge and "LEFT" or "RIGHT"
    if not force and side == self.side and high == self.high then return end
    self.side, self.high = side, high
    local near = side == "LEFT" and "RIGHT" or "LEFT"
    local function Hang(f)
        f:SetScale(high / H)
        f:ClearAllPoints()
        f:SetPoint("TOP" .. near, box, "TOP" .. side)
    end
    Hang(self.sample)
    for _, row in self:Rows() do
        Hang(row)
        if row.side ~= side then
            row.side = side
            Chain(row, side)
        end
    end
end

-- Settings, group and spell -> the button. Out of combat only: the game locks secure
-- frames in combat, so changes made then wait for the end of the fight.
function Curses:Apply()
    local d = db()
    if not self.sample or not d then return end
    if InCombatLockdown() then
        self.dirty = true
        self:Paint()
        return
    end
    self.dirty = nil
    self.sample:SetShown(self.preview and d.enabled and ns.db.shown and true or false)
    -- part of Quick Buff: off with it
    local on = self.native and d.enabled and ns.db.shown and ns.Decurse.Known() and true or false
    -- The raid set is made the first time it is needed. From then on the game itself
    -- picks the set, so that also works mid-fight. In combat only: before it, the box
    -- removes curses and the target button has this place.
    if on and d.raid and IsInRaid() and not self.raid then
        self.raid = self:NewRow("MageKitCurseRaid", Curses.RAID_UNITS, true)
        if not self.native then
            self.raid = nil              -- (the party one still works)
            self.native = true
        end
    end
    local raid = on and d.raid and self.raid and true or false
    self:Place(true)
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

-- Names and how far everyone is. Touches nothing the game locks in combat.
function Curses:Paint()
    local spell = ns.Decurse.Spell()
    for _, row in self:Rows() do
        for _, b in ipairs(row.people) do self:PaintPerson(b, spell) end
    end
end

function Curses:PaintPerson(b, spell)
    local unit = b.unit
    if not UnitExists(unit) then b.name:SetText("") return end
    local name = UnitName(unit)
    local _, class = UnitClass(unit)
    local c = Readable(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    b.name:SetText(Readable(name) and type(name) == "string" and name or "")
    b.name:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
    local dead = UnitIsDeadOrGhost(unit)
    local faint = (Readable(dead) and dead) or Util.InRange(spell, unit) == false
    if faint ~= b.faint then
        b.faint = faint
        pcall(b.aura.SetAlpha, b.aura, faint and Curses.FAR or 1)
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
    for _, row in self:Rows() do
        Util.Print(("%s: %s, at the %s."):format(row.raid and "Raid" or "Party", row:IsShown() and "on" or "waiting for a fight",
            (self.side or "?"):lower()))
        for _, b in ipairs(row.people) do
            if UnitExists(b.unit) then
                local r = Util.InRange((ns.Decurse.Spell()), b.unit)
                print(("  %s: %s, in range %s"):format(b.unit, Util.UnitLabel(b.unit), r == nil and "unknown" or tostring(r)))
            end
        end
    end
end
