-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_CitiesPanel");
IGE = nil;

local data = {};
local buildingIndex = {};
local buildingGroups = {};
local religionRows = InstanceManager:new("ReligionInstance", "Row", Controls.ReligionBlock);
local currentPlot = nil;
local currentCity = nil;
local newCity = { selected = false };	-- what is in the hand when a city is to be founded
local keepReligionOrder = false;
local panel = nil;

--===============================================================================================
-- RELIGION
-- The functions of the game can only convert a share of one religion to another, so the
-- wanted numbers are reached in small steps.
--===============================================================================================
function SetReligionState(state)
	-- What is the majority?
	local maxFollowers = -1;
	local majority = -1;
	for i in pairs(state) do
		state[i] = math.floor(state[i] + 0.5)
		if state[i] > maxFollowers then
			majority = i;
			maxFollowers = state[i]
		end
	end

	-- EDIT: Those crashes may actually have only been caused by tests with a religion not founded yet. Doesn't matter, leave the code like that
	-- ConvertPercentFollowers is full of nasty bugs (can only convert from majority to minority) hence this twisted method
	currentCity:AdoptReligionFully(majority);

	for i, v in pairs(state) do
		if i ~= majority and i >= 0 then
			-- Convert 1% at a time because followers are internally stored as real numbers.
			local steps = 0;
			while (currentCity:GetNumFollowers(i) + 0.5) < v and steps < 200 do
				steps = steps + 1;
				currentCity:ConvertPercentFollowers(i, majority, 1)
			end
		end
	end

	-- We do atheists in the end because of a rounding error in civ5 (sum of followers can be population + 1)
	-- Since they're never displayed, we actually use the majority as a loop condition.
	if majority >= 0 then
		local steps = 0;
		while (currentCity:GetNumFollowers(majority) - 0.5) > state[majority] and steps < 200 do
			steps = steps + 1;
			currentCity:ConvertPercentFollowers(-1, majority, 1)
		end
	end
end

-------------------------------------------------------------------------------------------------
function ConvertState(state, sourceID, targetID, toConvert)
	-- Enough people from that other religion?
	local converted = toConvert
	if state[sourceID] < toConvert then
		converted = state[sourceID]
	end

	state[sourceID] = state[sourceID] - converted;
	state[targetID] = state[targetID] + converted;
	return toConvert - converted;
end

-------------------------------------------------------------------------------------------------
local function OnReligionChanged()
	keepReligionOrder = true;
	Events.SerialEventCityInfoDirty();
	LuaEvents.IGR_Update();
end

function SetFollowers(religionID, num)
	local current = currentCity:GetNumFollowers(religionID);
	if num == current then return end

	local count = 0;
	local state = {};
	for _, v in ipairs(data.religions) do
		state[v.ID] = currentCity:GetNumFollowers(v.ID);
		count = count + state[v.ID];
	end
	state[-1] = math.max(currentCity:GetPopulation() - count, 0);

	if num < current then
		ConvertState(state, religionID, -1, current - num);
	else
		-- Atheists first, then the pantheon, then whoever has the most followers
		local toConvert = ConvertState(state, -1, religionID, num - current);
		if religionID ~= 0 and state[0] then
			toConvert = ConvertState(state, 0, religionID, toConvert);
		end
		while toConvert > 0 do
			local maxFollowers, sourceID = 0, nil;
			for _, v in ipairs(data.religions) do
				if v.ID ~= religionID and v.ID > 0 and state[v.ID] > maxFollowers then
					sourceID = v.ID;
					maxFollowers = state[v.ID];
				end
			end
			if not sourceID then break end
			toConvert = toConvert - 1 + ConvertState(state, sourceID, religionID, 1);
		end
	end
	SetReligionState(state);
	OnReligionChanged();
end

