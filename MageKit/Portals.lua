-- MageKit: a round wheel of your teleports and portals in the middle of the screen.
-- The "MK Portals" macro runs /magekit portals; click a spell to cast it.
-- Out of combat only: the ring holds secure buttons, so it can't open or close in combat.
local _, ns = ...
local Util = ns.Util

local P = {}
ns.Portals = P

-- Each city: its teleport (inner ring) and portal (outer ring).
P.CITIES = {
    { city = "Orgrimmar",     teleport = 3567, portal = 11417 },
    { city = "Undercity",     teleport = 3563, portal = 11418 },
    { city = "Thunder Bluff", teleport = 3566, portal = 11420 },
    { city = "Stormwind",     teleport = 3561, portal = 10059 },
    { city = "Ironforge",     teleport = 3562, portal = 11416 },
    { city = "Darnassus",     teleport = 3565, portal = 11419 },
}
P.RUNE_TELEPORT = 17031
P.RUNE_PORTAL = 17032
P.MACRO = "MK Portals"
P.HEARTHSTONE = 6948

local SIZE = 40
local HOVER = 1.3                     -- hovered icons grow by this much
local OPEN_TIME, CLOSE_TIME = 0.18, 0.12
local INNER, OUTER = 78, 132
local LABEL = OUTER + 64             -- city names, outside the rune rim
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local RIM = OUTER + 30                -- the rune rim; slices end here
local HUB = 40                        -- slices start here, around the Hearthstone

local function Line(parent, x1, y1, x2, y2, r, g, b, a, w, layer)
    if not parent.CreateLine then return end
    local line = parent:CreateLine(nil, layer or "BACKGROUND")
    line:SetColorTexture(r, g, b, a)
    line:SetThickness(w)
    line:SetStartPoint("CENTER", parent, x1, y1)
    line:SetEndPoint("CENTER", parent, x2, y2)
    return line
end

