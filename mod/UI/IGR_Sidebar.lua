-- Released under GPL v3
-- The docked sidebar: tools, active player, tile summary, search and filters.
-- The tabs themselves are separate contexts and talk to this one through LuaEvents.
--------------------------------------------------------------
include("IGR_API_All");
print("IGR_Sidebar");
IGE = nil;

local TOOLS = {
	{ id = "TERRAIN",			icon = 0, key = "F1", title = "TXT_KEY_IGR_TOOL_TERRAIN",	short = "TXT_KEY_IGR_SHORT_TERRAIN" },
	{ id = "CITIES_AND_UNITS",	icon = 1, key = "F2", title = "TXT_KEY_IGR_TOOL_CITIES",	short = "TXT_KEY_IGR_SHORT_CITIES" },
	{ id = "UNITS",				icon = 2, key = "F4", title = "TXT_KEY_IGR_TOOL_UNITS",	short = "TXT_KEY_IGR_SHORT_UNITS" },
	{ id = "PLAYERS",			icon = 3, key = "F6", title = "TXT_KEY_IGR_TOOL_PLAYERS",	short = "TXT_KEY_IGR_SHORT_PLAYERS" },
	{ id = "TECHS",				icon = 4, key = "F7", title = "TXT_KEY_IGR_TOOL_TECHS",	short = "TXT_KEY_IGR_SHORT_TECHS" },
	{ id = "POLICIES",			icon = 5, key = "F8", title = "TXT_KEY_IGR_TOOL_POLICIES",	short = "TXT_KEY_IGR_SHORT_POLICIES" },
};

-- What each tab shows around its content.
-- map: it works on the map, so it has the bar with the hand. The others say in the place of the tile
-- summary what they change, and get the room of the bar for their content.
local TABS = {
	TERRAIN				= { tool = "TERRAIN",			map = true, undo = true },
	CITIES_AND_UNITS	= { tool = "CITIES_AND_UNITS",	map = true },
	UNITS				= { tool = "UNITS",				map = true },
	PLAYERS				= { tool = "PLAYERS",			title = "TXT_KEY_IGR_TARGET_PLAYERS",	hint = "TXT_KEY_IGR_HINT_PLAYERS" },
	TECHS				= { tool = "TECHS",				title = "TXT_KEY_IGR_TARGET_TECHS",		hint = "TXT_KEY_IGR_HINT_TECHS" },
	POLICIES			= { tool = "POLICIES",			title = "TXT_KEY_IGR_TARGET_POLICIES",	hint = "TXT_KEY_IGR_HINT_POLICIES" },
	PLAYER_SELECTION	= { title = "TXT_KEY_IGR_CHOOSE_PLAYER",	hint = "TXT_KEY_IGR_HINT_CHOOSE_PLAYER" },
	OPTIONS				= { title = "TXT_KEY_IGR_OPTIONS",			hint = "TXT_KEY_IGR_HINT_OPTIONS",	noSearch = true },
};

local layout = nil;
local playersData = {};
local toolInstances = {};
local filterManager = InstanceManager:new("FilterInstance", "Button", Controls.FilterList);
local currentTab = nil;
local lastTool = "TERRAIN";		-- where closing the player list or the options leads back to
local matches = {};				-- search results in each tab
local selectedPlot = nil;
local hoveredPlot = nil;
local collapsed = false;

--===============================================================================================
-- TABS
--===============================================================================================
local function SetCollapsed(flag)
	collapsed = flag;
	Controls.Content:SetHide(collapsed);
	local width = collapsed and (layout.railWidth + 2 * layout.margin + 4) or layout.width;
	-- The frame is made of 70 pixel corners
	width = math.max(width, 141);
	Controls.Root:SetSizeVal(width, layout.height);
	-- The lines of this frame lie 32 pixels inside its picture
	Controls.Frame:SetSizeVal(width, layout.height + 64);
	Controls.CollapseLabel:SetText(L(collapsed and "TXT_KEY_IGR_EXPAND" or "TXT_KEY_IGR_COLLAPSE"));
	Controls.Root:ReprocessAnchoring();
