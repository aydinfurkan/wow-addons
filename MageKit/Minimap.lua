-- MageKit: a round button with the MageKit logo on the edge of the minimap.
-- Left-click opens the options, right-click the welcome window. Drag it
-- around the minimap edge; the place is saved (db.minimap.angle).
local _, ns = ...

local MM = {}
ns.Minimap = MM

MM.DEFAULTS = { hide = false, angle = 200 }   -- degrees, 0 = right, counter-clockwise

local function db() return ns.db.minimap end

-- Puts the button on the minimap edge at `angle` degrees.
local function Place(b, angle)
    local r = math.rad(angle)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 5
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(r) * radius, math.sin(r) * radius)
end

-- The angle of the cursor around the minimap's centre.
local function CursorAngle()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    return math.deg(math.atan2(cy - my, cx - mx)) % 360
end

function MM:Create()
    if self.button or not Minimap then return end
    local b = CreateFrame("Button", "MageKitMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ns.Welcome.LOGO)
    if b.CreateMaskTexture and icon.AddMaskTexture then
        local mask = b:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
    end
    b.icon = icon
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.Welcome:Show() else ns.Options:Open() end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function() db().angle = CursorAngle() Place(self, db().angle) end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("MageKit")
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Right-click: welcome", 1, 1, 1)
        GameTooltip:AddLine("Drag: move around the minimap", .7, .7, .7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.button = b
    self:Apply()
end

function MM:Apply()
    local b = self.button
    if not b then return end
    Place(b, db().angle or MM.DEFAULTS.angle)
    b:SetShown(not db().hide)
end
