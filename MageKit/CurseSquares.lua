-- MageKit Curse Squares: one square for you and one per party member, each beside
-- its own party frame (or all in a row of their own). In a raid, a grid of small
-- squares for everyone instead, a row per raid group. A square lights up when its person is cursed; click it to cast Remove
-- Lesser Curse on them. Works in combat:
--   * each square is a secure button with a fixed unit (player, party1-4, raid1-40), so the
--     click needs no change mid-fight;
--   * the game's own aura frame (Blizzard_AuraContainer) draws the curse, because
--     in combat Forever hides debuffs from addons. MageKit never knows who is cursed.
-- The Quick Buff step (Decurse.lua) stays as it is, out of combat only.
local _, ns = ...
local Util, Glass = ns.Util, ns.Glass
local Readable = Util.Readable

local Curses = {}
ns.Curses = Curses

Curses.DEFAULTS = {
    enabled = true,
    alone = true,     -- also show your own square when you're not in a group
    names = true,     -- names under the squares
    size = 34,
    anchor = "party", -- "party": each square beside its person's frame; "free": a row at point
    dx = 0, dy = 0,   -- pinned: how far the squares were dragged from that spot
    point = { "CENTER", "UIParent", "CENTER", 0, -215 },
    raid = true,      -- in a raid: the grid for everyone (off: only your own party)
    raidSize = 24,
    raidPoint = { "CENTER", "UIParent", "CENTER", -330, 0 },
}
Curses.UNITS = { "player", "party1", "party2", "party3", "party4" }
Curses.RAID_UNITS = {}
for i = 1, 40 do Curses.RAID_UNITS[i] = "raid" .. i end
Curses.COLOR = { .72, .30, 1 }           -- the game's purple for curses
Curses.FAR = .35                         -- how faint an out-of-range or dead member is
local BASE, GAP, RAID_GAP = 34, 6, 3     -- square size before scaling, space between
local SAMPLE_ICON = "Interface\\Icons\\Spell_Shadow_CurseOfTounges"

local function db() return ns.db and ns.db.curses end

-- ---------------------------------------------------------------------------
-- What a cursed square looks like
-- ---------------------------------------------------------------------------

-- The curse's icon in a purple outline with a glow. Used on the game's aura
-- button and on MageKit's own sample. Returns the icon texture.
local function Dress(f)
    local icon = f:CreateTexture(nil, "ARTWORK")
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
    glow:SetSize(BASE * 1.85, BASE * 1.85)
    glow:SetVertexColor(c[1], c[2], c[3])
    return icon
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

-- The game's aura frame on one square: shows a curse on `unit`, nothing else.
local function NewAura(b, unit)
    local failed
    local c
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, b, "CustomAuraContainerTemplate")
        c:SetAllPoints(b)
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
-- The squares
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- Beside the party frames
-- ---------------------------------------------------------------------------
local SIDE_GAP = 6                       -- between a party frame and its square

local function Num(f, method)
    if not (f and f[method]) then return end
    local ok, v = pcall(f[method], f)
    if ok and Readable(v) and type(v) == "number" then return v end
end

local function Visible(f)
    local v = f and f:IsVisible()
    return Readable(v) and v and true or false
end

-- Whose frame it is ("party2"), or nil when the frame doesn't say.
local function UnitOf(f)
    local u = f.unitToken or f.unit
    if Readable(u) and type(u) == "string" then return u end
end

-- The game's frame for a unit, or nil: raid-style party frames while they are in
-- use, else the usual ones. A frame that is hidden though its person is here
-- (in a raid, or replaced by another addon) doesn't count.
function Curses.FrameFor(unit)
    local compact
    for i = 1, 5 do
        local f = _G["CompactPartyFrameMember" .. i]
        if Visible(f) then
            compact = true
            if UnitOf(f) == unit then return f end
        end
    end
    if unit == "player" then return Visible(PlayerFrame) and PlayerFrame or nil end
    if compact then return end
    local n = tonumber(unit:match("%d+"))
    for i = 1, 4 do
        local f = PartyFrame and PartyFrame["MemberFrame" .. i] or _G["PartyMemberFrame" .. i]
        if f and (UnitOf(f) or "party" .. i) == "party" .. n then
            return (Visible(f) or not UnitExists(unit)) and f or nil
        end
    end
end

-- The player frame is wider than it looks: how far its health bar ends before
-- the frame's right edge, in the square's units.
local function PlayerInset(b, f)
    if f ~= PlayerFrame then return 0 end
    local _, right = ns.QuickBuff.SoloSpan()
    local edge, fs, bs = Num(f, "GetRight"), Num(f, "GetEffectiveScale"), Num(b, "GetEffectiveScale")
    if not (right and edge and fs and bs and bs > 0) then return 0 end
    return (right - edge) * fs / bs
