-- MageKit Curse Squares: a small row of squares, one for you and one per party
-- member. A square lights up when its person is cursed; click it to cast Remove
-- Lesser Curse on them. Works in combat:
--   * each square is a secure button with a fixed unit (player, party1-4), so the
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
    point = { "CENTER", "UIParent", "CENTER", 0, -215 },
}
Curses.UNITS = { "player", "party1", "party2", "party3", "party4" }
Curses.COLOR = { .72, .30, 1 }           -- the game's purple for curses
Curses.FAR = .35                         -- how faint an out-of-range or dead member is
local BASE, GAP = 34, 6                  -- square size before scaling, space between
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

local function StartDrag()
    local row = Curses.frame
    if InCombatLockdown() or not (Curses.unlocked or (IsShiftKeyDown and IsShiftKeyDown())) then return end
    row.moving = true
    row:StartMoving()
end

local function StopDrag()
    local row = Curses.frame
    if not row.moving then return end
    row.moving = nil
    row:StopMovingOrSizing()
    local d = db()
    if d then d.point = Curses.PointOf(row) end
    Curses:Apply()
end

-- Where the row sits, as an offset from the middle of the screen.
function Curses.PointOf(f)
    local fs, us = f:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local x, y = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    for _, v in ipairs({ fs or false, us or false, x or false, y or false, ux or false, uy or false }) do
        if not v or not Readable(v) then return { unpack(Curses.DEFAULTS.point) } end
    end
    return { "CENTER", "UIParent", "CENTER",
        math.floor((x * fs - ux * us) / us + .5), math.floor((y * fs - uy * us) / us + .5) }
end

local function NewSquare(row, i, unit)
    local b = CreateFrame("Button", "MageKitCurseSquare" .. i, row, "SecureActionButtonTemplate")
    b.unit = unit
    b:SetSize(BASE, BASE)
    b:SetPoint("LEFT", (i - 1) * (BASE + GAP), 0)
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
        if InCombatLockdown() then return end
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
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.name:SetWidth(BASE + GAP)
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
    local row = CreateFrame("Frame", "MageKitCurseSquares", UIParent, "SecureFrameTemplate")
    row:SetFrameStrata("MEDIUM")
    row:SetClampedToScreen(true)
    row:SetMovable(true)
    row:Hide()
    self.frame = row
    self.squares = {}
    self.native = AuraFrameReady()
    for i, unit in ipairs(Curses.UNITS) do
        local b = NewSquare(row, i, unit)
        self.squares[i] = b
        if self.native then
            b.aura = NewAura(b, unit)
            if not b.aura then self.native = false end
        end
    end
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
        if Curses.frame and Curses.frame:IsShown() then Curses:Paint() end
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
        if self.frame.moving then StopDrag() end
        if self.preview or self.unlocked then
            self.preview, self.unlocked = false, false
            self:Apply()
        end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- party2 may be someone else now: have the game look again
        for _, b in ipairs(self.squares) do
            if b.aura then pcall(b.aura.UpdateAllAuras, b.aura) end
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

-- Settings, group and spell -> the row. Out of combat only: the game locks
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
    local spell, icon = ns.Decurse.Spell()

    row:SetScale((d.size or BASE) / BASE)
    row:SetSize(Seats(sample) * (BASE + GAP) - GAP, BASE)
    if not row.moving then
        local p, s = d.point, (d.size or BASE) / BASE
        row:ClearAllPoints()
        row:SetPoint(p[1], UIParent, p[3], p[4] / s, p[5] / s)
    end

    for i, b in ipairs(self.squares) do
        b:SetAttribute("type1", not sample and "spell" or nil)
        b:SetAttribute("spell1", not sample and spell or nil)
        b.idle:SetTexture(icon)
        b.name:SetShown(d.names)
        if b.aura then pcall(b.aura.SetEnabled, b.aura, on and not sample) end
        if i > 1 then
            local watch = on and not sample
            if watch ~= b.watched then
                b.watched = watch
                if watch then RegisterUnitWatch(b) else UnregisterUnitWatch(b) end
            end
            if not watch then b:SetShown(sample) end
        end
    end

    local driver = on and not sample and (d.alone and "show" or "[group] show; hide") or nil
    if driver ~= self.driver then
        self.driver = driver
        if driver then RegisterStateDriver(row, "visibility", driver)
        else UnregisterStateDriver(row, "visibility") end
    end
    if not driver then row:SetShown(on) end
    self:Paint()
end

-- Names and how far everyone is. Touches nothing the game locks in combat.
function Curses:Paint()
    if not self.frame then return end
    local sample = (self.preview or self.unlocked) and not InCombatLockdown()
    local spell = ns.Decurse.Spell()
    for i, b in ipairs(self.squares) do
        local unit = b.unit
        local there = UnitExists(unit)
        if there then b.name:SetText(Util.UnitLabel(unit))
        else b.name:SetText(sample and "Party " .. (i - 1) or "") end
        local faint = false
        if there and not sample then
            local dead = UnitIsDeadOrGhost(unit)
            faint = (Readable(dead) and dead) or Util.InRange(spell, unit) == false
        end
        b:SetAlpha(faint and Curses.FAR or 1)
        -- sample: you and the third square; no aura frame: what MageKit can read itself
        local cursed = false
        if sample then cursed = i == 1 or i == 3
        elseif not self.native and there then cursed = ns.Decurse.CurseOn(unit) ~= nil end
        b.sample:SetShown(cursed)
    end
end

-- ---------------------------------------------------------------------------
-- Preview, move, report
-- ---------------------------------------------------------------------------

-- While the options tab is open: all five squares, two of them "cursed".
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
    for _, b in ipairs(self.squares) do
        if UnitExists(b.unit) then
            local r = Util.InRange((ns.Decurse.Spell()), b.unit)
            print(("  %s: %s, square %s, in range %s"):format(b.unit, Util.UnitLabel(b.unit),
                b:IsShown() and "shown" or "hidden", r == nil and "unknown" or tostring(r)))
        end
    end
end
