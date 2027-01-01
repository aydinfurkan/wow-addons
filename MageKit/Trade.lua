-- MageKit Trade: give water and food on the trade window. "- (water) 0/40 +" and the same
-- for food: - and + set how much, and the amount is the button. Each click on it does the
-- next step: conjure, put it in the trade, accept.
-- Out of combat only: the buttons cast spells, and the game locks those in combat.
local _, ns = ...
local Util = ns.Util

local Trade = {}
ns.Trade = Trade

-- What - and + were last set to, in stacks.
Trade.DEFAULTS = { enabled = true, stacks = 1, foodStacks = 0 }
-- What it is, for the What's new scroll and the Trade tab. The picture (428x179) sits at
-- the top left of its texture: { texture, width, height, right, bottom }.
Trade.ABOUT = {
    name = "Water and food on the trade window",
    text = "Pick how much with - and +. Then click the amount. Each click does the next step: conjure, put in, accept.",
    picture = { "Interface\\AddOns\\MageKit\\Media\\NewsTrade", 428, 179, 428 / 512, 179 / 256 },
}
local STACK = 20
local SLOTS = 6          -- the 7th trade slot is "will not be traded"

-- The level it takes to eat or drink each rank, lowest first (the same for both).
local LEVEL = { 1, 5, 15, 25, 35, 45, 55 }
-- What you can give, left to right. saved: its key in db.trade.
local GOODS = {
    { key = "water", label = "Water", saved = "stacks" },
    { key = "food", label = "Food", saved = "foodStacks" },
}
for _, g in ipairs(GOODS) do
    for _, def in ipairs(ns.Supplies.CONJURE) do if def.key == g.key then g.def = def end end
