local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local HealthPct, MakeRow, Safe, SaveBarPosition, StyleRow, Usable, bar, rosterFrame, seen, targetedGUIDs, targetedNames = ns.HealthPct, ns.MakeRow, ns.Safe, ns.SaveBarPosition, ns.StyleRow, ns.Usable, ns.bar, ns.rosterFrame, ns.seen, ns.targetedGUIDs, ns.targetedNames

----------------------------------------------------------------------
-- Size: picked from a dropdown in the settings (out of combat)
----------------------------------------------------------------------
local partyFrame -- created below
local function ApplyScale()
    if InCombatLockdown() then return end
    bar:SetScale(db.scale)
    if partyFrame then partyFrame:SetScale(db.scale) end
    rosterFrame:SetScale(db.scale)
    if ns.PlacePartyFrame then ns.PlacePartyFrame() end
end

-- A frame's position is stored in its own scaled units, so changing the
-- scale alone would slide it across the screen. Keep the top centre of the
-- counter on the same screen spot instead.
local function SetSize(scale)
    if not db or InCombatLockdown() then return end
    local old = bar:GetScale() or 1
    local cx, top = bar:GetCenter(), bar:GetTop()
    db.scale = scale
    if cx and top then
        bar:ClearAllPoints()
        bar:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx * old / scale, top * old / scale)
    end
    ApplyScale()
    if cx and top then SaveBarPosition() end
end

----------------------------------------------------------------------
-- Party members' targets: one click-to-target button per party member.
-- Targeting needs Blizzard's secure buttons. Their setup can only change
-- out of combat, but they work in combat, and a state driver shows each
-- one only while that party member has a hostile target (rows for
-- anything but Horde players and their pets are kept invisible).
----------------------------------------------------------------------
partyFrame = CreateFrame("Frame", "HordeSensePartyTargets", UIParent)
partyFrame:SetSize(ns.ROW_W, 5 * 20)
partyFrame:SetPoint("TOP", UIParent, "CENTER", 0, -200)

-- The buttons are protected, so they are positioned against the screen
-- (under the counter) instead of being attached to it, and only moved
-- out of combat.
ns.PlacePartyFrame = function()
    if InCombatLockdown() then return end
    local cx, bottom = bar:GetCenter(), bar:GetBottom()
    if not cx or not bottom then return end
    partyFrame:ClearAllPoints()
    partyFrame:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, bottom - 3)
end