-- An arc (or full circle) with no fill, from angle a1 to a2 in radians, as short segments.
local function Arc(parent, radius, a1, a2, r, g, b, a, w, layer, out, perCircle)
    local steps = math.max(4, math.floor(math.abs(a2 - a1) / (2 * math.pi) * (perCircle or 96)))
    for i = 1, steps do
        local t1, t2 = a1 + (a2 - a1) * (i - 1) / steps, a1 + (a2 - a1) * i / steps
        local l = Line(parent, radius * math.cos(t1), radius * math.sin(t1),
            radius * math.cos(t2), radius * math.sin(t2), r, g, b, a, w, layer)
        if out and l then out[#out + 1] = l end
    end
end

local function Circle(parent, radius, r, g, b, a, w)
    Arc(parent, radius, 0, 2 * math.pi, r, g, b, a, w)
end

-- A glowing arcane circle: a wide faint band under a thin bright line.
local function GlowCircle(parent, radius)
    Circle(parent, radius, 0.7, 0.55, 1, 0.22, 7)
    Circle(parent, radius, 0.88, 0.82, 1, 0.95, 1.5)
end

-- The rune rim: a thin circle, tick marks every 10 degrees (long ones at the cities), dots outside.
-- Where the first city sits (degrees, 90 = top). Two cities go left and right, not top and bottom.
local function StartAngle(n) return n == 2 and 180 or 90 end
P.StartAngle = StartAngle

local function RuneRim(parent, cities)
    local start = StartAngle(cities)
    Circle(parent, RIM, 0.78, 0.69, 1, 0.85, 1.5)
    for k = 0, 35 do
        local t = math.rad(start - k * 10)
        local major = cities > 0 and (k * 10) % (360 / cities) == 0  -- in line with a city
        local len = major and 12 or 6
        Line(parent, RIM * math.cos(t), RIM * math.sin(t), (RIM + len) * math.cos(t), (RIM + len) * math.sin(t),
            0.78, 0.69, 1, 0.85, major and 2.5 or 1)
    end
    for k = 0, 89 do
        local t = math.rad(k * 4)
        Line(parent, (RIM + 8) * math.cos(t), (RIM + 8) * math.sin(t), (RIM + 9.5) * math.cos(t), (RIM + 9.5) * math.sin(t),
            0.6, 0.5, 1, 0.7, 1.5)
    end
end

-- A slice's purple fill, as rings of thick arc segments; hidden until you hover that city.
local function SliceFill(parent, a1, a2)
    local lines = {}
    for radius = HUB + 4, RIM - 4, 8 do
        Arc(parent, radius, a1, a2, 0.7, 0.55, 1, 0.28, 8.5, "BACKGROUND", lines, 48)
    end
    for _, l in ipairs(lines) do l:Hide() end
    return lines
end

-- A texture cut to a circle (plain square if the client has no mask textures).
local function Round(tex, parent)
    if parent.CreateMaskTexture and tex.AddMaskTexture then
        local mask = parent:CreateMaskTexture()
        mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(tex)
        tex:AddMaskTexture(mask)
    end
    return tex
end

local function Disc(parent, layer, size, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    t:SetColorTexture(r, g, b, a)
    return Round(t, parent)
end

local ring, buttons, center = nil, {}, nil

local function Known(id) return Util.KnowsAny({ id }) end

-- The cities you know a teleport or portal for. Exposed for tests.
function P.KnownCities()
    local out = {}
    for _, c in ipairs(P.CITIES) do
        local t, p = Known(c.teleport), Known(c.portal)
        if t or p then out[#out + 1] = { city = c.city, teleport = t and c.teleport, portal = p and c.portal } end
    end
    return out
end

-- Fades the wheel out, then hides it. Combat hides it at once (see Create).
local function Close()
    if ring and ring:IsShown() and not InCombatLockdown() and ring.anim ~= "close" then
        ring.anim, ring.t = "close", 0
    end
end
P.Close = Close

-- Big outlined text that reads on any ground.
local function Bold(fs, size)
    local font = GameFontNormalLarge and GameFontNormalLarge.GetFont and GameFontNormalLarge:GetFont()
    if font then fs:SetFont(font, size, "OUTLINE") end
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    -- A see-through dark plate behind the text, sized to it by Say().
    local parent = fs:GetParent() or ring
    fs.bg = parent:CreateTexture(nil, "BORDER")
    fs.bg:SetColorTexture(0, 0, 0, 0.5)
    fs.bg:SetPoint("CENTER", fs, "CENTER")
    fs.bg:Hide()
end

-- Sets the text and fits its plate around it (hidden when empty).
local function Say(fs, text)
    fs:SetText(text)
    if not fs.bg then return end
    if not text or text == "" then fs.bg:Hide() return end
    local w = math.min(fs:GetStringWidth() or 0, fs:GetWidth() or 200)
    local h = fs.GetStringHeight and fs:GetStringHeight() or 16
    fs.bg:SetSize((w or 0) + 12, (h or 16) + 6)
    fs.bg:Show()
end

local function SetHover(b, on)
    local size = on and SIZE * HOVER or SIZE
    b:SetSize(size, size)
    b.rim:SetSize(size + 6, size + 6)
    b.glow:SetShown(on)
    local d = ring.current
    if d and b.slice and d.slices[b.slice] then
        for _, l in ipairs(d.slices[b.slice]) do l:SetShown(on) end
    end
    local label = b.slice and ring.labels[b.slice]
    if label then
        if on then label:SetTextColor(1, 1, 1) else label:SetTextColor(1, 0.82, 0) end
    end
    if on then
        local text = "|cffffd100" .. (b.spellName or "") .. "|r"
        if b.noRune then text = text .. "\n|cffff5555No " .. b.noRune .. "|r"
        elseif b.runes then text = text .. "\n|cffbbbbbb" .. b.runes .. " runes|r" end
        Say(center.hover, text)
    else
        Say(center.hover, "")
    end
end

local function MakeButton(i)
    local b = CreateFrame("Button", "MageKitPortalButton" .. i, ring, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type1", "spell")
    b.glow = Disc(b, "BACKGROUND", SIZE * HOVER + 22, 0.6, 0.5, 1, 0.45)  -- hover glow
    b.glow:Hide()
    b.rim = Disc(b, "BORDER", SIZE + 6, 0.75, 0.6, 0.25, 0.9)  -- gold rim
    b.icon = Round(b:CreateTexture(nil, "ARTWORK"), b)
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local hl = Disc(b, "HIGHLIGHT", SIZE, 1, 1, 1, 0.25)
    hl:SetBlendMode("ADD")
    b:SetScript("PostClick", function() Close() end)
    b:SetScript("OnEnter", function(self) SetHover(self, true) end)
    b:SetScript("OnLeave", function(self) SetHover(self, false) end)
    buttons[i] = b
    return b
end

local function Create()
    ring = CreateFrame("Frame", "MageKitPortalRing", UIParent)
    ring:SetSize(2 * (LABEL + 40), 2 * (LABEL + 40))
    ring:SetFrameStrata("DIALOG")
    ring:SetClampedToScreen(true)
    -- Block the mouse while open, so the world underneath doesn't react; right-click anywhere closes.
    ring:EnableMouse(true)
    ring:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then Close() end end)
    ring:SetPoint("CENTER")
    ring:Hide()
    ring.labels = {}
    ring.decor = {}       -- one drawing per number of cities (slices differ)
    tinsert(UISpecialFrames, "MageKitPortalRing")  -- Esc closes it

    -- The middle: your Hearthstone, where it goes and its cooldown; the hovered spell's name above.
    center = CreateFrame("Button", "MageKitPortalHearth", ring, "SecureActionButtonTemplate")
    center:SetSize(SIZE, SIZE)
    center:SetPoint("CENTER")
    center:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    center:SetAttribute("useOnKeyDown", false)
    center:SetAttribute("type1", "item")
    center:SetAttribute("item1", "item:" .. P.HEARTHSTONE)
    center.glow = Disc(center, "BACKGROUND", SIZE * HOVER + 22, 0.6, 0.5, 1, 0.45)
    center.glow:Hide()
    center.rim = Disc(center, "BORDER", SIZE + 6, 0.75, 0.6, 0.25, 0.9)
    center.icon = Round(center:CreateTexture(nil, "ARTWORK"), center)
    center.icon:SetAllPoints()
    center.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    center.text = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    center.text:SetPoint("TOP", center, "BOTTOM", 0, -6)
    center.text:SetJustifyH("CENTER")
    Bold(center.text, 14)
    center.hover = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    center.hover:SetPoint("BOTTOM", center, "TOP", 0, 8)
    center.hover:SetWidth(150)
    Bold(center.hover, 14)
    center.hover:SetJustifyH("CENTER")
    center:SetScript("PostClick", function() Close() end)
    center:SetScript("OnEnter", function(self)
        self.glow:Show()
        Say(center.hover, "|cffffd100" .. (self.itemName or "Hearthstone") .. "|r")
    end)
    center:SetScript("OnLeave", function(self) self.glow:Hide() Say(center.hover, "") end)

    -- Open: icons fly out from the middle and fade in. Close: everything fades out.
    ring:SetScript("OnUpdate", function(self, elapsed)
        if not self.anim then return end
        self.t = self.t + elapsed
        if self.anim == "open" then
            local p = math.min(1, self.t / OPEN_TIME)
            local e = 1 - (1 - p) * (1 - p)  -- ease out
            for _, b in ipairs(buttons) do
                if b:IsShown() and b.tx then
                    b:ClearAllPoints()
                    b:SetPoint("CENTER", self, "CENTER", b.tx * e, b.ty * e)
                end
            end
            self:SetAlpha(0.3 + 0.7 * e)
            if p >= 1 then self.anim = nil end
        else
            local p = math.min(1, self.t / CLOSE_TIME)
            self:SetAlpha(1 - p)
            if p >= 1 then
                self.anim = nil
                if not InCombatLockdown() then self:Hide() end
            end
        end
    end)

    local f = CreateFrame("Frame")
    -- PLAYER_REGEN_DISABLED fires just before combat lockdown starts, so the ring can still close.
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function() ring.anim = nil if ring:IsShown() then ring:Hide() end end)
end

-- Lays the known spells out around the center: teleports inside, portals outside, same angle per city.
local function Layout()
    for _, b in ipairs(buttons) do b:Hide() end
    for _, l in ipairs(ring.labels) do l:Hide() end
    local cities = P.KnownCities()
    local runesT, runesP = Util.ItemCount(P.RUNE_TELEPORT), Util.ItemCount(P.RUNE_PORTAL)
    local n, used = #cities, 0
    -- The drawing for this many cities: glow circles, rune rim, slice lines and fills.
    if ring.current then ring.current.frame:Hide() end
    local d = ring.decor[n]
    if not d and n > 0 then
        local f = CreateFrame("Frame", nil, ring)
        f:SetAllPoints()
        f:SetFrameLevel(ring:GetFrameLevel() or 1)  -- under the buttons
        d = { frame = f, slices = {} }
        GlowCircle(f, INNER)
        GlowCircle(f, OUTER)
        RuneRim(f, n)
        local w = 2 * math.pi / n
        for i = 1, n do
            local mid = math.rad(StartAngle(n) - (i - 1) * 360 / n)
            if n > 1 then
                local edge = mid - w / 2
                Line(f, HUB * math.cos(edge), HUB * math.sin(edge), RIM * math.cos(edge), RIM * math.sin(edge),
                    0.78, 0.69, 1, 0.5, 1)
            end
            d.slices[i] = SliceFill(f, mid - w / 2, mid + w / 2)
        end
        ring.decor[n] = d
    end
    ring.current = d
    if d then d.frame:Show() end
    for i, c in ipairs(cities) do
        local angle = math.rad(StartAngle(n) - (i - 1) * 360 / n)
        local label = ring.labels[i]
        if not label then
            label = ring:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            Bold(label, 15)
            label:SetWidth(120)
            ring.labels[i] = label
        end
        label:ClearAllPoints()
        label:SetPoint("CENTER", ring, "CENTER", LABEL * math.cos(angle), LABEL * math.sin(angle))
        Say(label, c.city)
        label:Show()
        for _, kind in ipairs({ "teleport", "portal" }) do
            local id = c[kind]
            if id then
                used = used + 1
                local b = buttons[used] or MakeButton(used)
                local name, icon = Util.SpellNameIcon(id)
                local r = kind == "teleport" and INNER or OUTER
                b.slice = i
                b.tx, b.ty = r * math.cos(angle), r * math.sin(angle)
                b:ClearAllPoints()
                b:SetPoint("CENTER", ring, "CENTER", b.tx, b.ty)
                SetHover(b, false)
                b:SetAttribute("spell1", name)
                b.spellID, b.spellName = id, name
                b.icon:SetTexture(icon or 134400)
                local runes = kind == "teleport" and runesT or runesP
                b.runes = runes
                b.noRune = runes == 0 and (kind == "teleport" and "Rune of Teleportation" or "Rune of Portals") or nil
                b.icon:SetDesaturated(b.noRune ~= nil)
                b:Show()
            end
        end
    end
    -- Hearthstone in the middle
    local hasHearth = Util.ItemCount(P.HEARTHSTONE) > 0
    center:SetShown(hasHearth)
    local home = GetBindLocation and GetBindLocation() or ""
    if hasHearth then
        local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(P.HEARTHSTONE))
            or (GetItemIcon and GetItemIcon(P.HEARTHSTONE)) or 134414
        center.icon:SetTexture(icon)
        center.itemName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(P.HEARTHSTONE))
            or (GetItemInfo and GetItemInfo(P.HEARTHSTONE)) or "Hearthstone"
        local left = P.CooldownLeft(P.HEARTHSTONE)
        center.icon:SetDesaturated(left > 0)
        local text = home
        local zone = P.BindZone(home)
        if zone then text = text .. "\n|cffbbbbbb" .. zone .. "|r" end
        if left > 0 then text = text .. string.format("\n|cffff5555%d min|r", math.ceil(left / 60)) end
        Say(center.text, text)
    else
        Say(center.text, "")
    end
    Say(center.hover, "")
    center.glow:Hide()
    return used
