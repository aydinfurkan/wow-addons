-- MageKit Scrolls: right-click an untranslated scroll in your bags to cast
-- Comprehend Scroll on it, and hold Alt to light up every untranslated scroll
-- in your bags.
--
-- How the right-click works: when the game shows the tooltip of a bag slot
-- (GameTooltip:SetBagItem) that holds an untranslated scroll, a secure button
-- is laid over that slot. Its right-click casts Comprehend Scroll and, while
-- the spell waits for an item, the secure code targets that bag slot
-- ("target-bag" / "target-slot"). Every other click (left, with a modifier,
-- or a right-click while a merchant, bank or mailbox is open) is handed to the
-- bag slot's own button, and a drag picks the scroll up, so the slot works as
-- usual. (The button can't let clicks fall through by itself: on Forever
-- SetPassThroughButtons is protected, and calling it got MageKit blocked.)
-- Secure buttons can't move in combat, so the button goes away when combat
-- starts and the bags behave as normal until it ends.
local _, ns = ...
local Util = ns.Util
local Readable = Util.Readable

local Scrolls = {}
ns.Scrolls = Scrolls

Scrolls.SPELL = 1296017   -- Comprehend Scroll

-- The 17 untranslated scrolls ("Scroll: ..." with a scrambled name) and the
-- Comprehension skill each one needs.
Scrolls.ITEMS = {
    [211780] = 1,   -- KWYJIBO
    [211785] = 1,   -- CWAL
    [211786] = 1,   -- CHAP BALK WELLES
    [211787] = 1,   -- LOWER PING WHOMEVER
    [211784] = 15,  -- WUBBA WUBBA
    [211853] = 15,  -- VOCE WELL
    [211854] = 15,  -- OMIT KESA
    [211855] = 15,  -- STHENIC LUNATE
    [213543] = 50,  -- UPDOG
    [213544] = 50,  -- TOPAZ YORAK
    [213545] = 50,  -- PEATCHY ATTAX
    [213546] = 50,  -- SHOOBEEDOOP
    [213547] = 50,  -- THAW WORDS
    [281015] = 175, -- DOST OREM
    [281016] = 175, -- FORGOT HOOF THUD
    [281017] = 175, -- KEEP CLEF FOCI
    [281018] = 175, -- RARE SERVICHI RADAR
}
-- The game's own line on every untranslated scroll (English clients), to catch
-- one that isn't in the list above.
Scrolls.TOOLTIP_LINE = "decipher this with their Comprehension skill"
-- and its skill line ("Requires Comprehension (15)"), in English too
Scrolls.TOOLTIP_SKILL = "Comprehension"

Scrolls.DEFAULTS = {
    enabled = true,
    rightClick = true,   -- right-click a scroll in your bags to comprehend it
    altGlow = true,      -- hold Alt to light up untranslated scrolls
    hint = true,         -- "Right-click: Comprehend Scroll" on the scroll's tooltip
    color = { .70, .45, 1 },
}

local function db() return ns.db and ns.db.scrolls end
local function On() local d = db() return d and d.enabled end

