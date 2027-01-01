-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
print("IGR_Window");

IGE = nil;
local initialized = false;
local currentPlot = nil;
local oldCurrentPlot = nil;
local mouseHandlers = {};
local mouseMode = 0;
--local busy = false;

-- Set non-EUI IGE button position here
local mainButtonAnchorXY = "R,T";					-- X: (L)eft, (R)ight, (C)enter	|| Y: (T)op, (B)ottom, (C)enter
local mainButtonOffsetX = 340;						-- X location
local mainButtonOffsetY = 6;						-- Y location

if IGR_EUI then
	-- Set EUI IGE button position here
	mainButtonAnchorXY = "L,T";						-- X: (L)eft, (R)ight, (C)enter	|| Y: (T)op, (B)ottom, (C)enter
	mainButtonOffsetX = 5;							-- X location
	mainButtonOffsetY = 0;							-- Y location

end

--===============================================================================================
-- INIT-SHOW-HIDE
--===============================================================================================
local function OnSharingGlobalAndOptions(_IGE)
	IGE = _IGE;
end
LuaEvents.IGR_SharingGlobalAndOptions.Add(OnSharingGlobalAndOptions);

-------------------------------------------------------------------------------------------------
local function IsVisible()
	return not Controls.Container:IsHidden();
end

-------------------------------------------------------------------------------------------------
local function SetBusy(flag, loading)
	busy = flag;
	UI.SetBusy(flag);--[[
	Controls.MainButton:SetDisabled(busy);
	UIManager:SetUICursor(busy and 1 or 0);]]
end

-------------------------------------------------------------------------------------------------
local function ClosePopups()
	-- Other mods may have replaced or removed these
	for _, path in ipairs({ "InGame/WorldView/InfoCorner/TechPanel", "InGame/TechAwardPopup", "InGame/ProductionPopup" }) do
		local control = LookUpControl(path);
		if control then control:SetHide(true) end
	end
	Controls.ChooseReligionPopup:SetHide(true);
	Controls.ChoosePantheonPopup:SetHide(true);
	Controls.ProductionPopup:SetHide(true);
	Controls.WonderPopup:SetHide(true);
end


-------------------------------------------------------------------------------------------------
local function PlaceMainButton(isOpen)
	if IGR_EUI then
		Controls.MainButton:ChangeParent(ContextPtr:LookUpControl(isOpen and "TopPanel/TopPanelInfoStack" or "/InGame/TopPanel/TopPanelInfoStack"));
	end
	Controls.MainButton:SetAnchor(mainButtonAnchorXY);
	Controls.MainButton:SetOffsetVal(mainButtonOffsetX, mainButtonOffsetY);
	Controls.MainButton:ReprocessAnchoring();
end

local function OnLoadScreenClosed()
	PlaceMainButton(false);
end
Events.LoadScreenClose.Add(OnLoadScreenClosed)

-------------------------------------------------------------------------------------------------
local function OpenCore()
	if not initialized then
		LuaEvents.IGR_Initialize();
		initialized = true;
		print("Initialization completed");
	end

	IGE.revealMap = false;
	LuaEvents.IGR_Showing();
	UpdateMouse();

	ClosePopups();
	UI.SetInterfaceMode(InterfaceModeTypes.INTERFACEMODE_SELECTION);
	print("OpenCore - step1");
    Events.SystemUpdateUI.CallImmediate(SystemUpdateUIType.BulkHideUI);
	Events.SerialEventMouseOverHex.Add(OnMouseMoveOverHex);
	print("OpenCore - step2");
	Events.CameraViewChanged.Add(UpdateMouse);
	Controls.Container:SetHide(false);
	print("OpenCore - done");
end

-------------------------------------------------------------------------------------------------
local reportedError = false;
local function OnInitializationError(err)
	if reportedError then return end
	reportedError = true;

	print("Failed to open IGE:");
	err = FormatError(err, 1);

	-- Show popup to user
	local str = L("TXT_KEY_IGR_LOADING_ERROR").."[NEWLINE][ICON_PIRATE] "..err;
	Events.SerialEventGameMessagePopup( { Type = ButtonPopupTypes.BUTTONPOPUP_TEXT, Data1 = 800, Option1 = true, Text = str } );

	-- Restore things up
	Events.SystemUpdateUI.CallImmediate(SystemUpdateUIType.BulkShowUI);
	Events.ClearHexHighlights();
	LuaEvents.IGR_Show_Fail();
	return false
end

