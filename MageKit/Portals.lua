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
local LABEL = OUTER + 46             -- city names, outside the portals
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- A thin circle outline with no fill, drawn as short line segments.
local function Circle(parent, radius)
    local steps = 72
    for i = 1, steps do
        local a1, a2 = 2 * math.pi * (i - 1) / steps, 2 * math.pi * i / steps
        if parent.CreateLine then
            local line = parent:CreateLine(nil, "BACKGROUND")
            line:SetColorTexture(0.6, 0.5, 1, 0.8)
            line:SetThickness(2)
            line:SetStartPoint("CENTER", parent, radius * math.cos(a1), radius * math.sin(a1))
            line:SetEndPoint("CENTER", parent, radius * math.cos(a2), radius * math.sin(a2))
        else
            local dot = parent:CreateTexture(nil, "BACKGROUND")
            dot:SetSize(2, 2)
            dot:SetColorTexture(0.6, 0.5, 1, 0.8)
            dot:SetPoint("CENTER", parent, "CENTER", radius * math.cos(a1), radius * math.sin(a1))
        end
    end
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

local function SetHover(b, on)
    local size = on and SIZE * HOVER or SIZE
    b:SetSize(size, size)
    b.rim:SetSize(size + 6, size + 6)
    b.glow:SetShown(on)
    if on then
        local text = "|cffffd100" .. (b.spellName or "") .. "|r"
        if b.noRune then text = text .. "\n|cffff5555No " .. b.noRune .. "|r"
        elseif b.runes then text = text .. "\n|cffbbbbbb" .. b.runes .. " runes|r" end
        center.hover:SetText(text)
    else
        center.hover:SetText("")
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
    ring:EnableMouse(false)
    ring:SetPoint("CENTER")
    ring:Hide()
    Circle(ring, INNER)   -- teleports sit on this line
    Circle(ring, OUTER)   -- portals on this one
    ring.labels = {}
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
    center.hover = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    center.hover:SetPoint("BOTTOM", center, "TOP", 0, 8)
    center.hover:SetWidth(130)
    center.hover:SetJustifyH("CENTER")
    center:SetScript("PostClick", function() Close() end)
    center:SetScript("OnEnter", function(self)
        self.glow:Show()
        center.hover:SetText("|cffffd100" .. (self.itemName or "Hearthstone") .. "|r")
    end)
    center:SetScript("OnLeave", function(self) self.glow:Hide() center.hover:SetText("") end)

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
    for i, c in ipairs(cities) do
        local angle = math.rad(90 - (i - 1) * 360 / n)
        local label = ring.labels[i]
        if not label then
            label = ring:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetWidth(76)
            ring.labels[i] = label
        end
        label:ClearAllPoints()
        label:SetPoint("CENTER", ring, "CENTER", LABEL * math.cos(angle), LABEL * math.sin(angle))
        label:SetText(c.city)
        label:Show()
        for _, kind in ipairs({ "teleport", "portal" }) do
            local id = c[kind]
            if id then
                used = used + 1
                local b = buttons[used] or MakeButton(used)
                local name, icon = Util.SpellNameIcon(id)
                local r = kind == "teleport" and INNER or OUTER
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
        local left = ns.Consumables.CooldownLeft(P.HEARTHSTONE)
        center.icon:SetDesaturated(left > 0)
        center.text:SetText(left > 0 and string.format("%s\n|cffff5555%d min|r", home, math.ceil(left / 60)) or home)
    else
        center.text:SetText("")
    end
    center.hover:SetText("")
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
