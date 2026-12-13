-- Minimal stand-ins for the WoW API, enough to load HordeSense and drive it.
local T = 1000
function GetTime() return T end
function advance(d) T = T + d end
local timers = {}
C_Timer = { After = function(d, f) timers[#timers+1] = {T + d, f} end,
  NewTicker = function(d, f) timers[#timers+1] = {T + d, f, d} return {} end }
function runTimers(upto)
  local ran = true
  while ran do ran = false
    for i, t in ipairs(timers) do
      if t[1] <= upto then
        table.remove(timers, i)
        local ok, e = pcall(t[2]) if not ok then print("TIMER ERR", e) end
        if t[3] then t[1] = t[1] + t[3] timers[#timers+1] = t end
        ran = true break
      end
    end
  end
end
local Obj = {}
local function new(kind)
  local o = setmetatable({ _kind = kind, _scripts = {}, _shown = true, _text = "" }, Obj)
  return o
end
Obj.__index = function(o, k)
  if k == "Text" or k == "text" or k == "UnitFrame" or k == "editBox" or k == "EditBox" or k=="SetBackdrop" and false then return nil end
  if k == "SetScript" then return function(self, n, f) self._scripts[n] = f end end
  if k == "GetScript" then return function(self, n) return self._scripts[n] end end
  if k == "HookScript" then return function() end end
  if k == "SetText" then return function(self, t) self._text = t end end
  if k == "GetText" then return function(self) return self._text end end
  if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
  if k == "Show" then return function(self) self._shown = true local f=self._scripts.OnShow if f then f(self) end end end
  if k == "Hide" then return function(self) self._shown = false end end
  if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
  if k == "GetStringWidth" or k == "GetWidth" or k == "GetHeight" then return function() return 50 end end
  if k == "GetCenter" then return function() return 500, 400 end end
  if k == "GetTop" or k=="GetBottom" then return function() return 400 end end
  if k == "GetScale" or k == "GetFrameLevel" or k == "GetZoom" then return function() return 1 end end
  if k == "GetFont" then return function() return "f", 12, "" end end
  if not k:match("^%u") then return nil end
  if k:match("^Create") then return function(self) return new(k) end end
  if k:match("^Is") or k:match("^Has") then return function() return false end end
  if k:match("^Get") then return function() return nil end end
  return function() end
end
function CreateFrame(kind, name) local f = new(kind) if name then _G[name] = f end return f end
UIParent = new("UIParent") Minimap = new("Minimap") GameTooltip = new("GT")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print("CHAT", m) end }
BackdropTemplateMixin = {}
function GetCVar() return "1" end function SetCVar() end
function UnitExists(u) return STUB_UNITS[u] ~= nil end
STUB_UNITS = {}
local function U(u, k) return STUB_UNITS[u] and STUB_UNITS[u][k] end
function UnitIsPlayer(u) return U(u,"player") or false end
function UnitFactionGroup(u) return U(u,"faction") end
function UnitGUID(u) if u == "player" then return "me" end return U(u,"guid") end
-- Forever: the surname is UnitName's second value (nil here unless a unit has one)
function GetBuildInfo() return "1.60.1", "71139", "Nov 4 2026", 16001 end
function UnitName(u) if u == "player" then return "Me" end return U(u,"name"), U(u,"surname") end
function UnitLevel(u) return U(u,"level") or 60 end
function UnitClass(u) return "Rogue", "ROGUE" end
function UnitRace() return "Orc" end
function UnitPVPName(u) return U(u,"name") end
function GetGuildInfo() return nil end
function UnitIsDeadOrGhost() return false end
function UnitHealth() return 50 end function UnitHealthMax() return 100 end
function UnitIsUnit(a,b) return a == b end
function UnitPlayerControlled() return true end
function InCombatLockdown() return false end
function IsInInstance() return false end
function IsInGroup() return true end function IsInRaid() return false end
SENT = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, m, ch) SENT[#SENT+1] = m end }
C_Map = { GetBestMapForUnit = function() return 1413 end, GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end,
  GetMapWorldSize = function() return 1000, 1000 end }
C_NamePlate = { GetNamePlateForUnit = function() return nil end }
RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 } }
CLASS_ICON_TCOORDS = { ROGUE = {0,1,0,1} }
LOCALIZED_CLASS_NAMES_MALE = { ROGUE = "Rogue", SHAMAN = "Shaman" }
function PlaySound(id) print("SOUND", id) end
function GetZoneText() return "The Barrens" end
function strsplit(d, s) local t = {} for p in (s..d):gmatch("(.-)"..d:gsub("%p","%%%0")) do t[#t+1]=p end return unpack(t) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
StaticPopupDialogs = {}
POPUPS = {}
function StaticPopup_Show(which, a1, a2, data) print("POPUP", which, a1, a2) POPUPS[#POPUPS+1] = {which=which, data=data} return new("popup") end
Settings = { RegisterCanvasLayoutCategory = function() return { GetID = function() return 1 end } end, RegisterAddOnCategory = function() end,
  RegisterCanvasLayoutSubcategory = function() return { GetID = function() return 2 end } end, OpenToCategory = function(id) print("OPEN", id) end }
SlashCmdList = {}
function RegisterStateDriver() end function UnregisterStateDriver() end
date = os.date time = os.time