-------------------------------------------------------------------------------------------------
local function Open()
	local player = Players[Game.GetActivePlayer()];
	if player.IsObserver and player:IsObserver() then return end
	if not IsVisible() and not busy then
		SetBusy(true);

		-- More than one version installed?
		local pingData = { count = 0 };
		LuaEvents.IGR_PingAllVersions(pingData);
		if LuaEvents.IGE_PingAllVersions then
			LuaEvents.IGE_PingAllVersions(pingData);		-- the original mod answers this one
		end
		if (pingData.count > 1) then
			local str = L("TXT_KEY_IGR_MORE_THAN_ONE_VERSION_ERROR");
			Events.SerialEventGameMessagePopup( { Type = ButtonPopupTypes.BUTTONPOPUP_TEXT, Data1 = 800, Option1 = true, Text = str } );
			SetBusy(false);
			return;
		end

		-- Try to init data
		reportedError = false;
		local status, err = xpcall(OpenCore, OnInitializationError);
		if not status then 
			SetBusy(false);
			return;
		end

		-- Autosave
		print("SaveFile - begin");
		if IGE.autoSave then
			SaveFile(IGE.cleanUpFiles);
		end
		print("SaveFile - done");

		-- Restore current plot
		if oldCurrentPlot then
			SetCurrentPlot(oldCurrentPlot);
		end

		SetBusy(false);
		print("SetBusy - done");
		LuaEvents.IGR_Update();
		PlaceMainButton(true);
	end
end

-------------------------------------------------------------------------------------------------
local function Close(keepBulkUIHidden, takingSeat)
	if IsVisible() and not busy then
		SetBusy(true);
		if not takingSeat then 
			-- The civilization the user came with may have been wiped out in the meantime
			if Game.GetActivePlayer() ~= IGE.initialPlayerID and Players[IGE.initialPlayerID]:IsAlive() then
				Game.SetActivePlayer(IGE.initialPlayerID);
			end
		end

		leftButtonDown = false;
		rightButtonDown = false;
		oldCurrentPlot = currentPlot;
		SetCurrentPlot(nil);
		LuaEvents.IGR_Closing(takingSeat);

		if not keepBulkUIHidden then
			Events.SystemUpdateUI.CallImmediate(SystemUpdateUIType.BulkShowUI);
		end
		ClosePopups();

		Events.SerialEventMouseOverHex.Remove(OnMouseMoveOverHex);
		Events.CameraViewChanged.Remove(UpdateMouse);

		Controls.Container:SetHide(true);
		UI.SetInterfaceMode(InterfaceModeTypes.INTERFACEMODE_SELECTION);
		SetMouseMode(IGR_MODE_NONE);
		Map.RecalculateAreas();

		SetBusy(false);
		PlaceMainButton(false);
	end
end

-------------------------------------------------------------------------------------------------
local function OnForceQuit(takingSeat)
	Close(false, takingSeat);
end
LuaEvents.IGR_ForceQuit.Add(OnForceQuit);

-------------------------------------------------------------------------------------------------
local function CloseAndKeepUIHidden()
	Close(true, false);
end
Events.SearchForPediaEntry.Add(CloseAndKeepUIHidden);
Events.GoToPediaHomePage.Add(CloseAndKeepUIHidden);


--===============================================================================================
-- MOUSE HOVER
--===============================================================================================
local selectedNewPlot = false;
local highlightedPlots = {};
function SetCurrentPlot(plot)
	selectedNewPlot = (plot ~= currentPlot);
	currentPlot = plot;

	LuaEvents.IGR_SelectedPlot(plot);
	LuaEvents.IGR_Update();
end

-- The other contexts select a tile through this. lookAt also moves the camera there.
LuaEvents.IGR_SelectPlot.Add(function(plot, lookAt)
	SetCurrentPlot(plot);
	if plot and lookAt then UI.LookAt(plot, 0) end
	UpdateMouse();
end);

-------------------------------------------------------------------------------------------------
-- Gold: selected. Green: a right-click puts something here. Red: not possible here.
local SELECTED = Vector4(1.0, 0.8, 0.1, 1);
local POSSIBLE = Vector4(0, 1.0, 0, 1);
local IMPOSSIBLE = Vector4(1.0, 0, 0, 1);
local POINTED = Vector4(1.0, 1.0, 1.0, 0.6);

local function GetPlaceColor(plot)
	local answer = { ok = true };
	LuaEvents.IGR_CanPlace(plot, answer);
	return answer.ok and POSSIBLE or IMPOSSIBLE;
end

local function HighlightPlot(plot, color)
	if plot then
		Events.SerialEventHexHighlight(ToHexFromGrid(Vector2(plot:GetX(), plot:GetY())), true, color);
	end