local partyButtons = {}
-- Row 1 is your own target, rows 2-5 are party members' targets.
for i = 1, 5 do
    local unit = i == 1 and "target" or ("party" .. (i - 1) .. "target")
    local b = CreateFrame("Button", "HordeSensePartyTarget" .. i, partyFrame, "SecureActionButtonTemplate")
    b:SetSize(ns.ROW_W, 18)
    b:SetPoint("TOP", partyFrame, "TOP", 0, -(i - 1) * 20)
    b:RegisterForClicks("AnyUp", "AnyDown")
    -- no "type": WoW Forever blocks addon targeting of enemy players, so
    -- the row is information only (the unit is kept for the click report)
    b:SetAttribute("unit", unit)
    MakeRow(b)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    -- Right-click: the blacklist menu, like the rows below. Left clicks
    -- pass through to the world, so a row never eats them. (Before 2.7.0
    -- the whole row let clicks through, so the top player of the list, the
    -- one you target, had no menu.)
    b.passLeft = b.SetPassThroughButtons and pcall(b.SetPassThroughButtons, b, "LeftButton") or false
    b:SetScript("OnMouseUp", function(self, button)
        local name = self.hsName
        if button == "RightButton" and not self.filtered and name and name ~= "?" and HS.BLMenu then
            HS.BLMenu(self, name)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.who or self.filtered then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Targeted by: " .. table.concat(self.who, ", "), 1, 0.82, 0)
        if self.passLeft and self.hsName then GameTooltip:AddLine("Right-click: blacklist", 0.5, 0.8, 1) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.unit, b.member = unit, i == 1 and "player" or ("party" .. (i - 1))
    b.index, b.slot = i, i
    b:Hide()
    partyButtons[i] = b
end

-- Left clicks always go through target rows to the world (an invisible
-- row could otherwise eat clicks in combat, when its mouse can't be
-- switched off); a visible one takes right-clicks for the blacklist menu.
-- Hover and clicks are switched out of combat only.
function HS.RowMouse(b, on)
    if b.SetMouseMotionEnabled then
        if b:IsMouseMotionEnabled() ~= on then b:SetMouseMotionEnabled(on) end
        local click = (on and b.passLeft) and true or false
        if b:IsMouseClickEnabled() ~= click then b:SetMouseClickEnabled(click) end
    elseif b:IsMouseEnabled() ~= on then
        b:EnableMouse(on)
    end
end
if not InCombatLockdown() then
    for _, b in ipairs(partyButtons) do HS.RowMouse(b, true) end
end

local function ApplyPartyDrivers()
    if InCombatLockdown() or not RegisterStateDriver then return end
    for i, b in ipairs(partyButtons) do
        if HS.On() and db.partyTargets and db.boxType ~= 1 then
            RegisterStateDriver(b, "visibility", ("[@%s,exists,harm,nodead] show; hide"):format(b.unit))
        else
            UnregisterStateDriver(b, "visibility")
            b:Hide()
        end
    end
end

-- Label and colour can change any time (they are not protected). Order
-- can only change out of combat: the enemy most of the group is targeting
-- goes on top. In combat the order stays as it was.
-- Same enemy? By GUID first (UnitIsUnit can come back hidden, which made
-- one enemy targeted by three of us show as three rows of "1"), then by
-- UnitIsUnit, then by name.
local function SameUnit(a, b)
    if a == b then return true end
    local okA, ga = pcall(UnitGUID, a)
    local okB, gb = pcall(UnitGUID, b)
    if okA and okB and Usable(ga) and Usable(gb) then return ga == gb end
    local ok, same = pcall(UnitIsUnit, a, b)
    if ok and Usable(same) then return same end
    local okN, na = pcall(UnitName, a)
    local okM, nb = pcall(UnitName, b)
    return okN and okM and Usable(na) and Usable(nb) and na == nb or false
end

-- scratch tables reused on every update
local first, shown, order = {}, {}, {}
local function MostTargetedFirst(a, b)
    local fa, fb = first[a] or a, first[b] or b
    if fa ~= fb then
        if fa.count ~= fb.count then return fa.count > fb.count end
        return fa.index < fb.index
    end
    return a.index < b.index
end
local partyIdle = false

-- Only Horde players and their pets belong in the list. The state driver
-- shows a row for any hostile target (mobs too) and can't tell players
-- apart, so other rows are made invisible here and moved to the end.
-- When the game hides a value, the row is not shown.
function HS.IsHordeOrPet(unit)
    local faction = UnitFactionGroup(unit)
    if not Usable(faction) or faction ~= db.faction then return false end
    local pc = UnitPlayerControlled(unit)
    return not Usable(pc) or pc
end

-- Hide a non-Horde row the moment it appears or its target changes,
-- instead of waiting for the next update (which showed mobs briefly).
function HS.FilterRow(b)
    if not b:IsShown() then return end
    b.filtered = not HS.IsHordeOrPet(b.unit)
    if b.filtered then b:SetAlpha(0) end
end
function HS.FilterRows()
    for _, b in ipairs(partyButtons) do HS.FilterRow(b) end
end
-- Checked every frame from a plain frame of our own. (Hooking the secure
-- buttons' OnShow ran our code inside the game's secure show and caused
-- errors in combat.)
HS.filterFrame = CreateFrame("Frame")
HS.filterFrame:SetScript("OnUpdate", function()
    if HS.On() and db.partyTargets then Safe("target rows", HS.FilterRows) end
end)

local function UpdatePartyButtons()
    wipe(first)
    wipe(shown)
    local fight = InCombatLockdown()
    -- turned off (in combat the state drivers can't be removed yet): keep
    -- the rows invisible until they are
    if not HS.On() or not db.partyTargets or db.boxType == 1 then
        for _, b in ipairs(partyButtons) do if b:IsShown() then b:SetAlpha(0) end end
        wipe(targetedGUIDs)
        wipe(targetedNames)
        ns.partyRowsShown = 0
        return
    end
    for _, b in ipairs(partyButtons) do
        if b:IsShown() then
            b.filtered = not HS.IsHordeOrPet(b.unit)
            if not b.filtered then
                shown[#shown + 1] = b
                if not fight then HS.RowMouse(b, true) end
            else
                b.hsName = nil
                b:SetAlpha(0)
                if not fight then HS.RowMouse(b, false) end
            end
        end
    end
    -- nobody in the group has a hostile target: clear once, then rest
    if #shown == 0 then
        if partyIdle then return end
        partyIdle = not InCombatLockdown()   -- slots can only be reset out of combat
    else
        partyIdle = false
    end
    for _, b in ipairs(shown) do
        b.count = 0
        b.who = b.who or {}
        wipe(b.who)
        for _, o in ipairs(shown) do
            if SameUnit(b.unit, o.unit) then
                b.count = b.count + 1
                local m = o.member == "player" and "you" or UnitName(o.member)
                b.who[#b.who + 1] = Usable(m) and m or "party"
                first[b] = first[b] or o
            end
        end
    end
    wipe(targetedGUIDs)
    wipe(targetedNames)
    for _, b in ipairs(shown) do
        local name, level = ns.UnitFull(b.unit), UnitLevel(b.unit)
        local isPlayer, faction = UnitIsPlayer(b.unit), UnitFactionGroup(b.unit)
        local enemy = Usable(isPlayer) and isPlayer and Usable(faction) and faction == db.faction
        local class, classTag = UnitClass(b.unit)
        local c = enemy and Usable(classTag) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classTag]
        local pct = HealthPct(b.unit)
        -- the name for the right-click menu: enemy players only
        b.hsName = enemy and name or nil
        StyleRow(b, b.count, level, name or "?", c,
            (Usable(isPlayer) and isPlayer and Usable(classTag)) and classTag or nil, pct, enemy)
        HS.LiveHealth(b, b.unit, pct, false)
        -- the same enemy targeted twice shows once, with a count of 2
        b:SetAlpha(first[b] == b and 1 or 0)
        local g = UnitGUID(b.unit)
        if Usable(g) then targetedGUIDs[g] = true end
        HS.RowEye(b, Usable(g) and g or nil)
        if name then targetedNames[name] = true end
    end

    if not InCombatLockdown() then
        -- Most-targeted first, duplicates right after their first row,
        -- then hidden buttons, so every button keeps its own slot.
        wipe(order)
        for _, b in ipairs(shown) do order[#order + 1] = b end
        table.sort(order, MostTargetedFirst)
        for _, b in ipairs(partyButtons) do
            if not b:IsShown() or b.filtered then order[#order + 1] = b end
        end
        -- A duplicate sits on top of its first row (it targets the same
        -- enemy, and is invisible), so there are no gaps.
        local slot = 0
        for _, b in ipairs(order) do
            local f = first[b]
            local s2
            if b:IsShown() and f and f ~= b then
                s2 = f.slot
            else
                slot = slot + 1
                s2 = slot
            end
            if b.slot ~= s2 then
                b.slot = s2
                b:ClearAllPoints()
                b:SetPoint("TOP", partyFrame, "TOP", 0, -(s2 - 1) * 20)
            end
        end
    end

    local deepest = 0
    for _, b in ipairs(shown) do
        if (b.slot or b.index) > deepest then deepest = b.slot or b.index end
    end
    ns.partyRowsShown = deepest
end
C_Timer.NewTicker(0.2, function() if db then Safe("party targets", UpdatePartyButtons) end end)

----------------------------------------------------------------------
-- Targeted-by number beside each enemy player's nameplate: how many of
-- you and your group have that player targeted. The badge is anchored to
-- the nameplate (the game moves it), we never read where it is.
----------------------------------------------------------------------
local plateBadges = {}   -- nameplate frame -> badge

local plateDbg = {}

-- The nameplate's health bar, so the badge can match its height.
local function PlateHealthBar(plate)
    local ok, bar = pcall(function()
        local uf = plate.UnitFrame
        return uf and (uf.healthBar or uf.HealthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    end)
    return ok and bar or nil
end

local BADGE_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function PlaceBadge(b, plate)
    local hb = PlateHealthBar(plate)
    b:ClearAllPoints()
    if hb then
        -- left of the health bar, as tall as it (plus a little)
        b:SetPoint("TOPRIGHT", hb, "TOPLEFT", -3, 3)
        b:SetPoint("BOTTOMRIGHT", hb, "BOTTOMLEFT", -3, -3)
        b:SetWidth(16)
    else
        b:SetSize(16, 16)
        b:SetPoint("RIGHT", plate, "LEFT", 2, 0)
    end
end

-- Square it up to its height and size the number to fit.
local function FitBadge(b)
    local ok, h = pcall(b.GetHeight, b)
    if not ok or not Usable(h) or h <= 0 then h = 16 end
    h = math.max(12, math.floor(h + 0.5))
    if b.size ~= h then
        b.size = h
        b:SetWidth(h)
        b.text:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(h * 0.68)), "OUTLINE")
    end
end

local function PlateBadge(plate)
    local b = plateBadges[plate]
    if b then return b end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    -- Parent to the nameplate so it moves, scales and hides with it; if the
    -- game refuses, sit on UIParent and only anchor to the nameplate.
    local ok, err = pcall(function()
        b = CreateFrame("Frame", nil, plate, template)
        PlaceBadge(b, plate)
    end)
    if not ok then
        plateDbg.parentErr = tostring(err)
        b = nil
        ok, err = pcall(function()
            b = CreateFrame("Frame", nil, UIParent, template)
            PlaceBadge(b, plate)
        end)
        if not ok then plateDbg.anchorErr = tostring(err) return nil end
        b.loose = true
    end
    b:SetFrameStrata("HIGH")
    if b.SetBackdrop then
        b:SetBackdrop(BADGE_BACKDROP)
        b:SetBackdropColor(0.88, 0.21, 0.17, 1)
        b:SetBackdropBorderColor(0.45, 0.06, 0.04, 1)
    else
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0.88, 0.21, 0.17, 1)
    end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("CENTER", b, "CENTER", 1, 0)
    b:Hide()
    plateBadges[plate] = b
    return b
end

local function GroupMembers()
    local m = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local u = "raid" .. i
            if UnitExists(u) and not UnitIsUnit(u, "player") then m[#m + 1] = u end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            if UnitExists("party" .. i) then m[#m + 1] = "party" .. i end
        end
    end
    return m
end

local badgesShown = false
local function UpdatePlateCounts()
    -- off or paused: hide the numbers once, then nothing to do
    if not (HS.On() and db.plateCount) and not badgesShown then return end
    badgesShown = false
    for _, b in pairs(plateBadges) do b.used = false end
    plateDbg.enemies, plateDbg.targeted, plateDbg.noPlate, plateDbg.shown = 0, 0, 0, 0
    if HS.On() and db.plateCount and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        -- what each of us is targeting, by GUID (UnitIsUnit can be hidden)
        local targets = {}
        for _, m in ipairs(GroupMembers()) do
            local tu = (m == "player") and "target" or (m .. "target")
            local g = UnitGUID(tu)
            if Usable(g) then targets[#targets + 1] = { unit = tu, guid = g } end
        end
        -- enemy players are the ones the scanner tracks by nameplate
        for guid, e in pairs(seen) do
            local unit = e.unit
            local ug = unit and UnitGUID(unit)
            if unit and not e.fake and UnitExists(unit) and (not Usable(ug) or ug == guid) then
                plateDbg.enemies = plateDbg.enemies + 1
                local n = 0
                for _, t in ipairs(targets) do
                    if t.guid == guid or SameUnit(t.unit, unit) then n = n + 1 end
                end
                if n > 0 then
                    plateDbg.targeted = plateDbg.targeted + 1
                    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
                    if not ok or not plate then
                        plateDbg.noPlate = plateDbg.noPlate + 1
                    else
                        local b = PlateBadge(plate)
                        if b then
                            FitBadge(b)
                            b.text:SetText(n)
                            b.used = true
                            b:Show()
                            plateDbg.shown = plateDbg.shown + 1
                        end
                    end
                end
            end
        end
    end
    for _, b in pairs(plateBadges) do
        if not b.used then b:Hide() else badgesShown = true end
    end
end
C_Timer.NewTicker(0.2, function() if db then Safe("nameplate counts", UpdatePlateCounts) end end)

-- shared with the files loaded after this one
ns.ApplyPartyDrivers = ApplyPartyDrivers
ns.ApplyScale = ApplyScale
ns.SetSize = SetSize
ns.plateDbg = plateDbg