-------------------------------------------------------------------------------------------------
local function UpdateReligionRows()
	if not keepReligionOrder then
		local own = IGE.currentPlayer:GetReligionCreatedByPlayer();
		for _, v in ipairs(data.religions) do
			v.priority = (v.ID == own) and 1000 or currentCity:GetNumFollowers(v.ID);
			if v.priority == 0 and v.ID == 0 then v.priority = -1 end
		end
		table.sort(data.religions, DefaultSort);
	end
	keepReligionOrder = false;

	-- Converting to a religion that nobody has founded crashes the game
	local founded = {};
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		local player = Players[i];
		if player:IsEverAlive() and player:HasCreatedReligion() then
			founded[player:GetReligionCreatedByPlayer()] = true;
		end
	end

	religionRows:ResetInstances();
	local count = 0;
	for _, v in ipairs(data.religions) do
		if founded[v.ID] then
			local id = v.ID;
			local name = L(Game.GetReligionName(id));
			local row = religionRows:GetInstance();
			row.Row:SetOffsetVal(0, count * 28);
			TruncateString(row.Name, 180, (v.iconString or "").." "..name);
			local update = HookNumericBox("Followers",
				function() return currentCity:GetNumFollowers(id) end,
				function(amount) SetFollowers(id, amount) end,
				0, currentCity:GetPopulation(), 1, row);
			update(currentCity:GetNumFollowers(id));
			row.MinButton:SetToolTipString(L("TXT_KEY_IGR_FOLLOWERS_MIN_HELP", name));
			row.MaxButton:SetToolTipString(L("TXT_KEY_IGR_FOLLOWERS_MAX_HELP", name));
			row.MinButton:RegisterCallback(Mouse.eLClick, function() SetFollowers(id, 0) end);
			row.MaxButton:RegisterCallback(Mouse.eLClick, function()
				currentCity:AdoptReligionFully(id);
				OnReligionChanged();
			end);
			count = count + 1;
		end
	end
	return count;
end

--===============================================================================================
-- CITY
--===============================================================================================
local function InvalidateCity()
	-- The city object does not survive a change of owner
	currentCity = currentPlot and currentPlot:GetPlotCity();
	if currentCity then
		local playerID, cityID = currentCity:GetOwner(), currentCity:GetID();
		Events.SpecificCityInfoDirty(playerID, cityID, CityUpdateTypes.CITY_UPDATE_TYPE_BANNER);
		Events.SpecificCityInfoDirty(playerID, cityID, CityUpdateTypes.CITY_UPDATE_TYPE_PRODUCTION);
	end
	Events.SerialEventGameDataDirty();
	LuaEvents.IGR_Update();
end

-------------------------------------------------------------------------------------------------
local function DeleteCity()
	local playerID, cityID = currentCity:GetOwner(), currentCity:GetID();
	local hexPosition = ToHexFromGrid(Vector2(currentPlot:GetX(), currentPlot:GetY()));
	currentCity:Kill();
	Events.SerialEventCityDestroyed(hexPosition, playerID, cityID, -1);
	InvalidateCity();
end

-------------------------------------------------------------------------------------------------
local function ExpandBorders()
	local teamID = IGE.currentTeamID;
	local revealed = {};
	for i = 0, Map.GetNumPlots() - 1 do
		revealed[i] = Map.GetPlotByIndex(i):IsRevealed(teamID, false);
	end
	currentCity:DoJONSCultureLevelIncrease();
	for i = 0, Map.GetNumPlots() - 1 do
		local plot = Map.GetPlotByIndex(i);
		if plot:IsRevealed(teamID, false) ~= revealed[i] then
			plot:UpdateFog();
			Events.HexFOWStateChanged(ToHexFromGrid(Vector2(plot:GetX(), plot:GetY())), true, false);
		end
	end
	InvalidateCity();
end

-------------------------------------------------------------------------------------------------
local function CelebrateKing(turns)
	local gold = GameInfo.Resources["RESOURCE_GOLD"];
	if gold and IGE.currentPlayerID == currentCity:GetOwner() then
		IGE.currentPlayer:AddNotification(NotificationTypes.NOTIFICATION_DISCOVERED_LUXURY_RESOURCE,
			L("TXT_KEY_NOTIFICATION_CITY_WLTKD", gold.Description, currentCity:GetNameKey()),
			L("TXT_KEY_NOTIFICATION_SUMMARY_CITY_WLTKD", currentCity:GetNameKey()),
			currentCity:GetX(), currentCity:GetY(), gold.ID);
	end
	-- Vox Populi 5 only has the second function
	if currentCity.SetWeLoveTheKingDayCounter then
		currentCity:SetWeLoveTheKingDayCounter(turns);
	else
		currentCity:ChangeWeLoveTheKingDayCounter(turns - currentCity:GetWeLoveTheKingDayCounter());
	end
	currentCity:SetResourceDemanded(-1);
	Events.SerialEventCityInfoDirty();
	InvalidateCity();