end

-------------------------------------------------------------------------------------------------
function UpdateMouse(mouseOver, gridX, gridY)
	if gridX == nil then
		gridX, gridY = UI.GetMouseOverHex();
	end
	if mouseOver == nil then
		mouseOver = Controls.Background:HasMouseOver();
	end

	local shift = UIManager:GetShift();
	local plot = mouseOver and Map.GetPlot(gridX, gridY) or nil;
	Events.ClearHexHighlights();

	if mouseMode == IGR_MODE_PAINT then
		if plot then
			-- Shift makes the brush one ring larger
			for _, target in ipairs(GetPlotsInRadius(plot, IGE.brush + (shift and 1 or 0))) do
				HighlightPlot(target, GetPlaceColor(target));
			end

			if rightButtonDown then
				LuaEvents.IGR_PaintPlot(2, plot, shift);
			end
		end
	elseif mouseMode == IGR_MODE_PLOP then
		if plot then HighlightPlot(plot, GetPlaceColor(plot)) end
	elseif mouseMode == IGR_MODE_EDIT then
		if plot then HighlightPlot(plot, POINTED) end
	end
	if currentPlot and mouseMode ~= IGR_MODE_NONE then HighlightPlot(currentPlot, SELECTED) end

	-- Plots that have been undone
	for i, v in ipairs(highlightedPlots) do
		HighlightPlot(v, Vector4(0, 0, 1, 1));
	end

	LuaEvents.IGR_BroadcastingMouseState(mouseOver, gridX, gridY, plot, shift);
end

-------------------------------------------------------------------------------------------------
function OnMouseMoveOverHex(hexX, hexY)
	UpdateMouse(nil, hexX, hexY);
end

-------------------------------------------------------------------------------------------------
function OnBackgroundMouseEnter()
	if IsVisible() then
		leftButtonDown = false;
		rightButtonDown = false;
		UpdateCursor(true);
		UpdateMouse(true);
	end
end
Controls.Background:RegisterCallback(Mouse.eMouseEnter, OnBackgroundMouseEnter);

-------------------------------------------------------------------------------------------------
function OnBackgroundMouseExit()
	if IsVisible() then
		leftButtonDown = false;
		rightButtonDown = false;
		UpdateCursor(false);
		UpdateMouse(false);
	end
end
Controls.Background:RegisterCallback(Mouse.eMouseExit, OnBackgroundMouseExit);

-------------------------------------------------------------------------------------------------
function UpdateCursor(hasMouseOver)
	local cursor = 0;
	if hasMouseOver then
		if mouseMode > IGR_MODE_EDIT then
			cursor = 8;
		elseif mouseMode > 0 then
			cursor = 3;
		end
	end
	UIManager:SetUICursor(cursor);
end

-------------------------------------------------------------------------------------------------
function SetMouseMode(mode)
	if mode == mouseMode then return end
	leftButtonDown = false;
	rightButtonDown = false;
	mouseMode = mode;
	UpdateCursor();
	UpdateMouse();
end
LuaEvents.IGR_SetMouseMode.Add(SetMouseMode);

-------------------------------------------------------------------------------------------------
function OnFlashPlot(plot)
	table.insert(highlightedPlots, plot);
	UpdateMouse();

	LuaEvents.IGR_Schedule(nil, 1.0, function()
		table.remove(highlightedPlots, 1);
		UpdateMouse();
	end);
end
LuaEvents.IGR_FlashPlot.Add(OnFlashPlot);


--===============================================================================================
-- INPUTS
--===============================================================================================
mouseHandlers[IGR_MODE_NONE] = function(uiMsg)
end

-------------------------------------------------------------------------------------------------
-- The same in every tab that uses the map: left-click chooses, right-click puts what is in the hand,
-- Ctrl + click copies. No key turns one of these into something that destroys.
-- Left-click selects a tile, or deselects it. With Ctrl it takes what is there in the hand.
local function OnLeftClick()
	local plot = Map.GetPlot(UI.GetMouseOverHex());
	if UIManager:GetControl() then
		LuaEvents.IGR_PickUp(plot);
	else
		local isSame = plot and currentPlot and plot:GetPlotIndex() == currentPlot:GetPlotIndex();
		SetCurrentPlot(not isSame and plot or nil);
	end
	UpdateMouse();
end

mouseHandlers[IGR_MODE_EDIT] = function(uiMsg)
	if uiMsg == MouseEvents.RButtonDown then
		SetCurrentPlot(nil);
		UpdateMouse();
	elseif uiMsg == MouseEvents.LButtonDown then
		OnLeftClick();
	end
