-- MageKit: "MK Health" and "MK Mana" macros that use the best potion, gem or Healthstone in your bags,
-- and "MK Sit", which eats and drinks the best food and water in your bags in one click.
--
-- Free items (mana gems, Healthstones) and potions have separate 2-minute cooldowns.
-- Out of combat MageKit checks the real cooldowns and writes a /castsequence that starts with
-- whatever is ready, free item first. In combat addons can't edit macros, so the sequence
-- alternates free item and potion: the free item was used first, so its cooldown always ends first.
local _, ns = ...
local Util = ns.Util

local C = {}
ns.Consumables = C

-- Biggest first.
C.MANA_GEMS = { 8008, 8007, 5513, 5514 }                   -- Mana Ruby, Citrine, Jade, Agate
C.MANA_POTIONS = { 13444, 13443, 6149, 3827, 3385, 2455 }  -- Major .. Minor Mana Potion
C.HEALTHSTONES = {                                         -- Major .. Minor, improved versions first
    19013, 19012, 9421, 19011, 19010, 5510, 19009, 19008, 5509,
    19007, 19006, 5511, 19005, 19004, 5512,
}
C.HEALTH_POTIONS = { 13446, 3928, 1710, 929, 858, 118 }    -- Major .. Minor Healing Potion

-- Water and food for MK Sit, best first. Each tier (55, 45, 35, 25, 15, 5, 1) lists the conjured
-- item before the vendor ones, so your own water and food go first when they're as good.
C.WATER = {
    8079,                                    -- 55 Conjured Crystal Water
    8078, 8766,                              -- 45 Conjured Sparkling Water, Morning Glory Dew
    8077, 1645,                              -- 35 Conjured Mineral Water, Moonberry Juice
    3772, 1708,                              -- 25 Conjured Spring Water, Sweet Nectar
    2136, 1205,                              -- 15 Conjured Purified Water, Melon Juice
    2288, 1179,                              --  5 Conjured Fresh Water, Ice Cold Milk
    5350, 159,                               --  1 Conjured Water, Refreshing Spring Water
}
C.FOOD = {
    22895,                                   -- 55 Conjured Cinnamon Roll
    8076, 8950, 8932, 8952, 8953, 8948, 21552, 8957,  -- 45 Sweet Roll, vendor breads, cheese, meat, fruit, mushrooms, fish
    8075, 4601, 3927, 4599, 4602, 4608, 6887, -- 35
    1487, 4544, 1707, 3771, 4539, 4607, 4594, -- 25
    1114, 4542, 422, 3770, 4538, 4606, 4593,  -- 15
    1113, 4541, 414, 2287, 4537, 4605, 4592,  --  5
    5349, 4540, 2070, 117, 4536, 4604, 787,   --  1
}

C.MACROS = {
    { key = "health", name = "MK Health", free = C.HEALTHSTONES, freeAll = false, potions = C.HEALTH_POTIONS },
    { key = "mana", name = "MK Mana", free = C.MANA_GEMS, freeAll = true, potions = C.MANA_POTIONS },
    { key = "sit", name = "MK Sit", water = C.WATER, food = C.FOOD },
}

local MAX_BODY = 255
local QUESTION_MARK = 134400  -- icon chosen by #showtooltip

-- MK Sit has a fixed icon: the resting "Zzz".
C.SIT_ICON = "Interface\\Icons\\Spell_Nature_Sleep"
function C.SitIcon()
    local id = GetFileIDFromPath and GetFileIDFromPath(C.SIT_ICON)
    return id or "Spell_Nature_Sleep"
end
local function MacroIcon(def)
    if def.water then return C.SitIcon() end
    return QUESTION_MARK
end

local function CooldownLeft(itemID)
    local start, duration
    if C_Container and C_Container.GetItemCooldown then
        start, duration = C_Container.GetItemCooldown(itemID)
    elseif GetItemCooldown then
        start, duration = GetItemCooldown(itemID)
    end
    if not Util.Readable(start) or not Util.Readable(duration) or not start or not duration then return 0 end
    if start == 0 or duration <= 1.5 then return 0 end  -- the global cooldown doesn't count
    return math.max(0, start + duration - GetTime())
end
C.CooldownLeft = CooldownLeft

