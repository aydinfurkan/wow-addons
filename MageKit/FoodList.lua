-- MageKit: food list. A window with every buff food MageKit knows. On top what Quick
-- Buff eats next; under it one tab per food group, best food first, with what each
-- gives, the level it needs and how many you carry. The search looks in all groups.
-- Opened with "Food list" on the food step of the Quick Buff options, or /magekit foods.
local _, ns = ...
local Glass, Util, X = ns.Glass, ns.Util, ns.XP

local List = { group = "spell", search = "", bagsOnly = false }
ns.FoodList = List

local WIDTH, HEIGHT, ROW_H = 440, 560, 28
local LIST_W = WIDTH - 50                       -- room for the scroll bar
local GIVES_X, GIVES_W = 206, 134              -- columns, x inside a row
local LEVEL_R, BAGS_R = -50, -6
local GREY, WHITE_, RED = { .71, .69, .77 }, { .95, .94, .97 }, { 1, .33, .33 }
-- Tab names (short) and widths.
List.TABS = {
    { key = "spell", label = "Spell damage", w = 100 }, { key = "int", label = "Intellect", w = 78 },
    { key = "spirit", label = "Spirit", w = 60 }, { key = "stam", label = "Stamina", w = 78 },
    { key = "other", label = "Other", w = 68 },
}