end
-- (def.items is biggest first)
local function RankItem(g, rank) return g.def.items[#g.def.items - rank + 1] end

local buttons = {}       -- by key
Trade.buttons = buttons
local accepted

local function Stacks(g) return math.max(0, math.min(SLOTS, ns.db.trade[g.saved] or 0)) end
local function AllStacks() local n = 0 for _, g in ipairs(GOODS) do n = n + Stacks(g) end return n end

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

-- Water (or food) in your bags they can use: stacks free to give (best rank first, then the
-- fullest), how much that is, and how much is locked (already in the trade or on its way).
local function InBags(usable)
    local stacks, free, locked = {}, 0, 0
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

-- Your side of the trade: how much of it they can use, and the empty slots.
local function InTrade(usable)
    local n, empty = 0, {}
    for i = 1, SLOTS do
        local link = GetTradePlayerItemLink(i)
        if link then
            local id = tonumber(link:match("item:(%d+)"))
            local _, _, count = GetTradePlayerItemInfo(i)
            if id and usable[id] then n = n + (count or 1) end
        else
            empty[#empty + 1] = i
        end
    end
    return n, empty
end

-- The next step for each: key -> { kind, text, have, want }. have: how much is there for
-- them, in the trade and in your bags. kind:
--   "conjure", "put", "accept"   what a click does
--   "wait"                       nothing to do now (on its way, in the trade, accepted)
--   "off"                        you don't want to give any, or can't make it
function Trade.Next()
    local out, given, todo = {}, 0, false
    for _, g in ipairs(GOODS) do
        local usable, want = Usable(g), Stacks(g) * STACK
        local inside, empty = InTrade(usable)
        local stacks, free, locked = InBags(usable)
        local spell = ConjureSpell(g, usable)
        local a = { want = want, have = math.max(inside, locked) + free }
        out[g.key] = a
        given = given + inside
        if want == 0 or (inside == 0 and free == 0 and locked == 0 and not spell) then
            a.kind = "off"
            a.cant = want > 0
        elseif inside >= want or #empty == 0 then
            a.kind, a.done = "wait", true
        elseif locked > inside then
            a.kind = "wait"      -- put in a moment ago, the trade window doesn't show it yet
        elseif free > 0 and (a.have >= want or not spell) then
            a.kind, a.stacks, a.empty, a.inside = "put", stacks, empty, inside
        elseif spell then
            a.kind, a.spell = "conjure", spell
        else
            a.kind, a.done = "wait", true      -- all there is
        end
        if a.kind ~= "off" and not a.done then todo = true end
    end
    for _, a in pairs(out) do
        -- Everything is in: a click on either one accepts.
        if accepted then
            if a.kind ~= "off" then a.kind, a.text = "wait", "Waiting" end
        elseif a.done and not todo and given > 0 then
            a.kind = "accept"
        end
        a.text = a.text or a.kind == "put" and "Put in" or a.kind == "accept" and "Accept"
            or a.want == 0 and "0" or math.min(a.have, a.want) .. "/" .. a.want
    end
    return out
end

-- Whole stacks into the empty slots until the trade holds enough.
local function Put(a)
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    local inside = a.inside
    ClearCursor()
    for i, s in ipairs(a.stacks) do
        if inside >= a.want or not a.empty[i] then break end
        pickup(s.bag, s.slot)
        ClickTradeButton(a.empty[i])
        inside = inside + s.count
    end
    ClearCursor()
end

-- A button casts and presses the game's own Trade button through its secure
-- attributes: an addon can't do either by itself.
local function Arm(b, a)
    local kind = a and a.kind
    b:SetAttribute("type", kind == "conjure" and "spell" or kind == "accept" and "click" or nil)
    b:SetAttribute("spell", kind == "conjure" and a.spell or nil)
    b:SetAttribute("clickbutton", kind == "accept" and TradeFrameTradeButton or nil)
end

local TIPS = {
    conjure = "Click: conjure it for them.",
    put = "Click: put it in the trade.",
    accept = "Click: accept the trade.",
}

local function ShowTooltip(b)
    local a = b.action
    if not a then GameTooltip:Hide() return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(b.goods.label)
    if a.cant then
        GameTooltip:AddLine("You can't conjure any they can use.", 1, .33, .33)
    elseif a.want == 0 then
        GameTooltip:AddLine("Press + to give some.", 1, 1, 1)
    else
        GameTooltip:AddLine(math.min(a.have, a.want) .. " of " .. a.want .. " ready.", 1, 1, 1)
        if TIPS[a.kind] then GameTooltip:AddLine(TIPS[a.kind], 1, 1, 1) end
    end
    GameTooltip:Show()
end

local STEP_W, AMOUNT_W, HEIGHT, ICON = 13, 50, 20, 13

local function Stepper(b, sign, by, tip)
    local s = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    s:SetSize(STEP_W, HEIGHT)
    s:SetNormalFontObject("GameFontNormal")
    s:SetHighlightFontObject("GameFontHighlight")
    s:SetDisabledFontObject("GameFontDisable")
    s:SetText(sign)
    s:SetScript("OnClick", function()
        local n = Stacks(b.goods) + by
        if n < 0 or by > 0 and AllStacks() >= SLOTS then return end
        ns.db.trade[b.goods.saved] = n
        Trade:Refresh()
    end)
    s:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(b.goods.label)
        GameTooltip:AddLine(tip, 1, 1, 1)
        GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return s
end

local function Create(g)
    local b = CreateFrame("Button", "MageKitTrade" .. g.label, UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    b:Hide()
    b.goods = g
    b:SetSize(AMOUNT_W, HEIGHT)
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetMotionScriptsWhileDisabled(true)   -- the tooltip also when a click does nothing
    -- The step may have changed since the button was drawn: then this click does
    -- nothing, so it never accepts while it says something else.
    b:SetScript("PreClick", function(self)
        self.run = nil
        if InCombatLockdown() then return end
        local was, now = self.action, Trade.Next()[g.key]
        if was and was.kind == now.kind then
            self.run = now
            Arm(self, now)
        else
            Arm(self, nil)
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
    b.minus = Stepper(b, "-", -1, "One stack less")
    b.minus:SetPoint("RIGHT", b, "LEFT")
    b.plus = Stepper(b, "+", 1, "One more stack (20)")
    b.plus:SetPoint("LEFT", b, "RIGHT")
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("LEFT", 3, 0)
    b.icon:SetTexture(ns.Supplies.ItemIcon(g.def.items[1]) or 134400)
    b.icon:SetTexCoord(.07, .93, .07, .93)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    return b
end

local function Draw(b, a)
    b.action = a
    Arm(b, a)
    b.label:SetText(a.text)
    -- "100/120", "Accept" and "Waiting" need the icon's place too.
    local wide = a.want >= 100 or a.text == "Accept" or a.text == "Waiting"
    b.icon:SetShown(not wide)
    b.label:ClearAllPoints()
    b.label:SetPoint("CENTER", wide and 0 or ICON / 2, 0)
    local clicks = TIPS[a.kind] ~= nil
    b:SetEnabled(clicks)
    b.icon:SetDesaturated(a.kind == "off")
    if clicks then b.label:SetTextColor(1, .82, 0)
    elseif a.done then b.label:SetTextColor(.4, 1, .4)     -- in the trade
    else b.label:SetTextColor(.6, .6, .6) end
    b.minus:SetEnabled(not accepted and Stacks(b.goods) > 0)
    b.plus:SetEnabled(not accepted and AllStacks() < SLOTS)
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

-- Is there anything you could give them, now or after a conjure?
local function Useful(steps)
    for _, g in ipairs(GOODS) do
        if steps[g.key].have > 0 or ConjureSpell(g, Usable(g)) then return true end
    end
end

function Trade:Refresh()
    if InCombatLockdown() then return end
    local steps = self.open and On() and TradeFrame and TradeFrameTradeButton and Trade.Next()
    if not steps or not Useful(steps) then self:Hide() return end
    -- From the game's own Trade button to the left: food, then water.
    local right = -4 - STEP_W
    for i = #GOODS, 1, -1 do
        local g = GOODS[i]
        local b = buttons[g.key] or Create(g)
        buttons[g.key] = b
        Draw(b, steps[g.key])
        if not b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("RIGHT", TradeFrameTradeButton, "LEFT", right, 0)
            b:SetFrameStrata("HIGH")
            b:Show()
        end
        if GameTooltip:IsOwned(b) then ShowTooltip(b) end
        right = right - AMOUNT_W - 2 * STEP_W - 4
    end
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
            Trade:Hide()   -- the last moment secure buttons may be hidden
            return
        elseif event == "TRADE_SHOW" then
            Trade.open, accepted = true, false
        elseif event == "TRADE_CLOSED" then
            Trade.open, accepted = false, false
        elseif event == "TRADE_ACCEPT_UPDATE" then
            accepted = arg1 == 1   -- back to 0 when either side changes something
        end
        Trade:Refresh()
    end)
end

-- Settings changed (or the feature turned off).
function Trade:Apply() self:Refresh() end