end

-------------------------------------------------------------------------------------------------
-- While searching, the tools show how many matches they have instead of their keys
local function ShowMatches()
	local isSearching = Controls.SearchBox:GetText() ~= "";
	for _, tool in ipairs(TOOLS) do
		local text = tool.key;
		if isSearching then
			local count = matches[tool.id] or 0;
			text = count > 0 and "[COLOR_POSITIVE_TEXT]"..count.."[ENDCOLOR]" or "";
		end
		toolInstances[tool.id].Key:SetFontByName(isSearching and "TwCenMT24" or "TwCenMT14");
		toolInstances[tool.id].Key:SetText(text);
	end
end
LuaEvents.IGR_SearchCount.Add(function(id, count) matches[id] = count end);

-------------------------------------------------------------------------------------------------
local function ClearSearch()
	if Controls.SearchBox:GetText() ~= "" then
		Controls.SearchBox:SetText("");
	end
	Controls.SearchHint:SetHide(false);
	Controls.ClearSearch:SetHide(true);
	matches = {};
	LuaEvents.IGR_SearchChanged("");
	ShowMatches();
end

-------------------------------------------------------------------------------------------------
-- What just happened, beside the item in the hand
local function ShowResult(text)
	Controls.Result:SetText(text or "");
end
LuaEvents.IGR_Result.Add(ShowResult);

-------------------------------------------------------------------------------------------------
-- The item that a right-click places, and what else can be done now
local function ShowHand(item, hint)
	Controls.HandIcon:SetHide(item == nil);
	Controls.HandFrame:SetHide(item == nil);
	if item then
		local offset = item.textureOffset or nullOffset;
		Controls.HandIcon:SetHide(item.texture == nil);
		if item.texture then
			Controls.HandIcon:SetTexture(item.texture);
			Controls.HandIcon:SetTextureOffset(Vector2(offset.x + 6, offset.y + 6));
		end
	end
	local undoWidth = TABS[currentTab].undo and 92 or 4;
	local width = layout.contentWidth - 66 - undoWidth;
	TruncateString(Controls.HandName, math.floor(width * 0.6), item and L("TXT_KEY_IGR_IN_HAND", item.name) or L("TXT_KEY_IGR_HAND_EMPTY"));
	Controls.HandName:SetAlpha(item and 1 or 0.7);
	Controls.Result:SetOffsetVal(undoWidth, 4);
	Controls.Hint:SetWrapWidth(width);
	Controls.Hint:SetText(hint);
end
LuaEvents.IGR_ShowHand.Add(ShowHand);

-------------------------------------------------------------------------------------------------
-- Tabs that do not use the map start higher
local function PlaceTab(tab)
	local y = layout.panelY - (tab.map and 0 or layout.handHeight);
	Controls.HandBar:SetHide(not tab.map);
	Controls.SearchArea:SetOffsetVal(0, y);
	Controls.FilterList:SetOffsetVal(0, y + 2);
	Controls.Panels:SetOffsetVal(0, y);
	ShowResult("");
end

-------------------------------------------------------------------------------------------------
local function SetTab(id)
	local tab = TABS[id];
	if not tab then return end
	if id ~= currentTab then
		-- The old tab must not draw itself again for the cleared search
		LuaEvents.IGR_SelectedPanel("");
		-- A search goes on in a tab that has matches
		if (matches[id] or 0) == 0 or Controls.SearchBox:GetText() == "" then ClearSearch() end
	end
	currentTab = id;
	if tab.tool then lastTool = id end
	if collapsed then SetCollapsed(false) end

	Controls.UndoButtons:SetHide(not tab.undo);
	PlaceTab(tab);
	Controls.SearchArea:SetHide(tab.noSearch or false);
	for _, tool in ipairs(TOOLS) do
		toolInstances[tool.id].Selected:SetHide(tool.id ~= tab.tool);
	end
	LuaEvents.IGR_SelectedPanel(id);
	LuaEvents.IGR_Update();
