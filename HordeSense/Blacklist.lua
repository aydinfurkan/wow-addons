local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local GRACE, Gradient, NO_DETAILS, Print, RemoteList, Safe, Send, Usable, seen = ns.GRACE, ns.Gradient, ns.NO_DETAILS, ns.Print, ns.RemoteList, ns.Safe, ns.Send, ns.Usable, ns.seen

----------------------------------------------------------------------
-- Blacklist (kill on sight)
-- Players on the list get a red skull on their row, and a KOS banner with
-- its own sound when they come near you or a group member running
-- HordeSense spots them. The list lives in HordeSenseDB.blacklist, which
-- is saved per account, so every character shares it:
--   name -> { note, added, last (time()), count, zone, from }
-- The name is the full one, "Gorzak Skull": only that player matches.
-- An entry with a first name alone (typed that way, or saved before
-- 2.6.0) matches every player with that first name, as it always did.
----------------------------------------------------------------------
HS.KOS_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0:64:64:0:64:0:64:255:40:40|t"
-- the list entry a player falls under: its key, or nil
function HS.BLKey(name)
    local bl = db and db.blacklist
    if not bl or type(name) ~= "string" then return nil end
    if bl[name] then return name end
    -- names come the way the game writes them (typed ones go through
    -- BLNorm before they get here), so no tidying on this path: it runs
    -- for every row on every update
    local first = ns.First(name)
    if first ~= name and bl[first] then return first end
    return nil
end
function HS.IsKos(name) return HS.BLKey(name) ~= nil end
local function BLEntry(name)
    local key = HS.BLKey(name)
    return key and db.blacklist[key] or nil, key
end
HS.BLEntry = BLEntry

local NOTE_MAX = 100   -- bytes; keeps one entry inside one addon message

-- "gorzak" -> "Gorzak", "gorzak skull" -> "Gorzak Skull" (the way the game
-- writes names); realm dropped. A surname the game or the user wrote with
-- capitals of its own ("McDuff") keeps them.
local function Cap(word, lowerRest)
    local first, rest = word:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
    if not first then return nil end
    return first:upper() .. (lowerRest and rest:lower() or rest)
