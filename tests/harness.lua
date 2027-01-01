-- A stand-in for the game: loads the mod's contexts, plays a session and writes draw lists.
-- Globals set by run.ps1: MOD, GAME, WORK, LANG, SCREENX, SCREENY
local SX, SY = tonumber(SCREENX), tonumber(SCREENY)
local realprint = print
local log = io.open(WORK.."/log.txt", "w")
local function out(s) log:write(tostring(s), "\n") log:flush() end
local failures = 0
local function fail(s) failures = failures + 1; out("FAIL "..s) end
local function readall(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return (s:gsub("^\239\187\191", "")) end
local function lines(p) local t = {} for l in readall(p):gmatch("[^\r\n]+") do t[l] = true end return t end
local KNOWN, CONTROL = lines(TESTS.."/known_methods.txt"), lines(TESTS.."/control_methods.txt")

------------------------------------------------------------------ database and texts
local DBT = dofile(WORK.."/db.lua")
local VP = PROFILE == "vp" and lines(TESTS.."/vox_populi_methods.txt")
local VPTABLES = VP and lines(TESTS.."/vox_populi_tables.txt")
if PROFILE == "bare" then
	local function without(name, kind) for i, r in ipairs(DBT[name]) do if r.Type == kind then table.remove(DBT[name], i) return end end error("no "..kind) end
	for _, name in ipairs{ "Feature_TerrainBooleans", "Improvement_ValidFeatures", "Building_ResourceCultureChanges", "Policy_ImprovementYieldChanges" } do DBT[name] = nil end
	without("Resources", "RESOURCE_GOLD"); without("Victories", "VICTORY_SPACE_RACE")
	for _, r in ipairs(DBT.Units) do if r.Type == "UNIT_SETTLER" then r.Type = "UNIT_COLONIST" end end
end
local TXT = {}
for _, t in pairs(dofile(WORK.."/text.lua")) do for _, r in ipairs(t) do if r.Language == "en_US" then TXT[r.Tag] = r.Text end end end
local unesc = { ["&lt;"]="<", ["&gt;"]=">", ["&quot;"]='"', ["&apos;"]="'", ["&amp;"]="&" }
do local s = readall(MOD.."/Localization/IGR_"..LANG..".xml")
	for tag, text in s:gmatch('<Row Tag="([^"]+)">%s*<Text>(.-)</Text>') do TXT[tag] = text:gsub("&%a+;", unesc) end end
local used, missing = {}, {}
Locale = {
	ConvertTextKey = function(k, ...)
		if type(k) ~= "string" then error("ConvertTextKey: "..type(k), 2) end
		local a = {...}
		local s = TXT[k]
		if not s then if k:find("^TXT_KEY") and not missing[k] then missing[k] = true; out("no text: "..k) end s = k end
		return (s:gsub("{(%d+)[^}]*}", function(i) local v = a[tonumber(i)]; return v == nil and "" or (TXT[v] or tostring(v)) end))
	end,
	Compare = function(a, b) if type(a) ~= "string" or type(b) ~= "string" then error("Compare: "..type(a).." "..type(b), 2) end return a < b and -1 or (a > b and 1 or 0) end,
	ToLower = string.lower, ToUpper = string.upper, Length = function(s) return (select(2, s:gsub("[^\128-\191]", ""))) end,
	Substring = function(s, i, n) local c = {} for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do c[#c+1] = ch end return table.concat(c, "", i, math.min(i+n-1, #c)) end,
	Lookup = function(k) return TXT[k] end,
}
GameInfo = setmetatable({}, { __index = function(G_, name)
	local rows = DBT[name] or (VP and VPTABLES[name] and {}); if not rows then return nil end
	local by = {}
	for _, r in ipairs(rows) do if r.ID then by[r.ID] = r end if r.Type then by[r.Type] = r end end
	local function match(r, c)
		if c == nil then return true end
		if type(c) == "table" then for k, v in pairs(c) do if r[k] ~= v then return false end end return true end
		for part in (c.." and "):gmatch("(.-) [aA][nN][dD] ") do
			local k, op, v = part:match("^%s*([%w_]+)%s*([=<>!]+)%s*(.-)%s*$")
			if not k then error("condition: "..c, 3) end
			local q = v:match("^['\"](.*)['\"]$")
			local x = r[k]; if x == true then x = 1 elseif x == false then x = 0 end
			local y = q or tonumber(v)
			if op == "=" or op == "==" then if x ~= y then return false end
			elseif op == ">" then if not (x and x > y) then return false end
			elseif op == "<>" or op == "!=" then if x == y then return false end else error("condition: "..c, 3) end
		end
		return true
	end
	local t = setmetatable({}, { __index = by, __call = function(_, c) local i = 0; return function() while true do i = i + 1; local r = rows[i]; if not r then return nil end if match(r, c) then return r end end end end })
	rawset(G_, name, t); return t
end })
GameInfoTypes = setmetatable({}, { __index = function(_, k) for _, rows in pairs(DBT) do for _, r in ipairs(rows) do if r.Type == k then return r.ID end end end end })
GameDefines = setmetatable({}, { __index = function(_, k) for _, r in ipairs(DBT.Defines) do if r.Name == k then return r.Value end end if k == "MAX_CIV_PLAYERS" then return 63 elseif k == "MAX_MAJOR_CIVS" then return 22 end end })
DB = { Query = function() return function() end end }

------------------------------------------------------------------ engine objects
local function enum(names) local t, i = {}, 0 for n in names:gmatch("%S+") do t[n] = i; i = i + 1 end return t end
local loose = function(prefix) local n = 1000; return setmetatable({}, { __index = function(t, k) n = n + 1; rawset(t, k, n); return n end }) end
ResourceUsageTypes = { RESOURCEUSAGE_BONUS=0, RESOURCEUSAGE_STRATEGIC=1, RESOURCEUSAGE_LUXURY=2 }
PlotTypes = { PLOT_MOUNTAIN=0, PLOT_HILLS=1, PLOT_LAND=2, PLOT_OCEAN=3, NO_PLOT=-1 }
TerrainTypes = setmetatable({ NO_TERRAIN=-1 }, { __index = function(_, k) local r = GameInfo.Terrains[k]; return r and r.ID end })
FeatureTypes = setmetatable({ NO_FEATURE=-1 }, { __index = function(_, k) local r = GameInfo.Features[k]; return r and r.ID end })
YieldTypes = { YIELD_FOOD=0, YIELD_PRODUCTION=1, YIELD_GOLD=2, YIELD_SCIENCE=3, YIELD_CULTURE=4, YIELD_FAITH=5, NUM_YIELD_TYPES=6 }
DirectionTypes = { DIRECTION_NORTHEAST=0, DIRECTION_EAST=1, DIRECTION_SOUTHEAST=2, DIRECTION_SOUTHWEST=3, DIRECTION_WEST=4, DIRECTION_NORTHWEST=5, NUM_DIRECTION_TYPES=6 }
FlowDirectionTypes = { NO_FLOWDIRECTION=-1, FLOWDIRECTION_NORTH=0, FLOWDIRECTION_NORTHEAST=1, FLOWDIRECTION_SOUTHEAST=2, FLOWDIRECTION_SOUTH=3, FLOWDIRECTION_SOUTHWEST=4, FLOWDIRECTION_NORTHWEST=5, NUM_FLOWDIRECTION_TYPES=6 }
for _, n in ipairs{"GameTypes","SaveTypes","NotificationTypes","CityUpdateTypes","ButtonPopupTypes","SystemUpdateUIType","InterfaceModeTypes","GameOptionTypes","DomainTypes","OrderTypes","ActivityTypes","ReligionTypes","TaskTypes","MinorCivTraitTypes","CityAIFocusTypes","MinorCivTypes","TechTypes","PopupPriority","ImprovementTypes","RouteTypes","ArtDefineTypes","UnitTypes","BuildingTypes","ProcessTypes","ProjectTypes","AdvisorTypes","EndTurnBlockingTypes","CombatPredictionTypes","MovementTypes"} do _G[n] = loose() end
Mouse = { eLClick=1, eRClick=2, eMouseEnter=3, eMouseExit=4, eLDblClick=5 }
MouseEvents = { LButtonDown=11, LButtonUp=12, RButtonDown=13, RButtonUp=14, MouseMove=15, LButtonDoubleClick=16, PointerDown=17, PointerUp=18 }
KeyEvents = { KeyDown=21, KeyUp=22 }
Keys = setmetatable({ VK_ESCAPE=27, VK_RETURN=13 }, { __index = function(t, k) local f = tostring(k):match("^VK_F(%d+)$"); if f then return 111 + f end if #k == 1 then return k:byte() end error("Keys."..k) end })
ColorCulture = 1
local defaulted = {}
local function object(kind, methods)
	return setmetatable({}, { __index = function(o, k)
		if VP and type(k) == "string" and k:match("^[A-Z]") and not VP[k] then return nil end
		local m = methods[k]; if m then return m end
		if type(k) ~= "string" then return nil end
		if not KNOWN[k] then return nil end
		if ABSENT[k] and not (VP and k:find("CustomModOption")) then return nil end
		return function() if not defaulted[kind.."."..k] then defaulted[kind.."."..k] = true; out("default "..kind..":"..k) end return 0 end
	end })
end
-- things that only exist with other rules or DLL mods; the scripts test for them
ABSENT = {}
for n in ("GetCulture GetYieldRateTimes100 GetCustomModOption IsCustomModOption IsObserver"):gmatch("%S+") do ABSENT[n] = true end

local W, H = 24, 16
local plots, units, cities = {}, {}, {}
local T = function(n) return GameInfo.Terrains[n].ID end
local P = {}
local function g(f) return function(s) return s[f] end end
local function sset(f) return function(s, v) if v == nil then error("nil value for "..f, 2) end s[f] = v end end
P.GetX, P.GetY, P.GetPlotIndex = g"x", g"y", g"i"
for m, f in pairs{ TerrainType="terrain", PlotType="ptype", FeatureType="feature", ResourceType="resource", ImprovementType="improvement", RouteType="route", ContinentArtType="art" } do P["Get"..m] = g(f); P["Set"..m] = sset(f) end
P.SetResourceType = function(s, id, n) assert(type(id) == "number" and type(n) == "number"); s.resource = id; s.num = n end
P.SetFeatureType = function(s, id, v) assert(type(id) == "number"); s.feature = id end
P.GetNumResource = g"num"; P.SetNumResource = sset"num"
P.GetOwner = g"owner"; P.SetOwner = function(s, id) assert(type(id) == "number"); s.owner = id end
P.IsWater = function(s) return s.ptype == 3 end; P.IsMountain = function(s) return s.ptype == 0 end; P.IsHills = function(s) return s.ptype == 1 end
P.IsLake = function() return false end; P.IsFreshWater = function() return false end; P.IsRiver = P.IsFreshWater; P.IsCity = function(s) return s.city ~= nil end
P.IsImprovementPillaged = g"pillaged"; P.SetImprovementPillaged = function(s, v) assert(type(v) == "boolean"); s.pillaged = v end
P.IsRoutePillaged = function() return false end
P.IsRevealed = g"revealed"; P.IsVisible = g"revealed"; P.SetRevealed = function(s, t, v) assert(type(v) == "boolean"); s.revealed = v end
P.GetPlotCity = g"city"; P.GetWorkingCity = function() return nil end; P.GetArea = function() return 1 end; P.SetArea = function() end; P.Area = function() return object("Area", { GetID=function() return 1 end }) end
P.GetNumUnits = function(s) return #s.units end; P.GetUnit = function(s, i) return s.units[i+1] end
P.CalculateYield = function(s, y) return y <= 1 and 2 or 0 end; P.GetYield = P.CalculateYield
P.IsCoastalLand = function() return true end; P.GetVisibilityCount = function() return 1 end; P.IsAdjacentToLand = function() return true end
P.CanHaveResource = function() return true end; P.CanHaveFeature = function() return true end; P.CanHaveImprovement = function() return true end
P.IsNEOfRiver = function(s) return s.r1 or false end; P.IsWOfRiver = function(s) return s.r2 or false end; P.IsNWOfRiver = function(s) return s.r3 or false end
P.SetNEOfRiver = function(s, v) s.r1 = v end; P.SetWOfRiver = function(s, v) s.r2 = v end; P.SetNWOfRiver = function(s, v) s.r3 = v end
P.GetRiverEFlowDirection = function() return -1 end; P.GetRiverSEFlowDirection = P.GetRiverEFlowDirection; P.GetRiverSWFlowDirection = P.GetRiverEFlowDirection
P.GetArchaeologyArtifactEra = function() return -1 end
for y = 0, H-1 do for x = 0, W-1 do local p = object("Plot", P)
	p.x, p.y, p.i, p.terrain, p.ptype, p.feature, p.resource, p.num, p.improvement, p.route, p.art, p.owner, p.pillaged, p.revealed, p.units = x, y, y*W+x, T"TERRAIN_GRASS", 2, -1, -1, 0, -1, -1, 1, -1, false, true, {}
	if x < 4 then p.terrain, p.ptype = T(x < 2 and "TERRAIN_OCEAN" or "TERRAIN_COAST"), 3 end
	plots[p.i] = p end end
local offs = { [0]={{0,1},{1,0},{0,-1},{-1,-1},{-1,0},{-1,1}}, [1]={{1,1},{1,0},{1,-1},{0,-1},{-1,0},{0,1}} }
Map = { GetPlot = function(x, y) if x < 0 or y < 0 or x >= W or y >= H then return nil end return plots[y*W+x] end, GetPlotByIndex = function(i) return plots[i] end, GetNumPlots = function() return W*H end, GetGridSize = function() return W, H end,
	PlotDirection = function(x, y, d) local o = offs[y%2][d+1]; return Map.GetPlot(x+o[1], y+o[2]) end, RecalculateAreas = function() end, GetWorldSize = function() return 2 end, IsWrapX = function() return false end, IsWrapY = function() return false end,
	PlotDistance = function(x1, y1, x2, y2) local function c(x, y) local q = x - (y - y%2)/2; return q, y, -q-y end local a, b, d = c(x1, y1) local e, f, h = c(x2, y2); return math.max(math.abs(a-e), math.abs(b-f), math.abs(d-h)) end }
local U = {}
U.GetUnitType, U.GetOwner, U.GetDamage, U.GetExperience, U.GetReligion = g"type", g"owner", g"damage", g"xp", function() return -1 end
U.SetDamage, U.SetExperience = sset"damage", sset"xp"; U.MovesLeft = g"moves"; U.SetMoves = sset"moves"; U.MaxMoves = function() return 120 end; U.GetX, U.GetY = function(u) return u.plot.x end, function(u) return u.plot.y end
U.GetPlot = g"plot"; U.HasName = function() return false end; U.GetNameKey = function(u) return GameInfo.Units[u.type].Description end; U.GetName = U.GetNameKey
U.GetBaseCombatStrength = function(u) return GameInfo.Units[u.type].Combat or 0 end; U.SetPromotionReady = function(u, v) assert(type(v) == "boolean") end; U.SetMadeAttack = U.SetPromotionReady
U.GetID = g"id"; U.GetLevel = function() return 1 end
local function unplace(u) for i, v in ipairs(u.plot.units) do if v == u then table.remove(u.plot.units, i) break end end end
U.Kill = function(u, delay, killer) assert(killer == -1 or TESTING, "a player gets the credit for the kill"); assert(not u.dead, "CRASH: dead unit"); unplace(u); u.dead = true end; U.SetXY = function(u, x, y) assert(not u.dead, "CRASH: dead unit"); unplace(u); u.plot = Map.GetPlot(x, y); table.insert(u.plot.units, u) end
local C = {}
C.GetName, C.GetOwner, C.GetID, C.GetPopulation, C.GetDamage = g"name", g"owner", g"id", g"pop", g"damage"; C.GetNameKey = C.GetName; C.SetName = sset"name"; C.SetDamage = sset"damage"
C.SetPopulation = function(c, n, b) assert(n >= 1 and b == true); c.pop = n end; C.GetX, C.GetY = function(c) return c.plot.x end, function(c) return c.plot.y end; C.Plot = g"plot"
for _, f in ipairs{"NeverLost","Occupied","Puppet"} do C["Is"..f] = g(f); C["Set"..f] = function(c, v) assert(type(v) == "boolean"); c[f] = v end end
C.GetNumRealBuilding = function(c, b) return c.real[b] or 0 end; C.GetNumFreeBuilding = function(c, b) return c.free[b] or 0 end
C.SetNumRealBuilding = function(c, b, n) assert(type(n) == "number" and n >= 0); c.real[b] = n end; C.SetNumFreeBuilding = function(c, b, n) assert(type(n) == "number" and n >= 0); c.free[b] = n end
C.CanConstruct = function(c, b) return b % 3 ~= 0 end; C.GetReligiousMajority = function(c) local best, id = 0, -1 for k, v in pairs(c.fol) do if v > best then best, id = v, k end end return id end
C.GetNumFollowers = function(c, r) return c.fol[r] or 0 end; C.AdoptReligionFully = function(c, r) c.fol = { [r] = c.pop } end
C.ConvertPercentFollowers = function(c, to, from, pct) if (c.fol[from] or 0) > 0 then c.fol[from] = c.fol[from] - 1; if to >= 0 then c.fol[to] = (c.fol[to] or 0) + 1 end end end
C.IsHolyCityAnyReligion = function() return true end; C.GetProductionNeeded = function() return 100 end; C.Kill = function(c) c.plot.city = nil end; C.DoJONSCultureLevelIncrease = function() end
C.SetWeLoveTheKingDayCounter = function(c, n) assert(type(n) == "number") end; C.IsCanPurchase = function() return true end
C.IsHasBuilding = function() return false end
local names = { [0]={"Player","CIVILIZATION_GERMANY"}, {"Napoleon","CIVILIZATION_FRANCE"}, {"Kamehameha","CIVILIZATION_POLYNESIA"}, {"Askia","CIVILIZATION_SONGHAI"} }
local minors = { [22]="MINOR_CIV_GENEVA", [23]="MINOR_CIV_SINGAPORE" }
local PL = {}
PL.IsAlive = g"alive"; PL.IsEverAlive = g"alive"; PL.IsHuman = function(p) return p.id == 0 end; PL.IsMinorCiv = function(p) return p.id >= 22 and p.id < 63 end; PL.IsBarbarian = function(p) return p.id == 63 end
PL.GetTeam = g"id"; PL.GetID = g"id"; PL.GetName = function(p) return p.name end; PL.GetNameKey = PL.GetName; PL.GetCivilizationType = function(p) return GameInfo.Civilizations[p.civ].ID end
PL.GetMinorCivType = function(p) return minors[p.id] and GameInfo.MinorCivilizations[minors[p.id]].ID or -1 end
PL.GetLeaderType = function(p) for r in GameInfo.Civilization_Leaders("CivilizationType = '"..p.civ.."'") do return GameInfo.Leaders[r.LeaderheadType].ID end return 0 end
PL.GetCivilizationShortDescription = function(p) return Locale.ConvertTextKey(minors[p.id] and GameInfo.MinorCivilizations[minors[p.id]].ShortDescription or GameInfo.Civilizations[p.civ].ShortDescription) end
PL.GetCivilizationDescription = PL.GetCivilizationShortDescription; PL.GetCivilizationAdjectiveKey = PL.GetCivilizationShortDescription; PL.GetCivilizationAdjective = PL.GetCivilizationShortDescription
PL.GetPlayerColor = function(p) return 1 end; PL.GetMinorCivTrait = function() return 0 end
PL.GetPlayerColors = function() return {x=1,y=1,z=1,w=1}, {x=0,y=0,z=0,w=1} end
for m, f in pairs{ Gold="gold", JONSCulture="culture", Faith="faith" } do PL["Get"..m] = g(f); PL["Set"..m] = sset(f) end
PL.HasPolicy = function(p, i) return p.pol[i] or false end; PL.SetHasPolicy = function(p, i, v) assert(type(i) == "number" and type(v) == "boolean"); p.pol[i] = v end
PL.IsPolicyBranchUnlocked = function(p, i) return p.br[i] or false end; PL.SetPolicyBranchUnlocked = function(p, i, v) p.br[i] = v end
PL.InitUnit = function(p, t, x, y) local u = object("Unit", U); NEXTID = (NEXTID or 0) + 1; u.id = NEXTID; u.type, u.owner, u.damage, u.xp, u.moves, u.plot = t, p.id, 0, 0, 120, Map.GetPlot(x, y); table.insert(u.plot.units, u); return u end
PL.InitCity = function(p, x, y) assert(p.id ~= 63 and not Map.GetPlot(x, y).city and Map.GetPlot(x, y).ptype ~= 3, "CRASH: no city possible"); local c = object("City", C); c.name, c.owner, c.id, c.pop, c.damage, c.plot, c.real, c.free, c.fol = ({ "Berlin", "Hamburg", "Munich", "Cologne" })[#p.cities % 4 + 1], p.id, #cities, 8, 3, Map.GetPlot(x, y), {}, {}, {}; c.NeverLost, c.Occupied, c.Puppet = false, false, false; c.plot.city = c; cities[#cities+1] = c; p.cities[#p.cities+1] = c; return c end
PL.Cities = function(p) local i = 0; return function() i = i + 1; return p.cities[i] end end; PL.GetNumCities = function(p) return #p.cities end; PL.GetCityByID = function(p, i) for _, c in ipairs(p.cities) do if c.id == i then return c end end end; PL.GetCapitalCity = function(p) for _, c in ipairs(p.cities) do if c.plot.city == c and (c.real[PALACE] or 0) > 0 then return c end end end
PALACE = GameInfo.Buildings.BUILDING_PALACE.ID
for _, m in ipairs{"DoForceDoF","DoForceDenounce","IsDenouncedPlayer","IsDoF"} do PL[m] = function(p, o) assert(p.id < 22 and o < 22, "CRASH: "..m.." outside the list"); return false end end
PL.ChangeMinorCivFriendshipWithMajor = function(p, o) assert(o < 22, "CRASH: influence outside the list") end; PL.GetMinorCivFriendshipWithMajor = function(p, o) assert(o < 22, "CRASH: influence outside the list"); return 0 end; PL.DoMinorLiberationByMajor = PL.ChangeMinorCivFriendshipWithMajor
PL.GetUnitByID = function(p, id) for i = 0, W*H-1 do for _, u in ipairs(plots[i].units) do if u.id == id and u.owner == p.id then return u end end end end
PL.Units = function(p) local list, i = {}, 0; for n = 0, W*H-1 do for _, u in ipairs(plots[n].units) do if u.owner == p.id then list[#list+1] = u end end end return function() i = i + 1; return list[i] end end; PL.GetNumUnits = function(p) local n = 0; for _ in p:Units() do n = n + 1 end return n end
U.IsFound = function(u) return GameInfo.Units[u.type].Found == true or GameInfo.Units[u.type].Found == 1 end
local function dropCity(c) local list = Players[c.owner].cities; for i, v in ipairs(list) do if v == c then table.remove(list, i) break end end end
C.Kill = function(c) assert(c.plot.city == c, "CRASH: dead city"); dropCity(c); c.plot.city = nil end
PL.AcquireCity = function(p, c) assert(p.id ~= 63, "CRASH: barbarian city"); dropCity(c); c.owner = p.id; p.cities[#p.cities+1] = c end; PL.HasCreatedPantheon = function(p) return p.id < 2 end; PL.HasCreatedReligion = function(p) return p.id < 2 end; PL.GetReligionCreatedByPlayer = function(p) return p.id < 2 and p.id + 1 or -1 end
PL.AddNotification = function(p, t, s, d) assert(type(t) == "number" and type(s) == "string" and type(d) == "string", "AddNotification") end
local no = function() return false end; PL.IsDenouncing = no; PL.GetStartingPlot = function() return Map.GetPlot(10, 8) end; PL.KillUnits = function() end; PL.KillCities = function() end; PL.IsObserver = nil; PL.GetPolicyBuildingClassYieldModifier = function() return 0 end
PL.CanEmbarkAllWaterPassage = no
local TM = { IsHasTech=function(t, i) return t.tech[i] or false end, SetHasTech=function(t, i, v, p, a, b) assert(type(v) == "boolean"); t.tech[i] = v end, IsHasMet=function(t, o) return o ~= 3 end, IsAtWar=function(t, o) return o == 2 end, GetID=g"id", Meet=function() end, IsAlive=function() return true end, IsPermanentWarPeace=function() return false end, IsForcePeace=function() return false end, CanDeclareWar=function() return true end, IsVassal=function() return false end, GetTeamTechs=function(t) return { HasTech=function(_, i) return t.tech[i] or false end } end }
Players, Teams = {}, {}
for i = 0, 63 do local p = object("Player", PL); p.id, p.alive, p.gold, p.culture, p.faith, p.pol, p.br, p.cities = i, names[i] ~= nil or minors[i] ~= nil or i == 63, 250, 40, 90, {}, {}, {}
	p.name, p.civ = names[i] and names[i][1] or (minors[i] and Locale.ConvertTextKey(GameInfo.MinorCivilizations[minors[i]].Description)) or "Player "..i, names[i] and names[i][2] or (minors[i] and "CIVILIZATION_MINOR") or "CIVILIZATION_BARBARIAN"
	Players[i] = p; local t = object("Team", TM); t.id, t.tech = i, {}; Teams[i] = t end
local active = 0
Game = object("Game", { GetActivePlayer=function() return active end, SetActivePlayer=function(i) active = i end, GetActiveTeam=function() return active end, GetGameTurn=function() return 0 end, GetStartTurn=function() return 0 end, IsOption=function() return false end,
	GetReligionName=function(i) return GameInfo.Religions[i].Description end, GetBeliefsInReligion=function() return {1,2,3} end, GetNumReligionsStillToFound=function() return 3 end, GetCustomModOption=nil, IsHotSeat=function() return false end, IsNetworkMultiPlayer=function() return false end })
PreGame = { IsVictory=function() return true end, GetCivilization=function(i) return GameInfo.Civilizations[Players[i].civ].ID end, GetCivilizationColor=function() return -1 end, GetLeaderName=function() return "" end }
local store = {}
Modding = { GetActivatedMods=function() return VP and { { ID="d1b6328c-ff44-4b0d-aad7-c657f83610cd" } } or {} end, OpenUserData=function() return { GetValue=function(k) return store[k] end, SetValue=function(k, v) store[k] = v end } end }
Path = { GetFileNameWithoutExtension=function(s) return s end }
UI = setmetatable({ GetMouseOverHex=function() return HEX[1], HEX[2] end, CompareFileTime=function() return 0 end, SaveFileList=function() end }, { __index=function(_, k) if KNOWN[k] then return function() end end end })
HEX = {10, 8}
local keyShift, keyCtrl = false, false
UIManager = { GetScreenSizeVal=function() return SX, SY end, GetShift=function() return keyShift end, GetControl=function() return keyCtrl end, SetUICursor=function() end, QueuePopup=function() end, DequeuePopup=function() end }
local function events() return setmetatable({}, { __index = function(t, k)
	local h = {}
	local e = setmetatable({ Add=function(f) if type(f) ~= "function" then error("event "..k.." got a "..type(f), 2) end h[#h+1] = f end, Remove=function(f) for i, v in ipairs(h) do if v == f then table.remove(h, i) break end end end, count=function() return #h end },
		{ __call=function(_, ...) for _, f in ipairs({unpack(h)}) do f(...) end end })
	e.Call = function(...) e(...) end; e.CallImmediate = e.Call
	rawset(t, k, e); return e end }) end
LuaEvents, Events, GameEvents = events(), events(), events()
ToHexFromGrid = function(v) return v end

------------------------------------------------------------------ XML, fonts, styles
local function parsexml(s, file)
	s = s:gsub("<!%-%-.-%-%->", ""):gsub("<%?.-%?>", "")
	local root = { kids={} }; local stack = { root }
	for close, tag, attrs, empty in s:gmatch("<(/?)([%w_:]+)(.-)(/?)>") do
		if close == "/" then if stack[#stack].tag ~= tag then error(file..": </"..tag..">") end stack[#stack] = nil
		else local n = { tag=tag, a={}, kids={} }
			for k, _, v in attrs:gmatch("([%w_:]+)%s*=%s*(['\"])(.-)%2") do n.a[k] = v:gsub("&%a+;", unesc) end
			local up = stack[#stack]; up.kids[#up.kids+1] = n
			if empty ~= "/" then stack[#stack+1] = n end end
	end
	return root.kids[1]
end
local STYLE = {}
for _, n in ipairs(parsexml(readall(GAME.."/Assets/UI/Styles.xml"), "Styles").kids) do STYLE[n.tag] = n end
local FONT = {}
local function font(name)
	if FONT[name] then return FONT[name] end
	local s = readall(GAME.."/Assets/UI/Fonts/Tw Cent MT/"..name..".ggxml")
	if not s then error("font "..tostring(name)) end
	local f = { g={}, height=tonumber(s:match('<glyphs.- height="(%d+)"')), ascent=tonumber(s:match('ascent="(%d+)"')), name=name }
	for at in s:gmatch("<glyph (.-)/>") do local t = {} for k, v in at:gmatch('(%w+)="(-?[%d%.]+)"') do t[k] = tonumber(v) end f.g[t.ch] = t end
	FONT[name] = f; return f
end
local ICON = {}
for _, r in ipairs(DBT.IconFontMapping) do ICON[r.IconName] = { n=r.IconMapping, tex=r.IconFontTexture } end
local ICONTEX = {} for _, r in ipairs(DBT.IconFontTextures) do ICONTEX[r.IconFontTexture] = r.IconFontTextureFile end
local COLOR = {} for _, r in ipairs(DBT.Colors) do COLOR[r.Type] = { r.Red, r.Green, r.Blue, r.Alpha } end
local function layoutText(str, fnt, wrap)
	local f = font(fnt); local rows, row, w, color = {}, {}, 0, nil
	local lastSpace
	local function newline() rows[#rows+1] = { w=w, row=row }; row, w, lastSpace = {}, 0, nil end
	local i = 1
	while i <= #str do
		local tag = str:match("^%[([%u%d_]+)%]", i)
		if tag then i = i + #tag + 2
			if tag == "NEWLINE" then newline() elseif tag == "ENDCOLOR" then color = nil elseif COLOR[tag] then color = COLOR[tag] elseif ICON[tag] then row[#row+1] = { x=w, icon=ICON[tag] }; w = w + 22
			elseif tag:find("^ICON") or tag:find("^COLOR") then if not missing[tag] then missing[tag] = true; out("no tag: "..tag) end end
		else
			local ch = str:match("^[%z\1-\127\194-\244][\128-\191]*", i) or str:sub(i, i); i = i + #ch
			local b = { ch:byte(1, -1) }; local cp = b[1]; if #b == 2 then cp = (b[1]-192)*64 + b[2]-128 elseif #b == 3 then cp = (b[1]-224)*4096 + (b[2]-128)*64 + b[3]-128 end
			if cp == 10 then newline() else
				local gl = f.g[cp]; if not gl then if not missing[cp] then missing[cp] = true; out("no glyph: "..cp.." in "..fnt) end gl = f.g[63] end
				if cp == 32 then lastSpace = { #row, w } end
				row[#row+1] = { x=w + gl.a, g=gl, c=color, cp=cp }; w = w + gl.a + gl.b + gl.c end
		end
		if wrap and wrap > 0 and w > wrap and lastSpace then
			local keep, nx = lastSpace[1], lastSpace[2]; local rest = {}
			for k = keep + 2, #row do rest[#rest+1] = row[k] end
			for k = #row, keep + 1, -1 do row[k] = nil end
			local shift = rest[1] and rest[1].x or w; for _, q in ipairs(rest) do q.x = q.x - shift end
			local total = w; w = nx; newline(); row = rest; w = total - shift
		end
	end
	newline(); local mw = 0; for _, r in ipairs(rows) do mw = math.max(mw, r.w) end
	local lh = f.height + 2
	return rows, mw, #rows * lh, lh, f
end

------------------------------------------------------------------ controls
local function pair(s, dx, dy) if not s then return dx, dy end local a, b = s:match("^%s*([^,%.]+)[,%.]%s*([^,]+)$"); return a, b end
local M = {}
local Control = { __index = function(c, k) if M[k] then return M[k] end if type(k) == "string" and k:match("^[A-Z]") then error("control "..tostring(rawget(c, "id")).." ("..tostring(rawget(c, "tag"))..") has no method "..k, 2) end end }
local TEXTCACHE = {}
local function textsize(c) local key = c.font.."\0"..(c.wrap or 0).."\0"..c.text; local t = TEXTCACHE[key]; if not t then local rows, w, h, lh, f = layoutText(c.text, c.font, c.wrap); t = { rows, w, h, lh, f }; TEXTCACHE[key] = t end return t end
local function size(c)
	if c.tag == "Label" or c.tag == "TextButton" then local t = textsize(c); return t[2], t[3] end
	local pw, ph = SX, SY
	if (c.w == "F" or c.h == "F") and c.parent then pw, ph = size(c.parent) end
	return c.w == "F" and pw or c.w, c.h == "F" and ph or c.h
end
local loadContext
local function build(node, parent, ids, ctx)
	local a = node.a
	local c = setmetatable({ tag=node.tag, id=a.ID, parent=parent, kids={}, cb={}, a=a, hidden=(a.Hidden == "1" or a.Hidden == "true"), alpha=tonumber(a.Alpha) or 1, disabled=(a.Disabled == "1") }, Control)
	c.style = a.Style and STYLE[a.Style]
	if a.Style and not c.style then fail(ctx.name..": style "..a.Style) end
	local sa = c.style and c.style.a or {}
	local w, h = pair(a.Size or sa.Size, 0, 0); c.w = w == "F" and "F" or tonumber(w) or 0; c.h = h == "F" and "F" or tonumber(h) or 0
	local x, y = pair(a.Offset or sa.Offset, 0, 0); c.x, c.y = tonumber(x) or 0, tonumber(y) or 0
	c.anchor = a.Anchor or sa.Anchor or "L,T"; c.side = a.AnchorSide or "I,I"
	c.tex = a.Texture or sa.Texture; local ox, oy = pair(a.TextureOffset or sa.TextureOffset, 0, 0); c.ox, c.oy = tonumber(ox), tonumber(oy)
	c.font = a.Font or (parent and parent.font) or ctx.font; c.text = a.String and Locale.ConvertTextKey(a.String) or ""; c.wrap = tonumber(a.WrapWidth)
	c.shadow = a.FontStyle or "Shadow"
	if a.Length then c.h = tonumber(a.Length) end
	if a.Color then local r, gg, b, al = a.Color:match("(%d+),(%d+),(%d+),(%d+)"); if r then c.color = { r/255, gg/255, b/255, al/255 } end end
	if a.ToolTip then c.tip = Locale.ConvertTextKey(a.ToolTip) end
	if c.id and ids then if rawget(ids, c.id) then fail(ctx.name..": duplicate ID "..c.id) end ids[c.id] = c end
	if parent then parent.kids[#parent.kids+1] = c end
	if node.tag == "LuaContext" then
		local file = a.FileName
		if file:find("^IGR_") and readall(MOD.."/UI/"..file..".lua") or file == "IGR_RiversElement" or file == "IGR_ConfirmPopup" then c.w, c.h = "F", "F"; if a.Size == nil and file == "IGR_RiversElement" then c.w, c.h = 178, 173 end; loadContext(file, c) else out("not run: "..file) end
	end
	for _, k in ipairs(node.kids) do if k.tag ~= "GridData" then build(k, c, ids, ctx) end end
	return c
end
function M.SetHide(c, v) if type(v) ~= "boolean" then error("SetHide: "..type(v), 2) end c.hidden = v end
function M.IsHidden(c) return c.hidden end
function M.SetText(c, s) if type(s) ~= "string" and type(s) ~= "number" then error("SetText: "..type(s), 2) end if c.tag ~= "Label" and c.tag ~= "EditBox" and c.tag ~= "TextButton" then error("SetText on "..c.tag, 2) end c.text = tostring(s) end
function M.GetText(c) return c.text end
function M.SetWrapWidth(c, w) c.wrap = w end
function M.SetOffsetVal(c, x, y) if type(x) ~= "number" or type(y) ~= "number" then error("SetOffsetVal", 2) end c.x, c.y = x, y end
function M.SetOffset(c, v) c.x, c.y = v.x, v.y end
function M.SetSizeVal(c, x, y) if type(x) ~= "number" or type(y) ~= "number" then error("SetSizeVal", 2) end c.w, c.h = x, y end
function M.SetSizeX(c, x) if type(x) ~= "number" then error("SetSizeX", 2) end c.w = x end
function M.SetSizeY(c, y) if type(y) ~= "number" then error("SetSizeY", 2) end c.h = y end
function M.GetSizeX(c) return (size(c)) end
function M.GetSizeY(c) return (select(2, size(c))) end
function M.GetSizeVal(c) return size(c) end
function M.GetSize(c) local w, h = size(c); return { x=w, y=h } end
function M.SetTexture(c, t) if type(t) ~= "string" then error("SetTexture: "..type(t), 2) end c.tex = t end
function M.SetTextureOffset(c, v) if not v or not v.x then error("SetTextureOffset", 2) end c.ox, c.oy = v.x, v.y end
function M.SetTextureOffsetVal(c, x, y) c.ox, c.oy = x, y end
function M.SetAlpha(c, a) if type(a) ~= "number" then error("SetAlpha", 2) end c.alpha = a end
function M.SetDisabled(c, v) if type(v) ~= "boolean" then error("SetDisabled: "..type(v), 2) end c.disabled = v end
function M.SetToolTipString(c, s) if type(s) ~= "string" then error("SetToolTipString: "..type(s), 2) end c.tip = s end
function M.SetToolTipType(c, s) c.tiptype = s end
function M.SetToolTipCallback(c, f) c.tipf = f end
function M.RegisterCallback(c, k, f) if c.tag == "EditBox" then if type(k) ~= "function" then error("EditBox callback", 2) end c.edit = k else if k == nil or type(f) ~= "function" then error("RegisterCallback", 2) end c.cb[k] = f end end
function M.ReprocessAnchoring() end
function M.CalculateInternalSize() end
function M.DoAutoSize() end
function M.CalculateSize() end
function M.SetScrollValue(c, v) if type(v) ~= "number" then error("SetScrollValue", 2) end c.scroll = v end
function M.GetScrollValue(c) return c.scroll or 0 end
function M.SetAnchor(c, s) c.anchor = s end
function M.SetVoid1(c, v) c.void1 = v end
function M.SetVoids(c, a, b) c.void1, c.void2 = a, b end
function M.HasMouseOver() return OVERMAP end
function M.SetFontByName(c, f) if c.tag ~= "Label" then error("SetFontByName", 2) end c.font = f end
function M.TakeFocus(c) if c.tag ~= "EditBox" then error("TakeFocus", 2) end end
function M.ChangeParent() end
function M.SetColor(c, v) end
for k in pairs(M) do if k ~= "HasMouseOver" and not CONTROL[k] then out("harness-only control method "..k) end end
OVERMAP = true

------------------------------------------------------------------ contexts
local FILES = {}
for l in readall(WORK.."/lua_files.txt"):gmatch("[^\r\n]+") do local n, p = l:match("^(.-)|(.*)$"); FILES[n:lower()] = p end
local CTX, updates, inputs, typecontrols = {}, {}, {}, {}
function loadContext(name, control)
	local env = setmetatable({}, { __index=_G }); env._G = env
	local ctx = { name=name, env=env, control=control, ids={} }; CTX[name] = ctx
	env.print = function(...) end
	env.include = function(f) local key = f:lower():gsub("%.lua$", "")..".lua"; local p = FILES[key]; if not p then error("include "..f, 2) end local fn, e = loadstring(readall(p), "@"..f); if not fn then error(e) end setfenv(fn, env)(); return { f } end
	env.Controls = setmetatable(ctx.ids, { __index=function(_, k) error(name..": no control "..tostring(k), 2) end })
	local inst = {}
	env.LookUpControl = function(p) return PROFILE ~= "bare" and { SetHide=function() end } end
	env.ContextPtr = { BuildInstanceForControl=function(_, n, t, parent) if not inst[n] then error("instance "..n, 2) end for _, k in ipairs(inst[n].kids) do build(k, parent, t, ctx) end end,
		SetInputHandler=function(_, f) inputs[name] = f end, SetUpdate=function(_, f) updates[name] = f end, ClearUpdate=function() updates[name] = nil end, SetHide=function(_, v) control.hidden = v end, IsHidden=function() return control.hidden end, LookUpControl=function() return control end, SetShowHideHandler=function() end }
	env.TTManager = { GetTypeControlTable=function(_, n, t) for k, v in pairs(typecontrols[n] or {}) do t[k] = v end typecontrols[n.."_t"] = typecontrols[n.."_t"] or {}; table.insert(typecontrols[n.."_t"], t) end }
	local x = readall(MOD.."/UI/"..name..".xml") or readall(MOD.."/Core/"..name..".xml")
	if x then local root = parsexml(x, name); ctx.font = root.a.Font or "TwCenMT14"; control.font = ctx.font
		for _, n in ipairs(root.kids) do if n.tag == "ToolTipType" then local t = {} build(n.kids[1], nil, t, ctx); typecontrols[n.a.Name] = t end end
		for _, n in ipairs(root.kids) do if n.tag == "Instance" then inst[n.a.Name] = n elseif n.tag ~= "ToolTipType" then build(n, control, ctx.ids, ctx) end end end
	env.include(name)
	return ctx
end

------------------------------------------------------------------ drawing
local function place(c, px, py, pw, ph)
	local w, h = size(c); local ax, ay = c.anchor:match("(%a),(%a)"); local sx, sy = c.side:match("(%a),(%a)"); local x, y
	if ax == "L" then x = px + c.x - (sx == "O" and w or 0) elseif ax == "R" then x = sx == "O" and px + pw + c.x or px + pw - w - c.x else x = px + (pw - w) / 2 + c.x end
	if ay == "T" then y = py + c.y elseif ay == "B" then y = py + ph - h - c.y else y = py + (ph - h) / 2 + c.y end
	return math.floor(x + .5), math.floor(y + .5), w, h
end
local dl, hoverc
local overflow = {}
local function emit(kind, clip, x, y, w, h, col, tex, sx, sy, sw, sh)
	if x >= clip[1] + clip[3] or y >= clip[2] + clip[4] or x + w <= clip[1] or y + h <= clip[2] then return end
	dl:write(table.concat({ kind, clip[1], clip[2], clip[3], clip[4], x, y, w, h, col[1], col[2], col[3], col[4], tex or "", sx or 0, sy or 0, sw or 0, sh or 0 }, "|"), "\n") end
local function grid9(a, clip, x, y, w, h, col, extra)
	local function sz(k) local p, q = pair((extra and extra[k.."Size"]) or a[k.."Size"], 0, 0); return tonumber(p) or 0, tonumber(q) or 0 end
	local function tx(k) local p, q = pair(a[k.."TexStart"], 0, 0); return tonumber(p) or 0, tonumber(q) or 0 end
	if not a.ULSize then local lw = sz"L"; local cw, chh = sz"C"; local rw = sz"R"; local X = { {x, lw, "L"}, {x+lw, w-lw-rw, "C"}, {x+w-rw, rw, "R"} }
		for _, v in ipairs(X) do local sw, sh = sz(v[3]); local tx1, ty1 = tx(v[3]); emit("I", clip, v[1], y, v[2], h, col, a.Texture, tx1, ty1, sw, sh) end return end
	local lw, th = sz"UL"; local rw, bh = sz"LR"
	local cols, rows = { {x, lw}, {x+lw, w-lw-rw}, {x+w-rw, rw} }, { {y, th}, {y+th, h-th-bh}, {y+h-bh, bh} }
	local k = { {"UL","UC","UR"}, {"L","C","R"}, {"LL","LC","LR"} }
	for r = 1, 3 do for q = 1, 3 do local n = k[r][q]; local sw, sh = sz(n); local a1, b1 = tx(n); emit("I", clip, cols[q][1], rows[r][1], cols[q][2], rows[r][2], col, a.Texture, a1, b1, sw, sh) end end
end
local function drawtext(c, clip, x, y, alpha)
	local t = textsize(c); local f = t[5]; local base = { 1, .96, .82, alpha }
	if c.a.NormalState then base = { 1, .96, .82, alpha } end
	local cx = c.anchor:sub(1, 1) == "C" and c.wrap
	for r, row in ipairs(t[1]) do local ry = y + (r - 1) * t[4]; local rx = x + (cx and (t[2] - row.w) / 2 or 0)
		for pass = 1, 2 do for _, q in ipairs(row.row) do
			if q.icon then if pass == 2 then local n = q.icon.n - 1; emit("I", clip, rx + q.x, ry + (t[4] - 22) / 2, 22, 22, { 1, 1, 1, alpha }, ICONTEX[q.icon.tex], (n % 11) * 22, math.floor(n / 11) * 22, 22, 22) end
			elseif q.g.width > 0 then local col = pass == 1 and { 0, 0, 0, alpha } or (q.c and { q.c[1], q.c[2], q.c[3], alpha } or base)
				local px, py = rx + q.x - q.g.originx + (pass == 1 and 1 or 0), ry + f.ascent - q.g.originy + (pass == 1 and 1 or 0)
				emit("I", clip, px, py, q.g.width, q.g.height, col, f.name.."Base", q.g.u, q.g.v, q.g.width, q.g.height) end end end end
end
local function draw(c, px, py, pw, ph, clip, alpha, ctxname, path)
	if c.hidden then return end
	local x, y, w, h = place(c, px, py, pw, ph); alpha = alpha * c.alpha; c.abs = { x, y, w, h }
	local col = c.color and { c.color[1], c.color[2], c.color[3], c.color[4] * alpha } or { 1, 1, 1, alpha }
	if c.tag == "Label" or c.tag == "TextButton" then drawtext(c, clip, x, y, alpha)
		if c.text ~= "" and path.box and not (c.anchor == "C,B" and c.y < 0) and (x + w > path.box[1] + path.box[3] + 1 or x < path.box[1] - 1) then overflow[c.text:sub(1, 60).." ("..tostring(c.id)..", "..math.ceil(math.max(x + w - path.box[1] - path.box[3], path.box[1] - x)).." px)"] = true end
	elseif c.tag == "EditBox" then local k = c.tag; c.tag = "Label"; c.w0 = c.w; drawtext(c, clip, x, y, alpha); c.tag = k
	elseif c.tag == "Box" and c.color then emit("B", clip, x, y, w, h, col)
	elseif c.tag == "Image" or (c.tag == "Button" and c.tex) then if c.tex and w > 0 then emit("I", clip, x, y, w, h, col, c.tex, c.ox, c.oy, w, h) end
	elseif c.tag == "Grid" and c.style then grid9(c.style.a, clip, x, y, w, h, col, c.a)
	elseif c.tag == "GridButton" and c.style then local gd = c.style.kids[1]; grid9(STYLE[gd.a.Style].a, clip, x, y, w, h, col)
	elseif c.tag == "ScrollBar" then emit("I", clip, x, y, 18, h, col, c.style.a.Texture); emit("I", clip, x, y, 18, 18, col, "ScrollBar") 
	elseif c.tag == "UpButton" or c.tag == "DownButton" then emit("I", clip, x, y, 18, 18, col, c.style.a.Texture)
	elseif c.tag == "ShowOnMouseOver" then return end
	local kclip, box = clip, path.box
	if c.tag == "GridButton" or c.tag == "Button" then box = { x, y, w, h } end
	for _, k in ipairs(c.kids) do
		local kc, kx, ky = clip, x, y
		if c.tag == "ScrollPanel" and k.tag == "Container" then kc = { math.max(x, clip[1]), math.max(y, clip[2]), math.min(w, clip[3]), math.min(h, clip[4]) }; ky = y - (c.scrollpx or 0) end
		draw(k, kx, ky, w, h, kc, alpha, ctxname, { box=box })
	end
end
local top
local shots = 0
local function shot(name) for n, c in pairs(CTX) do local f, r = rawget(c.ids, "Field"), rawget(c.ids, "Container"); if f and r and not r.hidden then for _, k in ipairs(f.kids) do local t; for _, q in ipairs(k.kids) do if q.id == "Title" then t = q end end if t and not k.hidden and t:GetSizeX() > 110 then overflow["row name "..t.text] = true end end end end
	dl = io.open(WORK.."/"..name..".draw", "w"); draw(top, 0, 0, SX, SY, { 0, 0, SX, SY }, 1, "", {}); dl:close(); shots = shots + 1
	for n, c in pairs(CTX) do local f, p, r = rawget(c.ids, "Field"), rawget(c.ids, "ScrollPanel"), rawget(c.ids, "Container"); if f and p and r and not r.hidden then out(("height %-22s %5d of %d"):format(name, f.h, p.h)) end end end

------------------------------------------------------------------ session
-- What the test itself removes
local function kill(u) TESTING = true; u:Kill(); TESTING = false end
local function step(name, f) local ok, e = xpcall(f, function(e) return tostring(e).."\n"..debug.traceback("", 2) end); if ok then out("ok   "..name) else fail(name..": "..e) end end
local function check(v, what) if not v then error("check failed: "..what, 2) end end
local function click(c, b) if c.disabled then error("disabled: "..tostring(c.id), 2) end local f = c.cb[b or Mouse.eLClick]; if not f then error("no callback: "..tostring(c.id), 2) end f(c.void1, c.void2, c) end
local function type_(c, s) c.text = s; c.edit(s) end
local function visit(c, f) if c.hidden then return end f(c) for _, k in ipairs(c.kids) do visit(k, f) end end
local function field(name) return CTX[name].ids.Field end
local function labels(name, id) local t = {} visit(field(name), function(c) if c.id == id then t[#t+1] = c end end) return t end
local function button(name, text) local r; visit(field(name), function(c) if c.id == "Label" and c.parent.id == "Button" and (c.text:find(text, 1, true) or c.parent.tip == text or (c.text:match("^(.-)%.%.%.$") and #c.text > 8 and text:sub(1, #c.text - 3) == c.text:sub(1, -4))) then r = r or c.parent end end) if not r then error("no button "..text, 2) end return r end
-- Icons have no names, so tiles are found by their tooltips, like a player would
local function part(c, id) if c.id == id then return c end for _, k in ipairs(c.kids) do local r = part(k, id); if r then return r end end end
local tipnames = {}
local function tile(name, text) local r, n = nil, {}; visit(field(name), function(c) if r or not c.tipf or c.id ~= "Button" then return end c.tipf(); local s = part(typecontrols.IGR_ToolTip.Frame or typecontrols.IGR_ToolTip_t[1].Frame, "SmallLabel"); local l = part(typecontrols.IGR_ToolTip.Frame, "LargeLabel")
	local shown = (s.hidden and l or s).text:match("%[COLOR_POSITIVE_TEXT%](.-)%[ENDCOLOR%]"); n[#n+1] = tostring(shown); if shown == text then r = c end end)
	if not r then error("no tile "..text.." in: "..table.concat(n, ", ", 1, math.min(#n, 14)), 2) end return r end
local function txt(k) return Locale.ConvertTextKey(k) end
local function inhand(s) return Locale.ConvertTextKey("TXT_KEY_IGR_IN_HAND", s) end
local function tab(id) LuaEvents.IGR_SetTab(id) end
local function key(k, ctrl) keyCtrl = ctrl or false; inputs.IGR_Window(KeyEvents.KeyDown, Keys[k]); keyCtrl = false end
local function mouse(e, x, y) HEX = { x, y }; OVERMAP = true; inputs.IGR_Window(e, 0, 0) end
local terrain = { grass=txt"TXT_KEY_TERRAIN_GRASS", desert=txt"TXT_KEY_TERRAIN_DESERT", forest=txt"TXT_KEY_FEATURE_FOREST" }

top = setmetatable({ tag="Container", kids={}, x=0, y=0, w="F", h="F", anchor="L,T", side="I,I", alpha=1, hidden=false, a={}, cb={} }, Control)
local function sub(n) local c = setmetatable({ tag="Container", id=n, kids={}, x=0, y=0, w="F", h="F", anchor="L,T", side="I,I", alpha=1, hidden=false, a={}, cb={}, parent=top }, Control); top.kids[#top.kids+1] = c; return c end
step("load controller", function() loadContext("IGR_Controller_All", sub"ctl") end)
step("load window", function() loadContext("IGR_Window", sub"win") end)
if failures > 0 then out("RESULT "..failures.." failures"); log:close(); return end
-- A new game: two units, no city, nothing selected. Every tab has to say what can be done in it.
step("new game", function() Players[0]:InitUnit((GameInfo.Units.UNIT_SETTLER or GameInfo.Units.UNIT_COLONIST).ID, 10, 8); Players[0]:InitUnit(GameInfo.Units.UNIT_WARRIOR.ID, 11, 8); Events.LoadScreenClose(); OVERMAP = false; key("I", true); check(not CTX.IGR_Window.ids.Container.hidden, "opens")
	for _, v in ipairs{ {"VK_F1","terrain"}, {"VK_F2","city"}, {"VK_F4","units"}, {"VK_F6","players"}, {"VK_F7","techs"}, {"VK_F8","policies"} } do key(v[1]); shot("start-"..v[2]); local c = CTX[({ terrain="IGR_TerrainPanel", city="IGR_CitiesPanel", units="IGR_UnitsPanel", players="IGR_PlayersPanel", techs="IGR_TechsPanel", policies="IGR_PoliciesPanel" })[v[2]]].ids; check(c.Field.h > 350, "nearly empty: "..v[2].." "..c.Field.h) end
	key("VK_F2"); local n = 0; click(tile("IGR_CitiesPanel", txt(GameInfo.Buildings.BUILDING_MONUMENT.Description))); local city = Map.GetPlot(10, 8); check(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_FOUND_HERE").disabled, "no tile yet")
	click(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_FOUND_SETTLER")); check(city.city and #city.units == 0, "settler founds and is gone"); check(Players[0]:GetCapitalCity() == city.city, "capital"); check(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_ALL_CITIES"), "city is chosen"); shot"start-founded"; click(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_ALL_CITIES")); check(button("IGR_CitiesPanel", "Berlin"), "listed"); city.city:Kill(); key("VK_F1"); OVERMAP = true; key("VK_ESCAPE"); for _, u in ipairs{ Map.GetPlot(10, 8), Map.GetPlot(11, 8) } do while u.units[1] do kill(u.units[1]) end end end)
step("open", function() Events.SerialEventGameMessagePopup.Add(function(t) if t and t.Text then fail("message: "..t.Text) end end); Players[0]:InitCity(10, 8); Players[0]:InitCity(12, 5); Players[1]:InitCity(20, 13); Players[22]:InitCity(22, 2); Players[0]:InitUnit(GameInfo.Units.UNIT_WARRIOR.ID, 10, 8); Events.LoadScreenClose(); key("I", true); check(not CTX.IGR_Window.ids.Container.hidden, "opens") end)
if failures > 0 then out("RESULT "..failures.." failures"); log:close(); return end
step("no tile chosen", function() shot"terrain-empty" end)
step("edit a tile", function()
	mouse(MouseEvents.LButtonDown, 14, 8); local p = Map.GetPlot(14, 8); shot"terrain"
	click(tile("IGR_TerrainPanel", terrain.desert)); check(p.terrain == T"TERRAIN_DESERT", "desert")
	click(tile("IGR_TerrainPanel", terrain.grass)); click(tile("IGR_TerrainPanel", terrain.forest)); check(p.feature == GameInfo.Features.FEATURE_FOREST.ID, "forest")
	check(not part(tile("IGR_TerrainPanel", terrain.forest), "Owned").hidden and not part(tile("IGR_TerrainPanel", terrain.forest), "SelectionFrame").hidden, "marked as there and in hand"); check(CTX.IGR_Sidebar.ids.HandName.text == inhand(terrain.forest) and not CTX.IGR_Sidebar.ids.HandIcon.hidden, "hand slot")
	key("Z", true); check(p.feature == -1, "undo"); key("Y", true); check(p.feature == GameInfo.Features.FEATURE_FOREST.ID, "redo"); key("Z", true); key("Z", true); check(p.terrain == T"TERRAIN_DESERT", "undo 2"); key("Z", true); check(p.terrain == T"TERRAIN_GRASS", "undo 3")
	click(tile("IGR_TerrainPanel", txt"TXT_KEY_RESOURCE_IRON")); check(p.resource == GameInfo.Resources.RESOURCE_IRON.ID, "iron"); local before = p.num; click(CTX.IGR_TerrainPanel.ids.ResourceAmountUp); check(p.num == before + 1, "amount "..p.num.." after "..before); shot"terrain-iron"
	click(button("IGR_TerrainPanel", txt"TXT_KEY_IGR_YOUR_LAND_SETTING")); check(p.owner == 0, "owner") end)
step("city tile is protected", function() mouse(MouseEvents.LButtonDown, 10, 8); local p = Map.GetPlot(10, 8); click(tile("IGR_TerrainPanel", txt"TXT_KEY_IGR_COAST_OR_LAKE")); check(p.ptype == 2, "still land"); click(tile("IGR_TerrainPanel", terrain.forest)); check(p.feature == -1, "no forest") end)
step("click again to deselect", function() mouse(MouseEvents.LButtonDown, 10, 8); check(part(tile("IGR_TerrainPanel", terrain.grass), "Owned").hidden, "no marks without a tile"); shot"terrain-hand" end)
step("brush leaves the selected tile", function() mouse(MouseEvents.LButtonDown, 14, 8); mouse(MouseEvents.RButtonDown, 15, 8); mouse(MouseEvents.RButtonUp, 15, 8); local before = Map.GetPlot(14, 8).terrain; click(tile("IGR_TerrainPanel", terrain.desert)); check(Map.GetPlot(14, 8).terrain == before, "tile is no longer selected"); key("Z", true) end)
step("pick up", function() local p = Map.GetPlot(14, 8); p.feature = GameInfo.Features.FEATURE_FOREST.ID; local hand = CTX.IGR_Sidebar.ids.HandName; keyCtrl = true; mouse(MouseEvents.LButtonDown, 14, 8); check(hand.text == inhand(txt"TXT_KEY_RESOURCE_IRON"), "iron, got "..hand.text); mouse(MouseEvents.LButtonDown, 14, 8); check(hand.text == inhand(terrain.forest), "below it, got "..hand.text); keyCtrl = false
	check(part(tile("IGR_TerrainPanel", terrain.forest), "Owned").hidden, "nothing selected"); mouse(MouseEvents.RButtonDown, 15, 9); mouse(MouseEvents.RButtonUp, 15, 9); check(Map.GetPlot(15, 9).feature == p.feature, "placed"); key("Z", true); p.feature = -1 end)
step("quick keys", function() local row = {}; local desert; visit(field"IGR_TerrainPanel", function(c) if c.id == "Slot" and c.text ~= "" then row[#row+1] = c.text end end); check(#row >= 3 and #row <= 9, #row.." slots"); click(tile("IGR_TerrainPanel", terrain.desert)); visit(field"IGR_TerrainPanel", function(c) if c.id == "Button" and c.tipf and part(c, "Slot").text ~= "" and not part(c, "SelectionFrame").hidden then desert = part(c, "Slot").text end end)
	click(tile("IGR_TerrainPanel", terrain.grass)); inputs.IGR_Window(KeyEvents.KeyDown, 48 + tonumber(desert)); check(CTX.IGR_Sidebar.ids.HandName.text == inhand(terrain.desert), "key "..desert); OVERMAP = false; click(tile("IGR_TerrainPanel", terrain.grass)); inputs.IGR_Window(KeyEvents.KeyDown, 48 + tonumber(desert)); check(CTX.IGR_Sidebar.ids.HandName.text == inhand(terrain.grass), "not while typing"); OVERMAP = true
	for _, v in ipairs{ "FEATURE_FOREST", "FEATURE_JUNGLE", "FEATURE_MARSH", "FEATURE_ICE", "FEATURE_OASIS", "FEATURE_FALLOUT", "FEATURE_FLOOD_PLAINS" } do click(tile("IGR_TerrainPanel", txt(GameInfo.Features[v].Description))) end local _, n = store.slots_terrain:gsub("[^;]+", ""); check(n <= 9, n.." stored") end)
step("paint", function() key("VK_F3"); click(CTX.IGR_TerrainPanel.ids.Brush2Button); click(tile("IGR_TerrainPanel", terrain.desert)); mouse(MouseEvents.RButtonDown, 16, 10)
	local n = 0; for i = 0, W*H-1 do if plots[i].terrain == T"TERRAIN_DESERT" then n = n + 1 end end check(n == 19, "19 tiles, got "..n); visit(field"IGR_TerrainPanel", function(c) if c.id == "Icon" then check(c.alpha == 1, "all brushes look available") end end); HEX = {17, 10}; Events.SerialEventMouseOverHex(17, 10); mouse(MouseEvents.RButtonUp, 17, 10); shot"paint"
	key("Z", true); n = 0; for i = 0, W*H-1 do if plots[i].terrain == T"TERRAIN_DESERT" then n = n + 1 end end check(n == 0, "one undo for the stroke, left "..n) end)
step("search", function() local s = CTX.IGR_Sidebar.ids; type_(s.SearchBox, terrain.forest:sub(1, 4):lower()); check(#labels("IGR_TerrainPanel", "NameLabel") >= 1 and #labels("IGR_TerrainPanel", "NameLabel") < 6, "few results"); shot"search"; type_(s.SearchBox, "zzz"); shot"search-none"; click(s.ClearSearch); check(#labels("IGR_TerrainPanel", "Icon") > 40, "all back")
	local warrior = txt(GameInfo.Units.UNIT_WARRIOR.Description); type_(s.SearchBox, warrior:lower()); local count; for _, c in ipairs(s.ToolList.kids) do local k = part(c, "Key"); if c.tip and c.tip:find("(F4)", 1, true) then count = k.text end end check(count and count:find"%d", "number beside the units: "..tostring(count)); shot"search-all"; key("VK_F4"); check(s.SearchBox.text == warrior:lower(), "search goes on"); click(tile("IGR_UnitsPanel", warrior)); key("VK_F6"); check(s.SearchBox.text == "", "search ends"); key("VK_F1"); key("F", true) end)
step("favourite", function() click(tile("IGR_TerrainPanel", terrain.forest), Mouse.eRClick); check(store.slots_terrain:find("*features:FEATURE_FOREST", 1, true), tostring(store.slots_terrain)); click(tile("IGR_TerrainPanel", terrain.forest), Mouse.eRClick); check(not store.slots_terrain:find("*", 1, true), "released") end)
step("city", function() key("VK_F2"); mouse(MouseEvents.LButtonDown, 10, 8); local c = Map.GetPlot(10, 8).city; c.fol = { [1]=5, [2]=2 }; LuaEvents.IGR_Update(); shot"city"
	click(CTX.IGR_CitiesPanel.ids.PopulationUp); check(c.pop == 9, "population"); type_(CTX.IGR_CitiesPanel.ids.CityNameBox, "Basel"); check(c.name == "Basel", "name")
	local b = GameInfo.Buildings.BUILDING_MONUMENT; click(tile("IGR_CitiesPanel", txt(b.Description))); check(c.real[b.ID] == 1, "monument"); keyShift = true; click(tile("IGR_CitiesPanel", txt(b.Description))); check(c.real[b.ID] == 2, "second"); click(tile("IGR_CitiesPanel", txt(b.Description)), Mouse.eRClick); keyShift = false; check(c.real[b.ID] == 0, "removed")
	keyCtrl = true; click(tile("IGR_CitiesPanel", txt(b.Description))); keyCtrl = false; check(c.free[b.ID] == 1, "free")
	for _, n in ipairs{"HEAL_CITY_BUTTON","HURRY_CITY_BUTTON","EXPAND_CITY_BUTTON","LOVE_KING_10_BUTTON","LOVE_KING_250_BUTTON","OCCUPIED_CITY_CB","PUPPET_CITY_CB","RECONQUERED_CITY_CB","NEVER_LOST_CITY_CB"} do click(button("IGR_CitiesPanel", txt("TXT_KEY_IGR_"..n))) end
	check(c.NeverLost and not c.Puppet, "status"); visit(field"IGR_CitiesPanel", function(k) if k.id == "FollowersUp" and not k.disabled and not DONE then DONE = true; click(k) end end); shot"city-2"
	local d = button("IGR_CitiesPanel", txt"TXT_KEY_IGR_DISBAND_CITY_BUTTON"); click(d); check(Map.GetPlot(10, 8).city, "asks first") end)
step("units on the tile", function() key("VK_F4"); click(CTX.IGR_Sidebar.ids.HandSlot); check(CTX.IGR_Sidebar.ids.HandIcon.hidden, "empty hand"); shot"tile-units"; local u = Map.GetPlot(10, 8).units[1]; u.damage = 30
	for _, n in ipairs{"HEAL_UNIT_BUTTON","PROMOTE_UNIT_BUTTON","RESTORE_MOVES_UNIT_BUTTON","RESET_ATTACK_UNIT_BUTTON",not VP and "ADD_MOVE_UNIT_BUTTON" or nil} do click(button("IGR_UnitsPanel", txt("TXT_KEY_IGR_"..n))) end check(u.damage == 0 and u.xp > 0, "healed, promoted")
	click(button("IGR_UnitsPanel", txt"TXT_KEY_IGR_MOVE_UNIT")); check(not CTX.IGR_Sidebar.ids.HandIcon.hidden, "in the hand"); mouse(MouseEvents.RButtonDown, 8, 8); check(u.plot.x == 8, "teleported"); check(CTX.IGR_Sidebar.ids.Result.text ~= "", "says so")
	local d = button("IGR_UnitsPanel", txt"TXT_KEY_IGR_DISBAND_UNIT_BUTTON"); click(d); check(not u.dead, "asks"); click(button("IGR_UnitsPanel", "COLOR_NEGATIVE_TEXT")); check(u.dead, "deleted") end)
step("found a city", function() local P2 = "IGR_CitiesPanel"; key("VK_F2"); LuaEvents.IGR_SelectPlot(nil); shot"cities"; click(button(P2, txt"TXT_KEY_IGR_FOUND_ON_MAP")); mouse(MouseEvents.RButtonDown, 2, 2); check(not Map.GetPlot(2, 2).city, "not on water"); shot"new-city"; mouse(MouseEvents.RButtonDown, 18, 12); check(Map.GetPlot(18, 12).city, "founded"); check(CTX.IGR_Sidebar.ids.HandIcon.hidden, "hand is empty again"); check(CTX.IGR_Sidebar.ids.Result.text ~= "", "says so")
	mouse(MouseEvents.RButtonDown, 17, 2); check(not Map.GetPlot(17, 2).city, "only once"); mouse(MouseEvents.LButtonDown, 16, 12); click(button(P2, txt"TXT_KEY_IGR_FOUND_HERE")); check(Map.GetPlot(16, 12).city, "on the tile"); click(button(P2, txt"TXT_KEY_IGR_NEXT_CITY")); mouse(MouseEvents.LButtonDown, 20, 12); shot"no-city"
	keyShift = true; click(button(P2, txt"TXT_KEY_IGR_FOUND_ON_MAP")); mouse(MouseEvents.RButtonDown, 20, 9); mouse(MouseEvents.RButtonDown, 22, 9); keyShift = false; check(Map.GetPlot(20, 9).city and Map.GetPlot(22, 9).city, "several with Shift"); inputs.IGR_CitiesPanel(KeyEvents.KeyDown, Keys.VK_ESCAPE); check(CTX.IGR_Sidebar.ids.HandIcon.hidden, "Esc empties the hand") end)
step("choose cities", function() local P2 = "IGR_CitiesPanel"; LuaEvents.IGR_SelectPlot(nil); local paris = Map.GetPlot(20, 13); paris.city.name = "Paris"; LuaEvents.IGR_Update(); local s = CTX.IGR_Sidebar.ids.SearchBox; type_(s, "paris"); check(button(P2, "Paris"), "found"); check(not pcall(button, P2, "Hamburg"), "others hidden"); shot"search-city"; click(button(P2, "Paris")); type_(s, ""); shot"foreign-city"
	click(button(P2, Locale.ConvertTextKey("TXT_KEY_IGR_TAKE_CITY", Players[0]:GetCivilizationShortDescription()))); check(paris.city.owner == 0, "taken"); Players[1]:AcquireCity(paris.city)
	LuaEvents.IGR_SelectPlayer(63); key("VK_F2"); LuaEvents.IGR_SelectPlot(nil); shot"barbarians"; check(not pcall(button, P2, txt"TXT_KEY_IGR_FOUND_ON_MAP"), "no barbarian city"); for _, k in ipairs{ "VK_F6", "VK_F8" } do key(k) end LuaEvents.IGR_SelectPlayer(0)
	key("VK_F7"); LuaEvents.IGR_BannerClick(paris); check(not CTX.IGR_CitiesPanel.ids.Container.hidden and button(P2, txt"TXT_KEY_IGR_ALL_CITIES"), "name on the map leads to the city") end)
step("last city", function() local p = Players[0]; local keep, units = p.cities, PL.GetNumUnits; local c = Map.GetPlot(10, 8).city; p.cities = { c }; PL.GetNumUnits = function() return 0 end; key("VK_F2"); LuaEvents.IGR_SelectPlot(c.plot); click(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_DISBAND_CITY_BUTTON")); click(button("IGR_CitiesPanel", "COLOR_NEGATIVE_TEXT")); check(c.plot.city == c, "kept"); p.cities, PL.GetNumUnits = keep, units; LuaEvents.IGR_SelectPlot(nil) end)
step("units", function() key("VK_F4"); shot"units"; local P2 = "IGR_UnitsPanel"; mouse(MouseEvents.RButtonDown, 7, 7); check(#Map.GetPlot(7, 7).units == 0, "nothing in the hand yet"); click(tile(P2, txt(GameInfo.Units.UNIT_WORKER.Description))); shot"units-hand"; mouse(MouseEvents.RButtonDown, 7, 7); check(#Map.GetPlot(7, 7).units == 1, "placed"); keyShift = true; mouse(MouseEvents.RButtonDown, 7, 7); keyShift = false; check(#Map.GetPlot(7, 7).units == 2, "Shift destroys nothing")
	click(tile(P2, txt"TXT_KEY_IGR_REMOVE_UNITS")); mouse(MouseEvents.RButtonDown, 7, 7); mouse(MouseEvents.RButtonDown, 7, 7); mouse(MouseEvents.RButtonDown, 7, 7); check(#Map.GetPlot(7, 7).units == 0, "removed")
	click(CTX.IGR_UnitsPanel.ids.LevelUp); click(tile("IGR_UnitsPanel", txt(GameInfo.Units.UNIT_ARCHER.Description))); mouse(MouseEvents.RButtonDown, 7, 7); check(Map.GetPlot(7, 7).units[1].xp > 0, "level") 
	keyCtrl = true; Players[0]:InitUnit(GameInfo.Units.UNIT_WARRIOR.ID, 6, 7); mouse(MouseEvents.LButtonDown, 6, 7); keyCtrl = false; check(CTX.IGR_Sidebar.ids.HandName.text == inhand(txt(GameInfo.Units.UNIT_WARRIOR.Description)), "picked up")
	local jaguar = txt(GameInfo.Units.UNIT_AZTEC_JAGUAR.Description); check(not pcall(tile, "IGR_UnitsPanel", jaguar), "uniques of others are hidden"); click(button("IGR_UnitsPanel", txt"TXT_KEY_IGR_SHOW_UNIQUES")); check(tile("IGR_UnitsPanel", jaguar), "shown"); LuaEvents.IGR_UpdateOptions{ showNames = true }; LuaEvents.IGR_Update(); shot"units-names"; LuaEvents.IGR_UpdateOptions{ showNames = false, showUniques = false }; LuaEvents.IGR_Update() end)
step("players", function() key("VK_F6"); shot"players"; click(CTX.IGR_PlayersPanel.ids.GoldUp); check(Players[0].gold == 350, "gold")
	for _, n in ipairs{"FREE_TECH_BUTTON","FREE_POLICY_BUTTON","GOLDEN_AGE_10_BUTTON","REVEAL_MAP_BUTTON","EXPLORE_MAP_BUTTON"} do click(button("IGR_PlayersPanel", txt("TXT_KEY_IGR_"..n))) end
	LuaEvents.IGR_FilterSelected"diplomacy"
	for _, n in ipairs{"MEET","MAKE_PEACE","DECLARE_WAR","DECLARE_WAR_BY","SIGN_DOF","FORM_TEAM","DENOUNCE","DENOUNCED_BY","MAX_MINOR_INFLUENCE","FLAG_STATE_LIBERATED","SET_EMBARGO"} do local ok = true, nil; if VP and n == "SET_EMBARGO" then check(not pcall(button, "IGR_PlayersPanel", txt"TXT_KEY_IGR_SET_EMBARGO"), "no embargo in Vox Populi") break end local ok, e = xpcall(function() click(button("IGR_PlayersPanel", txt("TXT_KEY_IGR_"..n))); local first; visit(field"IGR_PlayersPanel", function(c) if c.id == "NameLabel" then first = first or c.parent end end) if first then click(first) end end, function(e) return e..debug.traceback() end) if not ok then fail("diplomacy "..n..": "..e) end end shot"diplomacy" end)
step("techs", function() key("VK_F7"); shot"techs"; click(tile("IGR_TechsPanel", txt"TXT_KEY_TECH_MINING_TITLE")); check(Teams[0].tech[GameInfo.Technologies.TECH_MINING.ID], "mining"); keyShift = true; click(tile("IGR_TechsPanel", txt"TXT_KEY_TECH_IRON_WORKING_TITLE")); keyShift = false; check(Teams[0].tech[GameInfo.Technologies.TECH_BRONZE_WORKING.ID], "prerequisites"); shot"techs-2" end)
step("policies", function() key("VK_F8"); shot"policies"; visit(field"IGR_PoliciesPanel", function(c) if c.id == "ExtraButton" and not DONE2 then DONE2 = true; click(c) end end); local n = 0
	while true do local hit; visit(field"IGR_PoliciesPanel", function(c) if c.id == "Button" and not hit then local on, icon icon = part(c, "Icon"); if icon then on = not part(c, "Owned").hidden end if icon and icon.alpha == 1 and not on then hit = c end end end) if not hit then break end click(hit); n = n + 1; if n > 40 then break end end
	check(n == 5, "five policies, got "..n); local fin = GameInfo.Policies.POLICY_TRADITION_FINISHER; check(Players[0].pol[fin.ID], "finisher"); shot"policies-2" end)
step("choose a player", function() click(CTX.IGR_Sidebar.ids.PlayerButton); shot"choose-player"; click(tile("IGR_PlayerSelection", "Napoleon")); check(active == 1, "active player"); check(not CTX.IGR_PoliciesPanel.ids.Container.hidden, "back to the last tab"); shot"other-player"; LuaEvents.IGR_SelectPlayer(0) end)
step("options", function() click(CTX.IGR_Sidebar.ids.OptionsButton); shot"options"; click(button("IGR_OptionsPanel", txt"TXT_KEY_IGR_SHOW_YIELDS")); check(store.ShowYields == "false", "stored"); click(CTX.IGR_Sidebar.ids.OptionsButton) end)
step("collapse", function() click(CTX.IGR_Sidebar.ids.CollapseButton); shot"collapsed"; click(CTX.IGR_Sidebar.ids.CollapseButton) end)
step("tooltips", function() for _, n in ipairs{"IGR_TerrainPanel","IGR_CitiesPanel","IGR_UnitsPanel","IGR_TechsPanel","IGR_PoliciesPanel","IGR_PlayersPanel"} do local seen, count, bad = {}, 0, 0
	local function all(c) if c.tipf then count = count + 1; local ok, e = pcall(c.tipf); if not ok and not seen[e] then seen[e] = true; bad = bad + 1; if bad <= 3 then fail("tooltip "..n..": "..tostring(e)) end end end for _, k in ipairs(c.kids) do all(k) end end all(field(n)); out("  "..n..": "..count.." tooltips") end end)
step("no pantheon without a capital", function() Players[0].cities, Players[0].pan = {}, false; local old = PL.HasCreatedPantheon; PL.HasCreatedPantheon, PL.HasCreatedReligion = no, no; key("VK_F6"); LuaEvents.IGR_FilterSelected"all"; local b = button("IGR_PlayersPanel", txt"TXT_KEY_IGR_FOUND_PANTHEON"); check(b.disabled, "disabled"); check(b.tip == txt"TXT_KEY_IGR_NEEDS_CAPITAL", "says why")
	Map.GetPlot(20, 3).owner = -1; key("VK_F1"); check(button("IGR_TerrainPanel", txt"TXT_KEY_IGR_YOUR_LAND_SETTING").disabled, "nor without a tile"); mouse(MouseEvents.LButtonDown, 20, 3); check(button("IGR_TerrainPanel", txt"TXT_KEY_IGR_YOUR_LAND_SETTING").disabled, "no land without a city") end)
step("first city gets a palace, which stays", function() key("VK_F2"); LuaEvents.IGR_FilterSelected"all"; click(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_FOUND_HERE")); local c = Map.GetPlot(20, 3).city; check(Players[0]:GetCapitalCity() == c, "capital")
	local name = txt(GameInfo.Buildings.BUILDING_PALACE.Description); click(tile("IGR_CitiesPanel", name)); check(Players[0]:GetCapitalCity() == c, "kept"); keyShift = true; click(tile("IGR_CitiesPanel", name), Mouse.eRClick); keyShift = false; check(Players[0]:GetCapitalCity() == c, "kept 2"); mouse(MouseEvents.LButtonDown, 15, 3); click(button("IGR_CitiesPanel", txt"TXT_KEY_IGR_FOUND_HERE")); click(tile("IGR_CitiesPanel", name)); check(Players[0]:GetCapitalCity() == Map.GetPlot(15, 3).city and c.real[PALACE] == 0, "moved") end)
step("undo under a new city", function() key("VK_F1"); mouse(MouseEvents.LButtonDown, 18, 6); click(tile("IGR_TerrainPanel", terrain.desert)); Players[0]:InitCity(18, 6); key("Z", true); check(Map.GetPlot(18, 6).terrain == T"TERRAIN_DESERT", "tile left alone"); mouse(MouseEvents.LButtonDown, 18, 6); click(tile("IGR_TerrainPanel", txt"TXT_KEY_TERRAIN_MOUNTAIN")); check(Map.GetPlot(18, 6).ptype == 2, "no mountain") end)
step("teleport of a unit that dies", function() local u = Players[0]:InitUnit(GameInfo.Units.UNIT_WARRIOR.ID, 6, 6); key("VK_F4"); mouse(MouseEvents.LButtonDown, 6, 6); while Map.GetPlot(6, 6).units[2] do kill(Map.GetPlot(6, 6).units[1]) end u = Map.GetPlot(6, 6).units[1]; click(button("IGR_UnitsPanel", txt"TXT_KEY_IGR_MOVE_UNIT")); kill(u); mouse(MouseEvents.RButtonDown, 8, 9); check(#Map.GetPlot(8, 9).units == 0, "nothing moved") end)
step("diplomacy of city-states and barbarians", function() for _, id in ipairs{22} do LuaEvents.IGR_SelectPlayer(id); key("VK_F6"); LuaEvents.IGR_FilterSelected"diplomacy"
	for _, n in ipairs{"SIGN_DOF","DENOUNCE","DENOUNCED_BY","MAX_MINOR_INFLUENCE","FLAG_STATE_LIBERATED"} do click(button("IGR_PlayersPanel", txt("TXT_KEY_IGR_"..n))); visit(field"IGR_PlayersPanel", function(c) if c.id == "ExtraButton" and not c.disabled then click(c) end end) end end LuaEvents.IGR_SelectPlayer(0)
	for _, n in ipairs{"DENOUNCE","DENOUNCED_BY"} do click(button("IGR_PlayersPanel", txt("TXT_KEY_IGR_"..n))); visit(field"IGR_PlayersPanel", function(c) if c.id == "ExtraButton" and not c.disabled then click(c) end end) end end)
step("kill own civilization", function() local killed; PL.KillCities = function(p) check(active ~= p.id, "active player killed"); p.alive = false; killed = p.id end; LuaEvents.IGR_FilterSelected"all"; local n = txt"TXT_KEY_IGR_KILL_CIV_BUTTON"; click(button("IGR_PlayersPanel", n)); check(not killed, "asks"); local b; visit(field"IGR_PlayersPanel", function(c) if c.id == "Label" and c.text:find("COLOR_NEGATIVE_TEXT", 1, true) then b = c.parent end end); click(b); check(killed == 0, "killed"); key("VK_ESCAPE"); check(active ~= 0, "no dead active player"); Players[0].alive = true; active = 0; key("I", true) end)
step("close and reopen", function() key("VK_ESCAPE"); check(CTX.IGR_Window.ids.Container.hidden, "closed"); key("I", true); check(not CTX.IGR_Window.ids.Container.hidden, "open"); key("VK_F1") end)
for k in pairs(overflow) do out("overflow: "..k) end
out("RESULT "..failures.." failures, "..shots.." pictures"); log:close()
