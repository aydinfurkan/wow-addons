-- MageKit curse button: part of Quick Buff. In a fight, a cursed person's button slides
-- out at the end of the box by itself, where the target button is out of combat (that
-- one is away in combat). Click it to cast Remove Lesser Curse on that person.
-- Works in combat:
--   * each person has a secure button with a fixed unit (player, party1-4, raid1-40) at
--     a fixed place, so a click needs no change mid-fight;
--   * the game's own aura frame (Blizzard_AuraContainer) draws the curse on it, because
--     in combat Forever hides debuffs from addons. MageKit never knows who is cursed,
--     so it can't move the cursed ones together: two (raid: three) sit above each
--     other, which keeps them close to the box.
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
Curses.FAR = .35                         -- how faint an out-of-range or dead member is
local BASE = 18                          -- a button's size before scaling
local ROWS, RAID_ROWS = 2, 3             -- how many above each other, as high as the box
local SLIDE = .24                        -- seconds, like the target button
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
    local back = Glass.Panel(f)              -- a piece of the box, purple
    back:SetColors({ .30, .14, .44, .85 }, { .16, .07, .26, .85 }, BASE)
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexCoord(.08, .92, .08, .92)
    local c = Curses.COLOR
    local edge = Glass.Outline(f)
    edge:SetColor(c[1], c[2], c[3], 1)
    edge:SetShown(true)
    local glow = f:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize(BASE * 1.7, BASE * 1.7)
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

-- Slides f out from the box each time it shows. Only a nicety: where the game doesn't
-- run it, f is simply there.
local function SlideOut(f)
    local g = f:CreateAnimationGroup()
    local function Move(order, seconds)
        local m = g:CreateAnimation("Translation")
        m:SetOrder(order)
        m:SetDuration(seconds)
        return m
    end
    local back, out = Move(1, 0), Move(2, SLIDE)
    out:SetSmoothing("OUT")
    local fade = g:CreateAnimation("Alpha")
    fade:SetOrder(2)
    fade:SetDuration(SLIDE)
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    local watch = CreateFrame("Frame", nil, f)
    watch:EnableMouse(false)
    watch:SetScript("OnShow", function()
        local dx = Curses.side == "LEFT" and BASE or -BASE
        back:SetOffset(dx, 0)
        out:SetOffset(-dx, 0)
        g:Stop()
        g:Play()
    end)
    return watch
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
        cd:SetPoint("TOPLEFT", 2, -2)
        cd:SetPoint("BOTTOMRIGHT", -2, 2)
        cd:EnableMouse(false)
        cd:SetReverse(true)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        a:SetDurationCooldown(cd)
    end)
    pcall(function() container.letter = Letter(a) end)
    pcall(SlideOut, a)
end

-- Can this client draw auras for us?
local function AuraFrameReady()
    local load = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
    if not load then return false end
    local ok, loaded, why = pcall(load, "Blizzard_AuraContainer")
    return ok and (loaded or why == "ALREADY_LOADED") and true or false
end