-- The foods of a group (nil = all), most useful for a mage first: { { id, stat, amount }, ... }.
function List.Foods(group)
    local out = {}
    for id, f in pairs(X.FOOD_IDS) do
        if not group or X.FoodGroup(id) == group then
            out[#out + 1] = { id = id, stat = f.stat, amount = f.amount, worth = X.FoodWorth(id) }
        end
    end
    table.sort(out, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        if a.stat ~= b.stat then return a.stat < b.stat end
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.id < b.id
    end)
    return out
end

-- The rows to show now: the open tab, or every group while you search.
function List:Shown()
    local out, find = {}, self.search:lower()
    for _, food in ipairs(List.Foods(find == "" and self.group or nil)) do
        local name = X.ItemName(food.id)
        local hit = find == "" or (name and name:lower():find(find, 1, true))
            or X.FoodNote(food.id):lower():find(find, 1, true)
        if hit and (not self.bagsOnly or Util.ItemCount(food.id) > 0) then out[#out + 1] = food end
    end
    return out
end

-- With nothing to eat: the best food your level can use, as something to look for.
function List.BestForLevel()
    local level = UnitLevel("player")
    if not Util.Readable(level) or not level then return end
    for _, food in ipairs(List.Foods()) do
        local req = X.ItemLevelNeeded(food.id)
        if food.worth > 0 and req and req <= level then return food.id end
    end
end

-- "Quick Buff eats this group in: Solo, Group"
function List.GroupLine(group)
    if group == "other" and X.Maxed() and not X.FoodWanted("other") then
        return ("|cffff5555Off at level %d:|r these only help while you level."):format(X.MaxLevel())
    end
    local on = {}
    for _, ctx in ipairs(ns.CONTEXTS) do
        if X.FoodWanted(group, ctx) then on[#on + 1] = ns.CONTEXT_LABELS[ctx] end
    end
    if #on == 0 then return "|cffff5555Quick Buff skips this group.|r Tick it in the Quick Buff options." end
    return "Quick Buff eats this group in: " .. table.concat(on, ", ")
end

local function Text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Icon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(.08, .92, .08, .92)
    Glass.RoundIcon(parent, t)
    return t
end

-- The game's tooltip on hover, and shift-click to link the item in chat.
local function ItemButton(b)
    b:SetScript("OnEnter", function(self)
        if self.hover then self.hover:Show() end
        if not self.id then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        if self.hover then self.hover:Hide() end
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self)
        if not self.id or not (HandleModifiedItemClick and GetItemInfo) then return end
        local _, link = GetItemInfo(self.id)
        if link then HandleModifiedItemClick(link) end
    end)
end

local function Row(parent, i)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(LIST_W, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.mark = r:CreateTexture(nil, "BACKGROUND")     -- green: the one Quick Buff eats next
    r.mark:SetAllPoints()
    r.mark:SetColorTexture(.24, .55, .32, .30)
    r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(1, 1, 1, .07)
    r.hover:Hide()
    r.icon = Icon(r, 22)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = Text(r, "GameFontHighlight")
    r.name:SetPoint("LEFT", 34, 0)
    r.name:SetWidth(GIVES_X - 40)
    r.note = Text(r, "GameFontHighlight")
    r.note:SetPoint("LEFT", GIVES_X, 0)
    r.note:SetWidth(GIVES_W)
    r.level = Text(r, "GameFontHighlight", "RIGHT")
    r.level:SetPoint("RIGHT", LEVEL_R, 0)
    r.count = Text(r, "GameFontGreen", "RIGHT")
    r.count:SetPoint("RIGHT", BAGS_R, 0)
    ItemButton(r)
    return r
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

    local title = Text(f, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Buff foods")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)

    -- What Quick Buff eats next.
    local card = CreateFrame("Button", nil, f)
    card:SetSize(WIDTH - 32, 52)
    card:SetPoint("TOPLEFT", 16, -44)
    card.bg = Glass.Panel(card)
    card.icon = Icon(card, 34)
    card.icon:SetPoint("LEFT", 10, 0)
    card.head = Text(card, "GameFontHighlightSmall")
    card.head:SetPoint("TOPLEFT", 54, -10)
    card.head:SetTextColor(unpack(GREY))
    card.name = Text(card, "GameFontHighlightLarge")
    card.name:SetPoint("TOPLEFT", 54, -25)
    card.name:SetWidth(210)
    card.note = Text(card, "GameFontHighlight", "RIGHT")
    card.note:SetPoint("TOPRIGHT", -12, -10)
    card.count = Text(card, "GameFontGreen", "RIGHT")
    card.count:SetPoint("TOPRIGHT", -12, -28)
    ItemButton(card)

    -- One tab per group.
    local tabs, x = {}, 16
    for _, def in ipairs(List.TABS) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(def.w, 24)
        b:SetPoint("TOPLEFT", x, -106)
        x = x + def.w + 6
        b.bg = Glass.Panel(b)
        b.text = Text(b, "GameFontHighlightSmall", "CENTER")
        b.text:SetPoint("CENTER")
        b.label = ("%s |cff8d879c%d|r"):format(def.label, #List.Foods(def.key))
        b:SetScript("OnClick", function()
            self.group = def.key
            self.search = ""
            f.search:SetText("")
            f.search:ClearFocus()
            f.scroll:SetVerticalScroll(0)
            self:Refresh()
        end)
        tabs[def.key] = b
    end

    local search = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    search:SetSize(220, 22)
    search:SetPoint("TOPLEFT", 22, -138)
    search:SetAutoFocus(false)
    search.hint = Text(search, "GameFontDisable")
    search.hint:SetPoint("LEFT", 2, 0)
    search.hint:SetText("Search all foods")
    search:SetScript("OnTextChanged", function(box)
        self.search = (box:GetText() or ""):trim()
        search.hint:SetShown((box:GetText() or "") == "")
        f.scroll:SetVerticalScroll(0)
        self:Refresh()
    end)
    search:SetScript("OnEscapePressed", function(box) box:SetText("") box:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    f.search = search

    local bags = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    bags:SetSize(24, 24)
    bags:SetPoint("TOPLEFT", 290, -137)
    bags.text2 = Text(bags, "GameFontHighlight")
    bags.text2:SetPoint("LEFT", bags, "RIGHT", 2, 0)
    bags.text2:SetText("In my bags")
    bags:SetHitRectInsets(0, -90, 0, 0)
    bags:SetScript("OnClick", function(b)
        self.bagsOnly = b:GetChecked() and true or false
        f.scroll:SetVerticalScroll(0)
        self:Refresh()
    end)

    -- Column names over the list.
    local function Column(text, justify, point, cx)
        local h = Text(f, "GameFontHighlightSmall", justify)
        h:SetTextColor(unpack(GREY))
        h:SetPoint(point, f, "TOPLEFT", 16 + cx, -170)
        h:SetText(text)
    end
    Column("Food", "LEFT", "TOPLEFT", 34)
    Column("Gives", "LEFT", "TOPLEFT", GIVES_X)
    Column("Level", "RIGHT", "TOPRIGHT", LIST_W + LEVEL_R)
    Column("Bags", "RIGHT", "TOPRIGHT", LIST_W + BAGS_R)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -186)
    scroll:SetPoint("BOTTOMRIGHT", -34, 38)
    local c = CreateFrame("Frame", nil, scroll)
    c:SetSize(LIST_W, 10)
    scroll:SetScrollChild(c)
    f.scroll = scroll

    local empty = Text(f, "GameFontDisable", "CENTER")
    empty:SetPoint("TOP", scroll, "TOP", 0, -40)
    local foot = Text(f, "GameFontHighlightSmall")
    foot:SetPoint("BOTTOMLEFT", 16, 15)
    foot:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    foot:SetTextColor(unpack(GREY))

    -- What you carry changes while the window is open.
    pcall(f.RegisterEvent, f, "BAG_UPDATE_DELAYED")
    pcall(f.RegisterEvent, f, "PLAYER_LEVEL_UP")
    f:SetScript("OnEvent", function() self:Refresh() end)
    f:SetScript("OnShow", function() self:Refresh() end)

    self.frame, self.rows, self.content = f, {}, c
    self.card, self.tabs, self.empty, self.foot, self.bags = card, tabs, empty, foot, bags
    return f
end

function List:PaintCard(eats)
    local card = self.card
    local id = eats or List.BestForLevel()
    card.id = id
    card.icon:SetTexture(id and ns.Supplies.ItemIcon(id) or 134400)
    card.icon:SetDesaturated(not eats)
    card.note:SetText(id and X.FoodNote(id) or "")
    if eats then
        card.bg:SetColors({ .16, .28, .20, .60 }, { .07, .13, .09, .60 }, 52)
        card.head:SetText("Quick Buff eats next")
        card.name:SetText(X.ItemName(id) or "...")
        card.count:SetText("x" .. Util.ItemCount(id))
    else
        card.bg:SetColors({ 1, 1, 1, .06 }, { 1, 1, 1, .03 }, 52)
        card.head:SetText(id and "Nothing to eat now. Best for your level:" or "Nothing to eat now")
        card.name:SetText(id and (X.ItemName(id) or "...") or "No buff food in your bags")
        card.count:SetText("")
    end
end

function List:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local level = UnitLevel("player")
    if not Util.Readable(level) then level = nil end
    local eats = X.BestFood(ns.Context())
    self:PaintCard(eats)

    local searching = self.search ~= ""
    for key, b in pairs(self.tabs) do
        local on = key == self.group and not searching
        b.bg:SetColors(on and { .40, .34, .58, .95 } or { 1, 1, 1, .07 }, on and { .30, .25, .45, .95 } or { 1, 1, 1, .05 }, 24)
        b.text:SetText(b.label)
        b.text:SetTextColor(unpack(on and { 1, .82, 0 } or GREY))
    end

    local foods = self:Shown()
    for i, food in ipairs(foods) do
        local r = self.rows[i] or Row(self.content, i)
        self.rows[i] = r
        local n, req = Util.ItemCount(food.id), X.ItemLevelNeeded(food.id)
        r.id = food.id
        r.icon:SetTexture(ns.Supplies.ItemIcon(food.id) or 134400)
        r.name:SetText(X.ItemName(food.id) or "...")
        r.name:SetTextColor(unpack(n > 0 and WHITE_ or GREY))
        r.note:SetText(X.FoodNote(food.id))
        r.note:SetTextColor(unpack(n > 0 and WHITE_ or GREY))
        r.level:SetText(req and tostring(req) or "")
        r.level:SetTextColor(unpack(req and level and req > level and RED or WHITE_))
        r.count:SetText(n > 0 and ("x" .. n) or "")
        r.mark:SetShown(food.id == eats)
        r:Show()
    end
    for i = #foods + 1, #self.rows do self.rows[i]:Hide() end
    self.content:SetHeight(math.max(10, #foods * ROW_H))

    self.empty:SetShown(#foods == 0)
    self.empty:SetText(self.bagsOnly and "None of these in your bags." or "No food with that name.")
    if searching then self.foot:SetText(("%d found in all groups"):format(#foods))
    else self.foot:SetText(List.GroupLine(self.group)) end
    self:LoadNames()
end

-- Names and levels come from the game, which loads them on first use: ask once for all
-- of them (the search needs every name), and look again every half second until they are in.
function List:LoadNames()
    local waiting = false
    for id in pairs(X.FOOD_IDS) do
        if not X.ItemName(id) or not X.ItemLevelNeeded(id) then
            waiting = true
            if not self.asked and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        end
    end
    self.asked = true
    local wait, tries = 0, self.tries or 0
    -- (a food the game never answers for doesn't keep it looking forever)
    self.frame:SetScript("OnUpdate", waiting and tries < 20 and function(_, elapsed)
        wait = wait + elapsed
        if wait >= 0.5 then
            self.tries = tries + 1
            self:Refresh()
        end
    end or nil)
end

function List:Toggle()
    local f = self:Create()
    if f:IsShown() then f:Hide() return end
    self.tries, self.asked = 0, false
    f:Show()
    self:Refresh()
end