end

-------------------------------------------------------------------------------------------------
local function SetCityStatus(neverLost, occupied, puppet)
	currentCity:SetNeverLost(neverLost);
	currentCity:SetOccupied(occupied);
	currentCity:SetPuppet(puppet);
	if puppet then currentCity:SetProductionAutomated(true) end
	InvalidateCity();
end

-------------------------------------------------------------------------------------------------
local UpdatePopulation = HookNumericBox("Population",
	function() return currentCity and currentCity:GetPopulation() or 1 end,
	function(amount, userInteraction)
		if userInteraction and currentCity and amount ~= currentCity:GetPopulation() then
			currentCity:SetPopulation(amount, true);
			InvalidateCity();
		end
	end,
	1, nil, 1);

Controls.CityNameBox:RegisterCallback(function(name)
	if currentCity and name and name ~= "" and name ~= currentCity:GetName() then
		currentCity:SetName(name);
		InvalidateCity();
	end
end);

--===============================================================================================
-- BUILDINGS
--===============================================================================================
local function IsPalace(building)
	local row = GameInfo.Buildings[building.ID];
	return row ~= nil and (row.Capital == true or row.Capital == 1);
end

-- A civilization with cities but without a capital breaks the rules of the game in many places
function EnsureCapital()
	local player = IGE.currentPlayer;
	if player:IsMinorCiv() or player:IsBarbarian() or player:GetCapitalCity() then return end
	for city in player:Cities() do
		for row in GameInfo.Buildings() do
			if row.Capital == true or row.Capital == 1 then
				city:SetNumRealBuilding(row.ID, 1);
				return;
			end
		end
	end
end

-- The palace can only be moved: it leaves the old capital when another city gets it
local function MovePalace(building)
	if currentCity:GetNumRealBuilding(building.ID) > 0 then
		LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_KEEP_PALACE"));
		return;
	end
	local oldCapital = Players[currentCity:GetOwner()]:GetCapitalCity();
	if oldCapital then oldCapital:SetNumRealBuilding(building.ID, 0) end
	currentCity:SetNumRealBuilding(building.ID, 1);
	InvalidateCity();
end

-- Click: add or remove. Shift: one more. Ctrl: the same for free copies, which cost no maintenance.
local function OnBuildingClick(building)
	if not currentCity then return end
	if IsPalace(building) then
		MovePalace(building);
		return;
	end
	local isFree = UIManager:GetControl();
	local count = isFree and currentCity:GetNumFreeBuilding(building.ID) or currentCity:GetNumRealBuilding(building.ID);
	if UIManager:GetShift() or building.noLimit then
		count = count + 1;
	else
		count = (count > 0) and count - 1 or 1;
	end
	if isFree then
		currentCity:SetNumFreeBuilding(building.ID, count);
	else
		currentCity:SetNumRealBuilding(building.ID, count);
	end
	InvalidateCity();

	if building.isWonder and count == 1 and Game.GetGameTurn() <= Game.GetStartTurn() then
		LuaEvents.IGR_WonderPopup(building.ID);
	end
end

-------------------------------------------------------------------------------------------------
local function RemoveBuilding(building)
	if not currentCity then return end
	if IsPalace(building) then
		LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_KEEP_PALACE"));
		return;
	end
	if UIManager:GetControl() then
		currentCity:SetNumFreeBuilding(building.ID, 0);
	else
		currentCity:SetNumRealBuilding(building.ID, 0);
	end
	InvalidateCity();
end

