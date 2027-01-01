-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
include("IGR_API_Rivers");
print("IGR_TerrainPanel");
IGE = nil;

-- There is one item in the hand, and there may be a selected tile.
-- Right-click puts the item in the hand on the map. Choosing an item also changes the selected
-- tile, if there is one. That covers both single tiles and painting without a switch between them.
local data = {};
local editSound = "AS2D_BUILD_UNIT";
local undoStack = {};
local redoStack = {};
local currentPlot = nil;
local handItem = nil;
local strokePlots = {};
local changedPlots = 0;			-- by the current stroke or click
local panel = nil;
local UpdateAmount = nil;

--===============================================================================================
-- UNDO
--===============================================================================================
local function ReportUndoState()
	local function HasContent(stack)
		for _, set in ipairs(stack) do
			if #set > 0 then return true end
		end
		return false;
	end
	LuaEvents.IGR_UndoState(HasContent(undoStack), HasContent(redoStack));
end

-------------------------------------------------------------------------------------------------
local function BeginUndoGroup()
	-- A click that changed nothing leaves an empty group behind
	if #undoStack > 0 and #undoStack[#undoStack] == 0 then return end
	table.insert(undoStack, {});
end
LuaEvents.IGR_BeginPaint.Add(function()
	strokePlots = {};
	changedPlots = 0;
	BeginUndoGroup();
end);