local function Held(list, all)
    local out = {}
    for _, id in ipairs(list) do
        if Util.ItemCount(id) > 0 then
            out[#out + 1] = id
            if not all then break end
        end
    end
    return out
end

-- Is a "missing" amount above zero? Forever hides your current mana and health as
-- secret numbers that can't be compared. C_StringUtil.TruncateWhenZero turns a
-- (secret) number into "" when it is 0 and a secret string otherwise, so a plain
-- "" means nothing is missing and a secret string means something is.
-- Returns true/false, or nil when it can't tell.
-- If even that string is secret, put it in a hidden font string and measure it:
-- an empty text has no width.
local probe
local function Probe()
    if not probe and CreateFrame then
        probe = CreateFrame("Frame", nil, UIParent)
        probe:SetSize(1, 1)
        probe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -500, 500)
        probe:SetAlpha(0)
        probe.text = probe:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        probe.text:SetPoint("LEFT")
        probe.bar = CreateFrame("StatusBar", nil, probe)
        probe.bar:SetSize(100, 4)
        probe.bar:SetPoint("LEFT")
        probe.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    end
    return probe
end
C.how = {}
local function AboveZero(v, tag)
    if v == nil then return nil end
    if Util.Readable(v) then C.how[tag] = "number" return v > 0 end
    local trunc = C_StringUtil and C_StringUtil.TruncateWhenZero
    if not trunc then return nil end
    local ok, s = pcall(trunc, v)
    if not ok or s == nil then return nil end
    if Util.Readable(s) then C.how[tag] = "string" return s ~= "" end
    local p = Probe()
    if not p then return nil end
    local ok2, w = pcall(function() p.text:SetText(s) return p.text:GetStringWidth() end)
    if ok2 and w ~= nil and Util.Readable(w) then C.how[tag] = "text width" return w > 0 end
    return nil
end

-- Last try: fill a hidden status bar with the secret value and measure the fill.
local function BarFull(cur, max, tag)
    local p = Probe()
    if not (p and p.bar) then return nil end
    local ok, full = pcall(function()
        p.bar:SetMinMaxValues(0, max)
        p.bar:SetValue(cur)
        local w = p.bar:GetStatusBarTexture():GetWidth()
        if w == nil or not Util.Readable(w) then return nil end
        return w >= 99.5
    end)
    if ok and full ~= nil then C.how[tag] = "bar width" return full end
    return nil
end
C.AboveZero = AboveZero