-------------------------------------------------------------------------------------------------
local function BuildBuildingGroups()
	-- One section for each era, and one for each special kind over all eras
	local function AddEras(prefix, filter, lists)
		for _, era in ipairs(data.eras) do
			local items = {};
			for _, list in ipairs(lists) do
				for _, item in ipairs(era[list] or {}) do table.insert(items, item) end
			end
			table.insert(buildingGroups, { key = prefix..era.ID, filter = filter, title = era.name, prefix = prefix, items = items });
		end
	end
	local function AddKind(key, filter, title, lists)
		local items = {};
		for _, list in ipairs(lists) do
			for _, item in ipairs(data[list] or {}) do table.insert(items, item) end
		end
		table.insert(buildingGroups, { key = key, filter = filter, title = L(title), items = items });
	end
	AddEras("buildings", "buildings", { "buildings" });
	AddKind("religious", "buildings", "TXT_KEY_IGR_RELIGIOUS_BUILDINGS", { "beliefbuildings" });
	AddKind("corporations", "buildings", "TXT_KEY_IGR_CORPORATION_BUILDINGS", { "corphqs", "corpoffices", "corpfranchises" });
	AddKind("national", "wonders", "TXT_KEY_IGR_NATIONAL_WONDERS", { "nationalwonders" });
	AddEras("wonders", "wonders", { "wonders" });
	AddKind("projects", "wonders", "TXT_KEY_IGR_PROJECT_WONDERS", { "projectwonders" });
	AddKind("dummy", "buildings", "TXT_KEY_IGR_DUMMY_BUILDINGS", { "freebuildings", "dummybuildings", "dummynationalwonders" });
	for _, group in ipairs(buildingGroups) do
		SortWithUniques(group.items);
		if group.prefix == "wonders" then group.title = group.title..": "..L("TXT_KEY_IGR_WONDERS") end
		IndexItems(buildingIndex, "building", group.items);
		for _, item in ipairs(group.items) do item.tip = L("TXT_KEY_IGR_BUILDING_TIP") end
	end
end

-------------------------------------------------------------------------------------------------
local function ReadBuildings()
	for _, building in pairs(buildingIndex) do
		local real = currentCity:GetNumRealBuilding(building.ID);
		local free = currentCity:GetNumFreeBuilding(building.ID);
		building.owned = real + free > 0;
		building.enabled = building.owned or currentCity:CanConstruct(building.ID, 1, 1, 1) or false;
		building.blocked = false;
		building.stateNote = not building.enabled and L("TXT_KEY_IGR_NOT_NORMAL") or nil;
		building.amount = nil;
		if free > 0 then
			building.amount = (real > 0 and real.."+" or "").."[COLOR_POSITIVE_TEXT]"..free.."[ENDCOLOR]";
		elseif real > 1 then
			building.amount = tostring(real);
		end
	end
end

--===============================================================================================
-- FOUNDING AND CHOOSING
-- Without a chosen city the tab lists all of them and the ways to found one, so it is never empty.
--===============================================================================================
-- Returns nil, or the reason why there cannot be a city
local function GetFoundingProblem(plot)
	if IGE.currentPlayer:IsBarbarian() then return "TXT_KEY_IGR_BARBARIAN_CITY" end
	if not plot then return "TXT_KEY_IGR_FOUND_NEEDS_TILE" end
	if plot:GetPlotCity() then return "TXT_KEY_IGR_FOUND_HAS_CITY" end
	local feature = GameInfo.Features[plot:GetFeatureType()];
	if plot:IsWater() or plot:IsMountain() or (feature and (feature.NaturalWonder == true or feature.NaturalWonder == 1)) then
		return "TXT_KEY_IGR_FOUND_NEEDS_LAND";
	end
	for i = 0, plot:GetNumUnits() - 1 do
		if plot:GetUnit(i):GetOwner() ~= IGE.currentPlayerID then return "TXT_KEY_IGR_FOREIGN_UNITS" end
	end
end

-------------------------------------------------------------------------------------------------
local function FoundCity(plot)
	local problem = GetFoundingProblem(plot);
	if problem then
		LuaEvents.IGR_FloatingMessage(L(problem));
		return false;
	end
	IGE.currentPlayer:InitCity(plot:GetX(), plot:GetY());
	EnsureCapital();
	Events.SerialEventGameDataDirty();
	return true;
