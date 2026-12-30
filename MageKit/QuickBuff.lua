-- MageKit Quick Buff: one secure button (and keybind) that casts the next missing buff
-- on the right person. It shows the buff, who gets it, and how many are still waiting.
local _, ns = ...
local Util = ns.Util

-- Frame sizes and positions can come back as Forever "secret" numbers, which
-- error when compared or added. N() turns those into nil so we fall back.
local function N(v)
    if type(v) == "number" and Util.Readable(v) then return v end
end
local function Get(f, method)
    if f and f[method] then return N(f[method](f)) end
end

local QB = {}
ns.QuickBuff = QB

local BUTTON_NAME = "MageKitQuickBuff"
local HEIGHT = 36             -- button height in a group
local SOLO_HEIGHT = 32        -- smaller when solo, under your name/health bars
local OFFSET_X, OFFSET_Y = 0, -6   -- gap under the party frame
local QUEUE_ICON = 18              -- icon size in the box under the button
QB.RENEW = 5 * 60                  -- a buff with less time left (s) counts as missing
local MANA_LESS = { WARRIOR = true, ROGUE = true }

-- ---------------------------------------------------------------------------
-- Scanning
-- ---------------------------------------------------------------------------

local function UnitList(db)
    local units = { "player" }
    if IsInRaid() and db.scanRaid then
        for i = 1, GetNumGroupMembers() do
            local u = "raid" .. i
            if not Util.SameUnit(u, "player") then units[#units + 1] = u end
        end
    else
        for i = 1, 4 do
            if UnitExists("party" .. i) then units[#units + 1] = "party" .. i end
        end
    end
    return units
end

-- True for you and your own party (your subgroup when in a raid).
local function InMyParty(unit)
    if Util.SameUnit(unit, "player") then return true end
    for i = 1, 4 do
        if UnitExists("party" .. i) and Util.SameUnit(unit, "party" .. i) then return true end
    end
    return false
end

-- Raid subgroup (1-8) of a unit; 0 outside a raid (everyone is "my party").
local function SubgroupOf(unit)
    if not IsInRaid() then return 0 end
    -- "raid7" is place 7 on the list: no need to ask who it is, which the game may hide.
    local place = tonumber(unit:match("^raid(%d+)$"))
    for i = place or 1, place or GetNumGroupMembers() do
        if place or Util.SameUnit(unit, "raid" .. i) then
            local _, _, subgroup = GetRaidRosterInfo(i)
            return Util.Readable(subgroup) and subgroup or 0
        end
    end
    return 0
end
ns.SubgroupOf = SubgroupOf

local function Buffable(unit)
    return UnitExists(unit) and UnitIsPlayer(unit) and UnitIsConnected(unit)
        and not UnitIsDeadOrGhost(unit) and UnitIsFriend("player", unit)
        and (not UnitCanAssist or UnitCanAssist("player", unit))
end

-- Map of tag -> expirationTime (0 = no expiry) for a unit.
local function BuffTags(unit)
    local tags = {}
    local complete = Util.ForEachBuff(unit, function(name, spellId, expires)
        local tag = ns.AuraTag(name, spellId)
        if tag then
            local base = tag:match("^[^:]+")
            tags[tag] = expires or 0
            tags[base] = tags[base] or (expires or 0)
        end
    end)
    tags.__unknown = not complete or QB.Restricted()
    return tags
end

-- The game hides buffs from addons in combat, and in a battleground all match long.
-- There Quick Buff goes by memory: what it last read on each person and what you cast
-- on them since. Someone it knows nothing about gets the buff once.
local memory = {}       -- [person] = { [tag] = when it runs out }
QB.memory = memory
local LASTS = { intellect = 1800, brilliance = 3600, armor = 1800, magic = 600 }  -- seconds

function QB.Restricted()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local ok, on = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and Util.Readable(on) and on and true or false
end

local function Who(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if Util.Readable(guid) and guid then return guid end
    local name = UnitName(unit)
    return Util.Readable(name) and name or unit
end

-- Everything read on someone replaces what we remembered.
local function Learn(unit, tags)
    if tags.__unknown then return end
    local m = {}
    for tag, exp in pairs(tags) do
        if tag ~= "__unknown" then
            m[tag] = exp > 0 and exp or GetTime() + (LASTS[tag:match("^[^:]+")] or 600)
        end
    end
    memory[Who(unit)] = m
end

-- "A more powerful spell is already active": they have a stronger one that MageKit can't
-- read (another mage's, in a battleground). Leave them alone for a while, then try again.
local refused = {}      -- [person] = { [tag] = when to try again }
QB.refused = refused
local REFUSED = 600
local function Refused(unit, tag)
    local r = refused[Who(unit)]
    return r and r[tag] and r[tag] > GetTime() or false
end

-- Buffs end when you die.
local function ForgetDead(units)
    for _, u in ipairs(units) do
        local dead = UnitIsDeadOrGhost(u)
        if Util.Readable(dead) and dead then memory[Who(u)], refused[Who(u)] = nil, nil end
    end
end

-- Your buff spell landed: remember it on whoever the button cast it on.
local clicked   -- { unit, group, tag, at }: the last click on Quick Buff
function QB.Remember(spellID)
    if not Util.Readable(spellID) or not spellID then return end
    local tag = ns.AuraTag((Util.SpellNameIcon(spellID)), spellID)
    if not tag then return end
    local base = tag:match("^[^:]+")
    local units
    if base == "armor" then units = { "player" }
    elseif clicked and clicked.tag == tag and GetTime() - clicked.at < 5 then
        units = clicked.units
    end
    if not units then return end
    local lasts = LASTS[base == "intellect" and clicked.group and "brilliance" or base] or 600
    if base ~= "armor" then clicked = nil end   -- one click, one cast
    for _, u in ipairs(units) do
        local m = memory[Who(u)] or {}
        memory[Who(u)] = m
        for t in pairs(m) do
            if t:match("^[^:]+") == base then m[t] = nil end   -- Amplify replaces Dampen
        end
        m[tag], m[base] = GetTime() + lasts, GetTime() + lasts
    end
    return true
end

-- The game's red error text, right after a click on Quick Buff or the target button.
-- true when it was about the buff just clicked.
function QB.Error(text)
    if not Util.Readable(text) or not text or not clicked or GetTime() - clicked.at > 2 then return end
    if text ~= (SPELL_FAILED_AURA_BOUNCED or "A more powerful spell is already active") then return end
    local who = Who(clicked.unit)
    refused[who] = refused[who] or {}
    refused[who][clicked.tag] = GetTime() + REFUSED
    clicked = nil
    return true
end

-- What a click is about to cast, and on whom (a group spell: everyone in that party).
local function Clicked(a)
    clicked = nil
    if not (a and a.entry and a.unit) then return end
    local units = { a.unit }
    if a.group then
        units = {}
        for _, m in ipairs(a.entry.missing) do
            if m.inRange ~= false and ns.SubgroupOf(m.unit) == a.subgroup then units[#units + 1] = m.unit end
        end
    end
    clicked = { unit = a.unit, units = units, group = a.group, tag = a.entry.tag, at = GetTime() }
end

-- For the target button (TargetBuff.lua).
QB.Buffable, QB.ForgetDead = Buffable, ForgetDead
-- Seconds a buff still lasts on someone: math.huge when the game doesn't say, nil when
-- they don't have it. Where the game hides buffs, by memory like Quick Buff.
function QB.BuffLeft(unit, tag)
    local tags = BuffTags(unit)
    Learn(unit, tags)
    local exp = tags[tag]
    if not exp and tags.__unknown then
        local m = memory[Who(unit)]
        exp = m and m[tag]
    end
    if not exp then return Refused(unit, tag) and math.huge or nil end
    if exp == 0 then return math.huge end
    local left = exp - GetTime()
    return left > 0 and left or nil
end
-- A click that casts a buff on one person, for QB.Remember.
function QB.NoteCast(unit, tag)
    clicked = { unit = unit, units = { unit }, tag = tag, at = GetTime() }
end

local function NeedsIt(tags, tag, threshold, unit)
    if Refused(unit, tag) then return false end
    -- "Rebuff under" can be longer than the buff lasts (Dampen Magic: 10 minutes): keep it
    -- shorter, or a fresh buff would count as running out and be cast again and again.
    threshold = math.min(threshold, (LASTS[tag:match("^[^:]+")] or 600) * 0.8)
    local exp = tags[tag]
    if not exp and tags.__unknown then
        -- Could not read all of this unit's buffs. For a moment that happens anywhere:
        -- don't claim it is missing. Where the game hides them for good, go by memory.
        if not tags.__byMemory then return false end
        exp = memory[Who(unit)] and memory[Who(unit)][tag]
    end
    if not exp then return true end
    if exp == 0 then return false end
    return (exp - GetTime()) < threshold
end

-- ---------------------------------------------------------------------------
-- Order: which step Quick Buff does first. One list of every buff, supply and
-- XP bonus, set on the Quick Buff options page (db.order, step ids like "buff:armor").
-- ---------------------------------------------------------------------------

-- Every step, in the default order: Remove Lesser Curse, buffs, then gem / water / food,
-- then XP bonuses.
function QB.Steps()
    local out = {}
    if ns.Decurse then
        out[1] = { id = "decurse", kind = "decurse", key = "curse", label = ns.Decurse.LABEL, icon = ns.Decurse.ICON }
    end
    for _, b in ipairs(ns.BUFFS) do
        out[#out + 1] = { id = "buff:" .. b.key, kind = "buff", key = b.key, label = b.label }
    end
    if ns.Supplies then
        for _, def in ipairs(ns.Supplies.CONJURE) do
            out[#out + 1] = { id = "conjure:" .. def.key, kind = "conjure", key = def.key, label = def.label }
        end
    end
    if ns.XP then
        for _, row in ipairs(ns.XP.ROWS) do
            out[#out + 1] = { id = "xp:" .. row.key, kind = "xp", key = row.key, label = row.label, icon = row.icon }
        end
    end
    return out
end

-- The steps in the player's order. Steps missing from db.order (new in a later
-- version) keep their default place after the step before them; unknown ids are dropped.
function QB.Order()
    local steps = QB.Steps()
    local byId, out, used = {}, {}, {}
    for _, st in ipairs(steps) do byId[st.id] = st end
    for _, id in ipairs((ns.db and ns.db.order) or {}) do
        if byId[id] and not used[id] then out[#out + 1] = byId[id]; used[id] = true end
    end
    for i, st in ipairs(steps) do
        if not used[st.id] then
            -- right after the nearest default-order step before it that is already placed
            local at = 1
            for j = i - 1, 1, -1 do
                local found
                for k, o in ipairs(out) do
                    if o.id == steps[j].id then found = k; break end
                end
                if found then at = found + 1; break end
            end
            table.insert(out, at, st)
            used[st.id] = true
        end
    end
    return out
end

-- Moves a step up (delta -1) or down (+1) and saves the order.
function QB.MoveStep(id, delta)
    local list = QB.Order()
    for i, st in ipairs(list) do
        if st.id == id then
            local j = i + delta
            if j < 1 or j > #list then return false end
            list[i], list[j] = list[j], list[i]
            local ids = {}
            for _, s2 in ipairs(list) do ids[#ids + 1] = s2.id end
            ns.db.order = ids
            return true
        end
    end
    return false
end

-- Moves a step to a place in the list (1 = first), for dragging on the Quick Buff options page.
function QB.MoveStepTo(id, index)
    local list = QB.Order()
    local from
    for i, st in ipairs(list) do if st.id == id then from = i end end
    if not from then return false end
    index = math.max(1, math.min(#list, index))
    if index == from then return false end
    local st = table.remove(list, from)
    table.insert(list, index, st)
    local ids = {}
    for _, s2 in ipairs(list) do ids[#ids + 1] = s2.id end
    ns.db.order = ids
    return true
end

function QB.ResetOrder() ns.db.order = nil end

-- Rank of each step id in the current order.
local function OrderRank()
    local rank = {}
    for i, st in ipairs(QB.Order()) do rank[st.id] = i end
    return rank
end

-- Builds the full picture: for each enabled buff, who is missing it.
-- Returns a list of { buff, spell, icon, tag, groupSpell, missing = { {unit, inRange}... } }
function QB:Scan()
    local db = ns.db
    local threshold = QB.RENEW
    local units = UnitList(db)
    local active = ns.Active(db)
    self.active = active

    ForgetDead(units)
    local result = {}
    local byMemory = active.context == "pvp" or QB.Restricted()
    local tagCache = {}
    local function tagsFor(u)
        local t = tagCache[u]
        if not t then
            t = BuffTags(u)
            Learn(u, t)
            t.__byMemory = byMemory
            if t.__unknown and byMemory then result.byMemory = true end
            tagCache[u] = t
        end
        return t
    end

    for _, b in ipairs(ns.BUFFS) do
        if active.enabled[b.key] then
            local spell, icon, tag, def = ns.ResolveSpell(b, active)
            if spell then
                local entry = { buff = b, spell = spell, icon = icon, tag = tag, def = def, missing = {},
                                single = active.single[b.key] ~= false, brilliance = active.brilliance }
                entry.groupSpell, entry.groupIcon = ns.ResolveGroupSpell(b)
                local list = (b.scope == "self") and { "player" } or units
                for _, u in ipairs(list) do
                    local _, class = UnitClass(u)
                    local skip = b.skippableForMelee and class and MANA_LESS[class]
                    if not skip and Buffable(u) and NeedsIt(tagsFor(u), tag, threshold, u) then
                        entry.missing[#entry.missing + 1] = { unit = u, inRange = Util.InRange(spell, u) }
                    end
                end
                result[#result + 1] = entry
            end
        end
    end
    -- Curses to take off (Remove Lesser Curse step).
    result.cursed = {}
    local D = ns.Decurse
    if D and D.Known() and D.Wanted(active.context) then
        local spell = D.Spell()
        for _, u in ipairs(units) do
            if Buffable(u) then
                local curse = D.CurseOn(u)
                if curse then
                    result.cursed[#result.cursed + 1] = { unit = u, curse = curse, inRange = Util.InRange(spell, u) }
                end
            end
        end
    end
    local rank = OrderRank()
    for i, e in ipairs(result) do e.pos = i end
    table.sort(result, function(x, y)
        local rx, ry = rank["buff:" .. x.buff.key] or 0, rank["buff:" .. y.buff.key] or 0
        if rx ~= ry then return rx < ry end
        return x.pos < y.pos
    end)
    return result
end

-- Picks what one click should do. Returns action table or nil.
--   { spell, icon, unit, entry, group = bool, groupSize = n, waiting = n, outOfRange = bool }
-- spell is what the button casts: for single-target buffs it carries the rank
-- the target's level can take ("Arcane Intellect(Rank 3)").
--
-- The group version (Arcane Brilliance) buffs the *target's* party, so in a raid
-- every subgroup counts on its own: the subgroup with the most people missing
-- it (at least the threshold, in range) gets it, your own party first on a tie.
function QB:PickBuff(scan)
    local waiting = 0
    for _, e in ipairs(scan) do waiting = waiting + #e.missing end
    for _, e in ipairs(scan) do
        local a = self:PickEntry(e, waiting)
        if a then return a end
    end
    -- Only people out of range still need something: nothing to click for them now
    -- (they still show in the box under the button and in the tooltip).
    return nil, waiting
end

-- The cast for one buff, or nil when nobody in range needs it.
function QB:PickEntry(e, waiting)
    local db = ns.db
    if #e.missing == 0 then return nil end
    if e.groupSpell and e.brilliance and db.groupThreshold > 0 then
        local groups, order = {}, {}
        for _, m in ipairs(e.missing) do
            if m.inRange ~= false then
                local g = SubgroupOf(m.unit)
                local grp = groups[g]
                if not grp then
                    grp = { n = 0, anchor = m.unit, mine = false, subgroup = g }
                    groups[g] = grp
                    order[#order + 1] = g
                end
                grp.n = grp.n + 1
                if InMyParty(m.unit) then grp.mine = true end
            end
        end
        local best
        for _, g in ipairs(order) do
            local grp = groups[g]
            if grp.n >= db.groupThreshold and (not best or grp.n > best.n
                or (grp.n == best.n and grp.mine and not best.mine)) then
                best = grp
            end
        end
        if best then
            return { spell = e.groupSpell, icon = e.groupIcon or e.icon, unit = best.anchor, entry = e,
                     group = true, groupSize = best.n, subgroup = best.subgroup, waiting = waiting }
        end
    end
    -- Only Arcane Brilliance ticked here: never fall back to the single version.
    if e.single then
        for _, m in ipairs(e.missing) do
            if m.inRange ~= false then
                local spell, castId = ns.SpellForUnit(e.spell, e.def, m.unit)
                return { spell = spell, castId = castId, icon = e.icon, unit = m.unit,
                         entry = e, waiting = waiting }
            end
        end
    end
end

local function ConjureAction(r, waiting)
    return { spell = r.spell, icon = r.icon, unit = "player", conjure = r, waiting = waiting or 0 }
end

-- Remove Lesser Curse on the first cursed person in range (you first).
local function DecurseAction(scan, waiting)
    for _, m in ipairs(scan.cursed or {}) do
        if m.inRange ~= false then
            local spell, icon = ns.Decurse.Spell()
            return { spell = spell, icon = icon, unit = m.unit, decurse = m, waiting = waiting or 0 }
        end
    end
end

local function XPAction(r, waiting)
    return { item = r.item, icon = r.icon, spell = r.verb .. " " .. (r.itemName or r.label or "item"), xp = r,
             unit = "player", waiting = waiting or 0 }
end

-- What one click should do: the first step in your order (Quick Buff options page)
-- that has something to do. By default the buffs, then conjure what is below its
-- threshold (mana gem, water, food), then the XP bonuses while you level.
--   buff actions:    see PickBuff
--   conjure actions: { spell, icon, unit = "player", conjure = supply, waiting = buffs still waiting }
--   XP actions:      { item, icon, spell = "Eat Bread", xp = status, unit = "player", waiting }
function QB:PickAction(scan)
    local waiting = #(scan.cursed or {})
    for _, e in ipairs(scan) do waiting = waiting + #e.missing end
    local entries = {}
    for _, e in ipairs(scan) do entries[e.buff.key] = e end
    local conj, xp = {}, {}
    if ns.Supplies then
        for _, r in ipairs(ns.Supplies.ConjuredAll()) do conj[r.key] = r end
    end
    if ns.XP then
        for _, r in ipairs(ns.XP.Status()) do xp[r.key] = r end
    end
    for _, st in ipairs(QB.Order()) do
        if st.kind == "decurse" then
            local a = DecurseAction(scan, waiting)
            if a then return a, waiting end
        elseif st.kind == "buff" then
            local e = entries[st.key]
            local a = e and self:PickEntry(e, waiting)
            if a then return a, waiting end
        elseif st.kind == "conjure" then
            local r = conj[st.key]
            if r and r.spell and r.keep > 0 then return ConjureAction(r, waiting), waiting end
        elseif st.kind == "xp" then
            local r = xp[st.key]
            if r and r.item then return XPAction(r, waiting), waiting end
        end
    end
    return nil, waiting
end

-- How many things are still to do: missing buffs, supplies to conjure and XP
-- bonuses to use. The box under the button shows all but the current one.
function QB.Pending(waiting)
    local n = waiting or 0
    if ns.Supplies then
        for _, r in ipairs(ns.Supplies.ConjuredAll()) do
            if r.spell and r.keep > 0 then n = n + 1 end
        end
    end
    if ns.XP then
        for _, r in ipairs(ns.XP.Status()) do
            if r.item then n = n + 1 end
        end
    end
    return n
end

-- What comes after this click, for the box under the button: one icon per buff
-- (with how many people still need it), supply to conjure and XP bonus.
--   { { icon, count }, ... }
function QB.Queue(scan, a)
    local out = {}
    local entries, conj, xp = {}, {}, {}
    for _, e in ipairs(scan or {}) do entries[e.buff.key] = e end
    if ns.Supplies then
        for _, r in ipairs(ns.Supplies.ConjuredAll()) do conj[r.key] = r end
    end
    if ns.XP then
        for _, r in ipairs(ns.XP.Status()) do xp[r.key] = r end
    end
    for _, st in ipairs(QB.Order()) do
        if st.kind == "decurse" then
            local n = #((scan and scan.cursed) or {})
            if a and a.decurse then n = n - 1 end
            if n > 0 then out[#out + 1] = { icon = ns.Decurse.ICON, count = n } end
        elseif st.kind == "buff" then
            local e = entries[st.key]
            if e then
                local n = #e.missing
                if a and a.entry == e then n = n - (a.group and (a.groupSize or 1) or 1) end
                if n > 0 then out[#out + 1] = { icon = e.icon, count = n } end
            end
        elseif st.kind == "conjure" then
            local r = conj[st.key]
            if r and r.spell and r.keep > 0 and not (a and a.conjure and a.conjure.key == r.key) then
                out[#out + 1] = { icon = r.icon, count = 1 }
            end
        elseif st.kind == "xp" then
            local r = xp[st.key]
            if r and r.item and not (a and a.xp and a.xp.key == r.key) then
                out[#out + 1] = { icon = r.icon, count = 1 }
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Button
-- ---------------------------------------------------------------------------

local button, lastScan, lastAction
local SoloBar

local Glass = ns.Glass
local TXT = Glass.text

-- ---------------------------------------------------------------------------
-- Anchoring under the bottom party frame
-- ---------------------------------------------------------------------------

local function PartyFrameCandidates()
    local list = {}
    for i = 1, 5 do list[#list + 1] = _G["CompactPartyFrameMember" .. i] end           -- raid-style party frames
    if PartyFrame and PartyFrame.MemberFrame1 then                                       -- newer party frames
        for i = 1, 4 do list[#list + 1] = PartyFrame["MemberFrame" .. i] end
    end
    for i = 1, 4 do list[#list + 1] = _G["PartyMemberFrame" .. i] end                    -- classic party frames
    return list
end

-- The lowest visible party frame, or the player frame when solo.
local function BottomPartyFrame()
    local best, bestBottom
    for _, f in ipairs(PartyFrameCandidates()) do
        if f and f.IsVisible and f:IsVisible() then
            local bottom = Get(f, "GetBottom")
            if bottom and (not bestBottom or bottom < bestBottom) then
                best, bestBottom = f, bottom
            end
        end
    end
    return best or PlayerFrame
end

-- Your health bar on the player frame (classic and newer frames).
SoloBar = function()
    local pf = PlayerFrame
    local function T(v) return type(v) == "table" and v or nil end
    local c = pf and T(pf.PlayerFrameContent)
    c = c and T(c.PlayerFrameContentMain)
    local bar = T(PlayerFrameHealthBar) or (pf and T(pf.healthbar))
        or (c and (T(c.HealthBarsContainer) or T(c.HealthBarArea)))
    if bar and (Get(bar, "GetWidth") or 0) > 0 then return bar end
end

-- Solo span: from your portrait's left edge to your health bar's right edge.
-- Returns left and right in the player frame's coordinates, or nil.
local function SoloSpan()
    local pf = PlayerFrame
    local bar = SoloBar()
    local right = Get(bar, "GetRight")
    if not (pf and right) then return end
    local function T(v) return type(v) == "table" and v or nil end
    local pc = T(pf.PlayerFrameContainer)
    local portrait = T(PlayerPortrait) or T(pf.portrait) or (pc and T(pc.PlayerPortrait))
    local left = Get(portrait, "GetLeft") or Get(pf, "GetLeft")
    if not left then return end
    if right <= left then return end
    return left, right
end

local currentAnchor, currentX
local function Reanchor(force)
    if not button or InCombatLockdown() then return end
    local db = ns.db
    if db.anchor ~= "party" then
        if currentAnchor or force then
            -- Unpinning keeps the button where it is.
            if currentAnchor then
                local x, y = Get(button, "GetLeft"), Get(button, "GetTop")
                if x and y then db.point = { "TOPLEFT", "UIParent", "BOTTOMLEFT", x, y } end
            end
            currentAnchor = nil
            button:ClearAllPoints()
            button:SetPoint(db.point[1], UIParent, db.point[3], db.point[4], db.point[5])
        end
        return
    end
    local frame = BottomPartyFrame()
    if not frame then return end
    local left = frame == PlayerFrame and SoloSpan()
    local x = OFFSET_X
    local frameLeft = Get(frame, "GetLeft")
    if left and frameLeft then
        -- Solo: start under your portrait's left edge.
        local fs = Get(frame, "GetEffectiveScale") or 1
        local bs = Get(button, "GetEffectiveScale") or 1
        x = math.floor((left - frameLeft) * fs / bs + 0.5)
    end
    if frame ~= currentAnchor or force or x ~= currentX then
        currentAnchor, currentX = frame, x
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x, OFFSET_Y)
    end
end

-- Always as wide as the party frame, pinned or not; solo from your portrait
-- to the end of your health bar, and a bit shorter. Long names are cut with "...".
local function IsSolo()
    return not ((IsInGroup and IsInGroup()) or UnitExists("party1"))
end

local function FitWidth()
    if not button or InCombatLockdown() then return end
    local frame = currentAnchor or BottomPartyFrame()
    local w = ns.db.width
    local h = IsSolo() and SOLO_HEIGHT or HEIGHT
    if button.h ~= h then
        button.h = h
        button:SetHeight(h)
        QB:LayoutInner()
        QB:SetLook(button.look)
    end
    local left, right
    if frame == PlayerFrame then left, right = SoloSpan() end
    if left then
        -- Solo: portrait's left edge to the health bar's right edge.
        local fs = Get(frame, "GetEffectiveScale") or 1
        local bs = Get(button, "GetEffectiveScale") or 1
        w = (right - left) * fs / bs
    elseif Get(frame, "GetWidth") then
        local fs = Get(frame, "GetEffectiveScale") or 1
        local bs = Get(button, "GetEffectiveScale") or 1
        w = Get(frame, "GetWidth") * fs / bs
    end
    if button.deco then button.deco.hint = w end   -- in case the game hides the real width
    button:SetWidth(w)
end

local function SetCast(action)
    if InCombatLockdown() then return end
    if action and action.item then
        button:SetAttribute("type", "item")
        button:SetAttribute("item", "item:" .. action.item)
        button:SetAttribute("spell", nil)
        button:SetAttribute("unit", nil)
    elseif action and not action.outOfRange then
        button:SetAttribute("type", "spell")
        button:SetAttribute("item", nil)
        button:SetAttribute("spell", action.castId or action.spell)
        button:SetAttribute("unit", action.unit)
    else
        button:SetAttribute("type", nil)
        button:SetAttribute("item", nil)
        button:SetAttribute("spell", nil)
        button:SetAttribute("unit", nil)
    end
end

function QB:Refresh()
    if not button then return end
    -- In combat Forever hides buff data and the button can't change anyway:
    -- keep showing what we knew before the pull, and rescan when combat ends.
    if InCombatLockdown() and lastScan then
        ForgetDead(UnitList(ns.db))
        if GameTooltip:IsOwned(button) then QB.ShowTooltip(button) end
        return
    end
    local db = ns.db
    if not db.shown then
        -- Quick Buff switched off: nothing to scan, the button does nothing.
        if not InCombatLockdown() then SetCast(nil) button:Hide() end
        return
    end
    lastScan = self:Scan()
    lastAction = self:PickAction(lastScan)
    local a = lastAction

    SetCast(a)

    if a and a.xp then
        button.icon:SetTexture(a.icon or 134400)
        button.icon:SetDesaturated(false)
        button.who:SetText(TXT.gold .. a.spell .. "|r")
        button.more:SetText(a.xp.note)
    elseif a and a.conjure then
        local c = a.conjure
        button.icon:SetTexture(a.icon or 134400)
        button.icon:SetDesaturated(false)
        button.who:SetText(TXT.gold .. a.spell .. "|r")
        if c.key == "gem" then
            button.more:SetText(c.count == 0 and "No mana gem" or (c.count .. (c.count == 1 and " gem" or " gems")))
        else
            button.more:SetText(c.count .. " left (keep " .. c.keep .. ")")
        end
    elseif a and a.decurse then
        button.icon:SetTexture(a.icon or ns.Decurse.ICON)
        button.icon:SetDesaturated(false)
        button.who:SetText(Util.UnitLabel(a.unit))
        button.more:SetText(a.decurse.curse)
    elseif a then
        button.icon:SetTexture(a.icon or 134400)
        button.icon:SetDesaturated(a.outOfRange or false)
        local who = a.group and (TXT.gold .. a.spell .. "|r"
            .. ((a.subgroup or 0) > 0 and (" " .. TXT.grey .. "(group " .. a.subgroup .. ")|r") or "")) or Util.UnitLabel(a.unit)
        if a.outOfRange then who = who .. " " .. TXT.far .. "(far)|r" end
        button.who:SetText(who)
        button.more:SetText(a.group and "Whole party" or a.spell)
    else
        -- All set: only your supplies, inside a grey outline.
        button.who:SetText("")
        button.more:SetText("")
        QB:ShowCounts(ns.Supplies and ns.Supplies.InfoItems() or {})
    end
    button.icon:SetShown(a and true or false)
    button.who:SetShown(a and true or false)
    button.more:SetShown(a and true or false)
    button.counts:SetShown(not a)
    button.allset:Hide()
    button:SetAlpha(1)
    button.more:SetTextColor(TXT.sub[1], TXT.sub[2], TXT.sub[3])
    if button.lock:IsShown() then button.lock:Hide() QB:LockRoom() end

    -- Box under the button with the icons of what comes next.
    local pending = a and math.max(QB.Pending(a.waiting), 1) or 0
    QB:ShowQueue(a and QB.Queue(lastScan, a) or {}, pending - 1)
    QB:SetLook(a and "normal" or "set")

    Reanchor()
    FitWidth()
    if not a and button.counts.items then QB:ShowCounts(button.counts.items) end  -- spread over the final width

    if not InCombatLockdown() then
        button:SetShown(db.shown and true or false)
    end
    ns.TargetBuff:Refresh()

    if GameTooltip:IsOwned(button) then QB.ShowTooltip(button) end
end

function QB.ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine("MageKit Quick Buff")
    local a = lastAction
    if a and (a.conjure or a.xp) then
        local verb = "Click: "
        GameTooltip:AddLine(verb .. a.spell, 1, 1, 1)
    elseif a then
        local target = a.group and ("the group of " .. Util.UnitLabel(a.unit) .. " (" .. (a.groupSize or 0) .. " need it)")
            or Util.UnitLabel(a.unit)
        local verb = "Click: "
        GameTooltip:AddLine(verb .. a.spell .. " on " .. target, 1, 1, 1)
    else
        GameTooltip:AddLine("Everyone has their buffs.", 0.6, 1, 0.6)
    end
    if a and (a.conjure or a.xp) and (a.waiting or 0) == 0 then
        GameTooltip:AddLine("Everyone has their buffs.", 0.6, 1, 0.6)
    end
    local cursed = lastScan and lastScan.cursed or {}
    if #cursed > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Cursed (" .. #cursed .. "):", 1, 0.82, 0)
        for _, m in ipairs(cursed) do
            local note = m.inRange == false and " |cffff5555out of range|r" or ""
            GameTooltip:AddLine("  " .. Util.UnitLabel(m.unit) .. " |cff999999" .. m.curse .. "|r" .. note)
        end
    end
    for _, e in ipairs(lastScan or {}) do
        if #e.missing > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(e.spell .. " missing (" .. #e.missing .. "):", 1, 0.82, 0)
            for _, m in ipairs(e.missing) do
                local note = ""
                if m.inRange == false then note = " |cffff5555out of range|r" end
                GameTooltip:AddLine("  " .. Util.UnitLabel(m.unit) .. note)
            end
        end
    end
    if lastScan and lastScan.byMemory then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("The game hides buffs here. Going by what you cast.", 1, 0.82, 0)
    end
    if ns.Supplies then ns.Supplies.AddTooltip(GameTooltip) end
    if ns.XP then ns.XP.AddTooltip(GameTooltip) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Right-click: options", 0.6, 0.6, 0.6)
    if InCombatLockdown() then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("In combat: back after the fight.", 1, 0.5, 0.3)
    end
    GameTooltip:AddLine("Shift+drag: move.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- /magekit buffs: what the game lets Quick Buff see here.
function QB.Report()
    local db = ns.db
    local units, hidden = UnitList(db), 0
    for _, u in ipairs(units) do if BuffTags(u).__unknown then hidden = hidden + 1 end end
    local _, kind = IsInInstance()
    local ctx = ns.Context()
    Util.Print(("Now: %s (instance: %s). %d people checked, buffs hidden on %d%s."):format(ns.CONTEXT_LABELS[ctx],
        tostring(kind), #units, hidden, QB.Restricted() and ", the game says buffs are hidden here" or ""))
    if ctx == "group" then Util.Print("Healer in the group: " .. (ns.HasHealer() and "yes" or "no")) end
    local scan = QB:Scan()
    local on = {}
    for _, e in ipairs(scan) do on[#on + 1] = ("%s: %d missing"):format(e.spell, #e.missing) end
    Util.Print(#on > 0 and table.concat(on, ", ") or "No buffs are ticked for here.")
    local a = QB:PickAction(scan)
    Util.Print("Next click: " .. (a and (a.spell .. " on " .. Util.UnitLabel(a.unit)) or "nothing"))
end

function QB:Create()
    local db = ns.db
    button = CreateFrame("Button", BUTTON_NAME, UIParent,
        BackdropTemplateMixin and "SecureActionButtonTemplate, BackdropTemplate" or "SecureActionButtonTemplate")
    button:SetSize(db.width, HEIGHT)
    button.h = HEIGHT
    button:SetPoint(db.point[1], UIParent, db.point[3], db.point[4], db.point[5])
    button:SetFrameStrata("MEDIUM")
    -- Up only, and useOnKeyDown=false so newer clients do not wait for a key-down click.
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    -- Right-click never casts (an empty macro); PostClick opens the options instead.
    button:SetAttribute("type2", "macro")
    button:SetAttribute("macrotext2", "")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForDrag("LeftButton")

    -- Glass: a rounded, see-through panel with a soft shadow, no outline.
    -- In combat tints it; All set swaps the panel for a thin grey outline.
    button.panel = Glass.Panel(button)
    button.sheen = button:CreateTexture(nil, "BORDER")      -- faint light along the top edge
    button.sheen:SetTexture("Interface\\Buttons\\WHITE8x8")
    button.sheen:SetPoint("TOPLEFT", Glass.RADIUS, 0)
    button.sheen:SetPoint("TOPRIGHT", -Glass.RADIUS, 0)
    button.sheen:SetHeight(1)
    button.halo = Glass.Halo(button)
    button.outline = Glass.Outline(button)
    button.hover = Glass.Panel(button, "HIGHLIGHT")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.icon = icon
    Glass.RoundIcon(button, icon)

    -- All set: the words in the middle of the box...
    local allset = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    allset:SetPoint("CENTER")
    allset:SetText("All set")
    allset:SetTextColor(TXT.set[1], TXT.set[2], TXT.set[3])
    allset:Hide()
    button.allset = allset

    -- All set shows Gem | Water | Food in the box, each part a button (see ShowCounts).
    local counts = CreateFrame("Frame", nil, button, BackdropTemplateMixin and "BackdropTemplate" or nil)
    counts:SetAllPoints(button)
    counts:Hide()
    counts.slots = {}
    button.counts = counts

    local who = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    who:SetJustifyH("LEFT")
    who:SetWordWrap(false)
    button.who = who

    local more = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    more:SetJustifyH("LEFT")
    more:SetWordWrap(false)
    more:SetTextColor(TXT.sub[1], TXT.sub[2], TXT.sub[3])
    button.more = more

    -- In combat: a lock inside the box, on the right.
    local lock = button:CreateTexture(nil, "OVERLAY")
    lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
    lock:SetSize(16, 16)
    lock:Hide()
    button.lock = lock

    -- Small box under the button: how many more things are waiting.
    local queue = CreateFrame("Frame", nil, button, BackdropTemplateMixin and "BackdropTemplate" or nil)
    queue:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, 0)
    queue:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, 0)
    queue:SetHeight(QUEUE_ICON + 4)
    queue.panel = Glass.Panel(queue)
    queue.panel:SetRound(false, true)
    queue.panel:SetColors(Glass.colors.under, nil, QUEUE_ICON + 4)
    queue.line = queue:CreateTexture(nil, "BORDER")        -- thin line where it joins the box
    queue.line:SetTexture("Interface\\Buttons\\WHITE8x8")
    queue.line:SetPoint("TOPLEFT")
    queue.line:SetPoint("TOPRIGHT")
    queue.line:SetHeight(1)
    queue.line:SetVertexColor(1, 1, 1, 0.08)
    queue.text = queue:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    queue.text:SetTextColor(TXT.queue[1], TXT.queue[2], TXT.queue[3])
    queue.icons = {}
    queue:Hide()
    button.queue = queue

    QB:LayoutInner()
    QB:SetLook("normal")
    -- Theme: a strip on top, lights under the box (or the waiting row), falling bits.
    ns.Theme.Decorate(button, { lights = true, flakes = 9, figure = 28, paint = function()
        queue.panel:SetColors(Glass.Colors(button).under, nil, QUEUE_ICON + 4)
        QB:SetLook(button.look)
    end })

    -- Shift+drag moves it (plain drags do nothing, so it can't be moved by accident).
    -- Moving a pinned button unpins it where you drop it.
    button:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not (IsShiftKeyDown and IsShiftKeyDown()) then return end
        if ns.db.anchor == "party" then
            ns.db.anchor = "free"
            Reanchor(true)
        end
        self.moving = true
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.point = { p, "UIParent", rp, x, y }
    end)
    -- Re-check right before the cast so the click always goes to the current best target.
    button:SetScript("PreClick", function(_, mouseButton)
        if not InCombatLockdown() then QB:Refresh() end
        -- In combat the button does nothing, and right-click opens the options.
        Clicked(mouseButton ~= "RightButton" and not InCombatLockdown() and lastAction or nil)
    end)
    button:SetScript("PostClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ns.Options:Open("Quick Buff")
            return
        end
        C_Timer.After(0.3, function() QB:Refresh() end)
    end)
    button:SetScript("OnEnter", QB.ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.button = button
end

-- Fills the box under the button with icons, left to right, then "+N more".
function QB:ShowQueue(list, extra)
    local q = button.queue
    q.list = list
    for _, ic in ipairs(q.icons) do ic:Hide(); ic.count:Hide() end
    if #list == 0 or (extra or 0) <= 0 then q:Hide() QB:FitHalo() return end
    q.text:SetText("+" .. extra .. " more")
    local width = Get(button, "GetWidth") or 100
    local textW = (Get(q.text, "GetStringWidth") or 40) + 6
    local fit = math.max(0, math.floor((width - 4 - textW) / (QUEUE_ICON + 2)))
    local shown = math.min(#list, fit)
    for i = 1, shown do
        local ic = q.icons[i]
        if not ic then
            ic = q:CreateTexture(nil, "ARTWORK")
            ic:SetSize(QUEUE_ICON, QUEUE_ICON)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            Glass.RoundIcon(q, ic)
            ic.count = q:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
            ic.count:SetPoint("BOTTOMRIGHT", ic, "BOTTOMRIGHT", 1, -1)
            q.icons[i] = ic
        end
        ic:ClearAllPoints()
        ic:SetPoint("LEFT", q, "LEFT", 3 + (i - 1) * (QUEUE_ICON + 2), 0)
        ic:SetTexture(list[i].icon or 134400)
        ic:SetDesaturated(false)
        ic:Show()
        ic.count:SetText(list[i].count > 1 and list[i].count or "")
        ic.count:Show()
    end
    q.text:ClearAllPoints()
    q.text:SetPoint("LEFT", q, "LEFT", 5 + shown * (QUEUE_ICON + 2), 0)
    q.text:Show()
    q:SetAlpha(1)
    q:Show()
    QB:FitHalo()
end

-- In combat the game freezes the button, so it keeps casting what it had ready
-- at the pull; a faint red tint says it can't follow changes until combat ends,
-- when Refresh sets it up again.
-- Lays the supplies out in equal parts across the strip under the box
-- (Gem | Water | Food): a small icon and its count. Each part is its own button: a click conjures that supply.
local function NewSlot(counts)
    local slot = CreateFrame("Button", nil, counts, "SecureActionButtonTemplate")
    slot:RegisterForClicks("AnyUp")
    slot:SetAttribute("useOnKeyDown", false)
    slot:SetAttribute("type2", "macro")
    slot:SetAttribute("macrotext2", "")
    slot:RegisterForDrag("LeftButton")
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Glass.RoundIcon(slot, slot.icon)
    slot.text = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slot.text:SetPoint("LEFT", slot.icon, "RIGHT", 3, 0)
    local hl = slot:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    slot.hl = hl
    slot.divider = slot:CreateTexture(nil, "OVERLAY")
    slot.divider:SetPoint("TOPLEFT", 0, -3)
    slot.divider:SetPoint("BOTTOMLEFT", 0, 3)
    slot.divider:SetWidth(1)
    slot.divider:SetColorTexture(1, 1, 1, 0.07)
    -- Right-click, Shift+drag and the tooltip work like on the rest of the box.
    slot:SetScript("PostClick", function(_, mouseButton)
        if mouseButton == "RightButton" then ns.Options:Open("Quick Buff") return end
        C_Timer.After(0.3, function() QB:Refresh() end)
    end)
    slot:SetScript("OnDragStart", function() local f = button:GetScript("OnDragStart") if f then f(button) end end)
    slot:SetScript("OnDragStop", function() local f = button:GetScript("OnDragStop") if f then f(button) end end)
    slot:SetScript("OnEnter", function() QB.ShowTooltip(button) end)
    slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return slot
end

function QB:ShowCounts(items)
    if InCombatLockdown() then return end   -- the parts are secure buttons
    local counts = button.counts
    local width = Get(button, "GetWidth") or 100
    local slotW = width / math.max(#items, 1)
    local size = math.min(button.h or HEIGHT, HEIGHT) - 12
    for i, it in ipairs(items) do
        local slot = counts.slots[i]
        if not slot then
            slot = NewSlot(counts)
            counts.slots[i] = slot
        end
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", counts, "TOPLEFT", (i - 1) * slotW, 0)
        slot:SetPoint("BOTTOMLEFT", counts, "BOTTOMLEFT", (i - 1) * slotW, 0)
        slot:SetWidth(slotW)
        slot.divider:SetShown(i > 1)
        slot.icon:SetSize(size, size)
        slot.text:SetText(tostring(it.count))
        if it.low then slot.text:SetTextColor(TXT.low[1], TXT.low[2], TXT.low[3]) else slot.text:SetTextColor(TXT.main[1], TXT.main[2], TXT.main[3]) end
        -- Icon and number centered together in the part.
        local pair = size + 3 + (Get(slot.text, "GetStringWidth") or 0)
        slot.icon:ClearAllPoints()
        slot.icon:SetPoint("LEFT", slot, "LEFT", math.max(0, (slotW - pair) / 2), 0)
        slot.icon:SetTexture(it.icon)
        -- Water and food conjure on click; the gem only shows its count.
        local spell = it.key ~= "gem" and it.spell or nil
        slot:SetAttribute("type", spell and "spell" or nil)
        slot:SetAttribute("spell", spell)
        slot.hl:SetShown(spell and true or false)
        slot.key = it.key
        slot:Show()
    end
    for i = #items + 1, #counts.slots do counts.slots[i]:Hide() end
    counts.items = items
end

-- Combat: when something was still to do, the box stays as it was, greyed out with a lock and "In combat", and the
-- click does nothing until the fight ends (the game won't let it follow changes).
-- All set stays as it is. Called from PLAYER_REGEN_DISABLED, the last moment the
-- button can still be changed.
function QB:SetCombat(inCombat)
    if not button then return end
    if not inCombat then
        button.allset:SetText("All set")
        button.allset:SetTextColor(TXT.set[1], TXT.set[2], TXT.set[3])
        return   -- Refresh after combat sets everything up again
    end
    if not lastAction then return end
    if not InCombatLockdown() then SetCast(nil) end
    -- The actions stay in view, greyed out, with a lock and "In combat" under the name.
    button.icon:SetDesaturated(true)
    button.more:SetText("In combat")
    button.more:SetTextColor(TXT.combat[1], TXT.combat[2], TXT.combat[3])
    button.lock:Show()
    QB:LockRoom()
    local q = button.queue
    for _, ic in ipairs(q.icons) do ic:SetDesaturated(true) end
    q:SetAlpha(0.6)
    QB:SetLook("combat")
end

-- Glass look: "normal" (something to do), "set" (All set) or "combat".
-- Normal and In combat sit on a soft shadow (In combat only tints the panel).
-- All set has no fill at
-- all, only a thin grey outline around the counts.
function QB:SetLook(look)
    look = look or "normal"
    local col = Glass.Colors(button)
    local set = look == "set"
    local c = set and col.clear or col[look] or col.normal
    local bh = button.h or HEIGHT
    button.panel:SetColors(c[1], c[2], bh)
    local h = col.hover
    button.hover:SetColors({ h[1][1], h[1][2], h[1][3], 0.35 }, { h[2][1], h[2][2], h[2][3], 0.35 }, bh)
    local g = col.shadow   -- In combat keeps the plain shadow: no red glow
    button.halo:SetColor(g[1], g[2], g[3], g[4])
    button.halo:SetShown(not set)
    button.sheen:SetShown(not set)
    local sh = col.sheen
    button.sheen:SetVertexColor(sh[1], sh[2], sh[3], sh[4])
    local o = col.outlineSet
    button.outline:SetColor(o[1], o[2], o[3], o[4])
    button.outline:SetShown(set)
    button.look = look
    ns.Theme.SetLook(button.deco, look)
    QB:FitHalo()
end

-- The box joins the row under it (waiting icons or supplies) into one panel:
-- square corners where they meet, and the shadow / glow goes round both.
function QB:FitHalo()
    if not button then return end
    local below = button.queue:IsShown() and button.queue or nil
    -- The target button is a part of the box while it is out: one panel, one outline.
    local part, side = ns.TargetBuff.Part()
    local l, r = side == "LEFT" and part or button, side == "RIGHT" and part or button
    if button.joinL ~= l or button.joinR ~= r or button.joinB ~= below then
        button.joinL, button.joinR, button.joinB = l, r, below
        button.panel:Stretch(l, r)
        button.outline:Stretch(l, r)
        button.sheen:SetPoint("TOPLEFT", l, "TOPLEFT", Glass.RADIUS, 0)
        button.sheen:SetPoint("TOPRIGHT", r, "TOPRIGHT", -Glass.RADIUS, 0)
        button.hover:SetRound(true, not below, nil, side)
    end
    button.panel:SetRound(true, not below, side)
    if InCombatLockdown() then return end
    if part then part.halo:SetShown(below ~= nil) end   -- it sticks out over what hangs below: its own shadow
    button.halo:ClearAllPoints()
    button.halo:SetPoint("TOPLEFT", below and button or l, "TOPLEFT")
    button.halo:SetPoint("BOTTOMRIGHT", below or r, "BOTTOMRIGHT")
    ns.Theme.Below(button.deco, below or button)
end

-- Icon and text positions follow the button height.
function QB:LayoutInner()
    local h = button.h or HEIGHT
    local pad = h < HEIGHT and 3 or 4
    local iconSize = h - pad * 2
    button.icon:ClearAllPoints()
    button.icon:SetPoint("LEFT", pad, 0)
    button.icon:SetSize(iconSize, iconSize)
    button.who:ClearAllPoints()
    button.who:SetPoint("TOPLEFT", button.icon, "TOPRIGHT", 6, -1)
    button.who:SetPoint("RIGHT", -4, 0)
    button.more:ClearAllPoints()
    button.more:SetPoint("BOTTOMLEFT", button.icon, "BOTTOMRIGHT", 6, 1)
    button.more:SetPoint("RIGHT", -4, 0)
    local lockSize = math.min(16, h - pad * 2)
    button.lock:SetSize(lockSize, lockSize)
    button.lock:ClearAllPoints()
    button.lock:SetPoint("RIGHT", -pad - 2, 0)
    QB:LockRoom()
end

-- While locked the texts stop short of the lock on the right.
function QB:LockRoom()
    local right = button.lock:IsShown() and -((button.lock:GetWidth() or 16) + 8) or -4
    button.who:SetPoint("RIGHT", right, 0)
    button.more:SetPoint("RIGHT", right, 0)
end

function QB:ApplyLayout()
    if not button or InCombatLockdown() then return end
    local db = ns.db
    button.h = nil   -- FitWidth sets the height for solo / group
    self:LayoutInner()
    Reanchor(true)
    self:Refresh()
end
