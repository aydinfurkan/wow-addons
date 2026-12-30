-- MageKit target button: select a friendly player and the Quick Buff box slides out a
-- small part at its right end. A click on it casts Arcane Intellect on them.
-- Out of combat only, like Quick Buff.
local _, ns = ...
local Util, Glass, QB = ns.Util, ns.Glass, ns.QuickBuff

local Target = {}
ns.TargetBuff = Target

local OPEN, CLOSE = .24, .16   -- seconds to slide out and back
local POP, FLASH = .18, .45    -- the icon's pop on another target, the flash when the buff lands
local UNIT = "target"
local BUFF             -- Arcane Intellect, the only one for now
for _, b in ipairs(ns.BUFFS) do if b.key == "intellect" then BUFF = b end end

-- What the button would do now, or nil when there is nobody to buff:
--   { spell, castId, icon, left = seconds the buff still lasts (nil: doesn't have it), far }
local function Pick()
    if not (ns.db.shown and ns.db.targetButton) then return end
    local sample = ns.Curses.sample                 -- the curse button's sample has this place
    if ns.Curses.preview or sample and sample:IsShown() then return end
    QB.ForgetDead({ UNIT })
    if not QB.Buffable(UNIT) or Util.SameUnit(UNIT, "player") then return end
    local spell, icon, tag, def = ns.ResolveSpell(BUFF, ns.db)
    if not spell then return end
    local name, castId = ns.SpellForUnit(spell, def, UNIT)
    return { spell = name, castId = castId, icon = icon, tag = tag, left = QB.BuffLeft(UNIT, tag),
             far = Util.InRange(spell, UNIT) == false }
end

-- The options show a sample when nobody is selected. It casts nothing.
function Target.Pick()
    local a = Pick()
    if a or not Target.preview or not (ns.db.shown and ns.db.targetButton) then return a end
    local curse = ns.Curses.sample                  -- still sliding back
    if ns.Curses.preview or curse and curse:IsShown() then return end
    local _, icon = Util.SpellNameIcon(BUFF.ranks[1])
    return { sample = true, icon = icon }
end

function Target:SetPreview(on)
    self.preview = on and not InCombatLockdown() and true or false
    self:Refresh(self.preview)                      -- (already out for your target: it pops)
end

-- "28m", "45s", or nothing when the game doesn't say how long.
local function Short(left)
    if not left or left == math.huge then return "" end
    return left >= 60 and math.floor(left / 60) .. "m" or math.floor(left) .. "s"
end

local function ShowTooltip(self)
    local a = Target.action
    if not a or a.sample then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine("Buff my target")
    GameTooltip:AddLine("Click: " .. a.spell .. " on " .. Util.UnitLabel(UNIT), 1, 1, 1)
    if a.left then
        local t = Short(a.left)
        GameTooltip:AddLine("Already has it" .. (t ~= "" and " (" .. t .. " left)" or "") .. ".", .6, 1, .6)
    end
    if a.far then GameTooltip:AddLine("Out of range.", 1, .33, .33) end
    GameTooltip:AddLine("Right-click: options", .6, .6, .6)
    GameTooltip:Show()
end

-- They have it: a grey icon with a green check.
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local GREY = .5

-- MageKit can't always read a stranger's buffs. The game's own aura frame can, so it lies
-- over the icon and shows "has it" whenever MageKit itself sees no Arcane Intellect.
-- One per height of the box: scaling it would blur it.
local function NewGameIcon(b, h)
    if not Util.AuraFrameReady() then return end
    local ICON = h - 10
    local ids, failed, c = {}, nil, nil
    for _, id in ipairs(BUFF.family) do ids[id] = true end
    local _, picture = Util.SpellNameIcon(BUFF.ranks[1])
    local ok, err = pcall(function()
        c = CreateFrame("AuraContainer", nil, b, "CustomAuraContainerTemplate")
        c:AddAuraGroup("has", "HELPFUL", {
            maxFrameCount = 1,
            layout = { elementWidth = ICON, elementHeight = ICON },
            candidateFilters = { includeSpellIDs = ids },
            initializeFrame = function(a)
                local fine, e = pcall(function()
                    a:SetSize(ICON, ICON)
                    a:EnableMouse(false)           -- clicks go to the button under it
                    local icon = a:CreateTexture(nil, "ARTWORK")
                    icon:SetAllPoints()
                    icon:SetTexture(picture or 134400)
                    icon:SetTexCoord(.08, .92, .08, .92)
                    icon:SetDesaturated(true)
                    icon:SetVertexColor(GREY, GREY, GREY)
                    Glass.RoundIcon(a, icon)
                    local check = a:CreateTexture(nil, "OVERLAY")
                    check:SetTexture(CHECK)
                    check:SetSize(16, 16)
                    check:SetPoint("CENTER")
                end)
                if not fine then failed = e end
            end,
        })
        c:SetFlowLayoutAnchorPoint("TOPLEFT")
        c:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down)
        c:SetFrameLevel((b:GetFrameLevel() or 1) + 2)
        c:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -5)
        c:SetUnit(UNIT)
        c:SetEnabled(false)
    end)
    if ok and not failed then return c end
    Target.err = tostring(failed or err)
    if c then pcall(c.SetEnabled, c, false) pcall(c.Hide, c) end