end

function P:Toggle()
    if InCombatLockdown() then
        Util.Print("Teleports and portals open out of combat.")
        return
    end
    if not ring then Create() end
    if ring:IsShown() and ring.anim ~= "close" then Close() return end
    if Layout() == 0 then
        Util.Print("You don't know any teleports or portals yet.")
        return
    end
    for _, b in ipairs(buttons) do  -- start in the middle
        if b:IsShown() then b:ClearAllPoints() b:SetPoint("CENTER", ring, "CENTER", 0, 0) end
    end
    ring.anim, ring.t = "open", 0
    ring:SetAlpha(0.3)
    ring:Show()
end

-- Seconds left on an item's cooldown (0 when ready; the global cooldown doesn't count).
function P.CooldownLeft(itemID)
    local start, duration
    if C_Container and C_Container.GetItemCooldown then
        start, duration = C_Container.GetItemCooldown(itemID)
    elseif GetItemCooldown then
        start, duration = GetItemCooldown(itemID)
    end
    if not Util.Readable(start) or not Util.Readable(duration) or not start or not duration then return 0 end
    if start == 0 or duration <= 1.5 then return 0 end
    return math.max(0, start + duration - GetTime())
end

-- The game only tells addons the inn's name ("Powderfuse Port"), not its zone. MageKit learns the
-- zone when you set your Hearthstone, or whenever you stand in that place, and remembers it.
function P.BindZone(home)
    local zones = ns.db and ns.db.bindZones
    local zone = zones and home and zones[home]
    if zone and zone ~= "" and zone ~= home then return zone end
