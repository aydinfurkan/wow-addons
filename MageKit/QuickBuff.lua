-- MageKit Quick Buff: one secure button (and keybind) that casts the next missing buff
-- on the right person. It shows the buff, who gets it, and how many are still waiting.
local _, ns = ...
local Util = ns.Util

local QB = {}
ns.QuickBuff = QB

local BUTTON_NAME = "MageKitQuickBuff"
local MANA_LESS = { WARRIOR = true, ROGUE = true }

-- ---------------------------------------------------------------------------
-- Scanning
-- ---------------------------------------------------------------------------

local function UnitList(db)
    local units = { "player" }
    if IsInRaid() and db.scanRaid then
        for i = 1, GetNumGroupMembers() do
            local u = "raid" .. i
            if not UnitIsUnit(u, "player") then units[#units + 1] = u end
        end
    else
        for i = 1, 4 do
            if UnitExists("party" .. i) then units[#units + 1] = "party" .. i end
        end
    end
    return units
end

-- True for you and your own party (your subgroup when in a raid).
local function InMyParty(unit)
    if UnitIsUnit(unit, "player") then return true end
    for i = 1, 4 do
        if UnitExists("party" .. i) and UnitIsUnit(unit, "party" .. i) then return true end
    end
    return false
end

local function Buffable(unit)
    return UnitExists(unit) and UnitIsPlayer(unit) and UnitIsConnected(unit)
        and not UnitIsDeadOrGhost(unit) and UnitIsFriend("player", unit)
        and (not UnitCanAssist or UnitCanAssist("player", unit))
end

-- Map of tag -> expirationTime (0 = no expiry) for a unit.
local function BuffTags(unit)
    local tags = {}
    local complete = Util.ForEachBuff(unit, function(name, spellId, expires)
        local tag = ns.AuraTag(name, spellId)
        if tag then
            local base = tag:match("^[^:]+")
            tags[tag] = expires or 0
            tags[base] = tags[base] or (expires or 0)
        end
    end)
    tags.__unknown = not complete
    return tags
end

local function NeedsIt(tags, tag, threshold)
    local exp = tags[tag]
    if not exp then
        -- Could not read all of this unit's buffs: don't claim it is missing.
        return not tags.__unknown
    end
    if exp == 0 then return false end
    return (exp - GetTime()) < threshold
end

-- Builds the full picture: for each enabled buff, who is missing it.
-- Returns a list of { buff, spell, icon, tag, groupSpell, missing = { {unit, inRange}... } }
function QB:Scan()
    local db = ns.db
    local threshold = (db.expireMinutes or 0) * 60
    local units = UnitList(db)

    local extraTarget
    if db.buffTarget and UnitExists("target") and Buffable("target")
        and not UnitIsUnit("target", "player")
        and not UnitInParty("target") and not UnitInRaid("target") then
        extraTarget = "target"
    end

    local tagCache = {}
    local function tagsFor(u)
        local t = tagCache[u]
        if not t then t = BuffTags(u); tagCache[u] = t end
        return t
    end

    local result = {}
    for _, b in ipairs(ns.BUFFS) do
        if db.enabled[b.key] then
            local spell, icon, tag = ns.ResolveSpell(b, db)
            if spell then
                local entry = { buff = b, spell = spell, icon = icon, tag = tag, missing = {} }
                entry.groupSpell, entry.groupIcon = ns.ResolveGroupSpell(b)
                local list = (b.scope == "self") and { "player" } or units
                for _, u in ipairs(list) do
                    local _, class = UnitClass(u)
                    local skip = b.skippableForMelee and db.skipManaless and class and MANA_LESS[class]
                    if not skip and Buffable(u) and NeedsIt(tagsFor(u), tag, threshold) then
                        entry.missing[#entry.missing + 1] = { unit = u, inRange = Util.InRange(spell, u) }
                    end
                end
                entry.groupCount = #entry.missing
                -- Your target only after your group is done, like HealKit.
                if b.scope == "group" and extraTarget and #entry.missing == 0
                    and NeedsIt(tagsFor(extraTarget), tag, threshold) then
                    entry.missing[1] = { unit = extraTarget, inRange = Util.InRange(spell, extraTarget), outside = true }
                end
                result[#result + 1] = entry
            end
        end
    end
    return result
end

-- Picks what one click should do. Returns action table or nil.
--   { spell, icon, unit, label, entry, group = bool, waiting = n, outOfRange = bool }
function QB:PickAction(scan)
    local db = ns.db
    local waiting = 0
    for _, e in ipairs(scan) do waiting = waiting + #e.missing end

    local firstOutOfRange
    for _, e in ipairs(scan) do
        if #e.missing > 0 then
            -- Group version when enough people in your party need it.
            local partyMissing = 0
            local anchor
            for _, m in ipairs(e.missing) do
                if not m.outside and InMyParty(m.unit) and m.inRange ~= false then
                    partyMissing = partyMissing + 1
                    anchor = anchor or m.unit
                end
            end
            if e.groupSpell and db.useBrilliance and db.groupThreshold > 0 and partyMissing >= db.groupThreshold then
                return { spell = e.groupSpell, icon = e.groupIcon or e.icon, unit = anchor, entry = e,
                         group = true, waiting = waiting }
            end
            for _, m in ipairs(e.missing) do
                if m.inRange ~= false then
                    return { spell = e.spell, icon = e.icon, unit = m.unit, entry = e, waiting = waiting }
                end
            end
            firstOutOfRange = firstOutOfRange or { spell = e.spell, icon = e.icon, unit = e.missing[1].unit,
                                                   entry = e, waiting = waiting, outOfRange = true }
        end
    end
    return firstOutOfRange, waiting
end

-- ---------------------------------------------------------------------------
-- Button
-- ---------------------------------------------------------------------------

local button, lastScan, lastAction

-- ---------------------------------------------------------------------------
-- Anchoring under the bottom party frame
-- ---------------------------------------------------------------------------

local function PartyFrameCandidates()
    local list = {}
    for i = 1, 5 do list[#list + 1] = _G["CompactPartyFrameMember" .. i] end           -- raid-style party frames
    if PartyFrame and PartyFrame.MemberFrame1 then                                       -- newer party frames
        for i = 1, 4 do list[#list + 1] = PartyFrame["MemberFrame" .. i] end
    end
    for i = 1, 4 do list[#list + 1] = _G["PartyMemberFrame" .. i] end                    -- classic party frames
    return list
end

-- The lowest visible party frame, or the player frame when solo.
local function BottomPartyFrame()
    local best, bestBottom
    for _, f in ipairs(PartyFrameCandidates()) do
        if f and f.IsVisible and f:IsVisible() then
            local bottom = f:GetBottom()
            if bottom and (not bestBottom or bottom < bestBottom) then
                best, bestBottom = f, bottom
            end
        end
    end
    return best or PlayerFrame
end

local currentAnchor
local function Reanchor(force)
    if not button or InCombatLockdown() then return end
    local db = ns.db
    if db.anchor ~= "party" then
        if currentAnchor or force then
            currentAnchor = nil
            button:ClearAllPoints()
            button:SetPoint(db.point[1], UIParent, db.point[3], db.point[4], db.point[5])
        end
        return
    end
    local frame = BottomPartyFrame()
    if frame and (frame ~= currentAnchor or force) then
        currentAnchor = frame
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", db.anchorX, db.anchorY)
    end
end

local function SetCast(action)
    if InCombatLockdown() then return end
    if action and not action.outOfRange then
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", action.spell)
        button:SetAttribute("unit", action.unit)
    else
        button:SetAttribute("type", nil)
        button:SetAttribute("spell", nil)
        button:SetAttribute("unit", nil)
    end
end

function QB:Refresh()
    if not button then return end
    -- In combat Forever hides buff data and the button can't change anyway:
    -- keep showing what we knew before the pull, and rescan when combat ends.
    if InCombatLockdown() and lastScan then
        if GameTooltip:IsOwned(button) then QB.ShowTooltip(button) end
        return
    end
    local db = ns.db
    lastScan = self:Scan()
    lastAction = self:PickAction(lastScan)
    local a = lastAction

    SetCast(a)
    Reanchor()

    if a then
        button.icon:SetTexture(a.icon or 134400)
        button.icon:SetDesaturated(a.outOfRange or false)
        button.count:SetText(a.waiting > 1 and a.waiting or "")
        local who = a.group and "Whole party" or Util.UnitLabel(a.unit)
        if a.outOfRange then who = who .. " |cffff5555(out of range)|r" end
        button.who:SetText(who)
        button:SetAlpha(1)
    else
        button.icon:SetTexture("Interface\\Icons\\Spell_Holy_MagicalSentry")
        button.icon:SetDesaturated(true)
        button.count:SetText("")
        button.who:SetText(db.locked and "" or "All buffed")
        button:SetAlpha(1)
    end

    if not InCombatLockdown() then
        button:SetShown(db.shown and true or false)
    end

    if GameTooltip:IsOwned(button) then QB.ShowTooltip(button) end
end

function QB.ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine("MageKit Quick Buff")
    local a = lastAction
    if a then
        local target = a.group and ("party of " .. Util.UnitLabel(a.unit)) or Util.UnitLabel(a.unit)
        GameTooltip:AddLine("Click: " .. a.spell .. " on " .. target, 1, 1, 1)
    else
        GameTooltip:AddLine("Everyone has their buffs.", 0.6, 1, 0.6)
    end
    for _, e in ipairs(lastScan or {}) do
        if #e.missing > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(e.spell .. " missing (" .. #e.missing .. "):", 1, 0.82, 0)
            for _, m in ipairs(e.missing) do
                local note = ""
                if m.inRange == false then note = " |cffff5555out of range|r" end
                if m.outside then note = note .. " |cff999999(target)|r" end
                GameTooltip:AddLine("  " .. Util.UnitLabel(m.unit) .. note)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Right-click: options", 0.6, 0.6, 0.6)
    if InCombatLockdown() then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Quick Buff works out of combat only.", 1, 0.3, 0.3)
    end
    if not ns.db.locked then
        GameTooltip:AddLine(" ")
        if ns.db.anchor == "party" then
            GameTooltip:AddLine("Pinned under your party frames. /magekit anchor free to move it yourself.", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine("Drag to move. /magekit lock when done.", 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:Show()
end

function QB:Create()
    local db = ns.db
    button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
    button:SetSize(db.size, db.size)
    button:SetPoint(db.point[1], UIParent, db.point[3], db.point[4], db.point[5])
    button:SetFrameStrata("MEDIUM")
    -- Up only, and useOnKeyDown=false so newer clients do not wait for a key-down click.
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    -- Right-click never casts (an empty macro); PostClick opens the options instead.
    button:SetAttribute("type2", "macro")
    button:SetAttribute("macrotext2", "")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    border:SetPoint("CENTER")
    border:SetSize(db.size * 1.75, db.size * 1.75)
    button.border = border

    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.count = count

    local who = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    who:SetPoint("TOP", button, "BOTTOM", 0, -3)
    button.who = who

    local combat = button:CreateTexture(nil, "OVERLAY")
    combat:SetAllPoints()
    combat:SetColorTexture(0.6, 0, 0, 0.45)
    combat:Hide()
    button.combat = combat

    button:SetScript("OnDragStart", function(self)
        if not ns.db.locked and ns.db.anchor ~= "party" and not InCombatLockdown() then self:StartMoving() end
    end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.point = { p, "UIParent", rp, x, y }
    end)
    -- Re-check right before the cast so the click always goes to the current best target.
    button:SetScript("PreClick", function() if not InCombatLockdown() then QB:Refresh() end end)
    button:SetScript("PostClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ns.Options:Open()
            return
        end
        C_Timer.After(0.3, function() QB:Refresh() end)
    end)
    button:SetScript("OnEnter", QB.ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button = button
end

function QB:SetCombat(inCombat)
    if not button then return end
    button.combat:SetShown(inCombat)
end

function QB:ApplyLayout()
    if not button or InCombatLockdown() then return end
    local db = ns.db
    button:SetSize(db.size, db.size)
    button.border:SetSize(db.size * 1.75, db.size * 1.75)
    Reanchor(true)
    self:Refresh()
end