end
LuaEvents.IGR_SetTab.Add(SetTab);

-------------------------------------------------------------------------------------------------
local function ToggleTab(id)
	SetTab(currentTab == id and lastTool or id);
end

LuaEvents.IGR_ClosePlayerSelection.Add(function() SetTab(lastTool) end);

--===============================================================================================
-- TILE SUMMARY
--===============================================================================================
local function GetNameOf(tableName, id)
	local row = id and id >= 0 and GameInfo[tableName][id];
	return row and L(row.Description) or nil;
end

-------------------------------------------------------------------------------------------------
local function DescribePlot(plot)
	local city = plot:GetPlotCity();
	local names = {};
	if city then table.insert(names, city:GetName()) end

	-- A mountain has a terrain below it, but nobody would look for it there
	if plot:IsMountain() then
		table.insert(names, L("TXT_KEY_TERRAIN_MOUNTAIN"));
	else
		table.insert(names, plot:IsLake() and L("TXT_KEY_PLOTROLL_LAKE") or GetNameOf("Terrains", plot:GetTerrainType()));
		if plot:IsHills() then table.insert(names, L("TXT_KEY_TERRAIN_HILL")) end
	end
	table.insert(names, GetNameOf("Features", plot:GetFeatureType()));
	local title = table.concat(names, ", ");

	local details = {};
	local yields = "";
	for row in GameInfo.Yields() do
		local amount = plot:CalculateYield(row.ID, true);
		if amount > 0 and row.IconString then
			yields = yields..amount..row.IconString.." ";
		end
	end
	if yields ~= "" then table.insert(details, yields) end

	local resource = GameInfo.Resources[plot:GetResourceType()];
	if resource then
		local count = plot:GetNumResource();
		table.insert(details, (resource.IconString or "")..L(resource.Description)..(count > 1 and " ("..count..")" or ""));
	end
	local improvement = GetNameOf("Improvements", plot:GetImprovementType());
	if improvement then
		if plot:IsImprovementPillaged() then improvement = improvement.." ("..L("TXT_KEY_IGR_PILLAGE_CB")..")" end
		table.insert(details, improvement);
	end
	table.insert(details, GetNameOf("Routes", plot:GetRouteType()));
	local owner = Players[plot:GetOwner()];
	if owner then table.insert(details, owner:GetCivilizationShortDescription()) end
	local units = plot:GetNumUnits();
	if units > 0 then table.insert(details, L("TXT_KEY_IGR_UNIT_COUNT", units)) end
	return title, table.concat(details, "   ");
end

-------------------------------------------------------------------------------------------------
local function UpdateTileCard()
	local tab = TABS[currentTab];
	if tab and not tab.map then
		local player = IGE and playersData.playersByID[IGE.currentPlayerID];
		Controls.TileCaption:SetText("");
		TruncateString(Controls.TileTitle, layout.contentWidth - 20, L(tab.title, player and player.shownName or ""));
		TruncateString(Controls.TileDetails, layout.contentWidth - 20, L(tab.hint));
		return;
	end

	-- The tile under the mouse, or the selected one while the mouse is over the sidebar
	local plot = hoveredPlot or selectedPlot;
	if not plot then
		Controls.TileCaption:SetText("");
		Controls.TileTitle:SetText(L("TXT_KEY_IGR_NO_TILE"));
		Controls.TileDetails:SetText("");
		return;
	end

	local caption = plot:GetX()..", "..plot:GetY();
	if selectedPlot and plot:GetPlotIndex() == selectedPlot:GetPlotIndex() then
		caption = L("TXT_KEY_IGR_SELECTED_TILE").."  "..caption;
	end
	Controls.TileCaption:SetText(caption);
	local title, details = DescribePlot(plot);
	TruncateString(Controls.TileTitle, layout.contentWidth - 40 - Controls.TileCaption:GetSizeX(), title);
	TruncateString(Controls.TileDetails, layout.contentWidth - 20, details);
