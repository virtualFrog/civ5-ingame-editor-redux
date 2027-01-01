-- Released under GPL v3
--------------------------------------------------------------
local debug = true;

function plot_to_str(plot)
	if plot then
		return "("..plot:GetX().." ; "..plot:GetY()..")";
	else
		return "nil";
	end
end

--===============================================================================================
-- INIT-SHOW-UPDATE
--===============================================================================================
function OnUpdate()
	print("IGR_Update");
end
LuaEvents.IGR_Update.Add(OnUpdate);

function OnPingAllVersions(data)
	print("IGR_PingAllVersions, data="..getstr(data));
end
LuaEvents.IGR_PingAllVersions.Add(OnPingAllVersions);

function OnInitialize()
	print("IGR_Initialize");
	print("IGE: Gods & Kings, check = "..getstr(IGR_HasGodsAndKings));
	print("IGE: Brave New World, check = "..getstr(IGR_HasBraveNewWorld));
	print("IGE: Science Victory is Enabled, check = "..getstr(IGR_ScienceVictory));
	print("IGE: Enhanced User Interface, check = "..getstr(IGR_EUI));
	print("IGE: Community Patch, check = "..getstr(IGR_HasCommunityPatch));
	print("IGE: Vox Populi, check = "..getstr(IGR_HasVoxPopuli));
	print("IGE: More Wonders for VP, check = "..getstr(IGR_HasMoreWondersVP));
end
LuaEvents.IGR_Initialize.Add(OnInitialize);

function OnShareGlobalAndOptions()
	print("IGR_ShareGlobalAndOptions");
end
LuaEvents.IGR_ShareGlobalAndOptions.Add(OnShareGlobalAndOptions);

function OnSharingGlobalAndOptions(IGE)
	print("IGR_SharingGlobalAndOptions"..", IGE="..getstr(IGE));
end
LuaEvents.IGR_SharingGlobalAndOptions.Add(OnSharingGlobalAndOptions);

function OnShowing()
	print("IGR_Showing");
end
LuaEvents.IGR_Showing.Add(OnShowing);

function OnShowingFailure()
	print("IGR_Showing_Failure");
end
LuaEvents.IGR_Showing_Failure.Add(OnShowingFailure);

function OnClosing(takingSeat)
	print("IGR_Closing"..", takingSeat="..getstr(takingSeat));
end
LuaEvents.IGR_Closing.Add(OnClosing);

function OnClosingPreview(takingSeat)
	print("IGR_Closing_Preview"..", takingSeat="..getstr(takingSeat));
end
LuaEvents.IGR_Closing_Preview.Add(OnClosingPreview);

function OnForceQuit(takingSeat)
	print("IGR_ForceQuit"..", takingSeat="..getstr(takingSeat));
end
LuaEvents.IGR_ForceQuit.Add(OnForceQuit);

--===============================================================================================
-- INPUTS
--===============================================================================================
function OnBroadcastingMouseState(mouseOver, gridX, gridY, plot, shift)
	--print("IGR_BroadcastingMouseState"..", mouseOver="..getstr(mouseOver)..", x="..getstr(gridX)..", y="..getstr(gridY)..", shift="..getstr(shift));
end
LuaEvents.IGR_BroadcastingMouseState.Add(OnBroadcastingMouseState);

function OnSelectedPlot(plot)
	--print("IGR_SelectedPlot"..", plot="..plot_to_str(plot));
end
LuaEvents.IGR_SelectedPlot.Add(OnSelectedPlot);

function OnBeginPaint()
	print("IGR_BeginPaint");
end
LuaEvents.IGR_BeginPaint.Add(OnBeginPaint);

function OnPaintPlot(button, plot, shift)
	--print("IGR_PaintPlot"..", button="..getstr(button)..", plot="..plot_to_str(plot)..", shift="..getstr(shift));
end
LuaEvents.IGR_PaintPlot.Add(OnPaintPlot);

function OnPlop(button, plot, shift)
	--print("IGR_Plop"..", button="..getstr(button)..", plot="..plot_to_str(plot)..", shift="..getstr(shift));
end
LuaEvents.IGR_Plop.Add(OnPlop);

function OnSetMouseMode(mode)
	print("IGR_SetMouseMode"..", mode="..getstr(mode));
end
LuaEvents.IGR_SetMouseMode.Add(OnSetMouseMode);

function OnPushUndoStack(set)
	print("IGR_PushUndoStack"..", set="..getstr(set));
end
LuaEvents.IGR_PushUndoStack.Add(OnPushUndoStack);

function OnRedo()
	print("IGR_Redo");
end
LuaEvents.IGR_Redo.Add(OnRedo);

function OnUndo()
	print("IGR_Undo");
