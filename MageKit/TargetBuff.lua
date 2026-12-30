-- MageKit target button: select a friendly player and a small button shows up beside
-- Quick Buff, always in the same spot. A click casts Arcane Intellect on them.
-- Out of combat only, like Quick Buff.
local _, ns = ...
local Util, Glass, QB = ns.Util, ns.Glass, ns.QuickBuff

local Target = {}
ns.TargetBuff = Target

local GAP = 6          -- space between Quick Buff and the button
local UNIT = "target"
local BUFF             -- Arcane Intellect, the only one for now
for _, b in ipairs(ns.BUFFS) do if b.key == "intellect" then BUFF = b end end

-- What the button would do now, or nil when there is nobody to buff:
--   { spell, castId, icon, left = seconds the buff still lasts (nil: doesn't have it), far }
function Target.Pick()
    if not (ns.db.shown and ns.db.targetButton) then return end
    QB.ForgetDead({ UNIT })
    if not QB.Buffable(UNIT) or Util.SameUnit(UNIT, "player") then return end
    local spell, icon, tag, def = ns.ResolveSpell(BUFF, ns.db)
    if not spell then return end
    local name, castId = ns.SpellForUnit(spell, def, UNIT)
    return { spell = name, castId = castId, icon = icon, tag = tag, left = QB.BuffLeft(UNIT, tag),
             far = Util.InRange(spell, UNIT) == false }
end

-- "28m", "45s", or nothing when the game doesn't say how long.
local function Short(left)
    if not left or left == math.huge then return "" end
    return left >= 60 and math.floor(left / 60) .. "m" or math.floor(left) .. "s"
end

local function ShowTooltip(self)
    local a = Target.action
    if not a then return end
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

    b.panel = Glass.Panel(b)
    b.halo = Glass.Halo(b)
    b.halo:SetAllPoints(b)
    local s = Glass.colors.shadow
    b.halo:SetColor(s[1], s[2], s[3], s[4])
    b.hover = Glass.Panel(b, "HIGHLIGHT")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4)
    b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(.08, .92, .08, .92)
    Glass.RoundIcon(b, b.icon)
    b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.time:SetPoint("BOTTOMRIGHT", -3, 3)

    b:SetScript("PreClick", function(_, mouse)
        if InCombatLockdown() then return end
        Target:Refresh()
        if mouse ~= "RightButton" and Target.action then QB.NoteCast(UNIT, Target.action.tag) end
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
    return b
end

-- Right of Quick Buff; on its left only when the right side is off the screen.
local function Place(b)
    local qb = QB.button
    local h = qb.h or 36
    if b.h ~= h then
        b.h = h
        b:SetSize(h, h)
        local c = Glass.colors
        b.panel:SetColors(c.normal[1], c.normal[2], h)
        b.hover:SetColors({ 1, 1, 1, .10 }, { 1, 1, 1, .10 }, h)
    end
    local right, edge = qb:GetRight(), UIParent:GetRight()
    local left = Util.Readable(right) and Util.Readable(edge) and right + GAP + h > edge or false
    if b.left ~= left then
        b.left = left
        b:ClearAllPoints()
        if left then b:SetPoint("TOPRIGHT", qb, "TOPLEFT", -GAP, 0)
        else b:SetPoint("TOPLEFT", qb, "TOPRIGHT", GAP, 0) end
    end
end

function Target:Refresh()
    -- The game locks the button in combat; SetCombat hid it at the pull.
    if not QB.button or InCombatLockdown() then return end
    local a = Target.Pick()
    self.action = a
    local b = self.button or (a and Create())
    if not b then return end
    if not a then
        b:SetAttribute("type", nil)
        if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
        b:Hide()
        return
    end
    b:SetAttribute("type", "spell")
    b:SetAttribute("spell", a.castId or a.spell)
    Place(b)
    -- Bright: they need it (or it runs out soon). Grey with the time left: they have it.
    local has = a.left and a.left >= (ns.db.expireMinutes or 0) * 60
    b.icon:SetTexture(a.icon or 134400)
    b.icon:SetDesaturated(has and true or false)
    b.icon:SetAlpha(has and .55 or 1)
    if a.far then b.icon:SetVertexColor(1, .4, .4) else b.icon:SetVertexColor(1, 1, 1) end
    b.time:SetText(Short(a.left))
    b:Show()
    if GameTooltip:IsOwned(b) then ShowTooltip(b) end
end

-- PLAYER_REGEN_DISABLED, the last moment the button can still be hidden.
function Target:HideForCombat()
    if self.button and not InCombatLockdown() then self.button:Hide() end
end