end

-- Puts every square on its spot; only touches the ones whose spot changed.
function Curses:Place()
    if InCombatLockdown() then return end
    local d = db()
    for i, b in ipairs(self.squares) do
        local f = d.anchor == "party" and Curses.FrameFor(b.unit) or nil
        local x, y = (i - 1) * (BASE + GAP), 0
        if f then x, y = SIDE_GAP + PlayerInset(b, f) + (d.dx or 0), d.dy or 0 end
        if f ~= b.beside or x ~= b.x or y ~= b.y or not b.placed then
            b.placed, b.beside, b.x, b.y = true, f, x, y
            b:ClearAllPoints()
            if f then b:SetPoint("LEFT", f, "RIGHT", x, y) else b:SetPoint("LEFT", self.frame, "LEFT", x, y) end
        end
    end
end

-- Dragging a pinned square moves all of them by the same amount.
local function FollowMouse()
    local drag = Curses.drag
    local x, y = GetCursorPosition()
    local d = db()
    d.dx = math.floor(drag.dx + (x - drag.x) / drag.scale + .5)
    d.dy = math.floor(drag.dy + (y - drag.y) / drag.scale + .5)
    Curses:Place()
end

local function StartDrag(b)
    local row = b.row
    if InCombatLockdown() or not (Curses.unlocked or (IsShiftKeyDown and IsShiftKeyDown())) then return end
    if b.beside then
        local x, y = GetCursorPosition()
        local d = db()
        Curses.drag = { x = x, y = y, dx = d.dx or 0, dy = d.dy or 0, scale = Num(b, "GetEffectiveScale") or 1 }
        b:SetScript("OnUpdate", FollowMouse)
        Curses.drag.b = b
        return
    end
    row.moving = true
    row:StartMoving()
end

local function StopDrag(b)
    local row = b.row
    if Curses.drag then
        Curses.drag.b:SetScript("OnUpdate", nil)
        Curses.drag = nil
        return
    end
    if not row.moving then return end
    row.moving = nil
    row:StopMovingOrSizing()
    local d = db()
    if d then d[row.key] = Curses.PointOf(row, row.key) end
    Curses:Apply()
end

-- Where the row sits, as an offset from the middle of the screen.
function Curses.PointOf(f, key)
    local fs, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local x, y = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    for _, v in ipairs({ fs or false, us or false, x or false, y or false, ux or false, uy or false }) do
        if not v or not Readable(v) then return { unpack(Curses.DEFAULTS[key or "point"]) } end
    end
    return { "CENTER", "UIParent", "CENTER",
        math.floor((x * fs - ux * us) / us + .5), math.floor((y * fs - uy * us) / us + .5) }
end

local function NewSquare(row, i, unit)
    local b = CreateFrame("Button", (row.raid and "MageKitCurseRaid" or "MageKitCurseSquare") .. i, row, "SecureActionButtonTemplate")
    b.unit, b.row = unit, row
    b:SetSize(BASE, BASE)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("unit", unit)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", StartDrag)
    b:SetScript("OnDragStop", StopDrag)
    b:SetScript("PostClick", function(_, mouse)
        if mouse ~= "RightButton" or InCombatLockdown() then return end
        if Curses.unlocked then Curses:SetUnlocked(false) else ns.Options:Open("Curse Squares") end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Curses.unlocked and "Curse Squares" or Util.UnitLabel(unit))
        GameTooltip:AddLine(Curses.unlocked and "Drag to move. Right-click when done."
            or "Lights up when cursed. Click: " .. ns.Decurse.Spell() .. ".", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Not cursed: a quiet glass square with a faint Remove Curse icon.
    b.panel = Glass.Panel(b)
    b.panel:SetColors(Glass.colors.normal[1], Glass.colors.normal[2], BASE)
    b.idle = b:CreateTexture(nil, "ARTWORK")
    b.idle:SetPoint("TOPLEFT", 5, -5)
    b.idle:SetPoint("BOTTOMRIGHT", -5, 5)
    b.idle:SetTexCoord(.08, .92, .08, .92)
    b.idle:SetDesaturated(true)
    b.idle:SetAlpha(.22)
    Glass.RoundIcon(b, b.idle)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if row.raid then
        b.idle:Hide()                       -- (a short name inside instead; the curse covers it)
        b.name:SetPoint("CENTER")
        b.name:SetWidth(BASE)
    else
        b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
        b.name:SetWidth(BASE + GAP)
    end
    b.name:SetWordWrap(false)

    -- MageKit's own copy of the cursed look: the options sample, and the fallback
    -- (out of combat only) on a client without the game's aura frame.
    b.sample = CreateFrame("Frame", nil, b)
    b.sample:SetAllPoints(b)
    b.sample:EnableMouse(false)
    Dress(b.sample):SetTexture(SAMPLE_ICON)
    b.sample:Hide()
    return b
end

function Curses:Create()
    if self.frame then return end
    -- Secure buttons can't be set up mid-fight (a /reload in combat): wait.
    if InCombatLockdown() then self.waiting = true return self:Listen() end
    self.waiting = nil
    self.native = AuraFrameReady()
    self.frame, self.squares = self:NewRow("MageKitCurseSquares", Curses.UNITS, false)
    self:Listen()
    self:Apply()
end

-- A frame holding one square per unit: the party row or the raid grid.
function Curses:NewRow(name, units, raid)
    local row = CreateFrame("Frame", name, UIParent, "SecureFrameTemplate")
    row.raid, row.key = raid, raid and "raidPoint" or "point"
    row:SetFrameStrata("MEDIUM")
    row:SetClampedToScreen(true)
    row:SetMovable(true)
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
        if Curses.frame and Curses.frame:IsShown() then
            Curses:Place()      -- (party frames show up or change a moment after the group does)
        end
        Curses:Paint()
    end)
    self.events = ev
