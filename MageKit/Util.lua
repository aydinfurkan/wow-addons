-- MageKit: small helpers that work on WoW Forever and fall back to older APIs.
local _, ns = ...

local Util = {}
ns.Util = Util

-- Forever can hand addons "secret" values that error when compared.
function Util.Readable(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" and issecretvalue(v) then return false end
    return true
end
local Readable = Util.Readable

function Util.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0MageKit|r: " .. tostring(msg))
end

-- Spell name and icon by spell id (localized).
function Util.SpellNameIcon(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if info then return info.name, info.iconID end
        if C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(id) end
        local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        local icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
        return name, icon
    elseif GetSpellInfo then
        local name, _, icon = GetSpellInfo(id)
        return name, icon
    end
end

-- "Rank 3": the game's (localized) rank text for a spell id, else English.
function Util.RankText(id, index)
    local text
    if C_Spell and C_Spell.GetSpellSubtext then
        local ok, t = pcall(C_Spell.GetSpellSubtext, id)
        if ok then text = t end
    elseif GetSpellSubtext then
        local ok, t = pcall(GetSpellSubtext, id)
        if ok then text = t end
    end
    if Readable(text) and text and text ~= "" then return text end
    return "Rank " .. index
end

-- True if the player knows any rank in the list.
function Util.KnowsAny(ids)
    for _, id in ipairs(ids) do
        if IsPlayerSpell and IsPlayerSpell(id) then return true end
        if IsSpellKnown and IsSpellKnown(id) then return true end
        if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) then return true end
    end
    return false
end

function Util.ItemCount(itemID)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID) or 0 end
    if GetItemCount then return GetItemCount(itemID) or 0 end
    return 0
end

-- Is this the same person? False when the game won't say.
function Util.SameUnit(a, b)
    local same = UnitIsUnit(a, b)
    return Readable(same) and same and true or false
end

-- Calls fn(name, spellId, expirationTime) for each helpful aura on unit.
-- Stops early when fn returns true. Safe against secret values and API errors.
-- Returns false when some auras could not be read (Forever hides aura data in combat),
-- so callers can treat the unit as "unknown" instead of "missing everything".
function Util.ForEachBuff(unit, fn)
    return Util.ForEachAura(unit, "HELPFUL", fn)
end

-- The same for any filter ("HARMFUL" for debuffs).
function Util.ForEachAura(unit, filter, fn)
    local complete = true
    local ok = pcall(function()
        for i = 1, 40 do
            local name, spellId, expires
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local a = C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
                if not a then return end
                name, spellId, expires = a.name, a.spellId, a.expirationTime
            elseif UnitAura then
                local n, _, _, _, _, e, _, _, _, id = UnitAura(unit, i, filter)
                if not n then return end
                name, spellId, expires = n, id, e
            else
                return
            end
            if not Readable(name) then name = nil end
            if not Readable(spellId) then spellId = nil end
            if not Readable(expires) then expires = nil end
            if not name and not spellId then
                complete = false
            elseif fn(name, spellId, expires) then
                return
            end
        end
    end)
    return ok and complete
end

-- Can this client draw auras for us (Blizzard_AuraContainer)? It shows buffs and debuffs
-- the game hides from addons.
function Util.AuraFrameReady()
    local load = C_AddOns and C_AddOns.LoadAddOn or _G.LoadAddOn
    if not load then return false end
    local ok, loaded, why = pcall(load, "Blizzard_AuraContainer")
    return ok and (loaded or why == "ALREADY_LOADED") and true or false
end

-- true / false / nil (unknown) like the game's range check.
-- true / false, or nil when the game won't say. The spell check comes first; when
-- it can't tell (it gives nothing for some spells and units on Forever), fall back
-- to the party range check and to whether the unit is even visible.
function Util.InRange(spellName, unit)
    if Util.SameUnit(unit, "player") then return true end
    local r
    pcall(function()
        if C_Spell and C_Spell.IsSpellInRange then
            r = C_Spell.IsSpellInRange(spellName, unit)
        elseif IsSpellInRange then
            local v = IsSpellInRange(spellName, unit)
            if v == 1 then r = true elseif v == 0 then r = false end
        end
    end)
    if Readable(r) and r ~= nil then return r end
    if UnitInRange then
        local ok, inRange, checked = pcall(UnitInRange, unit)
        if ok and Readable(inRange) and Readable(checked) and checked then return inRange and true or false end
    end
    if UnitIsVisible then
        local ok, vis = pcall(UnitIsVisible, unit)
        if ok and Readable(vis) and not vis then return false end
    end
    return nil
end

function Util.UnitLabel(unit)
    local name = UnitName(unit)
    if not Readable(name) or not name then return unit end
    local _, class = UnitClass(unit)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then
        return "|c" .. color.colorStr .. name .. "|r"
    end
    return name
end