end

local function ReportFounded(plot)
	local city = plot:GetPlotCity();
	if city then LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_FOUNDED", city:GetName())) end
end

-- And show what can be done with it
local function FoundAndSelect(plot, lookAt)
	if FoundCity(plot) then
		newCity.selected = false;
		LuaEvents.IGR_SelectPlot(plot, lookAt);
		ReportFounded(plot);
	end
end

-------------------------------------------------------------------------------------------------
-- The first settler that stands where a city can be
local function FindSettler()
	for unit in IGE.currentPlayer:Units() do
		if unit:IsFound() then
			local plot = Map.GetPlot(unit:GetX(), unit:GetY());
			if plot and not GetFoundingProblem(plot) then return unit, plot end
		end
	end
end

local function FoundWithSettler()
	local unit, plot = FindSettler();
	if not unit then return end
	local playerID, unitID = IGE.currentPlayerID, unit:GetID();
	if not FoundCity(plot) then return end
	-- It is used up, like in the game
	local settler = Players[playerID]:GetUnitByID(unitID);
	if settler then settler:Kill(false, -1) end
	newCity.selected = false;
	LuaEvents.IGR_SelectPlot(plot, true);
	ReportFounded(plot);
end

-------------------------------------------------------------------------------------------------
local function GetFoundingSection()
	local section = { key = "found", title = L("TXT_KEY_IGR_NEW_CITY"), columns = 3 };
	if IGE.currentPlayer:IsBarbarian() then
		section.text = L("TXT_KEY_IGR_BARBARIAN_CITY");
		return section;
	end
	local problem = GetFoundingProblem(currentPlot);
	section.actions = {
		{ key = "foundonmap", label = L("TXT_KEY_IGR_FOUND_ON_MAP"), toolTip = L("TXT_KEY_IGR_FOUND_ON_MAP_HELP"), selected = newCity.selected,
			onClick = function()
				newCity.selected = not newCity.selected;
				panel:Refresh();
			end },
		{ key = "foundhere", label = L("TXT_KEY_IGR_FOUND_HERE"), toolTip = L(problem or "TXT_KEY_IGR_FOUND_HERE_HELP"), disabled = problem ~= nil,
			onClick = function() FoundAndSelect(currentPlot) end },
		{ key = "foundsettler", label = L("TXT_KEY_IGR_FOUND_SETTLER"), disabled = FindSettler() == nil,
			toolTip = L(FindSettler() and "TXT_KEY_IGR_FOUND_SETTLER_HELP" or "TXT_KEY_IGR_FOUND_NO_SETTLER"), onClick = FoundWithSettler },
	};
	return section;
end

-------------------------------------------------------------------------------------------------
-- Every known city as a button: own ones, those of other civilizations, and city-states
local function GetCityLists()
	local own, others, minors = {}, {}, {};
	for playerID = 0, GameDefines.MAX_CIV_PLAYERS - 1 do
		local player = Players[playerID];
		if player and player:IsAlive() then
			local isOwn = playerID == IGE.currentPlayerID;
			for city in player:Cities() do
				local plot = Map.GetPlot(city:GetX(), city:GetY());
				if plot and (isOwn or plot:IsRevealed(IGE.currentTeamID, false)) then
					local name = city:GetName();
					local label = (city == player:GetCapitalCity() and "[ICON_CAPITAL]" or "")..name.." ("..city:GetPopulation()..")";
					local owner = player:GetCivilizationShortDescription();
					table.insert(isOwn and own or (player:IsMinorCiv() and minors or others), {
						key = "city"..playerID.."_"..city:GetID(), name = name.." "..owner, visible = true,
						label = label, toolTip = owner..": "..name.."[NEWLINE]"..L("TXT_KEY_IGR_CITY_BUTTON_HELP"),
						onClick = function() LuaEvents.IGR_SelectPlot(plot, true) end,
					});
				end
			end
		end
	end
	return own, others, minors;
end