end

function Curses:OnEvent(event)
    if self.waiting then
        if event == "PLAYER_REGEN_ENABLED" then self:Create() end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- (fires just before the lockdown) samples and dragging end; real squares are back
        if self.drag then StopDrag(self.drag.b) end
        for _, squares in ipairs({ self.squares, self.raidSquares }) do
            if squares[1].row.moving then StopDrag(squares[1]) end
        end
        if self.preview or self.unlocked then
            self.preview, self.unlocked = false, false
            self:Apply()
        end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, squares in ipairs({ self.squares, self.raidSquares }) do
            for _, b in ipairs(squares) do
                if b.aura then pcall(b.aura.UpdateAllAuras, b.aura) end
            end
        end
    end
    if event == "PLAYER_REGEN_ENABLED" and not self.dirty then return end
    if event == "UNIT_NAME_UPDATE" then self:Paint() else self:Apply() end
end

-- How many squares the row makes room for (it stays centered on its spot).
local function Seats(all)
    if all then return #Curses.UNITS end
    local n = 1
    for i = 2, #Curses.UNITS do if UnitExists(Curses.UNITS[i]) then n = i end end
    return n
end

-- Every raid square's spot in the grid: a row per raid group, five across. Seats
-- nobody has yet go to the raid units without a person, so someone who joins
-- mid-fight has a place too. Returns unit index -> row, column (from 0).
function Curses.RaidSeats()
    local groups, seats, taken = {}, {}, {}
    for i = 1, #Curses.RAID_UNITS do
        local g
        if IsInRaid() and UnitExists(Curses.RAID_UNITS[i]) then
            local _, _, sub = GetRaidRosterInfo(i)
            g = Readable(sub) and tonumber(sub) or nil
        end
        if g and g >= 1 and g <= 8 and (groups[g] or 0) < 5 then
            local col = groups[g] or 0
            groups[g] = col + 1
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

-- Size and spot of a row, and what each of its squares does.
local function SetUp(row, squares, size, point, on, sample)
    local spell, icon = ns.Decurse.Spell()
    local s = size / BASE
    row:SetScale(s)
    if not row.moving then
        row:ClearAllPoints()
        row:SetPoint(point[1], UIParent, point[3], point[4] / s, point[5] / s)
    end
    for _, b in ipairs(squares) do
        b:SetAttribute("type1", not sample and "spell" or nil)
        b:SetAttribute("spell1", not sample and spell or nil)
        b.idle:SetTexture(icon)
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

-- Settings, group and spell -> the squares. Out of combat only: the game locks
-- secure frames in combat, so changes made then wait for the end of the fight.
-- People who join or leave mid-fight still get or lose their square: the game's
-- unit watch does that.
function Curses:Apply()
    local row, d = self.frame, db()
    if not row or not d then return end
    if InCombatLockdown() then
        self.dirty = true
        self:Paint()
        return
    end
    self.dirty = nil
    local sample = (self.preview or self.unlocked) and d.enabled and true or false
    local on = d.enabled and (sample or ns.Decurse.Known()) and true or false

    row:SetSize(Seats(sample) * (BASE + GAP) - GAP, BASE)
    SetUp(row, self.squares, d.size or BASE, d.point, on, sample)
    Drive(row, on and not sample and ((d.raid and "[group:raid] hide; " or "")
        .. (d.alone and "show" or "[group] show; hide")) or nil, on)
    self:Place()

    -- The raid grid is made the first time it is needed.
    local raid = on and d.raid and (sample or IsInRaid()) and true or false
    if raid and not self.raidFrame then
        self.raidFrame, self.raidSquares = self:NewRow("MageKitCurseRaid", Curses.RAID_UNITS, true)
        self.raidFrame:SetSize(5 * (BASE + RAID_GAP) - RAID_GAP, 8 * (BASE + RAID_GAP) - RAID_GAP)
    end
    if self.raidFrame then
        SetUp(self.raidFrame, self.raidSquares, d.raidSize, d.raidPoint, raid, sample)
        for i, seat in ipairs(Curses.RaidSeats()) do
            local b = self.raidSquares[i]
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", seat[2] * (BASE + RAID_GAP), -seat[1] * (BASE + RAID_GAP))
        end
        Drive(self.raidFrame, raid and not sample and "[group:raid] show; hide" or nil, raid)
    end
    self:Paint()