end

-- on: MageKit sees no buff, so let the game look. changed: a new target.
local function GameLooks(b, on, changed)
    local c = b.game
    if not c then return end
    if b.gameOn ~= on then b.gameOn = on pcall(c.SetEnabled, c, on) changed = on end
    if on and changed then pcall(c.UpdateAllAuras, c) end
end

local function Create()
    local qb = QB.button
    local b = CreateFrame("Button", "MageKitTargetBuff", qb, "SecureActionButtonTemplate")
    b:Hide()
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("unit", UNIT)
    b:SetAttribute("type2", "macro")     -- right-click never casts
    b:SetAttribute("macrotext2", "")
    b:RegisterForDrag("LeftButton")

    -- No panel of its own: Quick Buff's runs on over it (QB:FitHalo).
    b.halo = Glass.Halo(b)
    b.halo:SetAllPoints(b)
    b.halo:SetFrameLevel(math.max(0, (qb:GetFrameLevel() or 1) - 1))
    local s = Glass.colors.shadow
    b.halo:SetColor(s[1], s[2], s[3], s[4])
    b.hover = Glass.Panel(b, "HIGHLIGHT")
    b.divider = b:CreateTexture(nil, "ARTWORK")      -- thin line where it joins the box
    b.divider:SetWidth(1)
    b.divider:SetColorTexture(1, 1, 1, .12)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER")
    b.icon:SetTexCoord(.08, .92, .08, .92)
    Glass.RoundIcon(b, b.icon)
    b.flash = b:CreateTexture(nil, "OVERLAY")
    b.flash:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.flash:SetBlendMode("ADD")
    b.flash:SetPoint("CENTER")
    b.flash:SetVertexColor(.72, .55, 1)
    b.flash:Hide()
    b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.time:SetPoint("BOTTOMRIGHT", -3, 3)
    b.check = b:CreateTexture(nil, "OVERLAY")
    b.check:SetTexture(CHECK)
    b.check:SetPoint("CENTER")
    b.check:Hide()
    b.games = {}

    b:SetScript("PreClick", function(_, mouse)
        if InCombatLockdown() then return end
        Target:Refresh()
        if mouse ~= "RightButton" and Target.action and not Target.action.sample then
            QB.NoteCast(UNIT, Target.action.tag)
            Target.cast = { tag = Target.action.tag, at = GetTime() }
        end
    end)
    b:SetScript("PostClick", function(_, mouse)
        if mouse == "RightButton" then ns.Options:Open("Quick Buff") return end
        C_Timer.After(.3, function() QB:Refresh() end)
    end)
    -- Shift+drag moves it together with Quick Buff.
    b:SetScript("OnDragStart", function() qb:GetScript("OnDragStart")(qb) end)
    b:SetScript("OnDragStop", function() qb:GetScript("OnDragStop")(qb) end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Target.button = b
    Target.p, Target.want, Target.pop, Target.flash = 0, 0, 0, 0
    -- Runs only while something moves.
    local anim = CreateFrame("Frame")
    anim:Hide()
    anim:SetScript("OnUpdate", function(_, elapsed) Target:Animate(elapsed or 0) end)
    Target.anim = anim
    return b
end

-- At the right end of the box; the left end only when the right side is off the screen.
local function Place(b)
    local qb = QB.button
    local h = qb.h or 36
    if b.h ~= h then
        b.h = h
        b:SetHeight(h)
        b.check:SetSize(16, 16)
        if b.game then pcall(b.game.SetEnabled, b.game, false) end
        if b.games[h] == nil then b.games[h] = NewGameIcon(b, h) or false end
        b.game, b.gameOn = b.games[h] or nil, nil
        b.hover:SetColors({ 1, 1, 1, .10 }, { 1, 1, 1, .10 }, h)
        Target.drawn = nil
    end
    local right, edge = qb:GetRight(), UIParent:GetRight()
    local side = Util.Readable(right) and Util.Readable(edge) and right + h > edge and "LEFT" or "RIGHT"
    if b.side ~= side then
        b.side = side
        local other = side == "LEFT" and "RIGHT" or "LEFT"
        b:ClearAllPoints()
        b:SetPoint("TOP" .. other, qb, "TOP" .. side)
        b.divider:ClearAllPoints()
        b.divider:SetPoint("TOP" .. other, 0, -4)
        b.divider:SetPoint("BOTTOM" .. other, 0, 4)
        b.hover:SetRound(true, true, nil, other)
    end
end

-- The button while any of it is out, and the end of the box it is at.
function Target.Part()
    local b = Target.button
    if b and b:IsShown() then return b, b.side end
end

-- Draws where the slide, the pop and the flash are now.
local function Draw()
    local b, h = Target.button, Target.button.h or 36
    local p = Target.p
    local out = 1 - (1 - p) ^ 3                              -- quick start, soft end
    if Target.drawn ~= p then
        Target.drawn = p
        b:SetWidth(math.max(1, (h + 2) * out))
        b.divider:SetAlpha(p)
        b.time:SetAlpha(p)
        b.check:SetAlpha(p)
        if b.game then b.game:SetAlpha(p) end
    end
    local size = (h - 10) * out * (1 + .22 * math.sin(math.pi * Target.pop))
    b.icon:SetSize(math.max(1, size), math.max(1, size))
    b.icon:SetAlpha(p * (b.dim and .55 or 1))
    local f = Target.flash
    b.flash:SetShown(f > 0)
    if f > 0 then
        local s = h * (1.5 + .5 * (1 - f))
        b.flash:SetSize(s, s)
        b.flash:SetAlpha(f)
    end
end

local function Gone(b)
    b:SetAttribute("type", nil)
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    b:Hide()
    QB:FitHalo()
end

function Target:Animate(elapsed)
    -- (the pull ends every slide first, see HideForCombat)
    if InCombatLockdown() then self.anim:Hide() return end
    if self.p < self.want then self.p = math.min(1, self.p + elapsed / OPEN)
    elseif self.p > self.want then self.p = math.max(0, self.p - elapsed / CLOSE) end
    self.pop = math.max(0, self.pop - elapsed / POP)
    self.flash = math.max(0, self.flash - elapsed / FLASH)
    Draw()
    if self.p ~= self.want or self.pop > 0 or self.flash > 0 then return end
    self.anim:Hide()
    if self.p == 0 then Gone(self.button) end
end

-- changed: you just selected someone else.
function Target:Refresh(changed)
    -- The game locks the button in combat; HideForCombat put it away at the pull.
    if not QB.button or InCombatLockdown() then return end
    local a = Target.Pick()
    self.action = a
    local b = self.button or (a and Create())
    if not b then return end
    if not a then
        b:SetAttribute("type", nil)      -- sliding back it casts nothing
        if self.want ~= 0 then self.want = 0 self.anim:Show() end
        return
    end
    b:SetAttribute("type", not a.sample and "spell" or nil)
    b:SetAttribute("spell", a.castId or a.spell)
    Place(b)
    -- Bright: they need it (or it runs out soon). Grey with the time left: they have it.
    b.dim = a.left and a.left >= ns.QuickBuff.RENEW or false
    b.icon:SetTexture(a.icon or 134400)
    b.icon:SetDesaturated(b.dim)
    b.check:SetShown(b.dim)
    GameLooks(b, a.left == nil and not a.sample, changed)
    if a.far then b.icon:SetVertexColor(1, .4, .4) else b.icon:SetVertexColor(1, 1, 1) end
    b.time:SetText(Short(a.left))
    if self.want ~= 1 then
        self.want = 1
        self.anim:Show()
    elseif changed then
        self.pop = 1
        self.anim:Show()
    end
    Draw()
    if not b:IsShown() then
        b:Show()
        QB:FitHalo()
    end
    if GameTooltip:IsOwned(b) then ShowTooltip(b) end
end

-- One of your spells went off: flash when it is the buff the button just cast.
function Target:Landed(spellID)
    local c = self.cast
    if not c or not Util.Readable(spellID) or not spellID then return end
    if ns.AuraTag((Util.SpellNameIcon(spellID)), spellID) ~= c.tag then return end
    self.cast = nil
    if GetTime() - c.at > 5 or not self.button:IsShown() or InCombatLockdown() then return end
    self.flash = 1
    self.anim:Show()
end

-- /magekit target: what the game lets MageKit see on your target.
function Target.Report()
    if not UnitExists(UNIT) then Util.Print("Select someone first.") return end
    local seen, named = 0, {}
    local complete = Util.ForEachBuff(UNIT, function(name, id)
        seen = seen + 1
        if ns.AuraTag(name, id) then named[#named + 1] = ("%s (%s)"):format(tostring(name), tostring(id)) end
    end)
    local b = Target.button
    Util.Print(("Target %s: %d buffs read%s, mage buffs: %s."):format(Util.UnitLabel(UNIT), seen,
        complete and "" or ", some are hidden", #named > 0 and table.concat(named, ", ") or "none"))
    Util.Print(("Buffs hidden here: %s. Game aura frame: %s."):format(QB.Restricted() and "yes" or "no",
        b and b.game and (b.gameOn and "looking" or "ready") or "none" .. (Target.err and ": " .. Target.err or "")))
end

-- PLAYER_REGEN_DISABLED, the last moment the button can still be hidden: no slide.
function Target:HideForCombat()
    self.preview = false
    if not self.button or InCombatLockdown() then return end
    self.p, self.want, self.pop, self.flash, self.cast = 0, 0, 0, 0, nil
    self.anim:Hide()
    Draw()
    Gone(self.button)
end