-- The game's aura frame on `parent` (someone's button): shows something while
-- `unit` has a curse, nothing else.
local function NewAura(parent, unit)
    local failed
    local c
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
        c:SetAllPoints(parent)
        c:AddAuraSlot("curse", "HARMFUL", {
            candidateFilters = { includeDispelTypes = { Curse = true } },
            -- (the game swallows errors in here, so note them)
            initializeFrame = function(a)
                local fine, e = pcall(InitAura, a, c)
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

-- Shift+drag moves the Quick Buff box, and the buttons with it.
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
    -- Not cursed: nothing to see. The button itself stays: in combat the game doesn't
    -- let an addon show, hide or move it, or know who is cursed. So no tooltip either:
    -- it would pop up over nothing.

    -- MageKit's own copy of the cursed look: the options sample, and the fallback.
    b.sample = CreateFrame("Frame", nil, b)
    b.sample:SetAllPoints(b)
    b.sample:EnableMouse(false)
    Dress(b.sample):SetTexture(SAMPLE_ICON)
    b.sample.letter = Letter(b.sample)
    b.sample:Hide()
    pcall(SlideOut, b.sample)
    return b
end

-- One set of buttons: for your party, or for the raid.
function Curses:NewRow(name, units, raid)
    local row = CreateFrame("Frame", name, ns.QuickBuff.button, "SecureFrameTemplate")
    row.raid = raid
    row:SetSize(BASE, BASE)
    row:Hide()
    local squares = {}
    for i, unit in ipairs(units) do
        local b = NewSquare(row, i, unit)
        squares[i] = b
        if self.native then
            b.aura = NewAura(b, unit)
            if not b.aura then self.native = false end
        end
    end
    return row, squares
end

function Curses:Create()
    if self.frame or not ns.QuickBuff.button then return end
    -- Secure buttons can't be set up mid-fight (a /reload in combat): wait.
    if InCombatLockdown() then self.waiting = true return self:Listen() end
    self.waiting = nil
    self.native = AuraFrameReady()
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
        if self.preview then self:SetPreview(false) ns.TargetBuff:HideForCombat() end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, squares in self:Pages() do
            for _, b in ipairs(squares) do
                if b.aura then pcall(b.aura.UpdateAllAuras, b.aura) end
            end
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and not self.dirty then return end
    if event == "UNIT_NAME_UPDATE" then self:Paint() else self:Apply() end
end

-- Every raid button's place in the grid, 0 is nearest to the box: people first, then
-- the seats nobody has yet, so someone who joins mid-fight has a place too.
function Curses.RaidSeats()
    local seats, n = {}, 0
    for _, there in ipairs({ true, false }) do
        for i, unit in ipairs(Curses.RAID_UNITS) do
            if (IsInRaid() and UnitExists(unit) and true or false) == there then
                seats[i], n = n, n + 1
            end
        end
    end
    return seats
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
        if b.aura then pcall(b.aura.SetEnabled, b.aura, on and not sample) end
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

-- One set of buttons, from the box outward, `rows` above each other.
local function LayPage(row, squares, side, high, rows, seats)
    local other = side == "LEFT" and "RIGHT" or "LEFT"
    local out = side == "LEFT" and -1 or 1
    row:ClearAllPoints()
    row:SetPoint("TOP" .. other, ns.QuickBuff.button, "TOP" .. side)
    local s = high / rows
    local scale = s / BASE
    for i, b in ipairs(squares) do
        local seat = seats and seats[i] or i - 1
        b:SetScale(scale)
        b:ClearAllPoints()
        b:SetPoint("TOP" .. other, row, "TOP" .. other, out * math.floor(seat / rows) * BASE, -(seat % rows) * BASE)
    end
end

-- At the right end of the box; the left end only when they would leave the screen.
function Curses:Place(force)
    local box = ns.QuickBuff.button
    if not self.frame or not box or InCombatLockdown() then return end
    local high = box.h or 36
    local people = self.raidFrame and IsInRaid() and GetNumGroupMembers() or #Curses.UNITS
    local rows = self.raidFrame and IsInRaid() and RAID_ROWS or ROWS
    local right, edge = Num(box, "GetRight"), Num(UIParent, "GetRight")
    local side = right and edge and right + math.ceil(people / rows) * high / rows > edge and "LEFT" or "RIGHT"
    if not force and side == self.side and high == self.high then return end
    self.side, self.high = side, high
    LayPage(self.frame, self.squares, side, high, ROWS)
    if self.raidFrame then LayPage(self.raidFrame, self.raidSquares, side, high, RAID_ROWS, Curses.RaidSeats()) end
end

-- Settings, group and spell -> the buttons. Out of combat only: the game locks
-- secure frames in combat, so changes made then wait for the end of the fight.
-- People who join or leave mid-fight still get or lose their button: the game's
-- unit watch does that.
function Curses:Apply()
    local d = db()
    if not self.frame or not d then return end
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

    -- The raid set is made the first time it is needed. From then on the game itself
    -- picks the set, so that also works mid-fight. The buttons are there in combat
    -- only: before it, the box removes curses and the target button has this place.
    if on and d.raid and inRaid and not self.raidFrame then
        self.raidFrame, self.raidSquares = self:NewRow("MageKitCurseRaid", Curses.RAID_UNITS, true)
    end
    local raid = on and d.raid and self.raidFrame and true or false

    SetUp(self.squares, on, sample)
    Drive(self.frame, on and not sample and "[combat" .. (d.alone and "" or ",group") .. (raid and ",nogroup:raid" or "")
        .. "] show; hide" or nil, sample)
    if self.raidFrame then
        SetUp(self.raidSquares, raid, false)
        Drive(self.raidFrame, raid and not sample and "[combat,group:raid] show; hide" or nil, false)
    end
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

-- Names and how far everyone is. Touches nothing the game locks in combat.
function Curses:Paint()
    if not self.frame then return end
    local sample = self.preview and not InCombatLockdown() and true or false
    local spell = ns.Decurse.Spell()
    for _, squares in self:Pages() do
        if squares[1].row:IsShown() then
            for i, b in ipairs(squares) do self:PaintSquare(b, i, sample, spell) end
        end
    end
end

function Curses:PaintSquare(b, i, sample, spell)
    local unit = b.unit
    local there = UnitExists(unit)
    PaintName(b, there, sample)
    local faint = false
    if there and not sample then
        local dead = UnitIsDeadOrGhost(unit)
        faint = (Readable(dead) and dead) or Util.InRange(spell, unit) == false
    end
    b:SetAlpha(faint and Curses.FAR or 1)
    -- sample: the first one; no aura frame: what MageKit can read itself
    local cursed = false
    if sample then cursed = i == 1
    elseif not self.native and there then cursed = ns.Decurse.CurseOn(unit) ~= nil end
    b.sample:SetShown(cursed)
end

-- ---------------------------------------------------------------------------
-- Preview, report
-- ---------------------------------------------------------------------------

-- The options: you as a sample, "cursed". The target button makes room.
function Curses:SetPreview(on)
    self.preview = on and not InCombatLockdown() and true or false
    if self.preview then ns.TargetBuff:HideForCombat() else ns.TargetBuff:Refresh() end
    self:Apply()
end

-- /magekit curses: what the game gives the squares (for checking in game).
function Curses.Report()
    local self = Curses
    if not self.frame then Util.Print("Curse button: waiting for combat to end.") return end
    Util.Print(("Curse button: %s, spell known %s, game aura frame %s."):format(
        db().enabled and "on" or "off", tostring(ns.Decurse.Known()),
        self.native and "yes (works in combat)" or "no, out of combat only" .. (self.err and ": " .. self.err or "")))
    local inRaid = self.raidFrame and self.raidFrame:IsShown()
    for _, b in ipairs(inRaid and self.raidSquares or self.squares) do
        if UnitExists(b.unit) then
            local r = Util.InRange((ns.Decurse.Spell()), b.unit)
            print(("  %s: %s, square %s, in range %s"):format(b.unit, Util.UnitLabel(b.unit),
                b:IsShown() and "ready" or "hidden", r == nil and "unknown" or tostring(r)))
        end
    end
end