-------------------------------------------------------------------------------------------------
local function AddCityLists(sections)
	local columns = (panel.layout.columns >= 10) and 4 or 3;
	local own, others, minors = GetCityLists();
	local title = L("TXT_KEY_IGR_CITIES_OF", IGE.currentPlayer:GetCivilizationShortDescription());
	if #own > 0 then
		table.insert(sections, { key = "own", title = title, actions = own, columns = columns, searchable = true });
	elseif not IGE.currentPlayer:IsBarbarian() then
		table.insert(sections, { key = "own", title = title, text = L("TXT_KEY_IGR_NO_CITIES") });
	end
	if #others > 0 then
		table.insert(sections, { key = "others", title = L("TXT_KEY_IGR_OTHER_CITIES"), actions = others, columns = columns, searchable = true });
	end
	if #minors > 0 then
		table.insert(sections, { key = "minors", title = L("TXT_KEY_IGR_CITY_STATES"), actions = minors, columns = columns, searchable = true });
	end
end

-------------------------------------------------------------------------------------------------
local function SelectNextCity()
	local owner = Players[currentCity:GetOwner()];
	local first, isNext = nil, false;
	local cityID = currentCity:GetID();
	for city in owner:Cities() do
		if isNext then first = city; break end
		first = first or city;
		isNext = city:GetID() == cityID;
	end
	if first then LuaEvents.IGR_SelectPlot(Map.GetPlot(first:GetX(), first:GetY()), true) end
end

-------------------------------------------------------------------------------------------------
-- Without cities and units a civilization is out of the game, and the game cannot go on if it is
-- the one that plays, or the one the user returns to
local function IsLastHope(city)
	local ownerID = city:GetOwner();
	if ownerID ~= Game.GetActivePlayer() and ownerID ~= IGE.initialPlayerID then return false end
	return Players[ownerID]:GetNumCities() <= 1 and Players[ownerID]:GetNumUnits() == 0;
end

local function UnlessLastHope(func)
	return function()
		if IsLastHope(currentCity) then
			LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_LAST_CITY"));
		else
			func();
		end
	end
end

--===============================================================================================
-- MAP INPUTS
--===============================================================================================
LuaEvents.IGR_SelectedPlot.Add(function(plot)
	currentPlot = plot;
	currentCity = plot and plot:GetPlotCity();
end);

LuaEvents.IGR_CanPlace.Add(function(plot, answer)
	if panel.visible and newCity.selected then answer.ok = GetFoundingProblem(plot) == nil end
end);

-- Shift keeps the settler in the hand, for more than one city
LuaEvents.IGR_Plop.Add(function(button, plot, shift)
	if not panel.visible or not plot or not newCity.selected then return end
	if shift then
		if FoundCity(plot) then ReportFounded(plot) end
		LuaEvents.IGR_Update();
	else
		FoundAndSelect(plot);
	end
end);

LuaEvents.IGR_EmptyHand.Add(function()
	if not panel.visible then return end
	newCity.selected = false;
	panel:Refresh();
end);

LuaEvents.IGR_Closing.Add(function() newCity.selected = false end);

ContextPtr:SetInputHandler(function(uiMsg, wParam)
	if panel.visible and newCity.selected and uiMsg == KeyEvents.KeyDown and wParam == Keys.VK_ESCAPE then
		newCity.selected = false;
		panel:Refresh();
		return true;
	end
	return false;
end);

--===============================================================================================
-- UPDATE
--===============================================================================================
local function CreateCityAction(name, onClick, options)
	options = options or {};
	local text = "TXT_KEY_IGR_"..name;
	return { key = name, label = options.label or L(text), toolTip = options.toolTip or L(text.."_HELP"), confirm = options.confirm,
		disabled = options.disabled, selected = options.selected, onClick = onClick };
end

