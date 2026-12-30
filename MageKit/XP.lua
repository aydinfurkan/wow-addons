-- MageKit XP bonus: while you level, Quick Buff reminds you of the XP buffs WoW Forever
-- hands out, once your buffs and supplies are done, and one click uses the item:
--   food  Well Fed from cooked food: +5% XP from kills for 15 minutes. Eats your best
--         food: one on the list below, or one whose tooltip says it makes you well fed
--         (conjured food doesn't).
--   bag   Cozy Sleeping Bag: a small XP buff for a couple of hours, once its cooldown is up.
--   tent  Camp Tent (Leatherworking, off by default): tops your rested XP up to 5% of a level. Only at a
--         campfire, when your rested XP is below that and Boosted Rest isn't on you.
-- Which ones are on is a table like the buffs one: db.xpWhen[key][context].
local _, ns = ...
local Util = ns.Util

local X = {}
ns.XP = X

X.ROWS = {
    { key = "food", label = "Well Fed (cooked food)", icon = 133943,
      desc = "Eats cooked food: +5% kill XP for 15 min." },
    { key = "bag", label = "Cozy Sleeping Bag", icon = 133662,
      desc = "Uses it when its XP buff is missing." },
    { key = "tent", label = "Camp Tent", icon = 134250,
      desc = "At a campfire, when rested XP is under 5% of a level." },
}
X.DEFAULT_WHEN = {
    food = { solo = true, group = true, dungeon = true },
    bag = { solo = true, group = true },
    tent = {},   -- off by default: tick it on the Quick Buff options page
}

-- Ids and names. Names are a fallback for ids that differ on Forever (English client).
X.WELL_FED_XP = 1243969              -- Well Fed XP Boost
X.WELL_FED_NAMES = { ["Well Fed"] = true, ["Well Fed XP Boost"] = true }
X.EATING_NAMES = { ["Food"] = true, ["Food & Drink"] = true, ["Refreshment"] = true }
-- Spells whose names are "Well Fed" and "Food" in the game's own language.
X.WELL_FED_SPELL, X.FOOD_SPELL = 1249520, 1129
X.BAG_ITEM, X.BAG_NAME = 211527, "Cozy Sleeping Bag"
X.BAG_BUFF_NAMES = { ["Cozy Sleeping Bag"] = true, ["Well-Rested"] = true, ["Well Rested"] = true,
                     ["Sleeping Bag"] = true }
X.TENT_ITEM, X.TENT_NAME = 279978, "Camp Tent"
X.BOOSTED_REST, X.BOOSTED_REST_NAME = 1229451, "Boosted Rest"
X.COZY_FIRE, X.COZY_FIRE_NAME = 7353, "Cozy Fire"   -- the aura you get standing at a campfire
X.TENT_SHARE = 0.05                                 -- the tent tops rested XP up to 5% of a level

-- Cooked food known to give Well Fed on Forever, by item id: no tooltip needed, so it works
-- in every language. Anything not listed is still found by its tooltip (X.IsWellFedFood).
X.FOOD_IDS = {}
for _, id in ipairs({
    -- Strength
    2681, 2888, 6890, 724, 3220, 2687, 3726, 2685, 5480, 250074, 274976, 250065, 20452, 250070, 250071,
    -- Agility
    2680, 2684, 3662, 1017, 3664, 12209, 3727, 20074, 3728, 13851, 12212, 18045, 250072, 250069,
    -- Stamina
    6888, 5472, 5474, 3663, 250080, 5479, 12213, 263509, 3666, 3665, 12214, 3729, 250078, 6038, 12215,
    17222, 12218, 250068,
    -- Intellect
    12224, 250079, 5477, 2682, 2683, 250077, 1082, 263512, 12210, 4457, 250073, 12216, 250076, 18254,
    250067, 250075, 250066,
    -- Spirit (smoothies)
    249871, 249872, 249873, 249874, 249875, 249876,
    -- Healing power (teas)
    249865, 249866, 249867, 249868, 249869, 249870,
    -- Spell damage
    21072, 5095, 274971, 21217, 6887, 13931, 13935, 13933,
    -- Attack power
    787, 6290, 4592, 8364, 13932, 13927, 13934,
    -- Critical strike, armor, fishing
    13928, 13929, 286152, 5476, 6316, 4593, 4594, 13930, 8957,
    -- Movement speed in Westfall
    733,
}) do X.FOOD_IDS[id] = true end

function X.Wanted(key, ctx)
    local w = ns.db.xpWhen and ns.db.xpWhen[key]
    return w and w[ctx or (ns.Context and ns.Context()) or "solo"] or false
end

function X.Migrate(db)
    if type(db.xpWhen) == "table" then
        -- 0.9.0 test builds had the Camp Tent on: turn it off once, like the new default.
        if not db.xpTentOff then
            db.xpWhen.tent = {}
            db.xpTentOff = true
        end
        return
    end
    db.xpTentOff = true
    db.xpWhen = {}
    for key, cols in pairs(X.DEFAULT_WHEN) do
        db.xpWhen[key] = {}
        for ctx, on in pairs(cols) do db.xpWhen[key][ctx] = on end
    end
end

function X.SetAll(db, on)
    db.xpWhen = {}
    for key, cols in pairs(X.DEFAULT_WHEN) do
        db.xpWhen[key] = {}
        if on then for ctx, v in pairs(cols) do db.xpWhen[key][ctx] = v end end
    end
end

local function MaxLevel()
    if GetMaxPlayerLevel then
        local ok, v = pcall(GetMaxPlayerLevel)
        if ok and Util.Readable(v) and v and v > 0 then return v end
    end
    return 60
end

function X.Leveling()
    local level = UnitLevel("player")
    if not Util.Readable(level) or not level or level <= 0 then return false end
    return level < MaxLevel()
end

-- ---------------------------------------------------------------------------
-- Bags
-- ---------------------------------------------------------------------------

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function SlotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
end

-- Distinct item ids in your bags, in bag order.
function X.BagItems()
    local seen, out = {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local id = SlotItem(bag, slot)
            if Util.Readable(id) and id and not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
    end
    return out
end

local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then
        local n = C_Item.GetItemNameByID(id)
        if n then return n end
    end
    if GetItemInfo then return (GetItemInfo(id)) end
end

local function ReqLevel(id)
    if not GetItemInfo then return 0 end
    local _, _, _, _, req = GetItemInfo(id)
    return (Util.Readable(req) and req) or 0
end

-- Tooltip text of an item, lower case, or nil while the game hasn't loaded it.
local scanTip
local function TooltipText(id)
    local parts = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and data and data.lines then
            for _, line in ipairs(data.lines) do
                if Util.Readable(line.leftText) and line.leftText then parts[#parts + 1] = line.leftText end
            end
        end
    elseif CreateFrame then
        if not scanTip then
            scanTip = CreateFrame("GameTooltip", "MageKitScanTip", nil, "GameTooltipTemplate")
        end
        if scanTip and scanTip.SetItemByID then
            scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
            scanTip:ClearLines()
            scanTip:SetItemByID(id)
            for i = 1, (scanTip.NumLines and scanTip:NumLines() or 0) do
                local fs = _G["MageKitScanTipTextLeft" .. i]
                local t = fs and fs:GetText()
                if Util.Readable(t) and t then parts[#parts + 1] = t end
            end
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n"):lower()
end

-- The game can hand out an item's tooltip before its "Use:" text has loaded, so only a
-- yes is final. A no is checked again after 1, 2, 4... up to 60 seconds.
local RETRY_MAX = 60
local wellFedFood = {}   -- itemId -> true
local notFood = {}       -- itemId -> { at = when to read it again, wait = seconds }
function X.IsWellFedFood(id)
    if X.FOOD_IDS[id] or wellFedFood[id] then return true end
    local now, no = GetTime(), notFood[id]
    if no and now < no.at then return false end
    local text = TooltipText(id)
    if not text then return false end   -- nothing loaded yet: try again next time
    if text:find("well fed", 1, true) then
        wellFedFood[id], notFood[id] = true, nil
        return true
    end
    local wait = no and math.min(no.wait * 2, RETRY_MAX) or 1
    notFood[id] = { at = now + wait, wait = wait }
    return false
end

-- The cooked food to eat: the highest level one you can eat.
function X.BestFood()
    local level = UnitLevel("player") or 0
    local best, bestReq
    for _, id in ipairs(X.BagItems()) do
        if X.IsWellFedFood(id) then
            local req = ReqLevel(id)
            if req <= level and (not bestReq or req > bestReq) then best, bestReq = id, req end
        end
    end
    return best
end

local function FindItem(id, name)
    if Util.ItemCount(id) > 0 then return id end
    for _, bagId in ipairs(X.BagItems()) do
        if ItemName(bagId) == name then return bagId end
    end
end

-- ---------------------------------------------------------------------------
-- What you have on you
-- ---------------------------------------------------------------------------

-- { wellFed, eating, bagBuff, campfire, boostedRest, unknown }
function X.PlayerState()
    local s = {}
    local wellFedName, foodName = Util.SpellNameIcon(X.WELL_FED_SPELL), Util.SpellNameIcon(X.FOOD_SPELL)
    local complete = Util.ForEachBuff("player", function(name, spellId)
        if spellId == X.WELL_FED_XP or (name and (X.WELL_FED_NAMES[name] or name == wellFedName)) then
            s.wellFed = true
        end
        if name and (X.EATING_NAMES[name] or name == foodName) then s.eating = true end
        if name and X.BAG_BUFF_NAMES[name] then s.bagBuff = true end
        if spellId == X.COZY_FIRE or name == X.COZY_FIRE_NAME then s.campfire = true end
    end)
    Util.ForEachAura("player", "HARMFUL", function(name, spellId)
        if spellId == X.BOOSTED_REST or name == X.BOOSTED_REST_NAME then s.boostedRest = true end
    end)
    s.unknown = not complete
    return s
end

local function RestedLow()
    local max = UnitXPMax and UnitXPMax("player")
    if not Util.Readable(max) or not max or max <= 0 then return false end
    local rested = GetXPExhaustion and GetXPExhaustion() or 0
    if not Util.Readable(rested) then return false end
    return (rested or 0) < max * X.TENT_SHARE
end

local function Ready(id)
    local cd = ns.Consumables and ns.Consumables.CooldownLeft
    return not cd or cd(id) == 0
end

local function ItemIcon(id)
    return ns.Supplies and ns.Supplies.ItemIcon(id)
end

-- Status of each bonus that is on for where you are:
--   { key, label, have (buff is up), item (to use now, or nil), why (when it can't) }
function X.Status()
    local out = {}
    if not ns.db or not X.Leveling() then return out end
    local ctx = ns.Context and ns.Context() or "solo"
    local s = X.PlayerState()
    for _, row in ipairs(X.ROWS) do
        if X.Wanted(row.key, ctx) then
            local r = { key = row.key, label = row.label }
            if row.key == "food" then
                r.have = s.wellFed or s.unknown
                if not r.have and not s.eating then
                    r.item = X.BestFood()
                    if not r.item then r.why = "no cooked food in your bags" end
                elseif s.eating then
                    r.why = "eating"
                end
                r.verb, r.note = "Eat", "+5% kill XP"
            elseif row.key == "bag" then
                local id = FindItem(X.BAG_ITEM, X.BAG_NAME)
                r.have = s.bagBuff or s.unknown
                if not id then
                    r.skip = true
                elseif not r.have then
                    if Ready(id) then r.item = id else r.why = "cooling down" end
                end
                r.verb, r.note = "Use", "XP buff"
            elseif row.key == "tent" then
                local id = FindItem(X.TENT_ITEM, X.TENT_NAME)
                r.have = s.boostedRest or not RestedLow()
                if not id then
                    r.skip = true
                elseif not r.have then
                    if not s.campfire then r.why = "at a campfire"
                    elseif Ready(id) then r.item = id
                    else r.why = "cooling down" end
                end
                r.verb, r.note = "Place", "rested XP"
            end
            if r.item then
                r.icon = ItemIcon(r.item)
                r.itemName = ItemName(r.item) or row.label
            end
            if not r.skip then out[#out + 1] = r end
        end
    end
    return out
end

-- What Quick Buff should use next, or nil: { item, icon, label, verb, note, xp = status }.
function X.Next()
    for _, r in ipairs(X.Status()) do
        if r.item then
            return { item = r.item, icon = r.icon, name = r.itemName, verb = r.verb, note = r.note, xp = r }
        end
    end
end

-- Tooltip lines: each bonus, green when up, grey with the reason when it can't be used now.
function X.AddTooltip(tt)
    local list = X.Status()
    if #list == 0 then return end
    tt:AddLine(" ")
    tt:AddLine("XP bonus:", 1, 0.82, 0)
    for _, r in ipairs(list) do
        if r.have then
            tt:AddLine("  " .. r.label .. ": |cff66ff66up|r")
        elseif r.item then
            tt:AddLine("  " .. r.label .. ": |cffff5555missing|r")
        else
            tt:AddLine("  " .. r.label .. ": |cff999999missing (" .. (r.why or "not now") .. ")|r")
        end
    end
end