end
LuaEvents.IGR_Undo.Add(OnUndo);

--===============================================================================================
-- PANELS & TABS MANAGEMENT
--===============================================================================================
function OnSelectedPanel(ID)
	print("IGR_SelectedPanel"..", ID="..getstr(ID));
end
LuaEvents.IGR_SelectedPanel.Add(OnSelectedPanel);

function OnRegisterTab(ID, name, icon, group, toolTip, topData)
	print("IGR_RegisterTab"..", ID="..getstr(ID)..", name="..getstr(name)..", icon="..getstr(icon)..", group="..getstr(group));
end
LuaEvents.IGR_RegisterTab.Add(OnRegisterTab);

function OnSetTabData(data)
	print("IGR_SetTabData"..", data="..getstr(data));
end
LuaEvents.IGR_SetTabData.Add(OnSetTabData);

function OnClosePlayerSelection()
	print("IGR_ClosePlayerSelection");
end
LuaEvents.IGR_ClosePlayerSelection.Add(OnClosePlayerSelection);

function OnSetTab(tab)
	print("IGR_SetTab"..", tab="..getstr(tab));
end
LuaEvents.IGR_SetTab.Add(OnSetTab);

--===============================================================================================
-- OPTIONS
--===============================================================================================
function OnUpdateOptions(options)
	print("IGR_UpdateOptions"..", options="..getstr(options));
end
LuaEvents.IGR_UpdateOptions.Add(OnUpdateOptions);

function OnUpdatedOptions(IGE)
	print("IGR_UpdatedOptions"..", IGE="..getstr(IGE));
end
LuaEvents.IGR_UpdatedOptions.Add(OnUpdatedOptions);


--===============================================================================================
-- OTHERS
--===============================================================================================
function OnSelectPlayer(ID)
	print("IGR_SelectPlayer"..", ID="..getstr(ID));
end
LuaEvents.IGR_SelectPlayer.Add(OnSelectPlayer);

function OnSelectingPlayer(ID)
	print("IGR_SelectingPlayer"..", ID="..getstr(ID));
end
LuaEvents.IGR_SelectingPlayer.Add(OnSelectingPlayer);

function OnSelectedPlayer(ID)
	print("IGR_SelectedPlayer"..", ID="..getstr(ID));
end
LuaEvents.IGR_SelectedPlayer.Add(OnSelectedPlayer);

function OnToggleRevealMap(revealMap)
	print("IGR_ToggleRevealMap"..", revealMap="..getstr(revealMap));
end
LuaEvents.IGR_ToggleRevealMap.Add(OnToggleRevealMap);


function OnFlashPlot(plot)
	print("IGR_FlashPlot"..", plot="..plot_to_str(plot));
end
LuaEvents.IGR_FlashPlot.Add(OnFlashPlot);

function OnSchedule(frames, timeSpan, callback)
	print("IGR_Schedule"..", frames="..getstr(frames)..", timeSpan="..getstr(timeSpan)..", callback="..getstr(callback));
end
LuaEvents.IGR_Schedule.Add(OnSchedule);

function OnForceRevealMap(reveal, removeFoW)
	print("IGR_ForceRevealMap"..", reveal="..getstr(reveal)..", removeFoW="..getstr(removeFoW));
end
LuaEvents.IGR_ForceRevealMap.Add(OnForceRevealMap);

function OnConfirmPopup(text, yesCallback)
	print("IGR_ConfirmPopup"..", text="..getstr(text)..", yesCallback="..getstr(yesCallback));
end
LuaEvents.IGR_ConfirmPopup.Add(OnConfirmPopup);

function OnWonderPopup(buildingID)
	print("IGR_WonderPopup"..", buildingID="..getstr(buildingID));
end
LuaEvents.IGR_WonderPopup.Add(OnWonderPopup);

function OnChooseReligionPopup(player, city)
	print("IGR_ChooseReligionPopup"..", player="..getstr(player)..", city="..getstr(city));
end
LuaEvents.IGR_ChooseReligionPopup.Add(OnChooseReligionPopup);

function OnChoosePantheonPopup(player)
	print("IGR_ChoosePantheonPopup"..", player="..getstr(player));
end
LuaEvents.IGR_ChoosePantheonPopup.Add(OnChoosePantheonPopup);

function OnFloatingError(text)
	print("IGR_FloatingMessage"..", text="..getstr(text));
end
LuaEvents.IGR_FloatingMessage.Add(OnFloatingError)

function OnResizedReseedElement(w, h)
	print("IGR_ResizedReseedElement"..", w="..getstr(w)..", h="..getstr(h));
end
LuaEvents.IGR_ResizedReseedElement.Add(OnResizedReseedElement);