-- ---------------------------------------------------------------------------
-- Reading the bags
-- ---------------------------------------------------------------------------

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function ItemAt(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
end

-- Not in the list: does the game's tooltip say it's one? (cached per item id)
local byTooltip = {}
local function TooltipSaysScroll(bag, slot, id)
    if byTooltip[id] ~= nil then return byTooltip[id] end
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    local found = false
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if Readable(t) and type(t) == "string"
            and (t:find(Scrolls.TOOLTIP_LINE, 1, true) or t:find("^%S+ " .. Scrolls.TOOLTIP_SKILL .. " %(%d+%)")) then
            found = true
            break
        end
    end
    byTooltip[id] = found
    return found
end

-- Is the item in this bag slot an untranslated scroll? Returns its item id.
function Scrolls.IsScroll(bag, slot)
    if bag == nil or slot == nil then return nil end
    local ok, id = pcall(ItemAt, bag, slot)
    if not ok or not Readable(id) or not id then return nil end
    if Scrolls.ITEMS[id] or TooltipSaysScroll(bag, slot, id) then return id end
    return nil
end

-- Every untranslated scroll in your bags: { { bag, slot, id }, ... }
function Scrolls.Find()
    local list = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local id = Scrolls.IsScroll(bag, slot)
            if id then list[#list + 1] = { bag = bag, slot = slot, id = id } end
        end
    end
    return list
end

-- Do you know Comprehend Scroll? (by id, or by its name in your spellbook)
function Scrolls.Known()
    if Util.KnowsAny({ Scrolls.SPELL }) then return true end
    local name = Util.SpellNameIcon(Scrolls.SPELL)
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info then return true end
    end
    return false
end

-- Should a right-click try it? Any mage: Forever doesn't reliably say a
-- Comprehension skill spell is known, and a wrong "no" left right-click doing
-- nothing. A mage who hasn't learned it yet gets the game's own error.
function Scrolls.CanTry()
    if Scrolls.Known() then return true end
    if not UnitClass then return false end
    local _, class = UnitClass("player")
    return class == "MAGE"
end

-- The bag and slot an item button shows (default bags, Baganator and most bag
-- addons build their buttons the same way).
function Scrolls.ButtonSlot(btn)
    if not btn then return nil end
    local bag
    if btn.GetBagID then
        local ok, b = pcall(btn.GetBagID, btn)
        if ok then bag = b end
    end
    if bag == nil and btn.GetParent then
        local parent = btn:GetParent()
        if parent and parent.GetID then bag = parent:GetID() end
    end
    local slot = btn.GetID and btn:GetID()
    if bag == nil or not slot or slot == 0 then return nil end
    return bag, slot
end

-- Does the button itself say its bag (Blizzard's ContainerFrameItemButton does)?
function Scrolls.ownSlot(btn)
    if not (btn and btn.GetBagID) then return false end
    local ok, b = pcall(btn.GetBagID, btn)
    return ok and type(b) == "number"
end

-- ---------------------------------------------------------------------------
-- Right-click: the secure button over the hovered scroll
-- ---------------------------------------------------------------------------

local overlay

-- The overlay sits one strata above the bag (bag windows raise themselves when
-- clicked and would cover it otherwise).
local ABOVE = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG",
    DIALOG = "FULLSCREEN", FULLSCREEN = "FULLSCREEN_DIALOG" }

-- While one of these is open a right-click in the bags sells, deposits, mails
-- or trades the item, so it goes to the bag slot instead.
local BUSY = { "MerchantFrame", "BankFrame", "SendMailFrame", "TradeFrame", "AuctionHouseFrame", "GuildBankFrame" }
local function Busy()
    for _, name in ipairs(BUSY) do
        local f = _G[name]
        if f and f.IsShown and f:IsShown() then return true end
    end
    return false
end

local function SpellToCast()
    -- by name, so the game picks your best rank; the id when the name isn't loaded
    return Util.SpellNameIcon(Scrolls.SPELL) or Scrolls.SPELL
end

function Scrolls:HideOverlay()
    if not overlay or InCombatLockdown() then return end
    overlay:Hide()
    overlay:ClearAllPoints()
    overlay.owner, overlay.bag, overlay.slot = nil, nil, nil
end

local function CreateOverlay()
    local b = CreateFrame("Button", "MageKitScrollButton", UIParent, "SecureActionButtonTemplate")
    b:Hide()
    -- Every click acts on release, like the bag slot's own.
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type2", "spell")
    -- Before the click: only a plain right-click (no merchant, bank...) casts.
    b:SetScript("PreClick", function(self, button)
        self.handled = false
        if button ~= "RightButton" or InCombatLockdown() then return end
        local cast = not (IsModifierKeyDown and IsModifierKeyDown()) and not Busy()
            and Scrolls.IsScroll(self.bag, self.slot) ~= nil
        self:SetAttribute("type2", cast and "spell" or nil)
        self.handled = cast and true or false
    end)
    -- Everything we didn't cast for goes to the bag slot, as if it was clicked:
    -- left-click picks up or places, Shift-click links, a right-click sells.
    b:SetScript("PostClick", function(self, button)
        local owner = self.owner
        if not self.handled and owner and owner.Click then pcall(owner.Click, owner, button) end
        self.handled = false
    end)
    -- Dragging the scroll (or dropping something on its slot) works as usual.
    b:RegisterForDrag("LeftButton")
    local function pickup(self)
        if not (self.bag and self.slot) then return end
        if C_Container and C_Container.PickupContainerItem then
            C_Container.PickupContainerItem(self.bag, self.slot)
        elseif PickupContainerItem then
            PickupContainerItem(self.bag, self.slot)
        end
    end
    b:SetScript("OnDragStart", pickup)
    b:SetScript("OnReceiveDrag", pickup)
    -- A faint rim so you can see the scroll is armed.
    local rim = b:CreateTexture(nil, "OVERLAY")
    rim:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    rim:SetBlendMode("ADD")
    rim:SetPoint("CENTER")
    b.rim = rim
    -- The mouse is on us now, not on the slot: keep its tooltip up.
    b:SetScript("OnEnter", function(self)
        local owner = self.owner
        local fn = owner and owner.GetScript and owner:GetScript("OnEnter")
        if fn then pcall(fn, owner) end
    end)
    b:SetScript("OnLeave", function(self)
        local owner = self.owner
        local fn = owner and owner.GetScript and owner:GetScript("OnLeave")
        if fn then pcall(fn, owner) else GameTooltip:Hide() end
        Scrolls:HideOverlay()
    end)
    return b
end

-- Lay the button over `owner` (bag, slot holding scroll `id`). Out of combat only.
function Scrolls:Arm(owner, bag, slot)
    if InCombatLockdown() or not owner then return end
    overlay = overlay or CreateOverlay()
    Scrolls.overlay = overlay
    if overlay.owner == owner and overlay.bag == bag and overlay.slot == slot and overlay:IsShown() then return end
    overlay.owner, overlay.bag, overlay.slot = owner, bag, slot
    overlay:SetAttribute("spell", SpellToCast())
    overlay:SetAttribute("target-bag", bag)
    overlay:SetAttribute("target-slot", slot)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(owner)
    local strata = owner.GetFrameStrata and owner:GetFrameStrata()
    overlay:SetFrameStrata(ABOVE[strata] or "DIALOG")
    if owner.GetFrameLevel then overlay:SetFrameLevel((owner:GetFrameLevel() or 1) + 10) end
    local w = owner.GetWidth and owner:GetWidth() or 37
    local c = db().color or Scrolls.DEFAULTS.color
    overlay.rim:SetSize(w * 1.75, w * 1.75)
    overlay.rim:SetVertexColor(c[1], c[2], c[3], .7)
    overlay:Show()
end

-- GameTooltip:SetBagItem(bag, slot) ran: is it a scroll we should arm?
function Scrolls:OnBagTooltip(tooltip, bag, slot)
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if overlay and owner == overlay then owner = overlay.owner end
    local d = db()
    local id = On() and Scrolls.IsScroll(bag, slot)
    -- A button that says which slot it is must be this slot's (bag addons that
    -- don't say are trusted: the game showed this slot's tooltip for them).
    local ob, oslot = Scrolls.ButtonSlot(owner)
    local ok = id and d.rightClick and owner and not InCombatLockdown() and Scrolls.CanTry()
        and not (ob and (ob ~= bag or oslot ~= slot) and Scrolls.ownSlot(owner))
    if not ok then
        if overlay and overlay:IsShown() and owner ~= overlay.owner then self:HideOverlay() end
        return
    end
    self:Arm(owner, bag, slot)
    if d.hint and tooltip.AddLine then
        tooltip:AddLine("Right-click: " .. tostring(SpellToCast()), .70, .55, 1)
        if tooltip.Show then tooltip:Show() end
    end
end

-- ---------------------------------------------------------------------------
-- Hold Alt: light up every untranslated scroll in the open bags
-- ---------------------------------------------------------------------------

local glows = {}   -- button -> texture

local function Glow(btn)
    local g = glows[btn]
    if not g then
        g = btn:CreateTexture(nil, "OVERLAY", nil, 7)
        g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        g:SetBlendMode("ADD")
        g:SetPoint("CENTER")
        glows[btn] = g
    end
    local w = btn.GetWidth and btn:GetWidth() or 37
    local c = db().color or Scrolls.DEFAULTS.color
    g:SetSize(w * 1.85, w * 1.85)
    g:SetVertexColor(c[1], c[2], c[3], 1)
    return g
end

-- The default bags' item buttons that are on screen.
function Scrolls.BagButtons()
    local list = {}
    local function add(btn) if btn and btn.IsVisible and btn:IsVisible() then list[#list + 1] = btn end end
    local frames = {}
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
    frames[#frames + 1] = _G.ContainerFrameCombinedBags
    for _, frame in ipairs(frames) do
        if frame and frame.IsShown and frame:IsShown() then
            if type(frame.Items) == "table" then
                for _, btn in ipairs(frame.Items) do add(btn) end
            elseif frame.EnumerateValidItems then
                pcall(function() for _, btn in frame:EnumerateValidItems() do add(btn) end end)
            else
                local name = frame.GetName and frame:GetName()
                for j = 1, 40 do
                    local btn = name and _G[name .. "Item" .. j]
                    if not btn then break end
                    add(btn)
                end
            end
        end
    end
    return list
end

-- Alt down (and the feature on): glow the scrolls; else clear every glow.
function Scrolls:UpdateGlow()
    local d = db()
    local lit = d and d.enabled and d.altGlow and IsAltKeyDown and IsAltKeyDown()
    for _, g in pairs(glows) do g:Hide() end
    if not lit then return 0 end
    local n = 0
    for _, btn in ipairs(Scrolls.BagButtons()) do
        local bag, slot = Scrolls.ButtonSlot(btn)
        if bag and Scrolls.IsScroll(bag, slot) then
            Glow(btn):Show()
            n = n + 1
        end
    end
    return n
end

-- ---------------------------------------------------------------------------
-- Baganator: an "Untranslated scrolls" corner mark (Baganator > Icon Corners)
-- ---------------------------------------------------------------------------

function Scrolls:HookBaganator()
    if self.baganator then return end
    local api = Baganator and Baganator.API
    if not (api and api.RegisterCornerWidget) then return end
    self.baganator = true
    pcall(api.RegisterCornerWidget, "MageKit: Untranslated scrolls", "magekit_scrolls",
        function(corner, details)
            local id = details and details.itemID
            if not (On() and id and Scrolls.ITEMS[id]) then return false end
            local c = db().color or Scrolls.DEFAULTS.color
            corner:SetVertexColor(c[1], c[2], c[3])
            return true
        end,
        function(itemButton)
            local t = itemButton:CreateTexture(nil, "OVERLAY")
            t:SetTexture("Interface\\Icons\\INV_Scroll_11")
            t:SetSize(14, 14)
            return t
        end,
        { corner = "top_left", priority = 1 })
end

-- ---------------------------------------------------------------------------
-- Setup and events
-- ---------------------------------------------------------------------------

local events = CreateFrame("Frame")
Scrolls.events = events

function Scrolls:Create()
    if self.created then return end
    self.created = true
    if hooksecurefunc and GameTooltip and GameTooltip.SetBagItem then
        hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot) Scrolls:OnBagTooltip(tt, bag, slot) end)
        self.hooked = true
    end
    for _, e in ipairs({ "MODIFIER_STATE_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED", "ADDON_LOADED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    events:SetScript("OnEvent", function(_, event, arg1)
        if event == "PLAYER_REGEN_DISABLED" then
            -- the last moment a secure button may be hidden
            Scrolls:HideOverlay()
        elseif event == "BAG_UPDATE_DELAYED" then
            -- the scroll was read (or moved): drop the button if the slot changed
            if overlay and overlay:IsShown() and not Scrolls.IsScroll(overlay.bag, overlay.slot) then
                Scrolls:HideOverlay()
            end
            Scrolls:UpdateGlow()
        elseif event == "MODIFIER_STATE_CHANGED" then
            if arg1 == "LALT" or arg1 == "RALT" then Scrolls:UpdateGlow() end
        elseif event == "ADDON_LOADED" and arg1 == "Baganator" then
            Scrolls:HookBaganator()
        end
    end)
    self:HookBaganator()
end

-- Settings changed (or the feature turned off).
function Scrolls:Apply()
    if not On() or not db().rightClick then self:HideOverlay() end
    self:UpdateGlow()
end

-- /magekit scrolls: what the game tells it.
function Scrolls.Report()
    local P = Util.Print
    local d = db()
    P("Scrolls: " .. (d.enabled and "on" or "off") .. ", right-click " .. (d.rightClick and "on" or "off")
        .. ", Alt glow " .. (d.altGlow and "on" or "off") .. ".")
    P("Comprehend Scroll: " .. (Scrolls.Known() and "known" or (Scrolls.CanTry()
        and "the game doesn't say it's known (right-click still tries it)"
        or "not known (learn it from a mage trainer, level 6)"))
        .. "; bag tooltips " .. (Scrolls.hooked and "hooked" or "NOT hooked") .. "; Baganator corner "
        .. (Scrolls.baganator and "added" or "not loaded") .. ".")
    local list = Scrolls.Find()
    if #list == 0 then P("No untranslated scrolls in your bags.") return end
    P(#list .. " untranslated scroll(s):")
    for _, s in ipairs(list) do
        local name = GetItemInfo and GetItemInfo(s.id)
        local need = Scrolls.ITEMS[s.id]
        P(("  bag %d slot %d: %s (%d)%s"):format(s.bag, s.slot, tostring(name or "?"), s.id,
            need and (", skill " .. need) or ", found by its tooltip"))
    end
end
