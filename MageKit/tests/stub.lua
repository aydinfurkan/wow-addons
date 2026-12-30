-- Minimal stand-ins for the WoW API: enough to load MageKit and drive Quick Buff.
local T = 1000
function GetTime() return T end
function advance(d) T = T + d end
function time() return T end
C_Timer = { After = function() end, NewTicker = function() return {} end }

local Obj = {}
local function new(kind)
    return setmetatable({ _kind = kind, _scripts = {}, _attr = {}, _shown = true, _text = "" }, Obj)
end
Obj.__index = function(o, k)
    if k == "SetScript" then return function(self, n, f) self._scripts[n] = f end end
    if k == "SetVertexColor" then return function(self, r, g, b) self._color = { r, g, b } end end
    if k == "GetScript" then return function(self, n) return self._scripts[n] end end
    if k == "EnableMouse" then return function(self, on) self._mouse = on and true or false end end
    if k == "SetAttribute" then return function(self, n, v)
        if InCombatLockdown() then error("SetAttribute in combat") end
        self._attr[n] = v
    end end
    if k == "GetAttribute" then return function(self, n) return self._attr[n] end end
    if k == "SetText" then return function(self, t) self._text = t end end
    if k == "GetText" then return function(self) return self._text end end
    if k == "SetFontObject" then return function(self, f) self._font = f end end
    if k == "SetDesaturated" then return function(self, v) self._desat = v and true or false end end
    if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
    if k == "Show" then return function(self) self._shown = true end end
    if k == "Hide" then return function(self) self._shown = false end end
    if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
    if k == "GetStringWidth" or k == "GetWidth" or k == "GetHeight" then return function() return 50 end end
    if k == "GetBottom" then return function() return 400 end end
    if k == "GetValue" then return function() return 0 end end
    if k == "GetChecked" then return function() return false end end
    if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    if k:match("^Create") then return function() return new(k) end end
    if k:match("^Is") or k:match("^Has") then return function() return false end end
    if k:match("^Get") then return function() return nil end end
    return function() end