end

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_SelectedPlot.Add(function(plot)
	selectedPlot = plot;
	ShowResult("");
end);

-- The name of a city on the map is a place to click like its tile
LuaEvents.IGR_BannerClick.Add(function(plot)
	if not plot or not currentTab then return end
	if not TABS[currentTab].map then SetTab("CITIES_AND_UNITS") end
	LuaEvents.IGR_SelectPlot(plot);
end);

-- An edit also shows in the summary
LuaEvents.IGR_ModifiedPlot.Add(function(plot)
	local shown = hoveredPlot or selectedPlot;
	if layout and shown and plot:GetPlotIndex() == shown:GetPlotIndex() then UpdateTileCard() end
end);

LuaEvents.IGR_BroadcastingMouseState.Add(function(mouseOver, gridX, gridY, plot)
	hoveredPlot = plot;
	if layout then UpdateTileCard() end
end);

--===============================================================================================
-- UPDATES
--===============================================================================================
LuaEvents.IGR_SharingGlobalAndOptions.Add(function(_IGE) IGE = _IGE end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_Initialize.Add(function()
	layout = GetLayout();
	SetPlayersData(playersData, {});

	local width = layout.contentWidth;
	Controls.Root:SetOffsetVal(0, layout.top);
	Controls.Content:SetOffsetVal(layout.contentX, 0);
	Controls.Content:SetSizeVal(width, layout.height);
	for _, player in ipairs(playersData.allPlayers) do
		-- City-states and barbarians are known by their own names
		player.shownName = (player.isCityState or player.isBarbarians) and player.name or player.civilizationName;
	end
	for _, name in ipairs({ "PlayerButton", "PlayerBack", "PlayerHover" }) do
		Controls[name]:SetSizeX(width - 288);
	end
	Controls.TileCard:SetSizeX(width);
	Controls.FilterList:SetSizeX(width - layout.searchWidth - 10);
	Controls.Panels:SetSizeVal(width, layout.panelHeight);
	Controls.HandBar:SetSizeX(width);
	PlaceTab(TABS.TERRAIN);
	Controls.SearchHint:SetAlpha(0.6);
	Controls.Content:ReprocessAnchoring();

	-- The original disables saving when this function is missing
	local canSave = UI.CompareFileTime ~= nil;
	Controls.SaveButton:SetHide(not canSave);
	Controls.ReloadButton:SetHide(not canSave);

	for i, tool in ipairs(TOOLS) do
		local instance = {};
		ContextPtr:BuildInstanceForControl("ToolInstance", instance, Controls.ToolList);
		instance.Button:SetOffsetVal(0, (i - 1) * 90);
		instance.Button:SetToolTipString(L(tool.title).." ("..tool.key..")");
		instance.Button:RegisterCallback(Mouse.eLClick, function()
			SetTab(tool.id);
		end);
		instance.Icon:SetTextureOffset(Vector2(64 * tool.icon, 64));
		instance.Key:SetText(tool.key);
		instance.Name:SetText(L(tool.short));
		toolInstances[tool.id] = instance;
	end
	SetCollapsed(false);
end);

-- Not earlier: all tabs have to be initialized before one of them is shown
LuaEvents.IGR_Showing.Add(function()
	if not currentTab then SetTab(lastTool) end
end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_Update.Add(function()
	if not layout or not IGE then return end

	local player = playersData.playersByID[IGE.currentPlayerID];
	if player then
		Controls.PlayerImage:SetTexture(player.civTexture or player.texture);
		Controls.PlayerImage:SetTextureOffset(player.civTexture and player.civTextureOffset or player.textureOffset or nullOffset);
		TruncateString(Controls.PlayerLabel, layout.contentWidth - 356, player.name);
		TruncateString(Controls.PlayerSubLabel, layout.contentWidth - 356, L("TXT_KEY_IGR_CLICK_TO_CHANGE", player.shownName));
	end

	local isHuman = Players[Game.GetActivePlayer()]:IsHuman();
	Controls.GlanceButton:SetHide(not isHuman);
	Controls.HomeButton:SetHide(not isHuman);
	Controls.GlanceButton:SetTextureOffset(Vector2(0, IGE.revealMap and 40 or 0));
	Controls.GlanceButton:SetToolTipString(L(IGE.revealMap and "TXT_KEY_IGR_COVER_MAP_BUTTON_HELP" or "TXT_KEY_IGR_GLANCE_AT_MAP_BUTTON_HELP"));
	UpdateTileCard();
end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_ShowFilters.Add(function(filters, selected)
	filterManager:ResetInstances();
	if #filters == 0 then return end
	local width = math.floor((layout.contentWidth - layout.searchWidth - 10) / #filters);
	for i, filter in ipairs(filters) do
		local instance = filterManager:GetInstance();
		instance.Button:SetOffsetVal((i - 1) * width, 0);
		instance.Button:SetSizeX(width - 4);
		instance.Selected:SetSizeX(width - 4);
		instance.Selected:SetHide(filter.key ~= selected);
		TruncateString(instance.Label, width - 14, L(filter.label));
		instance.Button:SetToolTipString(L(filter.label));
		instance.Button:RegisterCallback(Mouse.eLClick, function() LuaEvents.IGR_FilterSelected(filter.key) end);
	end
end);

-------------------------------------------------------------------------------------------------
LuaEvents.IGR_UndoState.Add(function(canUndo, canRedo)
	Controls.UndoButton:SetDisabled(not canUndo);
	Controls.UndoLabel:SetAlpha(canUndo and 1 or 0.4);
	Controls.RedoButton:SetDisabled(not canRedo);
	Controls.RedoLabel:SetAlpha(canRedo and 1 or 0.4);
end);

--===============================================================================================
-- CONTROLS
--===============================================================================================
local function Command(name)
	return function() LuaEvents.IGR_Command(name) end
end
Controls.CloseButton:RegisterCallback(Mouse.eLClick, Command("close"));
Controls.SaveButton:RegisterCallback(Mouse.eLClick, Command("save"));
Controls.ReloadButton:RegisterCallback(Mouse.eLClick, Command("reload"));
Controls.HomeButton:RegisterCallback(Mouse.eLClick, Command("home"));
Controls.GlanceButton:RegisterCallback(Mouse.eLClick, Command("glance"));

Controls.PlayerButton:RegisterCallback(Mouse.eLClick, function() ToggleTab("PLAYER_SELECTION") end);
Controls.OptionsButton:RegisterCallback(Mouse.eLClick, function() ToggleTab("OPTIONS") end);
Controls.CollapseButton:RegisterCallback(Mouse.eLClick, function() SetCollapsed(not collapsed) end);
Controls.HandSlot:RegisterCallback(Mouse.eLClick, function() LuaEvents.IGR_EmptyHand() end);
Controls.UndoButton:RegisterCallback(Mouse.eLClick, function() LuaEvents.IGR_Undo() end);
Controls.RedoButton:RegisterCallback(Mouse.eLClick, function() LuaEvents.IGR_Redo() end);

Controls.SearchBox:RegisterCallback(function()
	local text = Controls.SearchBox:GetText() or "";
	Controls.SearchHint:SetHide(text ~= "");
	Controls.ClearSearch:SetHide(text == "");
	matches = {};
	LuaEvents.IGR_SearchChanged(text);
	ShowMatches();
end);
LuaEvents.IGR_FocusSearch.Add(function()
	if currentTab and not TABS[currentTab].noSearch then Controls.SearchBox:TakeFocus() end
end);
Controls.ClearSearch:RegisterCallback(Mouse.eLClick, ClearSearch);