-------------------------------------------------------------------------------------------------
local function DoAction(plot, func, arg)
	local backup = BackupPlot(plot);
	local changed, resourceChanged = func(arg, plot);
	if changed then
		InvalidateTerrain(plot, resourceChanged);
		table.insert(undoStack[#undoStack], backup);
		redoStack = {};
		changedPlots = changedPlots + 1;
	end
end

-------------------------------------------------------------------------------------------------
local function ReportResult(item)
	if changedPlots > 0 then LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_TILES", item.name, changedPlots)) end
end

-------------------------------------------------------------------------------------------------
local function Commit()
	CommitFogChanges();
	CommitTerrainChanges();
	ReportUndoState();
end

-------------------------------------------------------------------------------------------------
local function MoveChanges(source, target, result)
	if not panel.visible then return end
	local done = false;
	while #source > 0 do
		local set = table.remove(source);
		if #set > 0 then
			local opposite = {};
			for i = #set, 1, -1 do
				table.insert(opposite, BackupPlot(Map.GetPlot(set[i].x, set[i].y)));
				RestorePlot(set[i]);
			end
			table.insert(target, opposite);
			done = true;
			break;
		end
	end
	Commit();
	LuaEvents.IGR_Update();
	if done then LuaEvents.IGR_Result(L(result)) end
end
LuaEvents.IGR_Undo.Add(function() MoveChanges(undoStack, redoStack, "TXT_KEY_IGR_RESULT_UNDONE") end);
LuaEvents.IGR_Redo.Add(function() MoveChanges(redoStack, undoStack, "TXT_KEY_IGR_RESULT_REDONE") end);

-------------------------------------------------------------------------------------------------
-- Rivers are changed by their own element
LuaEvents.IGR_PushUndoStack.Add(function(set)
	if not panel.visible then return end
	table.insert(undoStack, set);
	redoStack = {};
	ReportUndoState();
end);

--===============================================================================================
-- ITEMS
--===============================================================================================
-- Names of the lists, in the order in which they are shown. Lists without a title continue the row.
-- notOnCity: the game cannot handle these below a city.
local GROUPS = {
	{ list = "terrains",			title = "TXT_KEY_IGR_TOOL_TERRAIN" },
	{ list = "waterTerrains",		notOnCity = true },
	{ list = "typeList" },
	{ list = "features",			title = "TXT_KEY_IGR_FEATURES",				notOnCity = true },
	{ list = "naturalWonders",		title = "TXT_KEY_IGR_NATURAL_WONDERS",		notOnCity = true },
	{ list = "bonusResources",		title = "TXT_KEY_IGR_BONUS_RESOURCES" },
	{ list = "luxuryResources",		title = "TXT_KEY_IGR_LUXURY_RESOURCES" },
	{ list = "strategicResources",	title = "TXT_KEY_IGR_STRATEGIC_RESOURCES" },
	{ list = "improvements",		title = "TXT_KEY_IGR_IMPROVEMENTS",			notOnCity = true },
	{ list = "greatImprovements",	title = "TXT_KEY_IGR_SPECIAL_IMPROVEMENTS",	notOnCity = true },
	{ list = "routes",				title = "TXT_KEY_IGR_ROUTES" },
};

-- Settings without a picture are shown as buttons
local SETTINGS = {
	{ list = "ownerships",		title = "TXT_KEY_IGR_OWNERSHIP",	columns = 2,	notOnCity = true },
	{ list = "fogs",			title = "TXT_KEY_IGR_EXPLORATION",	columns = 2 },
	{ list = "continentArts",	title = "TXT_KEY_IGR_ART_STYLE",	columns = 4 },
};

-------------------------------------------------------------------------------------------------
local function LoadData()
	SetContinentArtsData(data,	{});
	SetTerrainsData(data,		{});
	SetPlotTypesData(data,		{});
	SetFeaturesData(data,		{ none = true });
	SetResourcesData(data,		{ none = true });
	SetImprovementsData(data,	{ none = true });
	SetRoutesData(data,			{ none = true });
	data.typeList = { data.types[0], data.types[1], data.types[2] };

	data.fogs = {
		{ ID = 1, name = L("TXT_KEY_IGR_EXPLORED_SETTING"), action = SetFog, value = false, help = L("TXT_KEY_IGR_EXPLORED_SETTING_HELP") },
		{ ID = 2, name = L("TXT_KEY_IGR_UNEXPLORED_SETTING"), action = SetFog, value = true, help = L("TXT_KEY_IGR_UNEXPLORED_SETTING_HELP") },
	};
	data.ownerships = {
		{ ID = 1, name = L("TXT_KEY_IGR_FREE_LAND_SETTING"), action = SetOwnership, value = false, help = L("TXT_KEY_IGR_FREE_LAND_SETTING_HELP") },
		{ ID = 2, name = L("TXT_KEY_IGR_YOUR_LAND_SETTING"), action = SetOwnership, value = true, help = L("TXT_KEY_IGR_YOUR_LAND_SETTING_HELP") },
	};

	data.index = {};
	for _, group in ipairs(GROUPS) do
		IndexItems(data.index, group.list, data[group.list]);
		for _, item in ipairs(data[group.list]) do
			item.notOnCity = group.notOnCity;
		end
	end
	for _, setting in ipairs(SETTINGS) do
		for _, item in ipairs(data[setting.list]) do item.notOnCity = setting.notOnCity end
	end
end

-------------------------------------------------------------------------------------------------
-- What must never happen, because it damages the savegame
local function IsAllowed(plot, item)
	if plot:GetPlotCity() and (item.notOnCity or item.type == PlotTypes.PLOT_MOUNTAIN) then return false end
	if item.action == SetOwnership and item.value and IGE.currentPlayer:GetNumCities() == 0 then return false end
	if item.action == SetTerrain and item.water then return CanHaveTerrain(plot, item) end
	return true;
end

-------------------------------------------------------------------------------------------------
-- Marks what is on the selected tile and what can be placed on it
local function ReadPlot(plot)
	if not plot then
		for _, lists in ipairs({ GROUPS, SETTINGS }) do
			for _, group in ipairs(lists) do
				for _, v in ipairs(data[group.list]) do v.owned, v.enabled, v.blocked, v.stateNote = false, true, false, nil end
			end
		end
		for _, v in ipairs(data.waterTerrains) do v.note = nil end
		data.ownerships[2].enabled = IGE.currentPlayer:GetNumCities() > 0;
		return;
	end

	local hasCity = plot:GetPlotCity() ~= nil;
	local function Mark(list, value, canHave, field)
		for _, v in ipairs(data[list]) do
			v.owned = (v[field or "ID"] == value);
			v.enabled = not (hasCity and v.notOnCity) and (canHave == nil or canHave(plot, v) or false);
		end
	end

	Mark("terrains",			plot:GetTerrainType(), CanHaveTerrain);
	Mark("waterTerrains",		plot:GetTerrainType(), CanHaveTerrain);
	Mark("typeList",			plot:GetPlotType(), function() return not plot:IsWater() end, "type");
	Mark("features",			plot:GetFeatureType(), CanHaveFeature);
	Mark("naturalWonders",		plot:GetFeatureType(), CanHaveNaturalWonder);
	Mark("bonusResources",		plot:GetResourceType(), CanHaveResource);
	Mark("luxuryResources",		plot:GetResourceType(), CanHaveResource);
	Mark("strategicResources",	plot:GetResourceType(), CanHaveResource);
	Mark("improvements",		plot:GetImprovementType(), CanHaveImprovement);
	Mark("greatImprovements",	plot:GetImprovementType(), CanHaveImprovement);
	Mark("routes",				plot:GetRouteType(), function() return not plot:IsWater() and not plot:IsMountain() end);
	Mark("continentArts",		plot:GetContinentArtType());

	for _, v in ipairs(data.waterTerrains) do
		v.note = CanHaveTerrain(plot, v) and BUG_NoGraphicalUpdate or BUG_SavegameCorruption;
	end
	for _, v in ipairs(data.typeList) do
		v.enabled = v.enabled and IsAllowed(plot, v);
	end
	data.ownerships[1].enabled = not hasCity;
	data.ownerships[2].enabled = IsAllowed(plot, data.ownerships[2]);

	for _, group in ipairs(GROUPS) do
		for _, v in ipairs(data[group.list]) do
			v.blocked = not IsAllowed(plot, v);
			v.stateNote = nil;
			if v.blocked then
				v.stateNote = L(hasCity and "TXT_KEY_IGR_NOT_ON_CITY" or "TXT_KEY_IGR_NOT_ON_TILE");
			elseif not v.enabled and not v.owned then
				v.stateNote = L("TXT_KEY_IGR_NOT_NORMAL");
			end
		end
	end

	local isOwner = (plot:GetOwner() == IGE.currentPlayerID);
	data.ownerships[1].owned = not isOwner;
	data.ownerships[2].owned = isOwner;
	local isRevealed = plot:IsRevealed(IGE.currentTeamID, false);
	data.fogs[1].owned = isRevealed;
	data.fogs[2].owned = not isRevealed;
end

-------------------------------------------------------------------------------------------------
-- The strategic resource whose amount is shown: the one on the selected tile, else the one in the hand
local function GetStrategicResource()
	for _, v in ipairs(data.strategicResources) do
		if v.ID ~= -1 and currentPlot and v.owned then return v end
	end
	for _, v in ipairs(data.strategicResources) do
		if v.ID ~= -1 and v == handItem then return v end
	end
end

--===============================================================================================
-- INPUTS
--===============================================================================================
local function TakeInHand(item)
	if handItem then handItem.selected = false end
	handItem = item;
	if item then item.selected = true end
end

-------------------------------------------------------------------------------------------------
local function ChangeSelectedPlot(func, arg)
	BeginUndoGroup();
	changedPlots = 0;
	DoAction(currentPlot, func, arg);
	Commit();
end

-------------------------------------------------------------------------------------------------
local function OnItemClick(item)
	TakeInHand(item);
	if currentPlot then
		if IsAllowed(currentPlot, item) then
			Events.AudioPlay2DSound(editSound);
			ChangeSelectedPlot(item.action, item);
			ReportResult(item);
		else
			LuaEvents.IGR_FloatingMessage(L(item.notOnCity and "TXT_KEY_IGR_NOT_ON_CITY" or "TXT_KEY_IGR_NOT_ON_TILE"));
		end
	end
	LuaEvents.IGR_Update();
end

LuaEvents.IGR_EmptyHand.Add(function()
	if not panel.visible then return end
	TakeInHand(nil);
	panel:Refresh();
end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_PaintPlot.Add(function(button, plot, shift)
	if not panel.visible or not handItem then return end
	Events.AudioPlay2DSound(editSound);
	for _, target in ipairs(GetPlotsInRadius(plot, IGE.brush + (shift and 1 or 0))) do
		-- The brush overlaps itself while it is dragged
		local index = target:GetPlotIndex();
		if not strokePlots[index] then
			strokePlots[index] = true;
			if IsAllowed(target, handItem) then
				DoAction(target, handItem.action, handItem);
			end
		end
	end
	Commit();
	ReportResult(handItem);
end);

LuaEvents.IGR_CanPlace.Add(function(plot, answer)
	if panel.visible and handItem then answer.ok = IsAllowed(plot, handItem) end
end);

-------------------------------------------------------------------------------------------------
-- Ctrl + click on the map: take what lies on top. The next click on the same tile takes what is below.
LuaEvents.IGR_PickUp.Add(function(plot)
	if not panel.visible or not plot then return end
	local found = {};
	local function Look(value, field, ...)
		if value == nil or value < 0 then return end
		for _, list in ipairs({ ... }) do
			for _, item in ipairs(data[list]) do
				if item[field] == value then
					table.insert(found, item);
					return;
				end
			end
		end
	end
	Look(plot:GetImprovementType(), "ID", "improvements", "greatImprovements");
	Look(plot:GetResourceType(), "ID", "bonusResources", "luxuryResources", "strategicResources");
	Look(plot:GetFeatureType(), "ID", "features", "naturalWonders");
	Look(plot:GetRouteType(), "ID", "routes");
	if plot:IsMountain() or plot:IsHills() then Look(plot:GetPlotType(), "type", "typeList") end
	Look(plot:GetTerrainType(), "ID", "terrains", "waterTerrains");

	local nextIndex = 1;
	for i, item in ipairs(found) do
		if item == handItem then nextIndex = i % #found + 1 end
	end
	local item = found[nextIndex];
	if not item then return end
	if item.qty then item.qty = math.max(plot:GetNumResource(), 1) end
	TakeInHand(item);
	Events.AudioPlay2DSound("AS2D_IF_SELECT");
	LuaEvents.IGR_Update();
end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_SelectedPlot.Add(function(plot) currentPlot = plot end);

for radius = 0, 3 do
	Controls["Brush"..radius.."Button"]:RegisterCallback(Mouse.eLClick, function()
		IGE.brush = radius;
		panel:Refresh();
	end);
end

-------------------------------------------------------------------------------------------------
UpdateAmount = HookNumericBox("ResourceAmount",
	function()
		local resource = GetStrategicResource();
		return resource and resource.qty or 1;
	end,
	function(amount, userInteraction)
		local resource = GetStrategicResource();
		if not resource then return end
		resource.qty = amount;
		if userInteraction and currentPlot and resource.owned then
			ChangeSelectedPlot(SetResourceQty, amount);
		end
	end,
	1, nil, 1);

--===============================================================================================
-- UPDATE
--===============================================================================================
local function GetHint()
	if currentPlot and currentPlot:GetPlotCity() then return L("TXT_KEY_IGR_CITY_ON_TILE") end
	if currentPlot then return L("TXT_KEY_IGR_HINT_TILE") end
	return L(handItem and "TXT_KEY_IGR_HINT_PAINT" or "TXT_KEY_IGR_HINT_EDIT");
end

-------------------------------------------------------------------------------------------------
local function GetPillageAction()
	return {
		key = "pillaged", label = L("TXT_KEY_IGR_PILLAGE_CB"), toolTip = L("TXT_KEY_IGR_PILLAGE_CB_HELP"), selected = IGE.pillaged,
		disabled = currentPlot ~= nil and currentPlot:GetImprovementType() < 0,
		onClick = function()
			IGE.pillaged = not IGE.pillaged;
			if currentPlot then ChangeSelectedPlot(SetImprovementPillaged, IGE.pillaged) end
			LuaEvents.IGR_Update();
		end };
end

-------------------------------------------------------------------------------------------------
local lastPlot = nil;
local function GetSections()
	for radius = 0, 3 do
		Controls["Brush"..radius.."Selected"]:SetHide(IGE.brush ~= radius);
	end
	LuaEvents.IGR_SetMouseMode(handItem and IGR_MODE_PAINT or IGR_MODE_EDIT);
	LuaEvents.IGR_ShowHand(handItem, GetHint());
	ReportUndoState();
	ReadPlot(currentPlot);
	if currentPlot then
		IGE.pillaged = currentPlot:IsImprovementPillaged();
	elseif lastPlot then
		IGE.pillaged = false;			-- was a property of the tile, not a choice
	end
	lastPlot = currentPlot;

	local strategic = GetStrategicResource();
	if strategic and strategic.owned then strategic.qty = currentPlot:GetNumResource() end

	Controls.AmountBlock:SetHide(strategic == nil);
	if strategic then
		Controls.AmountLabel:SetText(strategic.iconString or "");
		UpdateAmount(strategic.qty or 1);
	end

	local sections = { panel.browser:GetQuickRow(data.index, OnItemClick) };
	for _, group in ipairs(GROUPS) do
		if group.title then
			table.insert(sections, { key = group.list, title = L(group.title), items = {}, onClick = OnItemClick });
		end
		local row = sections[#sections];
		for _, item in ipairs(data[group.list]) do table.insert(row.items, item) end
		if group.list == "routes" then row.sideAction = GetPillageAction() end
	end

	for _, setting in ipairs(SETTINGS) do
		local actions = {};
		for _, item in ipairs(data[setting.list]) do
			table.insert(actions, {
				key = setting.list..item.ID, selected = item.selected,
				toolTip = (item == data.ownerships[2] and IGE.currentPlayer:GetNumCities() == 0) and L("TXT_KEY_IGR_LAND_NEEDS_CITY") or item.help, disabled = not item.enabled,
				label = item.owned and "[COLOR_POSITIVE_TEXT]"..item.name.."[ENDCOLOR]" or item.name,
				onClick = function() OnItemClick(item) end,
			});
		end
		table.insert(sections, { key = setting.list, title = L(setting.title), actions = actions, columns = setting.columns });
	end

	-- Last, because it is only there for a selected tile and must not push the rows around
	if currentPlot and not currentPlot:IsWater() then
		table.insert(sections, { key = "rivers", title = L("TXT_KEY_IGR_RIVERS"), control = Controls.RiverBlock, height = 146 });
	end
	return sections;
end

-------------------------------------------------------------------------------------------------
panel = CreatePanel({
	ids = { "TERRAIN" },
	map = true,
	tool = "TERRAIN",
	memory = "terrain",
	search = function()
		local lists = {};
		for i, group in ipairs(GROUPS) do lists[i] = data[group.list] end
		return lists;
	end,
	init = LoadData,
	update = GetSections,
});