-------------------------------------------------------------------------------------------------
local function AddCitySections(sections)
	local city = currentCity;
	local owner = Players[city:GetOwner()];
	local ownerName = owner:GetCivilizationShortDescription();
	local civilizationName = IGE.currentPlayer:GetCivilizationShortDescription();
	UpdatePopulation(city:GetPopulation());
	if Controls.CityNameBox:GetText() ~= city:GetName() then
		Controls.CityNameBox:SetText(city:GetName());
	end
	table.insert(sections, { key = "city", title = L("TXT_KEY_IGR_CITY"), count = ownerName, control = Controls.CityBlock, height = 34 });
	table.insert(sections, { key = "cityactions", columns = (panel.layout.columns >= 8) and 3 or 2, actions = {
		{ key = "allcities", label = L("TXT_KEY_IGR_ALL_CITIES"), toolTip = L("TXT_KEY_IGR_ALL_CITIES_HELP"), onClick = function() LuaEvents.IGR_SelectPlot(nil) end },
		{ key = "nextcity", label = L("TXT_KEY_IGR_NEXT_CITY"), toolTip = L("TXT_KEY_IGR_NEXT_CITY_HELP", ownerName), disabled = owner:GetNumCities() < 2, onClick = SelectNextCity },
		CreateCityAction("HEAL_CITY_BUTTON", function() city:SetDamage(0); InvalidateCity(); end),
		CreateCityAction("HURRY_CITY_BUTTON", function()
			if city:IsProduction() then city:SetProduction(city:GetProductionNeeded()) end
			InvalidateCity();
		end),
		CreateCityAction("EXPAND_CITY_BUTTON", ExpandBorders),
		CreateCityAction("CAPTURE_CITY_BUTTON", UnlessLastHope(function() IGE.currentPlayer:AcquireCity(city); InvalidateCity(); end), {
			label = L("TXT_KEY_IGR_TAKE_CITY", civilizationName),
			toolTip = L("TXT_KEY_IGR_TAKE_CITY_HELP", ownerName, civilizationName),
			disabled = (city:GetOwner() == IGE.currentPlayerID) or IGE.currentPlayer:IsBarbarian() }),
		CreateCityAction("LOVE_KING_10_BUTTON", function() CelebrateKing(GameDefines.CITY_RESOURCE_WLTKD_TURNS) end),
		CreateCityAction("LOVE_KING_250_BUTTON", function() CelebrateKing(250) end),
		CreateCityAction("DISBAND_CITY_BUTTON", UnlessLastHope(DeleteCity), { confirm = true }),
	} });

	local isPuppet = city:IsPuppet();
	local isOccupied = not isPuppet and city:IsOccupied();
	local isNeverLost = not isPuppet and not isOccupied and city:IsNeverLost();
	table.insert(sections, { key = "status", title = L("TXT_KEY_IGR_CITY_STATUS"), columns = (panel.layout.columns >= 10) and 4 or 2, actions = {
		CreateCityAction("NEVER_LOST_CITY_CB", function() SetCityStatus(true, false, false) end, { selected = isNeverLost }),
		CreateCityAction("RECONQUERED_CITY_CB", function() SetCityStatus(false, false, false) end, { selected = not (isPuppet or isOccupied or isNeverLost) }),
		CreateCityAction("OCCUPIED_CITY_CB", function() SetCityStatus(false, true, false) end, { selected = isOccupied }),
		CreateCityAction("PUPPET_CITY_CB", function() SetCityStatus(false, true, true) end, { selected = isPuppet }),
	} });

	if IGR_HasGodsAndKings then
		local count = UpdateReligionRows();
		if count > 0 then
			local majority = city:GetReligiousMajority();
			Controls.ReligionBlock:SetSizeY(count * 28);
			table.insert(sections, { key = "religion", title = L("TXT_KEY_IGR_RELIGION"), control = Controls.ReligionBlock, height = count * 28,
				count = majority >= 0 and L(Game.GetReligionName(majority)) or L("TXT_KEY_IGR_NO_RELIGION") });
			if city:IsHolyCityAnyReligion() then
				table.insert(sections, { key = "holy", isBody = true, text = L("TXT_KEY_IGR_HOLY_CITY_BUG") });
			end
		end
	end
end