end

-------------------------------------------------------------------------------------------------
mouseHandlers[IGR_MODE_PAINT] = function(uiMsg)
	if uiMsg == MouseEvents.RButtonUp then
		UpdateMouse();
	elseif uiMsg == MouseEvents.LButtonDown then
		OnLeftClick();
	elseif uiMsg == MouseEvents.RButtonDown then
		-- The next item is meant for the brush, not for a tile that was edited before
		if currentPlot then SetCurrentPlot(nil) end
		LuaEvents.IGR_BeginPaint();
		UpdateMouse();
	end
end

-------------------------------------------------------------------------------------------------
mouseHandlers[IGR_MODE_PLOP] = function(uiMsg)
	if uiMsg == MouseEvents.RButtonUp then
		UpdateMouse();
	elseif uiMsg == MouseEvents.LButtonDown then
		OnLeftClick();
	elseif uiMsg == MouseEvents.RButtonDown then
		LuaEvents.IGR_Plop(2, Map.GetPlot(UI.GetMouseOverHex()), UIManager:GetShift());
		UpdateMouse();
	end
end

-------------------------------------------------------------------------------------------------
function InputHandler(uiMsg, wParam, lParam)
	if IsVisible() then
		if uiMsg == MouseEvents.LButtonDown then
			selectedNewPlot = false;
			leftButtonDown = true;
		elseif uiMsg == MouseEvents.LButtonUp then
			leftButtonDown = false;
		elseif uiMsg == MouseEvents.RButtonDown then
			rightButtonDown = true;
		elseif uiMsg == MouseEvents.RButtonUp then
			rightButtonDown = false;
		end

		if Controls.Background:HasMouseOver() then
			local func = mouseHandlers[mouseMode];
			func(uiMsg);
		end
		
		if uiMsg == MouseEvents.LButtonDown then
			return false;
		elseif uiMsg == MouseEvents.LButtonUp then
			return selectedNewPlot;
		elseif uiMsg == MouseEvents.RButtonDown then
			return true;
		elseif uiMsg == MouseEvents.RButtonUp then
			return true;
		elseif uiMsg == KeyEvents.KeyUp then
			UpdateMouse();
			if wParam == Keys.Z and UIManager:GetControl() then
				return true;
			end

		-- Shortcuts
		elseif uiMsg == KeyEvents.KeyDown then
			if ProcessShortcuts(wParam) then
				UpdateMouse();
				return true;
			else
				UpdateMouse();
			end
		end
	end

	-- Open IGE
	if uiMsg == KeyEvents.KeyDown and wParam == Keys.I and UIManager:GetControl() then
		Toggle();
		return true;
	end

	return false;
end
ContextPtr:SetInputHandler(InputHandler);

-------------------------------------------------------------------------------------------------
local DIGIT_1 = 49;			-- Windows key code. The game has no name for the digits.
function ProcessShortcuts(key)
	-- Escape = quit
	if key == Keys.VK_ESCAPE then
		Close(false, false);
		return true;
	end

	-- Ctrl + Z = undo
	if key == Keys.Z and UIManager:GetControl() then
		rightButtonDown = false;
		leftButtonDown = false;
		LuaEvents.IGR_Undo();
		return true;
	end
	-- Ctrl + Y = redo
	if key == Keys.Y and UIManager:GetControl() then
		rightButtonDown = false;
		leftButtonDown = false;
		LuaEvents.IGR_Redo();
		return true;
	end

	-- Ctrl + F = search
	if key == Keys.F and UIManager:GetControl() then
		LuaEvents.IGR_FocusSearch();
		return true;
	end

	-- 1 to 9 = quick slots. Only over the map, so that numbers can be typed into the boxes.
	if key >= DIGIT_1 and key <= DIGIT_1 + 8 and Controls.Background:HasMouseOver() then
		LuaEvents.IGR_QuickKey(key - DIGIT_1 + 1);
		return true;
	end

	-- F5 = quicksave
	-- Ctrl + F5 = save and reload
	if key == Keys.VK_F5 then
		if UIManager:GetControl() then
			OnReloadButtonClick();
		else
			OnSaveButtonClick();
		end
		return true;
	end

	-- F1-F4 and F6-F8 : panels
	if key == Keys.VK_F1 then
		LuaEvents.IGR_SetTab("TERRAIN");
		return true;
	end
	if key == Keys.VK_F2 then
		LuaEvents.IGR_SetTab("CITIES_AND_UNITS");
		return true;
	end
	if key == Keys.VK_F3 then
		-- Paint: like F1, but without a selected tile
		SetCurrentPlot(nil);
		LuaEvents.IGR_SetTab("TERRAIN");
		return true;
	end
	if key == Keys.VK_F4 then
		LuaEvents.IGR_SetTab("UNITS");
		return true;
	end
	if key == Keys.VK_F6 then
		LuaEvents.IGR_SetTab("PLAYERS");
		return true;
	end
	if key == Keys.VK_F7 then
		LuaEvents.IGR_SetTab("TECHS");
		return true;
	end
	if key == Keys.VK_F8 then
		LuaEvents.IGR_SetTab("POLICIES");
		return true;
	end
