-- MageKit Trade: two buttons left of the trade window's own Trade button, Water and Food.
-- Each click puts one stack in the trade. Without a full stack in your bags, it conjures.
-- Out of combat only: the buttons cast spells, and the game locks that in combat.
local _, ns = ...
local Util = ns.Util

local Trade = {}
ns.Trade = Trade

Trade.DEFAULTS = { enabled = true }
-- What it is, for the What's new scroll and the Trade tab. The picture (428x179) sits at
-- the top left of its texture: { texture, width, height, right, bottom }.
Trade.ABOUT = {
    name = "Water and food on the trade window",
    text = "Each click on Water or Food puts one stack in the trade. If you have no full stack, the click conjures.",
    picture = { "Interface\\AddOns\\MageKit\\Media\\NewsTrade", 428, 179, 428 / 512, 179 / 256 },
}
local STACK = 20
local SLOTS = 6          -- the 7th trade slot is "will not be traded"

-- The level it takes to eat or drink each rank, lowest first (the same for both).
local LEVEL = { 1, 5, 15, 25, 35, 45, 55 }
-- What you can give, left to right.
local GOODS = {
    { key = "water", label = "Water" },
    { key = "food", label = "Food" },
}
for _, g in ipairs(GOODS) do
    for _, def in ipairs(ns.Supplies.CONJURE) do if def.key == g.key then g.def = def end end