end
function CreateFrame(kind, name) local f = new(kind) if name then _G[name] = f end return f end
UIParent, PlayerFrame = new("UIParent"), new("PlayerFrame")
GameTooltip = new("GameTooltip")
GameTooltip.lines = {}
GameTooltip.AddLine = function(self, t) self.lines[#self.lines + 1] = t end
GameTooltip.SetOwner = function(self, owner) self.lines = {} self.owner = owner end
GameTooltip.IsOwned = function(self, f) return self.owner == f end

CHAT = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }
print = function(m) CHAT[#CHAT + 1] = m end
BackdropTemplateMixin = {}
RAID_CLASS_COLORS = {}
SlashCmdList = {}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function strsplit(sep, s, n)
    local out, start = {}, 1
    while true do
        if n and #out == n - 1 then out[#out + 1] = s:sub(start) break end
        local i = s:find(sep, start, true)
        if not i then out[#out + 1] = s:sub(start) break end
        out[#out + 1] = s:sub(start, i - 1)
        start = i + 1
    end
    return unpack(out)
end
string.trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- The world: units, their auras, levels and range; the raid roster.
COMBAT = false
SECRET = setmetatable({}, { __tostring = function() return "secret" end })
function issecretvalue(v) return v == SECRET end
function InCombatLockdown() return COMBAT end
UNITS = {}     -- unit -> { name, class, level, auras = { spellId... }, far, raidIndex }
RAID = nil     -- nil, or list of { unit, subgroup }
KNOWN = {}     -- spellId -> true
ITEMS = {}     -- itemId -> count
MY_CLASS = "MAGE"

local function info(u)
    if u == "target" then return TARGET and UNITS[TARGET] end
    return UNITS[u]
end
local function same(a, b)
    if a == b then return true end
    local ia, ib = info(a), info(b)
    return ia ~= nil and ia == ib
end
function UnitIsUnit(a, b) return same(a, b) end
function UnitExists(u) return info(u) ~= nil end
function UnitIsPlayer(u) return info(u) ~= nil end
function UnitIsConnected(u) return true end
function UnitIsDeadOrGhost(u) return info(u) and info(u).dead or false end
function UnitIsFriend() return true end
function UnitCanAssist() return true end
function UnitName(u) return info(u) and info(u).name end
function UnitClass(u) local i = info(u) if i then return i.class, i.class end end
function UnitLevel(u) return info(u) and info(u).level or 0 end
function UnitInParty(u) for i = 1, 4 do if same(u, "party" .. i) then return true end end return false end
function UnitInRaid(u) if not RAID then return nil end for i, r in ipairs(RAID) do if same(u, r.unit) then return i end end end
function IsInRaid() return RAID ~= nil end
INSTANCE = nil  -- nil, "party" or "raid"
function IsInInstance() return INSTANCE ~= nil, INSTANCE or "none" end
function IsInGroup() return RAID ~= nil or UNITS.party1 ~= nil end
function GetNumGroupMembers() return RAID and #RAID or 0 end
function GetRaidRosterInfo(i) local r = RAID[i] return UnitName(r.unit), 0, r.subgroup end

local NAMES = {
    [1459] = "Arcane Intellect", [1460] = "Arcane Intellect", [1461] = "Arcane Intellect",
    [10156] = "Arcane Intellect", [10157] = "Arcane Intellect", [23028] = "Arcane Brilliance",
    [6117] = "Mage Armor", [22782] = "Mage Armor", [22783] = "Mage Armor",
    [7302] = "Ice Armor", [7320] = "Ice Armor", [10219] = "Ice Armor", [10220] = "Ice Armor",
    [168] = "Frost Armor", [7300] = "Frost Armor", [7301] = "Frost Armor",
    [1008] = "Amplify Magic", [8455] = "Amplify Magic", [10169] = "Amplify Magic", [10170] = "Amplify Magic",
    [475] = "Remove Lesser Curse", [1714] = "Curse of Tongues", [8122] = "Psychic Scream",
    [604] = "Dampen Magic", [8450] = "Dampen Magic", [8451] = "Dampen Magic", [10173] = "Dampen Magic", [10174] = "Dampen Magic",
}
DEBUFF_TYPES = { [1714] = "Curse", [8122] = "Magic" }
function GetSpellInfo(id) if type(id) ~= "number" then return nil end return NAMES[id], nil, 100 + (id % 7) end
function IsPlayerSpell(id) return KNOWN[id] == true end
function GetItemCount(id) return ITEMS[id] or 0 end
function UnitAura(u, i, filter)
    local list = info(u) and (filter == "HARMFUL" and info(u).debuffs or info(u).auras)
    local a = list and list[i]
    if not a then return nil end
    if a == "hidden" then return SECRET, nil, 0, nil, SECRET, SECRET, nil, nil, nil, SECRET end
    return NAMES[a] or (NAMES_EXTRA and NAMES_EXTRA[a]) or "Other", nil, 0, filter == "HARMFUL" and DEBUFF_TYPES[a] or nil, 1800, T + 1800, nil, nil, nil, a
end
function IsSpellInRange(spell, u) if info(u) and info(u).far then return 0 end return 1 end

-- Macros, item cooldowns, the cursor.
MACROS = {}    -- list of { name, icon, body }
COOLDOWNS = {} -- itemId -> seconds left
MAX_MACROS = 18
function GetMacroIndexByName(n) for i, m in ipairs(MACROS) do if m.name == n then return i end end return 0 end
function GetMacroBody(i) return MACROS[i] and MACROS[i].body end
function CreateMacro(name, icon, body, perChar)
    if #MACROS >= MAX_MACROS then error("too many macros") end
    MACROS[#MACROS + 1] = { name = name, icon = icon, body = body }
    return #MACROS
end
function EditMacro(i, name, icon, body)
    if InCombatLockdown() then error("EditMacro in combat") end
    MACROS[i].body = body
    EDITS = (EDITS or 0) + 1
end
function GetItemCooldown(id)
    local left = COOLDOWNS[id]
    if left then return T - (120 - left), 120, 1 end
    return 0, 0, 1
end
function GetCursorPosition() return 500, 400 end
UISpecialFrames = {}
tinsert = table.insert
NAMES_EXTRA = {
    [3567] = "Teleport: Orgrimmar", [11417] = "Portal: Orgrimmar",
    [3563] = "Teleport: Undercity", [11418] = "Portal: Undercity",
    [3566] = "Teleport: Thunder Bluff", [11420] = "Portal: Thunder Bluff",
    [3561] = "Teleport: Stormwind", [10059] = "Portal: Stormwind",
    [3562] = "Teleport: Ironforge", [11416] = "Portal: Ironforge",
    [3565] = "Teleport: Darnassus", [11419] = "Portal: Darnassus",
}
local baseSpellInfo = GetSpellInfo
function GetSpellInfo(id) if NAMES_EXTRA[id] then return NAMES_EXTRA[id], nil, 200 end return baseSpellInfo(id) end
function PickupMacro(i) CURSOR = MACROS[i] and MACROS[i].name end
function GetItemIcon(id) return 9000 + id end
BIND, ZONE, SUBZONE = "Powderfuse Port", "Elwynn Forest", ""
function GetBindLocation() return BIND end
function GetRealZoneText() return ZONE end
function GetSubZoneText() return SUBZONE end

-- Health and mana (half by default), XP, bags and item tooltips for MK Sit and the XP bonus.
function UnitPower(u) return info(u) and info(u).mana or 50 end
function UnitPowerMax(u) return 100 end
function UnitHealth(u) return info(u) and info(u).hp or 50 end
function UnitHealthMax(u) return 100 end
XP_MAX, RESTED = 1000, nil
function UnitXPMax() return XP_MAX end
function GetXPExhaustion() return RESTED end
function GetMaxPlayerLevel() return 60 end
BAGS = {}      -- item ids in bag 0
TOOLTIPS = {}  -- itemId -> tooltip text
REQ = {}       -- itemId -> required level
ITEM_NAMES = {}
function GetContainerNumSlots(bag) return bag == 0 and #BAGS or 0 end
function GetContainerItemID(bag, slot) return bag == 0 and BAGS[slot] or nil end
C_TooltipInfo = { GetItemByID = function(id)
    if TOOLTIPS[id] then return { lines = { { leftText = ITEM_NAMES[id] or "Item" }, { leftText = TOOLTIPS[id] } } } end
end }
function GetItemInfo(id) if type(id) == "number" then return ITEM_NAMES[id], nil, 1, 1, REQ[id] or 0 end end
-- Secure show / hide by the game (the curse drawer).
function RegisterUnitWatch() end
function UnregisterUnitWatch() end
function RegisterStateDriver(f) f:Show() end
function UnregisterStateDriver() end