end

function P:Init()
    local f = CreateFrame("Frame")
    self.events = f
    for _, e in ipairs({ "HEARTHSTONE_BOUND", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED",
        "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event)
        local home = GetBindLocation and GetBindLocation()
        local zone = GetRealZoneText and GetRealZoneText()
        if not home or home == "" or not zone or zone == "" or not ns.db then return end
        local here = event == "HEARTHSTONE_BOUND"
            or (GetSubZoneText and GetSubZoneText() == home)
            or (GetMinimapZoneText and GetMinimapZoneText() == home)
            or zone == home
        if here then
            ns.db.bindZones = ns.db.bindZones or {}
            ns.db.bindZones[home] = zone
        end
    end)
end

function P:IsOpen() return ring and ring:IsShown() or false end

function P:Icon()
    local _, icon = Util.SpellNameIcon(P.CITIES[1].portal)
    return icon
end

-- Creates the "MK Portals" character macro. Returns true if made, false if full, nil if it exists.
function P:CreateMacro()
    local i = GetMacroIndexByName and GetMacroIndexByName(P.MACRO)
    if i and i > 0 then return nil end
    local _, icon = Util.SpellNameIcon(P.CITIES[1].portal)
    local ok, index = pcall(CreateMacro, P.MACRO, icon or 134400, "/magekit portals", true)
    return ok and index and true or false
end