end
-- (def.items is biggest first)
local function RankItem(g, rank) return g.def.items[#g.def.items - rank + 1] end

local buttons = {}       -- by key
Trade.buttons = buttons

local function On() return ns.db and ns.db.trade and ns.db.trade.enabled end

-- The other person's level, or nil when the game doesn't say. In a trade they are "npc".
local function PartnerLevel()
    local level = UnitLevel("npc")
    if Util.Readable(level) and level and level > 0 then return level end
end

-- What they can use: item id -> rank. Everything when the level is unknown.
local function Usable(g)
    local level, out = PartnerLevel(), {}
    for rank, need in ipairs(LEVEL) do
        if not level or need <= level then out[RankItem(g, rank)] = rank end
    end
    return out
end

-- The best rank you can make that they can use: what the button casts.
local function ConjureSpell(g, usable)
    local best, highest
    for rank, id in ipairs(g.def.spells) do
        if Util.KnowsAny({ id }) then
            highest = rank
            if usable[RankItem(g, rank)] then best = rank end
        end
    end
    if not best then return end
    local id = g.def.spells[best]
    -- Your best rank by name, a lower one by spell id ("Name(Rank N)" doesn't cast).
    return best == highest and Util.SpellNameIcon(id) or id
end

local function Slot(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if i then return i.itemID, i.stackCount, i.isLocked end
    elseif GetContainerItemInfo then
        local _, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count, locked
    end
end

-- Water (or food) in your bags they can use: the stacks free to give (best rank first, then
-- the fullest), and how much is locked (already in the trade or on its way).
local function InBags(usable)
    local stacks, locked = {}, 0
    local slots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, slots(bag) or 0 do
            local id, count, isLocked = Slot(bag, slot)
            local rank = Util.Readable(id) and id and usable[id]
            if rank then
                count = count or 1
                if isLocked then
                    locked = locked + count
                else
                    stacks[#stacks + 1] = { bag = bag, slot = slot, count = count, rank = rank }
                end
            end
        end
    end
    table.sort(stacks, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.count ~= b.count then return a.count > b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return stacks, locked
end

-- Your side of the trade: how much of it they can use, and the first empty slot.
local function InTrade(usable)
    local n, empty = 0
    for i = 1, SLOTS + 1 do
        local link = GetTradePlayerItemLink(i)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local _, _, count = GetTradePlayerItemInfo(i)
            if id and usable[id] then n = n + (count or 1) end
        elseif i <= SLOTS then
            empty = empty or i
        end
    end
    return n, empty
end

-- What a click does now, by key: { kind, stack, slot, spell }. kind:
--   "put"       one stack into the trade
--   "conjure"   no full stack in your bags
--   "wait"      the last one is still on its way, so its slot only looks empty
--   "full"      no empty slot
--   "off"       none, and you can't make any they can use
function Trade.Next()
    local out, moving = {}, false
    for _, g in ipairs(GOODS) do
        local usable = Usable(g)
        local inside, empty = InTrade(usable)
        local stacks, locked = InBags(usable)
        local a = { slot = empty, spell = ConjureSpell(g, usable) }
        out[g.key] = a
        for _, s in ipairs(stacks) do
            if s.count >= STACK then a.stack = s break end
        end
        if not a.spell then a.stack = a.stack or stacks[1] end      -- all there is
        moving = moving or locked > inside
        a.kind = not empty and "full" or a.stack and "put" or a.spell and "conjure" or "off"
    end
    for _, a in pairs(out) do
        if moving and a.kind == "put" then a.kind = "wait" end
    end
    return out
end

local function Put(a)
    ClearCursor()
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    pickup(a.stack.bag, a.stack.slot)
    ClickTradeButton(a.slot)
    ClearCursor()
end

-- A button casts through its secure attributes: an addon can't do it by itself.
local function Arm(b, a)
    local cast = a and a.kind == "conjure"
    b:SetAttribute("type", cast and "spell" or nil)
    b:SetAttribute("spell", cast and a.spell or nil)
end

local TIPS = {
    put = "Click: put one stack in the trade.",
    conjure = "No full stack in your bags. Click: conjure.",
    full = "The trade is full.",
    off = "You can't conjure any they can use.",
}

local function ShowTooltip(b)
    local tip = b.action and TIPS[b.action.kind]
    if not tip then GameTooltip:Hide() return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(b.goods.label)
    GameTooltip:AddLine(tip, 1, 1, 1)
    GameTooltip:Show()
end

local WIDTH, HEIGHT, ICON, GAP = 78, 22, 15, 4

local function Create(g)
    local b = CreateFrame("Button", "MageKitTrade" .. g.label, UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    b:Hide()
    b.goods = g
    b:SetSize(WIDTH, HEIGHT)
    b:SetFrameStrata("HIGH")
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetMotionScriptsWhileDisabled(true)   -- the tooltip also when a click does nothing
    b:SetScript("PreClick", function(self)
        self.run = nil
        if InCombatLockdown() then return end
        self.run = Trade.Next()[g.key]
        Arm(self, self.run)
    end)
    b:SetScript("PostClick", function(self)
        local a = self.run
        self.run = nil
        if a and a.kind == "put" then Put(a) end
        Trade:Refresh()
    end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.label:SetPoint("CENTER", (ICON + 4) / 2, 0)
    b.label:SetText(g.label)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("RIGHT", b.label, "LEFT", -4, 0)
    b.icon:SetTexture(ns.Supplies.ItemIcon(g.def.items[1]) or 134400)
    b.icon:SetTexCoord(.07, .93, .07, .93)
    return b
end

local function Draw(b, a)
    b.action = a
    Arm(b, a)
    local grey = a.kind == "off" or a.kind == "full"
    b:SetEnabled(not grey)
    b.icon:SetDesaturated(grey)
    if grey then b.label:SetTextColor(.5, .5, .5) else b.label:SetTextColor(1, .82, 0) end
end

-- Taken off the trade window too: while a secure button hangs on it, the game
-- locks the whole window in combat.
function Trade:Hide()
    if InCombatLockdown() then return end
    for _, b in pairs(buttons) do
        b:Hide()
        b:ClearAllPoints()
        b.action = nil
    end
end

function Trade:Refresh()
    if InCombatLockdown() then return end
    local steps = self.open and On() and TradeFrame and TradeFrameTradeButton and Trade.Next()
    -- Nothing you could give them, now or after a conjure: no buttons.
    local any
    for _, a in pairs(steps or {}) do any = any or a.stack or a.spell end
    if not any then self:Hide() return end
    for i, g in ipairs(GOODS) do
        local b = buttons[g.key] or Create(g)
        buttons[g.key] = b
        Draw(b, steps[g.key])
        if not b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", TradeFrameTradeButton, "LEFT", -GAP - (#GOODS - i) * (WIDTH + GAP), 0)
            b:Show()
        end
        if GameTooltip:IsOwned(b) then ShowTooltip(b) end
    end
end

local events = CreateFrame("Frame")
Trade.events = events

function Trade:Create()
    if self.created then return end
    self.created = true
    for _, e in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED",
        "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            Trade:Hide()   -- the last moment secure buttons may be hidden
            return
        elseif event == "TRADE_SHOW" then
            Trade.open = true
        elseif event == "TRADE_CLOSED" then
            Trade.open = false
        end
        Trade:Refresh()
    end)
end

-- Settings changed (or the feature turned off).
function Trade:Apply() self:Refresh() end