-------------------------------------------------------------------------------------------------
-- Also shown without a city: it tells what the tab is for, and stays where it is when one is chosen
local function AddBuildings(sections, filter)
	local onClick, onRemove = OnBuildingClick, RemoveBuilding;
	if currentCity then
		ReadBuildings();
		local quickRow = panel.browser:GetQuickRow(buildingIndex, OnBuildingClick);
		quickRow.onRemove = RemoveBuilding;
		table.insert(sections, quickRow);
	else
		panel.browser.quickRow = nil;
		onRemove = nil;
		onClick = function() LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_BUILDINGS_NEED_CITY")) end;
		for _, building in pairs(buildingIndex) do
			building.owned, building.blocked, building.amount = false, true, nil;
			building.stateNote = L("TXT_KEY_IGR_BUILDINGS_NEED_CITY");
		end
		table.insert(sections, { key = "needcity", title = L("TXT_KEY_IGR_BUILDINGS"), text = L("TXT_KEY_IGR_BUILDINGS_INTRO") });
	end
	for _, group in ipairs(buildingGroups) do
		if filter == "all" or filter == group.filter then
			MarkForeign(group.items, currentCity and Players[currentCity:GetOwner()] or IGE.currentPlayer);
			local owned, count = 0, 0;
			for _, item in ipairs(group.items) do
				if item.owned then owned = owned + 1 end
				if item.owned or not item.isForeign then count = count + 1 end
			end
			table.insert(sections, { key = group.key, title = group.title, items = group.items, count = currentCity and owned.." / "..count or nil,
				onClick = onClick, onRemove = onRemove });
		end
	end
	table.insert(sections, GetForeignSection());
end

-------------------------------------------------------------------------------------------------
local function GetHint()
	if newCity.selected then return L("TXT_KEY_IGR_HINT_NEW_CITY", IGE.currentPlayer:GetCivilizationShortDescription()) end
	if currentCity then return L("TXT_KEY_IGR_HINT_CITY") end
	return L("TXT_KEY_IGR_HINT_CITIES");
end

local function GetSections()
	currentCity = currentPlot and currentPlot:GetPlotCity();
	if IGE.currentPlayer:IsBarbarian() then newCity.selected = false end
	LuaEvents.IGR_SetMouseMode(newCity.selected and IGR_MODE_PLOP or IGR_MODE_EDIT);
	LuaEvents.IGR_ShowHand(newCity.selected and newCity or nil, GetHint());

	local filter = panel.filter;
	local sections = {};
	if not currentCity then
		table.insert(sections, GetFoundingSection());
		AddCityLists(sections);
	elseif filter == "all" or filter == "city" then
		AddCitySections(sections);
	end
	if filter ~= "city" then AddBuildings(sections, filter) end
	return sections;
end

-------------------------------------------------------------------------------------------------
panel = CreatePanel({
	ids = { "CITIES_AND_UNITS" },
	tool = "CITIES_AND_UNITS",
	map = true,
	search = function()
		local lists = {};
		for i, group in ipairs(buildingGroups) do lists[i] = group.items end
		if not (currentPlot and currentPlot:GetPlotCity()) then
			for _, list in ipairs({ GetCityLists() }) do table.insert(lists, list) end
		end
		return lists;
	end,
	memory = "buildings",
	filters = {
		{ key = "all",			label = "TXT_KEY_IGR_ALL_BUTTON" },
		{ key = "city",			label = "TXT_KEY_IGR_CITY" },
		{ key = "buildings",	label = "TXT_KEY_IGR_BUILDINGS" },
		{ key = "wonders",		label = "TXT_KEY_IGR_WONDERS" },
	},
	init = function()
		SetBuildingsData(data);
		SetReligionsData(data);
		data.religions = data.religions or {};
		BuildBuildingGroups();
		newCity.name = L("TXT_KEY_IGR_NEW_CITY");
		-- The picture of whatever unit founds cities, because mods may have renamed the settler
		for unit in GameInfo.Units() do
			if unit.Found == true or unit.Found == 1 then
				newCity.textureOffset, newCity.texture = IconLookup(unit.PortraitIndex, 64, unit.IconAtlas);
				break;
			end
		end
	end,
	update = GetSections,
	onSelected = function() newCity.selected = false end,
});
