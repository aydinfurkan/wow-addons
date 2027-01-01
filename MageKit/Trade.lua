-- MageKit Trade: one button on the trade window that gives a stack of water.
-- Each click does the next step: conjure water, put it in the trade, accept.
-- Out of combat only: the button casts a spell, and the game locks those in combat.
local _, ns = ...
local Util = ns.Util

local Trade = {}
ns.Trade = Trade

Trade.DEFAULTS = { enabled = true }
Trade.AMOUNT = 20        -- one stack
-- What it is, for the What's new scroll and the Trade tab. The picture (428x179) sits at
-- the top left of its texture: { texture, width, height, right, bottom }.
Trade.ABOUT = {
    name = "Water button on the trade window",
    text = "Each click does the next step: conjure a stack of water, put it in, accept.",
    picture = { "Interface\\AddOns\\MageKit\\Media\\NewsTrade", 428, 179, 428 / 512, 179 / 256 },
}
local SLOTS = 6          -- the 7th trade slot is "will not be traded"

local WATER
for _, def in ipairs(ns.Supplies.CONJURE) do if def.key == "water" then WATER = def end end
-- The level it takes to drink each water, lowest rank first (WATER.items is biggest first).
local DRINK_LEVEL = { 1, 5, 15, 25, 35, 45, 55 }
local function RankItem(rank) return WATER.items[#WATER.items - rank + 1] end

local button, accepted

local function On() return ns.db and ns.db.trade and ns.db.trade.enabled end

-- The other person's level, or nil when the game doesn't say. In a trade they are "npc".
local function PartnerLevel()
    local level = UnitLevel("npc")
    if Util.Readable(level) and level and level > 0 then return level end
end

-- Which waters they can drink: item id -> rank. Everything when the level is unknown.
local function Drinkable()
    local level, out = PartnerLevel(), {}
    for rank, need in ipairs(DRINK_LEVEL) do
        if not level or need <= level then out[RankItem(rank)] = rank end
    end
    return out
end

-- The best water you can make that they can drink: what the button casts.
local function ConjureSpell(drinkable)
    local best, highest
    for rank, id in ipairs(WATER.spells) do
        if Util.KnowsAny({ id }) then
            highest = rank
            if drinkable[RankItem(rank)] then best = rank end
        end
    end
    if not best then return end
    local id = WATER.spells[best]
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

-- Water in your bags they can drink: stacks free to give (best rank first, then the
-- fullest), how much that is, and how much is locked (already in the trade or on its way).
local function BagWater(drinkable)
    local stacks, free, locked = {}, 0, 0
    local slots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, slots(bag) or 0 do
            local id, count, isLocked = Slot(bag, slot)
            local rank = Util.Readable(id) and id and drinkable[id]
            if rank then
                count = count or 1
                if isLocked then
                    locked = locked + count
                else
                    free = free + count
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
    return stacks, free, locked
end

-- Your side of the trade: how much water they can drink, and the empty slots.
local function InTrade(drinkable)
    local n, empty = 0, {}
    for i = 1, SLOTS do
        local link = GetTradePlayerItemLink(i)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local _, _, count = GetTradePlayerItemInfo(i)
            if id and drinkable[id] then n = n + (count or 1) end
        else
            empty[#empty + 1] = i
        end
    end
    return n, empty
end

-- The next step: { kind = "conjure" | "put" | "accept" | "wait", text, ... }, or nil
-- when there is no water to give and none to make.
function Trade.Next()
    local drinkable = Drinkable()
    local given, empty = InTrade(drinkable)
    if accepted then return { kind = "wait", text = "Accepted" } end
    if given >= Trade.AMOUNT or (given > 0 and #empty == 0) then
        return { kind = "accept", text = "Accept" }
    end
    local stacks, free, locked = BagWater(drinkable)
    -- Put in a moment ago, but the trade window doesn't show it yet.
    if locked > given then return { kind = "wait", text = "Put water" } end
    local spell = ConjureSpell(drinkable)
    if #empty > 0 and free > 0 and (given + free >= Trade.AMOUNT or not spell) then
        return { kind = "put", text = "Put water", stacks = stacks, empty = empty, given = given }
    end
    if #empty > 0 and spell then
        return { kind = "conjure", spell = spell,
                 text = ("Conjure %d/%d"):format(given + free, Trade.AMOUNT) }
    end
    if given > 0 then return { kind = "accept", text = "Accept" } end
end

-- Whole stacks into the empty slots until the trade holds enough.
local function Put(a)
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    local given = a.given
    ClearCursor()
    for i, s in ipairs(a.stacks) do
        if given >= Trade.AMOUNT or not a.empty[i] then break end
        pickup(s.bag, s.slot)
        ClickTradeButton(a.empty[i])
        given = given + s.count
    end
    ClearCursor()
end

-- The button casts and presses the game's own Trade button through its secure
-- attributes: an addon can't do either by itself.
local function Arm(a)
    local kind = a and a.kind
    button:SetAttribute("type", kind == "conjure" and "spell" or kind == "accept" and "click" or nil)
    button:SetAttribute("spell", kind == "conjure" and a.spell or nil)
    button:SetAttribute("clickbutton", kind == "accept" and TradeFrameTradeButton or nil)
end

local TIPS = {
    conjure = "Click: conjure water for them.",
    put = "Click: put a stack of water in the trade.",
    accept = "Click: accept the trade.",
}

local function ShowTooltip(self)
    local tip = self.action and TIPS[self.action.kind]
    if not tip then GameTooltip:Hide() return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine("MageKit")
    GameTooltip:AddLine(tip, 1, 1, 1)
    GameTooltip:Show()
end

local function Create()
    local b = CreateFrame("Button", "MageKitTradeButton", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    b:Hide()
    b:SetSize(84, 20)
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    -- The step may have changed since the button was drawn: then this click does
    -- nothing, so it never accepts while it says something else.
    b:SetScript("PreClick", function(self)
        self.run = nil
        if InCombatLockdown() then return end
        local was, now = self.action, Trade.Next()
        if was and now and was.kind == now.kind then
            self.run = now
            Arm(now)
        else
            Arm(nil)
        end
    end)
    b:SetScript("PostClick", function(self)
        local a = self.run
        self.run = nil
        if a and a.kind == "put" then Put(a) end
        Trade:Refresh()
    end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Taken off the trade window too: while a secure button hangs on it, the game
-- locks the whole window in combat.
function Trade:Hide()
    if not button or InCombatLockdown() then return end
    button:Hide()
    button:ClearAllPoints()
    button.action = nil
end

function Trade:Refresh()
    if InCombatLockdown() then return end
    local action = self.open and On() and TradeFrame and TradeFrameTradeButton and Trade.Next()
    if not action then self:Hide() return end
    button = button or Create()
    Trade.button = button
    button.action = action
    Arm(action)
    button:SetText(action.text)
    button:SetEnabled(action.kind ~= "wait")
    if not button:IsShown() then
        -- Left of the game's own Trade button.
        button:ClearAllPoints()
        button:SetPoint("RIGHT", TradeFrameTradeButton, "LEFT", -4, 0)
        button:SetFrameStrata("HIGH")
        button:Show()
    end
    if GameTooltip:IsOwned(button) then ShowTooltip(button) end
end

local events = CreateFrame("Frame")
Trade.events = events

function Trade:Create()
    if self.created then return end
    self.created = true
    for _, e in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE",
        "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_REGEN_DISABLED" then
            Trade:Hide()   -- the last moment a secure button may be hidden
            return
        elseif event == "TRADE_SHOW" then
            Trade.open, accepted = true, false
        elseif event == "TRADE_CLOSED" then
            Trade.open, accepted = false, false
        elseif event == "TRADE_ACCEPT_UPDATE" then
            accepted = arg1 == 1   -- back to 0 when either side changes something
        end
        if Trade.open or button and button:IsShown() then Trade:Refresh() end
    end)
end

-- Settings changed (or the feature turned off).
function Trade:Apply() self:Refresh() end
