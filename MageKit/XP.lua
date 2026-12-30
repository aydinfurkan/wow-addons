-- MageKit XP bonus: while you level, Quick Buff reminds you of the XP buffs WoW Forever
-- hands out, once your buffs and supplies are done, and one click uses the item:
--   food  Well Fed from cooked food: +5% XP from kills for 15 minutes. Eats your best
--         food: one on the list below, or one whose tooltip says it makes you well fed
--         (conjured food doesn't). Best stats for a mage first; also at max level.
--   bag   Cozy Sleeping Bag: a small XP buff for a couple of hours, once its cooldown is up.
--   tent  Camp Tent (Leatherworking, off by default): tops your rested XP up to 5% of a level. Only at a
--         campfire, when your rested XP is below that and Boosted Rest isn't on you.
-- Which ones are on is a table like the buffs one: db.xpWhen[key][context], and for
-- food one row per food group: db.foodWhen[group][context].
local _, ns = ...
local Util = ns.Util

local X = {}
ns.XP = X

X.ROWS = {
    { key = "food", label = "Well Fed (cooked food)", icon = 133943,
      desc = "Eats your best cooked food: +5% kill XP and its stats for 15 min. At max level only caster food." },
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
-- The stats a mage uses come with their amount; X.FOOD_WORTH is roughly what one point is
-- worth next to one spell damage, to pick the best food. The rest counts as 0.
X.FOOD_WORTH = { spell = 1, int = 0.5, spirit = 0.3, stam = 0.2, both = 0.5 }   -- both: Spirit and Stamina
-- The food groups you can tick on the Quick Buff options page.
X.FOOD_GROUPS = {
    { key = "spell",  label = "Spell damage food", item = 6887,
      desc = "The best food for a mage. Also used at max level." },
    { key = "int",    label = "Intellect food",    item = 12210,
      desc = "Also used at max level." },
    { key = "spirit", label = "Spirit food",       item = 249876,
      desc = "Also used at max level." },
    { key = "stam",   label = "Stamina food",      item = 12218,
      desc = "Also used at max level." },
    { key = "other",  label = "Other food (XP only)", item = 2681,
      desc = "Any other Well Fed food, for +5% kill XP. Not used at max level." },
}
X.FOOD_NOTE = { spell = "+%d spell damage", int = "+%d Intellect", spirit = "+%d Spirit", stam = "+%d Stamina",
                both = "+%d Spirit and Stamina",
                strength = "+%d Strength", agility = "+%d Agility", healing = "+%d healing",
                attack = "+%d attack power", crit = "+%d%% critical strike", armor = "+%d armor",
                fishing = "+%d Fishing", speed = "+%d%% speed in Westfall" }
X.FOOD_IDS = {}   -- itemId -> { stat, amount }
for stat, amounts in pairs({
    spell = { [1] = { 5095 }, [4] = { 21072 }, [7] = { 21217 }, [14] = { 274971 }, [22] = { 6887, 13931 },
              [28] = { 13935, 13933 } },
    int = { [1] = { 12224, 250079, 5477, 2682, 263512 }, [3] = { 2683, 250077, 1082 }, [5] = { 12210 },
            [10] = { 4457, 250073, 12216 }, [15] = { 250076, 18254 }, [20] = { 250067, 250075, 250066 } },
    spirit = { [1] = { 249871 }, [3] = { 249872 }, [5] = { 249873 }, [10] = { 249874 }, [15] = { 249875 },
               [20] = { 249876 } },
    stam = { [1] = { 6888, 5472, 5474, 3663, 263509, 5525 }, [3] = { 250080, 5479, 12213, 5526 },
             [5] = { 3666, 3665, 12214, 3729, 5527 }, [10] = { 250078, 6038, 12215 },
             [15] = { 17222, 12218, 16766 }, [20] = { 250068, 250081 }, [25] = { 21023 } },
    both = { [2] = { 17197, 17198 }, [12] = { 16971 } },
    -- The rest is no use to a mage: only the XP counts ("other").
    strength = { [1] = { 2681, 2888, 6890 }, [3] = { 724, 3220, 2687, 3726 }, [5] = { 2685, 5480 },
                 [10] = { 250074, 274976 }, [15] = { 250065 }, [20] = { 20452, 250070, 250071 } },
    agility = { [1] = { 2680 }, [3] = { 2684, 3662 }, [5] = { 1017, 3664, 12209, 3727 },
                [10] = { 20074, 3728, 13851 }, [15] = { 12212, 18045 }, [20] = { 250072, 250069 } },
    healing = { [2] = { 249865 }, [7] = { 249866 }, [11] = { 249867 }, [22] = { 249868 }, [33] = { 249869 },
                [44] = { 249870 } },
    attack = { [2] = { 6290 }, [6] = { 787 }, [10] = { 4592 }, [20] = { 8364 }, [30] = { 13927 },
               [40] = { 13932, 13934 } },
    crit = { [1] = { 13928, 13929 } },
    armor = { [150] = { 286152 } },
    fishing = { [3] = { 6316 }, [5] = { 5476 }, [8] = { 4593 }, [12] = { 4594 }, [18] = { 13930, 8957 } },
    speed = { [15] = { 733 } },
}) do
    for amount, ids in pairs(amounts) do
        for _, id in ipairs(ids) do X.FOOD_IDS[id] = { stat = stat, amount = amount } end
    end
end

-- Well Fed from these gives the stats but not the +5% kill XP (their tooltip leaves it out):
-- Chimaerok Chops, Clamlette Surprise, Gingerbread Cookie, Egg Nog.
X.FOOD_NO_XP = { [21023] = true, [16971] = true, [17197] = true, [17198] = true }

-- The group a food is in; food MageKit only knows by its tooltip is "other".
function X.FoodGroup(id)
    local f = X.FOOD_IDS[id]
    if f and f.stat == "both" then return "spirit" end
    return f and X.FOOD_WORTH[f.stat] and f.stat or "other"
end

-- "+22 spell damage", or nil for a food not on the list.
function X.FoodNote(id)
    local f = X.FOOD_IDS[id]
    return f and X.FOOD_NOTE[f.stat]:format(f.amount)
end

-- How good a food's stats are for a mage, 0 when they don't help or aren't known.
function X.FoodWorth(id)
    local f = X.FOOD_IDS[id]
    return f and f.amount * (X.FOOD_WORTH[f.stat] or 0) or 0
end

-- What only helps XP (food group "other", the bag, the tent) has its own ticks at max
-- level, none set until you do: db.atMax[key][context].
X.XP_ONLY = { other = true, bag = true, tent = true }
local function AtMax(key, ctx)
    local w = ns.db.atMax and ns.db.atMax[key]
    return type(w) == "table" and w[ctx] or false
end
function X.SetAtMax(key, ctx, on)
    local all = ns.db.atMax or {}
    ns.db.atMax = all
    if type(all[key]) ~= "table" then all[key] = {} end
    all[key][ctx] = on or nil
end

function X.FoodWanted(group, ctx)
    ctx = ctx or (ns.Context and ns.Context()) or "solo"
    if X.XP_ONLY[group] and X.Maxed() then return AtMax(group, ctx) end
    local w = ns.db.foodWhen and ns.db.foodWhen[group]
    return w and w[ctx] or false
end

-- Is a bonus on here? Food is, when any of its groups is.
function X.Wanted(key, ctx)
    if key == "food" then
        for _, g in ipairs(X.FOOD_GROUPS) do if X.FoodWanted(g.key, ctx) then return true end end
        return false
    end
    ctx = ctx or (ns.Context and ns.Context()) or "solo"
    if X.XP_ONLY[key] and X.Maxed() then return AtMax(key, ctx) end
    local w = ns.db.xpWhen and ns.db.xpWhen[key]
    return w and w[ctx] or false
end

-- Ticks every food group like `cols` ({ [context] = true }).
local function SetFood(db, cols)
    db.foodWhen = {}
    for _, g in ipairs(X.FOOD_GROUPS) do
        db.foodWhen[g.key] = {}
        for ctx, on in pairs(cols or {}) do db.foodWhen[g.key][ctx] = on end
    end
end

function X.Migrate(db)
    -- 1.8.1: food became groups; each starts with the ticks your one food row had.
    if type(db.foodWhen) ~= "table" then
        SetFood(db, type(db.xpWhen) == "table" and (db.xpWhen.food or {}) or X.DEFAULT_WHEN.food)
    end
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
    db.atMax = {}
    SetFood(db, on and X.DEFAULT_WHEN.food)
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
X.MaxLevel = MaxLevel

-- At max level only caster food is left: the rest is just XP.
function X.Maxed()
    local level = UnitLevel("player")
    return (Util.Readable(level) and level and level >= MaxLevel()) or false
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

X.ItemName = ItemName

-- The level an item needs, or nil while the game hasn't loaded it.
function X.ItemLevelNeeded(id)
    if not GetItemInfo then return end
    local name, _, _, _, req = GetItemInfo(id)
    if name and Util.Readable(req) then return req end
end

local function ReqLevel(id)
    if not GetItemInfo then return 0 end
    local _, _, _, _, req = GetItemInfo(id)
    return Util.Readable(req) and req or 0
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

-- The cooked food to eat, of the groups you ticked for where you are and what your level allows: the best stats for a mage first, then
-- the highest level. While you level any Well Fed food will do, for the XP, and food without
-- the XP bonus comes last; at max level only food whose stats help you.
function X.BestFood(ctx)
    local level = UnitLevel("player") or 0
    local maxed = X.Maxed()
    local best, bestWorth, bestReq
    for _, id in ipairs(X.BagItems()) do
        local worth = X.FoodWorth(id)
        if X.FoodWanted(X.FoodGroup(id), ctx) and (worth > 0 or X.IsWellFedFood(id)) then
            if X.FOOD_NO_XP[id] and not maxed then worth = worth - 1000 end
            local req = ReqLevel(id)
            if req <= level and (not best or worth > bestWorth or (worth == bestWorth and req > bestReq)) then
                best, bestWorth, bestReq = id, worth, req
            end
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
    if not ns.db then return out end
    local leveling = X.Leveling()
    local maxed = X.Maxed()
    if not leveling and not maxed then return out end
    local ctx = ns.Context and ns.Context() or "solo"
    local s = X.PlayerState()
    for _, row in ipairs(X.ROWS) do
        if X.Wanted(row.key, ctx) then
            local r = { key = row.key, label = row.label }
            if row.key == "food" then
                r.have = s.wellFed or s.unknown
                if not r.have and not s.eating then
                    r.item = X.BestFood(ctx)
                    if not r.item then
                        r.why = "no " .. ((leveling or X.FoodWanted("other", ctx)) and "cooked" or "caster") .. " food in your bags"
                        for _, g in ipairs(X.FOOD_GROUPS) do
                            if not X.FoodWanted(g.key, ctx) then r.why = "no food you ticked in your bags" end
                        end
                    end
                elseif s.eating then
                    r.why = "eating"
                end
                r.verb, r.note = "Eat", "XP bonus: +5% kill XP"
                if maxed or X.FOOD_NO_XP[r.item or 0] then
                    r.note = "Well Fed" .. (r.item and X.FoodNote(r.item) and ": " .. X.FoodNote(r.item) or "")
                end
            elseif row.key == "bag" then
                local id = FindItem(X.BAG_ITEM, X.BAG_NAME)
                r.have = s.bagBuff or s.unknown
                if not id then
                    r.skip = true
                elseif not r.have then
                    if Ready(id) then r.item = id else r.why = "cooling down" end
                end
                r.verb, r.note = "Use", "XP bonus: XP buff"
            elseif row.key == "tent" then
                local id = FindItem(X.TENT_ITEM, X.TENT_NAME)
                r.have = s.boostedRest or not (maxed or RestedLow())
                if not id then
                    r.skip = true
                elseif not r.have then
                    if not s.campfire then r.why = "at a campfire"
                    elseif Ready(id) then r.item = id
                    else r.why = "cooling down" end
                end
                r.verb, r.note = "Place", "XP bonus: rested XP"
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
    tt:AddLine(X.Leveling() and "XP bonus:" or "Food and camp:", 1, 0.82, 0)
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