-- True when a player resource is below its max (or can't be read: then MK Sit uses the item).
-- Tries the plain numbers, then the game's own "missing" amount through AboveZero.
local function Missing(cur, max, missing, tag)
    local c, m = cur and cur("player"), max and max("player")
    if c ~= nil and m ~= nil and Util.Readable(c) and Util.Readable(m) then C.how[tag] = "number" return c < m end
    if missing then
        local ok, v = pcall(missing, "player")
        if ok then
            local r = AboveZero(v, tag)
            if r ~= nil then return r end
        end
    end
    if c ~= nil and m ~= nil and Util.Readable(m) then
        local ok, v = pcall(function() return m - c end)
        if ok then
            local r = AboveZero(v, tag)
            if r ~= nil then return r end
        end
        local full = BarFull(c, m, tag)
        if full ~= nil then return not full end
    end
    C.how[tag] = "can't read"
    return true
end
-- Mana from UnitPower, or UnitMana on clients that only have that.
local function Mana(u)
    local v = UnitPower and UnitPower(u, 0)
    if v == nil and UnitMana then v = UnitMana(u) end
    return v
end
local function ManaMax(u)
    local v = UnitPowerMax and UnitPowerMax(u, 0)
    if v == nil and UnitManaMax then v = UnitManaMax(u) end
    return v
end
function C.ManaMissing()
    return Missing(Mana, ManaMax, UnitPowerMissing and function(u) return UnitPowerMissing(u, 0) end, "mana")
end
function C.HealthMissing()
    return Missing(UnitHealth, UnitHealthMax, UnitHealthMissing, "health")
end

-- The item ids the macro steps through, in order. Exposed for tests.
-- For MK Sit: the best water unless your mana is full, then the best food unless
-- your health is full (either may be missing).
function C.Sequence(def)
    if def.water then
        local seq = {}
        if C.ManaMissing() then seq[#seq + 1] = Held(def.water, false)[1] end
        if C.HealthMissing() then seq[#seq + 1] = Held(def.food, false)[1] end
        return seq
    end
    local free = Held(def.free, def.freeAll)
    local potion = Held(def.potions, false)[1]
    if not potion then return free end
    local seq = {}
    -- A potion first when the free item is still cooling down and the potion isn't.
    if free[1] and CooldownLeft(free[1]) > 0 and CooldownLeft(potion) == 0 then
        seq[1] = potion
    end
    for _, id in ipairs(free) do
        seq[#seq + 1] = id
        seq[#seq + 1] = potion
    end
    if #seq == 0 then seq[1] = potion end
    return seq
end

-- The macro text for a sequence. Extra potions at the end keep the button on potions
-- once the free items are used up in a long fight.
-- MK Sit always sits, then uses water and food only when mana or health is missing
-- (food and drink share no cooldown). No #showtooltip: it keeps its fixed sit icon.
function C.Body(def, seq)
    if def.water then
        local lines = { "/sit" }
        for _, id in ipairs(seq) do lines[#lines + 1] = "/use item:" .. id end
        return table.concat(lines, "\n")
    end
    if #seq == 0 then
        return "#showtooltip item:" .. def.potions[1] .. "\n/use item:" .. def.potions[1]
    end
    if #seq == 1 then
        return "#showtooltip\n/use item:" .. seq[1]
    end
    local head = "#showtooltip\n/castsequence reset=combat "
    local parts = {}
    for i, id in ipairs(seq) do parts[i] = "item:" .. id end
    local potion = seq[#seq]
    local isPotion = false
    for _, p in ipairs(def.potions) do if p == potion then isPotion = true end end
    local body = head .. table.concat(parts, ", ")
    while isPotion and #body + #(", item:" .. potion) <= MAX_BODY and #parts < 24 do
        parts[#parts + 1] = "item:" .. potion
        body = head .. table.concat(parts, ", ")
    end
    while #body > MAX_BODY and #parts > 1 do
        parts[#parts] = nil
        body = head .. table.concat(parts, ", ")
    end
    return body
end

local function MacroIndex(name)
    local i = GetMacroIndexByName and GetMacroIndexByName(name)
    if i and i > 0 then return i end
end

-- Every macro with this name: an old account-wide copy and a character copy can
-- both exist, and the one on your bar may not be the first.
local function MacroIndices(name)
    local out = {}
    if GetMacroInfo then
        local total = (MAX_ACCOUNT_MACROS or 120) + (MAX_CHARACTER_MACROS or 18)
        for i = 1, total do
            if GetMacroInfo(i) == name then out[#out + 1] = i end
        end
    end
    if #out == 0 then out[1] = MacroIndex(name) end
    return out
end

local function Clean(text)
    return (text or ""):gsub("\r", ""):gsub("%s+$", "")
end

-- Rewrites the macros that exist (out of combat only) when their text isn't what it should be.
function C:Update()
    if InCombatLockdown() or not EditMacro then return end
    local waiting = false
    local now = GetTime()
    for _, def in ipairs(C.MACROS) do
        local indices = MacroIndices(def.name)
        if indices[1] then
            local seq = C.Sequence(def)
            local body = C.Body(def, seq)
            for _, index in ipairs(indices) do
                local current = Clean(GetMacroBody and GetMacroBody(index))
                -- Edit only on a real change (UPDATE_MACROS fires after each edit). If something put the
                -- old text back, such as the macro window saving as it closes, write ours again, but not
                -- the same text more than once every few seconds, so an edit can never loop.
                local key = def.key .. ":" .. index
                local last = self.last[key]
                if body ~= current and not (last and last.body == body and now - last.at < 3) then
                    EditMacro(index, def.name, MacroIcon(def), body)
                    self.last[key] = { body = body, at = now }
                end
            end
            for _, id in ipairs(seq) do
                if CooldownLeft(id) > 0 then waiting = true end
            end
        end
    end
    -- The ticker in Init checks again every second, so the gem moves back to the front as soon
    -- as it's ready and MK Sit follows your mana and health.
    self.waiting = waiting
end

C.last = {}

-- /magekit sit: what MK Sit sees right now, to check it in game.
function C:Debug()
    local p = function(m) Util.Print(m) end
    local function v(f, ...) if not f then return "n/a" end local ok, r = pcall(f, ...) return ok and tostring(r) or "error" end
    p("MK Sit check:")
    p("  UnitPower " .. v(UnitPower, "player", 0) .. " / " .. v(UnitPowerMax, "player", 0)
        .. ", UnitMana " .. v(UnitMana, "player") .. " / " .. v(UnitManaMax, "player"))
    p("  Health " .. v(UnitHealth, "player") .. " / " .. v(UnitHealthMax, "player"))
    local sec = function(f, ...) if not f then return "n/a" end local ok, r = pcall(f, ...) return ok and tostring(not Util.Readable(r)) or "error" end
    p("  Hidden: mana " .. sec(UnitPower, "player", 0) .. ", health " .. sec(UnitHealth, "player")
        .. ", UnitPowerMissing " .. (UnitPowerMissing and "yes" or "no")
        .. ", TruncateWhenZero " .. ((C_StringUtil and C_StringUtil.TruncateWhenZero) and "yes" or "no"))
    local mm, hm = C.ManaMissing(), C.HealthMissing()
    p("  Read by: mana " .. tostring(C.how.mana) .. ", health " .. tostring(C.how.health))
    p("  Mana missing: " .. tostring(mm) .. ", health missing: " .. tostring(hm)
        .. (InCombatLockdown() and " (in combat: macro can't change)" or ""))
    for _, def in ipairs(C.MACROS) do
        if def.key == "sit" then
            p("  Should be: " .. C.Body(def, C.Sequence(def)):gsub("\n", " | "))
            for _, i in ipairs(MacroIndices(def.name)) do
                p("  Macro #" .. i .. ": " .. Clean(GetMacroBody and GetMacroBody(i)):gsub("\n", " | "))
            end
        end
    end
end

-- Creates the missing macros as character macros. Returns names created and names that didn't fit.
function C:CreateMacros(only)
    local made, full = {}, {}
    for _, def in ipairs(C.MACROS) do
        if (not only or only == def.key) and not MacroIndex(def.name) then
            local body = C.Body(def, C.Sequence(def))
            local ok, index = pcall(CreateMacro, def.name, MacroIcon(def), body, true)
            if ok and index then
                made[#made + 1] = def.name
            else
                full[#full + 1] = def.name
            end
        end
    end
    return made, full
end

local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    if GetItemIcon then return GetItemIcon(id) end
end

-- The icon of what the macro would use now (the biggest one if you have nothing).
function C:Icon(key)
    for _, def in ipairs(C.MACROS) do
        if def.key == key then
            local seq = C.Sequence(def)
            if def.water then return (GetFileIDFromPath and GetFileIDFromPath(C.SIT_ICON)) or C.SIT_ICON end
            return ItemIcon(seq[1] or (def.free[1] and key == "mana" and def.free[1]) or def.potions[1])
        end
    end
end

function C:Init()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED",
        "PLAYER_ENTERING_WORLD", "UPDATE_MACROS" }) do
        pcall(f.RegisterEvent, f, e)
    end
    -- MK Sit drops water at full mana and food at full health. Older clients send
    -- UNIT_MANA instead of UNIT_POWER_UPDATE, so listen for both.
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
        "UNIT_HEALTH_FREQUENT", "UNIT_POWER_FREQUENT", "UNIT_MANA", "UNIT_MAXMANA" }) do
        if f.RegisterUnitEvent then pcall(f.RegisterUnitEvent, f, e, "player") else pcall(f.RegisterEvent, f, e) end
    end
    local pending = false
    f:SetScript("OnEvent", function(_, event, unit)
        if event:sub(1, 5) == "UNIT_" and unit ~= "player" then return end
        if pending then return end
        pending = true
        C_Timer.After(0.2, function()
            pending = false
            C:Update()
        end)
    end)
    -- Every second out of combat as a safety net: if an event is missed, MK Sit still
    -- drops the water once your mana fills up (Update edits only when the text changes).
    C_Timer.NewTicker(1, function()
        if not InCombatLockdown() then C:Update() end
    end)
    self:Update()
end