end

-- The first letters of a name, whole characters only: "Cand".
local function Short(name)
    local out, n = "", 0
    for ch in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > 4 then break end
        out = out .. ch
    end
    return out
end

local function RaidName(b, there)
    local name = there and UnitName(b.unit)
    if not Readable(name) or type(name) ~= "string" then b.name:SetText("") return end
    local _, class = UnitClass(b.unit)
    local c = Readable(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    b.name:SetText(Short(name))
    b.name:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
end

-- Names and how far everyone is. Touches nothing the game locks in combat.
function Curses:Paint()
    local sample = (self.preview or self.unlocked) and not InCombatLockdown()
    local spell = ns.Decurse.Spell()
    for _, squares in ipairs({ self.squares, self.raidSquares }) do
        if squares[1].row:IsShown() then
            for i, b in ipairs(squares) do self:PaintSquare(b, i, sample, spell) end
        end
    end
end

function Curses:PaintSquare(b, i, sample, spell)
    local unit = b.unit
    local there = UnitExists(unit)
    if b.row.raid then
        RaidName(b, there)
    else
        if there then b.name:SetText(Util.UnitLabel(unit))
        else b.name:SetText(sample and "Party " .. (i - 1) or "") end
        -- Beside its own frame a square needs no name, unless the game gave that
        -- frame to someone else mid-fight, when the square can't move along.
        local owner = b.beside and b.beside ~= PlayerFrame and UnitOf(b.beside)
        b.name:SetShown((not b.beside and db().names) or (owner and owner ~= unit) or false)
    end
    local faint = false
    if there and not sample then
        local dead = UnitIsDeadOrGhost(unit)
        faint = (Readable(dead) and dead) or Util.InRange(spell, unit) == false
    end
    b:SetAlpha(faint and Curses.FAR or 1)
    -- sample: two of the squares; no aura frame: what MageKit can read itself
    local cursed = false
    if sample then cursed = i == 1 or i == 3
    elseif not self.native and there then cursed = ns.Decurse.CurseOn(unit) ~= nil end
    b.sample:SetShown(cursed)
end

-- ---------------------------------------------------------------------------
-- Preview, move, report
-- ---------------------------------------------------------------------------

-- While the options tab is open: every square, party and raid, some of them "cursed".
function Curses:SetPreview(on)
    self.preview = on and not InCombatLockdown() and true or false
    self:Apply()
end

function Curses:SetUnlocked(on)
    if on and InCombatLockdown() then
        Util.Print("The curse squares can't be moved in combat.")
        return
    end
    local was = self.unlocked
    self.unlocked = on and true or false
    if was and not on then Util.Print("Curse squares position saved.") end
    if on then Util.Print("Drag the curse squares. Right-click one when done.") end
    self:Apply()
end

-- /magekit curses: what the game gives the squares (for checking in game).
function Curses.Report()
    local self = Curses
    if not self.frame then Util.Print("Curse squares: waiting for combat to end.") return end
    Util.Print(("Curse squares: %s, spell known %s, game aura frame %s."):format(
        db().enabled and "on" or "off", tostring(ns.Decurse.Known()),
        self.native and "yes (works in combat)" or "no, out of combat only" .. (self.err and ": " .. self.err or "")))
    local inRaid = self.raidFrame and self.raidFrame:IsShown()
    for _, b in ipairs(inRaid and self.raidSquares or self.squares) do
        if UnitExists(b.unit) then
            local r = Util.InRange((ns.Decurse.Spell()), b.unit)
            print(("  %s: %s, square %s %s, in range %s"):format(b.unit, Util.UnitLabel(b.unit),
                b:IsShown() and "shown" or "hidden", b.beside and "beside its frame" or inRaid and "in the raid grid" or "in the row",
                r == nil and "unknown" or tostring(r)))
        end
    end
end
