-- MageKit: food list. A window with every buff food MageKit knows, by group: icon,
-- name, what it gives and how many you carry. Opened with "Food list" on the food
-- step of the Quick Buff options page, or /magekit foods.
local _, ns = ...
local Glass, Util, X = ns.Glass, ns.Util, ns.XP

local List = {}
ns.FoodList = List

local WIDTH, HEIGHT, ROW_H, HEAD_H = 380, 480, 22, 28

-- The foods of a group, best first: { { id, stat, amount }, ... }.
function List.Foods(group)
    local out = {}
    for id, f in pairs(X.FOOD_IDS) do
        if X.FoodGroup(id) == group then out[#out + 1] = { id = id, stat = f.stat, amount = f.amount } end
    end
    table.sort(out, function(a, b)
        if a.stat ~= b.stat then return a.stat < b.stat end
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.id < b.id
    end)
    return out
end

function List:Create()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "MageKitFoodList", UIParent)
    f:SetFrameStrata("DIALOG")
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "MageKitFoodList")   -- Esc closes it

    local shadow = Glass.Halo(f)
    shadow:SetAllPoints(f)
    shadow:SetColor(unpack(Glass.colors.shadow))
    -- Nearly solid: it opens on top of the options page.
    Glass.Panel(f):SetColors({ .15, .13, .20, .98 }, { .07, .06, .10, .98 }, HEIGHT)

    local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -42)
    scroll:SetPoint("BOTTOMRIGHT", -34, 12)
    local c = CreateFrame("Frame", nil, scroll)
    local w = WIDTH - 48
    scroll:SetScrollChild(c)

    local rows, y = {}, 0
    for _, g in ipairs(X.FOOD_GROUPS) do
        local foods = List.Foods(g.key)
        local head = c:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        head:SetPoint("TOPLEFT", 2, -y - 9)
        head:SetText(("%s  |cff999999%d|r"):format(g.label, #foods))
        y = y + HEAD_H
        for _, food in ipairs(foods) do
            local r = CreateFrame("Frame", nil, c)
            r:SetSize(w, ROW_H)
            r:SetPoint("TOPLEFT", 0, -y)
            r:EnableMouse(true)
            r.id = food.id
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(18, 18)
            r.icon:SetPoint("LEFT", 2, 0)
            r.icon:SetTexCoord(.08, .92, .08, .92)
            r.count = r:CreateFontString(nil, "ARTWORK", "GameFontGreenSmall")
            r.count:SetPoint("RIGHT", -2, 0)
            r.count:SetWidth(34)
            r.count:SetJustifyH("RIGHT")
            r.note = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            r.note:SetPoint("RIGHT", -38, 0)
            r.note:SetText(X.FoodNote(food.id))
            r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
            r.name:SetPoint("RIGHT", r.note, "LEFT", -6, 0)
            r.name:SetJustifyH("LEFT")
            r.name:SetWordWrap(false)
            r:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) end
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
            rows[#rows + 1] = r
            y = y + ROW_H
        end
    end
    c:SetSize(w, y + 8)
    title:SetText(("Buff foods (%d)"):format(#rows))

    -- Names come from the game, which loads them on first use: until then "..." and
    -- another look every half second.
    local asked = {}
    local function Refresh()
        local waiting = false
        for _, r in ipairs(rows) do
            local name = X.ItemName(r.id)
            if not name then
                waiting = true
                if not asked[r.id] and C_Item and C_Item.RequestLoadItemDataByID then
                    asked[r.id] = true
                    C_Item.RequestLoadItemDataByID(r.id)
                end
            end
            r.name:SetText(name or "...")
            r.icon:SetTexture(ns.Supplies.ItemIcon(r.id) or 134400)
            local n = Util.ItemCount(r.id)
            r.count:SetText(n > 0 and ("x" .. n) or "")
        end
        local wait = 0
        f:SetScript("OnUpdate", waiting and function(_, elapsed)
            wait = wait + elapsed
            if wait >= 0.5 then Refresh() end
        end or nil)
    end
    -- What you carry changes while the window is open.
    pcall(f.RegisterEvent, f, "BAG_UPDATE_DELAYED")
    f:SetScript("OnEvent", function() if f:IsShown() then Refresh() end end)
    f:SetScript("OnShow", Refresh)

    self.frame, self.rows, self.refresh = f, rows, Refresh
    return f
end

function List:Toggle()
    local f = self:Create()
    if f:IsShown() then f:Hide() else f:Show() end
end