end


--===============================================================================================
-- COMMANDS
--===============================================================================================
function OnSaveButtonClick()
	SaveFile(IGE.cleanUpFiles);
end

-------------------------------------------------------------------------------------------------
function OnReloadButtonClick()
	LuaEvents.IGR_ConfirmPopup(L("TXT_KEY_IGR_CONFIRM_SAVE_AND_RELOAD"), function()
		local fileName = "IGE - reload";
		if IGE.cleanUpFiles then
			DeleteFiles(fileName);
		end
		UI.SaveGame(fileName, true);
		LoadFile(fileName);
	end);
end

-------------------------------------------------------------------------------------------------
local function OnIGECameraHome()
	local capital = IGE.currentPlayer:GetCapitalCity();
	local plot = capital and capital:Plot() or IGE.currentPlayer:GetStartingPlot();
	if plot then 
		print("Go home")
		UI.LookAt(plot) 
	end
end

-------------------------------------------------------------------------------------------------
function Toggle() 
	if IsVisible() then
		Close();
	else
		Open();
	end
end 
Controls.MainButton:RegisterCallback(Mouse.eLClick, Toggle);
Controls.MainButton:RegisterCallback(Mouse.eRClick, function()
	if not IsVisible() then Open() end
	if IsVisible() then LuaEvents.IGR_SetTab("OPTIONS") end
end);

-------------------------------------------------------------------------------------------------
-- Buttons of the sidebar
local commands = {
	close = function() Close(false, false) end,
	save = OnSaveButtonClick,
	reload = OnReloadButtonClick,
	home = OnIGECameraHome,
	glance = function()
		IGE.revealMap = not IGE.revealMap;
		LuaEvents.IGR_ToggleRevealMap(IGE.revealMap);
		LuaEvents.IGR_Update();
	end,
};
LuaEvents.IGR_Command.Add(function(name) commands[name]() end);

-------------------------------------------------------------------------------------------------
local TOP    = 0;
local BOTTOM = 1;
local LEFT   = 2;
local RIGHT  = 3;

local function ScrollMouseEnter(which)
    if which == TOP then
		Events.SerialEventCameraStartMovingForward();
    elseif which == BOTTOM then
		Events.SerialEventCameraStartMovingBack();
    elseif which == LEFT then
		Events.SerialEventCameraStartMovingLeft();
    else
		Events.SerialEventCameraStartMovingRight();
    end
end

local function ScrollMouseExit(which)
    if which == TOP then
		Events.SerialEventCameraStopMovingForward();
    elseif which == BOTTOM then
		Events.SerialEventCameraStopMovingBack();
    elseif which == LEFT then
		Events.SerialEventCameraStopMovingLeft();
    else
		Events.SerialEventCameraStopMovingRight();
    end
end
Controls.ScrollTop:RegisterCallback( Mouse.eMouseEnter, ScrollMouseEnter);
Controls.ScrollTop:RegisterCallback( Mouse.eMouseExit, ScrollMouseExit);
Controls.ScrollTop:SetVoid1(TOP);

Controls.ScrollBottom:RegisterCallback( Mouse.eMouseEnter, ScrollMouseEnter);
Controls.ScrollBottom:RegisterCallback( Mouse.eMouseExit, ScrollMouseExit);
Controls.ScrollBottom:SetVoid1(BOTTOM);

Controls.ScrollLeft:RegisterCallback( Mouse.eMouseEnter, ScrollMouseEnter);
Controls.ScrollLeft:RegisterCallback( Mouse.eMouseExit, ScrollMouseExit);
Controls.ScrollLeft:SetVoid1(LEFT);

Controls.ScrollRight:RegisterCallback( Mouse.eMouseEnter, ScrollMouseEnter);
Controls.ScrollRight:RegisterCallback( Mouse.eMouseExit, ScrollMouseExit);
Controls.ScrollRight:SetVoid1(RIGHT);

LuaEvents.IGR_ShareGlobalAndOptions();
print("IGE loaded");