end
function HS.BLNorm(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub('"', ""):match("^%s*(.-)%s*$"):match("^[^-]*")
    local first, sur = name:match("^(%S+)%s*(.-)%s*$")
    if not first or first == "?" then return nil end
    first = Cap(first, true)
    if not first then return nil end
    if sur == "" then return first end
    sur = sur:gsub("%s+", " ")
    if sur == sur:lower() or sur == sur:upper() then sur = sur:gsub("%S+", function(w) return Cap(w, true) or w end) end
    return first .. " " .. sur
end

-- notes go in addon messages and chat: no escape codes or separators
local function CleanNote(note)
    note = tostring(note or ""):gsub("[|%^~%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    if #note > NOTE_MAX then
        note = note:sub(1, NOTE_MAX):gsub("[\192-\255][\128-\191]*$", "")
    end
    return note
end

-- Settings page refresh (defined with the page further down)
local function Changed()
    if HS.BLRefresh then HS.BLRefresh() end
    if HS.HistRefresh then HS.HistRefresh() end
end

function HS.BLAdd(name, note, quiet)
    name = HS.BLNorm(name)
    if not name or not db then return end
    local e = db.blacklist[name]
    if e then
        e.note = CleanNote(note)
        if not quiet then Print(("note for %s saved"):format(name)) end
    else
        db.blacklist[name] = { note = CleanNote(note), added = time(), last = 0, count = 0 }
        if not quiet then
            Print(("|cffff4040%s|r added to your blacklist"):format(name))
            if ns.hasSurnames and not ns.HasSurname(name) then
                Print(('a first name alone matches every player called %s; for one player use the full name: /hs bl add "%s Surname"')
                    :format(name, name))
            end
        end
    end
    Changed()
end

function HS.BLRemove(name)
    name = HS.BLNorm(name)
    if not name or not db then return end
    if not db.blacklist[name] then
        local key = HS.BLKey(name)
        if key then
            Print(('%s is on your blacklist through the entry "%s", which matches every %s: /hs bl remove %s takes it off')
                :format(name, key, key, key))
        else
            Print(name .. " is not on your blacklist")
        end
        return
    end
    db.blacklist[name] = nil
    Print(name .. " removed from your blacklist")
    Changed()
end

function HS.BLClear()
    wipe(db.blacklist)
    Print("blacklist cleared")
    Changed()
end

function HS.BLCount()
    local n = 0
    for _ in pairs(db.blacklist) do n = n + 1 end
    return n
end

------------------------------------------------------------------
-- Popups: note box, remove, clear, add by name, group offer
------------------------------------------------------------------
local function EditBoxOf(dialog)
    if dialog.GetEditBox then
        local ok, eb = pcall(dialog.GetEditBox, dialog)
        if ok and eb then return eb end
    end
    return dialog.editBox or dialog.EditBox
end
local function DataOf(dialog, data) return data or dialog.data end
-- Enter in the box = the first button; Escape = close
local function EnterPressed(eb)
    local dialog = eb:GetParent()
    local info = dialog and dialog.which and StaticPopupDialogs[dialog.which]
    if info and info.OnAccept then info.OnAccept(dialog, dialog.data) end
    if dialog then dialog:Hide() end
end
local function EscapePressed(eb) local d = eb:GetParent() if d then d:Hide() end end

StaticPopupDialogs.HORDESENSE_BL_NOTE = {
    text = "HordeSense blacklist: |cffff4040%s|r\n\nNote (optional), for example where they ganked you:",
    button1 = SAVE or "Save", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = NOTE_MAX, editBoxWidth = 260,
    OnShow = function(self, data)
        local eb = EditBoxOf(self)
        local e = db.blacklist[DataOf(self, data) or ""]
        if eb then eb:SetText(e and e.note or "") eb:HighlightText() eb:SetFocus() end
    end,
    OnAccept = function(self, data)
        local eb = EditBoxOf(self)
        HS.BLAdd(DataOf(self, data), eb and eb:GetText() or "")
    end,
    EditBoxOnEnterPressed = EnterPressed, EditBoxOnEscapePressed = EscapePressed,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs.HORDESENSE_BL_REMOVE = {
    text = "Remove |cffff4040%s|r from your HordeSense blacklist?",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(self, data) HS.BLRemove(DataOf(self, data)) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs.HORDESENSE_BL_CLEAR = {
    text = "Remove all %s players from your HordeSense blacklist? This can't be undone.",
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() HS.BLClear() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs.HORDESENSE_BL_NAME = {
    text = "Add a player to your HordeSense blacklist.\n\nFull name (a first name alone matches everyone with it):",
    button1 = ACCEPT or "Next", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = 48,   -- first name and surname
    OnShow = function(self)
        local eb = EditBoxOf(self)
        if eb then eb:SetText("") eb:SetFocus() end
    end,
    OnAccept = function(self)
        local eb = EditBoxOf(self)
        local name = HS.BLNorm(eb and eb:GetText())
        -- the next box opens once this one has closed
        if name then C_Timer.After(0, function() HS.BLAskNote(name) end) end
    end,
    EditBoxOnEnterPressed = EnterPressed, EditBoxOnEscapePressed = EscapePressed,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs.HORDESENSE_BL_OFFER = {
    text = "|cffffd200%s|r wants to share their HordeSense blacklist with you: %s.\n\nAdd them to your list?",
    button1 = ACCEPT or "Accept", button2 = IGNORE or "Ignore",
    OnAccept = function(self, data) HS.BLMerge(DataOf(self, data)) end,
    timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function HS.BLAskNote(name)
    name = HS.BLNorm(name)
    if not name then return end
    StaticPopup_Show("HORDESENSE_BL_NOTE", name, nil, name)
end
function HS.BLAskRemove(name)
    name = HS.BLNorm(name)
    if name then StaticPopup_Show("HORDESENSE_BL_REMOVE", name, nil, name) end
end
function HS.BLAskClear()
    local n = HS.BLCount()
    if n == 0 then Print("your blacklist is empty") return end
    StaticPopup_Show("HORDESENSE_BL_CLEAR", n)
end
function HS.BLAskName() StaticPopup_Show("HORDESENSE_BL_NAME") end

------------------------------------------------------------------
-- Right-click on a row of the HordeSense list
------------------------------------------------------------------
local function Menu(owner, name)
    if MenuUtil and MenuUtil.CreateContextMenu then
        local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
            root:CreateTitle(name)
            local key = HS.BLKey(name)
            if key then
                root:CreateButton("Edit blacklist note", function() HS.BLAskNote(key) end)
                root:CreateButton("Remove from blacklist", function() HS.BLAskRemove(key) end)
            else
                root:CreateButton("Add to blacklist", function() HS.BLAskNote(name) end)
            end
        end)
        if ok then return end
    end
    -- clients without the context menu: go straight to the box
    local key = HS.BLKey(name)
    if key then HS.BLAskRemove(key) else HS.BLAskNote(name) end
end

HS.BLMenu = Menu

function HS.RowMenu(r)
    r:EnableMouse(true)
    r:SetScript("OnMouseUp", function(self, button)
        local name = self.hsName
        if button == "RightButton" and name and name ~= "?" then Menu(self, name) end
    end)
    r:SetScript("OnEnter", function(self)
        local name = self.hsName
        if not name or name == "?" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local e = BLEntry(name)
        if e then
            GameTooltip:AddLine(HS.KOS_ICON .. " " .. name .. ": on your blacklist", 1, 0.3, 0.3)
            if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
        else
            GameTooltip:AddLine(name, 1, 1, 1)
        end
        GameTooltip:AddLine("Right-click: blacklist", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------
-- KOS banner: below the "targeted by" one, with the note under it
------------------------------------------------------------------
local banner = CreateFrame("Frame", "HordeSenseKosBanner", UIParent)
banner:SetSize(620, 58)
banner:SetPoint("TOP", UIParent, "TOP", 0, -246)
banner:SetFrameStrata("HIGH")
banner:EnableMouse(false)
banner:Hide()
local left = banner:CreateTexture(nil, "BACKGROUND")
left:SetPoint("TOPLEFT")
left:SetPoint("BOTTOMRIGHT", banner, "BOTTOM")
Gradient(left, 0.25, 0, 0, 0, 0.35, 0, 0, 0.9)
local right = banner:CreateTexture(nil, "BACKGROUND")
right:SetPoint("TOPLEFT", banner, "TOP")
right:SetPoint("BOTTOMRIGHT")
Gradient(right, 0.35, 0, 0, 0.9, 0.25, 0, 0, 0)
local line = banner:CreateTexture(nil, "ARTWORK")
line:SetHeight(2)
line:SetPoint("TOPLEFT", 120, 0)
line:SetPoint("TOPRIGHT", -120, 0)
line:SetColorTexture(1, 0.15, 0.1, 0.9)
local main = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
main:SetPoint("TOP", 0, -9)
main:SetTextColor(1, 0.82, 0.78)
pcall(main.SetShadowOffset, main, 2, -2)
local sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
sub:SetPoint("TOP", main, "BOTTOM", 0, -6)
sub:SetWidth(580)
sub:SetWordWrap(false)
sub:SetTextColor(0.92, 0.92, 0.92)
local HOLD, FADE = 4, 1
local shownAt = 0
banner:SetScript("OnUpdate", function(self)
    local t = GetTime() - shownAt
    if t >= HOLD + FADE then self:Hide() return end
    self:SetAlpha(t < 0.15 and (t / 0.15) or (t > HOLD and (1 - (t - HOLD) / FADE)) or 1)
end)

local function ClassName(classTag, class)
    if class then return class end
    if not classTag then return nil end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[classTag] or (classTag:sub(1, 1) .. classTag:sub(2):lower())
end

-- hit = { name, level, class, classTag, sender }
function HS.ShowKosBanner(hit, more)
    local name = hit.name
    local c = hit.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[hit.classTag]
    local shown = c and ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, name) or name
    local info = {}
    local cls = ClassName(hit.classTag, hit.class)
    if cls then info[#info + 1] = cls end
    info[#info + 1] = (Usable(hit.level) and hit.level > 0) and hit.level or "??"
    local msg = ("%s KOS: %s (%s) %s"):format(HS.KOS_ICON, shown, table.concat(info, " "),
        hit.sender and ("spotted by " .. hit.sender) or "is nearby")
    if more and more > 0 then msg = msg .. ("  +%d more"):format(more) end
    local e = BLEntry(name)
    local note = e and e.note or ""
    main:SetText(msg)
    sub:SetText(note ~= "" and ('"' .. note .. '"') or "")
    banner:SetHeight(note ~= "" and 58 or 38)
    shownAt = GetTime()
    banner:SetAlpha(0)
    banner:Show()
    local id = db.kosSoundId or 8459
    -- spotted by my party: silent unless party sightings have sound on
    if id ~= 0 and (not hit.sender or db.partyAlert) then PlaySound(id, "Master") end
end

-- a chat line for each, since the banner shows only the first
local function KosLine(hit)
    local e = BLEntry(hit.name)
    local note = e and e.note or ""
    Print(("|cffff4040KOS|r %s %s%s"):format(hit.name, hit.sender and ("spotted by " .. hit.sender) or "is nearby",
        note ~= "" and (": " .. note) or ""))
end

------------------------------------------------------------------
-- Who on the list is near: my own sightings first, then my group's.
-- Twice a second, and nothing at all while the list is empty.
------------------------------------------------------------------
local near = {}    -- name -> last time they were near (GetTime)
local fresh = {}   -- reused: hits that just came near
local mineNow = {} -- reused: listed players handled this round (mine first, then my group's)
local stamp = 0
-- name is the player's own (full) name; e the list entry they fall under
local function Present(name, e, now, level, class, classTag, sender)
    -- the same player under the first name alone (an older version's
    -- report, a surname read late) is still the same encounter
    local key = name
    if not near[name] then
        for k in pairs(near) do
            if ns.SameName(k, name) then key = k break end
        end
    end
    local last = near[key]
    if key ~= name and ns.HasSurname(name) then near[key] = nil key = name end
    near[key] = now
    if last and now - last <= db.memory then return end
    -- a new encounter: it counts, and it alerts
    e.count = (e.count or 0) + 1
    e.last = time()
    local zone = GetZoneText and GetZoneText()
    e.zone = (Usable(zone) and zone ~= "") and zone or nil
    e.by = sender
    fresh[#fresh + 1] = { name = name, level = level, class = class, classTag = classTag, sender = sender }
end

function HS.KosTick()
    local bl = db and db.blacklist
    if not bl or not next(bl) or not HS.On() then return end
    local now = GetTime()
    wipe(fresh)
    wipe(mineNow)
    for _, e in pairs(seen) do
        local name = e.name
        if name and name ~= "?" and not e.fake and (e.unit or now - (e.lastTarget or 0) <= GRACE) then
            local entry = BLEntry(name)
            if entry then
                local d = e.details or NO_DETAILS
                mineNow[#mineNow + 1] = name
                Present(name, entry, now, d.level, d.class, d.classTag, nil)
            end
        end
    end
    for _, r in ipairs(RemoteList()) do
        for _, name in ipairs(r.names) do
            local entry = BLEntry(name)
            if entry and near[name] ~= now then
                -- the same player I see myself or another member already
                -- reported, shared without the surname (an older
                -- HordeSense): not a second encounter
                local dup = false
                for i = 1, #mineNow do
                    if ns.SameName(mineNow[i], name) then dup = true break end
                end
                if not dup then
                    mineNow[#mineNow + 1] = name
                    local st = r.stats and r.stats[name] or NO_DETAILS
                    Present(name, entry, now, st.level, nil, st.classTag, r.sender)
                end
            end
        end
    end
    -- forget who left, now and then
    if now - stamp > 10 then
        stamp = now
        for name, t in pairs(near) do
            if now - t > db.memory then near[name] = nil end
        end
    end
    if #fresh == 0 then return end
    Changed()
    if not db.kosAlert then return end
    for i = 1, #fresh do KosLine(fresh[i]) end
    HS.ShowKosBanner(fresh[1], #fresh - 1)
end
C_Timer.NewTicker(0.5, function() Safe("blacklist", HS.KosTick) end)

-- /hs test kos: the banner with a made-up player and note
function HS.RunKosTest()
    HS.ShowKosBanner({ name = "Test Orc", level = 60, classTag = "ROGUE" }, 0)
    sub:SetText('"camped me at the Crossroads (test)"')
    banner:SetHeight(58)
end

------------------------------------------------------------------
-- "Send my list": offered to my party/raid in a few addon messages,
--   1;faction;bl;id;part;parts;Name~note^Name~note
-- Each member gets a popup and chooses to accept or ignore it.
------------------------------------------------------------------
local sending = false
function HS.BLSend()
    if not (IsInGroup and IsInGroup()) then Print("join a party or raid to send your blacklist") return end
    if sending then Print("still sending your blacklist, one moment") return end
    local entries = {}
    for name, e in pairs(db.blacklist) do
        -- test players (the page's Test button) never go to the group
        if not e.test then entries[#entries + 1] = name .. "~" .. CleanNote(e.note) end
    end
    if #entries == 0 then Print("your blacklist is empty") return end
    table.sort(entries)
    local id = tostring(math.random(100000, 999999))
    local head = ("1;%s;bl;%s;00;00;"):format(db.faction, id)
    local room = 255 - #head
    local parts, cur = {}, ""
    for _, entry in ipairs(entries) do
        if cur ~= "" and #cur + 1 + #entry > room then parts[#parts + 1] = cur cur = "" end
        cur = (cur == "") and entry or (cur .. "^" .. entry)
    end
    parts[#parts + 1] = cur
    if #parts > 99 then Print("your blacklist is too long to send in one go") return end
    -- one message a second, inside the game's addon message limit
    sending = true
    for i, part in ipairs(parts) do
        C_Timer.After((i - 1) * 1, function()
            Send(("1;%s;bl;%s;%d;%d;%s"):format(db.faction, id, i, #parts, part))
            if i == #parts then sending = false end
        end)
    end
    Print(("offering your blacklist (%d players) to your group; each member chooses to accept it or not")
        :format(#entries))
end

local incoming = {}   -- sender -> { id, total, got, parts }
function HS.OnBlacklistChunk(sender, msg)
    local faction, id, part, total, body = msg:match("^1;([^;]*);bl;(%w+);(%d+);(%d+);(.*)$")
    if not faction or faction ~= db.faction then return end
    part, total = tonumber(part), tonumber(total)
    if not part or not total or total < 1 or total > 99 or part < 1 or part > total then return end
    local t = incoming[sender]
    if not t or t.id ~= id then
        t = { id = id, total = total, got = 0, parts = {} }
        incoming[sender] = t
    end
    if t.parts[part] then return end
    t.parts[part] = body
    t.got = t.got + 1
    if t.got < t.total then return end
    incoming[sender] = nil
    local list, count, new = {}, 0, 0
    for i = 1, t.total do
        for entry in (t.parts[i] or ""):gmatch("[^%^]+") do
            local name, note = entry:match("^([^~]+)~?(.*)$")
            name = HS.BLNorm(name)
            if name and not list[name] and count < 500 then
                list[name] = note or ""
                count = count + 1
                if not db.blacklist[name] then new = new + 1 end
            end
        end
    end
    if count == 0 then return end
    if new == 0 then
        Print(("%s shared their blacklist; you already have all %d players"):format(sender, count))
        return
    end
    local what = ("%d players, %d new to you"):format(count, new)
    StaticPopup_Show("HORDESENSE_BL_OFFER", sender, what, { from = sender, list = list })
end

-- Accepted: add the players I don't have yet (my own notes stay)
function HS.BLMerge(data)
    if not data or not data.list then return end
    local added = 0
    for name, note in pairs(data.list) do
        if not db.blacklist[name] then
            db.blacklist[name] = { note = CleanNote(note), added = time(), last = 0, count = 0, from = data.from }
            added = added + 1
        end
    end
    Print(("added %d players from %s's blacklist"):format(added, data.from or "?"))
    Changed()
end

------------------------------------------------------------------
-- /hs bl ...
------------------------------------------------------------------
local function TargetName()
    if not UnitExists("target") then return nil end
    local isPlayer = UnitIsPlayer("target")
    if not Usable(isPlayer) or not isPlayer then return nil end
    local me = UnitIsUnit("target", "player")
    if Usable(me) and me then return nil end
    return ns.UnitFull("target")
end

-- is this full name one we have met?
local function KnownFull(full)
    if ns.UnitFull("target") == full then return true end
    for _, e in pairs(seen) do if e.name == full then return true end end
    local list = db.history
    if list then
        for i = #list, math.max(1, #list - 300), -1 do
            if list[i].name == full then return true end
        end
    end
    return false
end

function HS.BLSlash(rest)
    local sub, args = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    sub = (sub or ""):lower()
    if sub == "add" then
        -- a full name goes in quotes, so the note can follow it:
        -- /hs bl add "Gorzak Skull" camper
        local name, note = args:match('^"([^"]+)"%s*(.-)$')
        if not name then
            -- without quotes: two words are the name when a player we know
            -- (near now, targeted, or in the history) is called that
            local two, rest2 = args:match("^(%S+%s+%S+)%s*(.-)$")
            local full = two and HS.BLNorm(two)
            if full and KnownFull(full) then name, note = full, rest2 end
        end
        if not name then name, note = args:match("^(%S+)%s*(.-)$") end
        name = HS.BLNorm(name) or TargetName()
        if not name then Print('target a player, or type /hs bl add Name (note), or /hs bl add "First Surname" (note)') return end
        if note and note ~= "" then HS.BLAdd(name, note) else HS.BLAskNote(name) end
    elseif sub == "remove" or sub == "rm" or sub == "del" or sub == "delete" then
        -- no note here: everything typed is the name
        local name = HS.BLNorm((args:gsub('"', ""))) or TargetName()
        if not name then Print("target a player, or type /hs bl remove Name") return end
        HS.BLRemove(name)
    elseif sub == "list" then
        local names = {}
        for name in pairs(db.blacklist) do names[#names + 1] = name end
        table.sort(names)
        Print(#names == 0 and "your blacklist is empty"
            or ("blacklist (%d): %s"):format(#names, table.concat(names, ", ")))
    elseif sub == "send" then
        HS.BLSend()
    elseif sub == "clear" then
        HS.BLAskClear()
    elseif sub == "" or sub == "show" then
        if HS.OpenBlacklist then HS.OpenBlacklist() end
    else
        Print('/hs bl | bl add [Name or "First Surname"] [note] | bl remove [Name] | bl list | bl send | bl clear')
    end
end
