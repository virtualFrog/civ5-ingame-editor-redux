-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_PlayersPanel");
IGE = nil;

local data = {};
local actions = nil;
local currentAction = nil;
local panel = nil;

--===============================================================================================
-- DIPLOMACY
-- Can...(source, target) returns: is listed, can be used, why not
--===============================================================================================
-- The game keeps friendships, denouncements and influence in lists that only have room for
-- major civilizations. Any other player would make it write outside of them.
local function IsMajor(playerID)
	return not Players[playerID]:IsMinorCiv() and not Players[playerID]:IsBarbarian();
end

-------------------------------------------------------------------------------------------------
function NotifyDiplo(sourceID, targetID, type, summaryKey, detailsKey)
	local name = Players[targetID]:GetCivilizationDescription();
	Players[sourceID]:AddNotification(type, L(detailsKey, name), L(summaryKey, name), nil, nil, targetID);
end

-------------------------------------------------------------------------------------------------
function CanMeet(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false ;
	else
		local visible = not GetTeam(sourceID):IsHasMet(GetTeamID(targetID));
		return visible, true;
	end
end

function CanFormTeam(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not IsMajor(sourceID) or not IsMajor(targetID) then
		return false;
	elseif GetTeamID(sourceID) == GetTeamID(targetID) then
		return true, false, L("TXT_KEY_IGR_ALREADY_IN_TEAM_ERROR") ;
	else
		return true, true;
	end
end

function CanMakePeace(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not GetTeam(sourceID):IsAtWar(GetTeamID(targetID)) then
		return false;
	else
		return true, true;
	end
end

function CanMakeDoF(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not IsMajor(sourceID) or not IsMajor(targetID) then 
		return false;
	elseif Players[sourceID]:IsDoF(targetID) then
		return true, false, L("TXT_KEY_IGR_ALREADY_UNDER_DOF_ERROR");
	else
		return true, true;
	end
end

function CanAllyMinor(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not IsMajor(sourceID) or not Players[targetID]:IsMinorCiv() then
		return false;
	elseif Players[targetID]:GetMinorCivFriendshipWithMajor(sourceID) >= GameDefines.FRIENDSHIP_THRESHOLD_MAX then
		return true, false, L("TXT_KEY_IGR_MAX_MINOR_INFLUENCE_ERROR");
	else
		return true, true;
	end
end

function CanDeclareWar(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif GetTeamID(sourceID) == GetTeamID(targetID) then
		return true, false, L("TXT_KEY_IGR_SAME_TEAM_ERROR");
	elseif GetTeam(sourceID):IsAtWar(GetTeamID(targetID)) then
		return true, false, L("TXT_KEY_IGR_ALREADY_AT_WAR_ERROR");
	else
		return true, true;
	end
end

function CanBeDeclaredWar(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	else
		return CanDeclareWar(targetID, sourceID);
	end
end

function CanDenounce(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not IsMajor(sourceID) or not IsMajor(targetID) then
		return false;
	elseif Players[sourceID]:IsDenouncedPlayer(targetID) then
		return true, false, L("TXT_KEY_IGR_ALREADY_DENOUNCED_ERROR");
	else
		return true, true;
	end
end

function CanBeDenounced(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif not IsMajor(sourceID) or not IsMajor(targetID) then
		return false;
	elseif Players[targetID]:IsDenouncedPlayer(sourceID) then
		return true, false, L("TXT_KEY_IGR_ALREADY_DENOUNCED_BY_ERROR");
	else
		return true, true;
	end
end

function CanFlagLiberated(sourceID, targetID)
	if not IsMajor(sourceID) or not Players[targetID]:IsMinorCiv() or not Players[targetID]:IsAlive() then
		return false;
	else
		return true, true;
	end
end

function CanSetEmbargo(sourceID, targetID)
	if not Players[targetID]:IsAlive() then 
		return false;
	elseif GetTeamID(sourceID) == GetTeamID(targetID) then
		return true, false, L("TXT_KEY_IGR_SAME_TEAM_ERROR");
	elseif GetTeam(sourceID):IsAtWar(GetTeamID(targetID)) then
		return true, false, L("TXT_KEY_IGR_ALREADY_AT_WAR_ERROR");
	else
		return true, true;
	end
end

-------------------------------------------------------------------------------------------------
function Meet(sourceID, targetID)
	GetTeam(sourceID):Meet(GetTeamID(targetID), false);
end

function MakePeace(sourceID, targetID)
	GetTeam(sourceID):MakePeace(GetTeamID(targetID));
end

function FormTeam(sourceID, targetID)
	GetTeam(sourceID):AddTeam(GetTeamID(targetID));
	NotifyDiplo(sourceID, targetID, NotificationTypes.NOTIFICATION_PEACE_ACTIVE_PLAYER, 
		"TXT_KEY_IGR_NOTIFY_ALLIANCE_SHORT","TXT_KEY_IGR_NOTIFY_ALLIANCE_LONG" );
end

function MakeDoF(sourceID, targetID)
	Players[sourceID]:DoForceDoF(targetID);
	NotifyDiplo(sourceID, targetID, NotificationTypes.NOTIFICATION_PEACE_ACTIVE_PLAYER, 
		"TXT_KEY_IGR_NOTIFY_DOF_SHORT", "TXT_KEY_IGR_NOTIFY_DOF_LONG");
end

function AllyMinor(sourceID, targetID)
	local offset = GameDefines.FRIENDSHIP_THRESHOLD_MAX - Players[targetID]:GetMinorCivFriendshipWithMajor(sourceID);
	if offset > 0 then
		Players[targetID]:ChangeMinorCivFriendshipWithMajor(sourceID, offset);
	end
end

function DeclareWar(sourceID, targetID)
	-- In the game nobody fights a stranger
	if not GetTeam(sourceID):IsHasMet(GetTeamID(targetID)) then Meet(sourceID, targetID) end
	GetTeam(sourceID):DeclareWar(GetTeamID(targetID));
end

function MakeDeclaredWar(sourceID, targetID)
	DeclareWar(targetID, sourceID);
end

function Denounce(sourceID, targetID)
	Players[sourceID]:DoForceDenounce(targetID);
end

function MakeDenounced(sourceID, targetID)
	Denounce(targetID, sourceID);
end

function SetEmbargo(sourceID, targetID)
	Players[sourceID]:StopTradingWithTeam(GetTeamID(targetID));
	NotifyDiplo(sourceID, targetID, NotificationTypes.NOTIFICATION_WAR_ACTIVE_PLAYER, "TXT_KEY_IGR_NOTIFY_EMBARGO_SHORT","TXT_KEY_IGR_NOTIFY_EMBARGO_LONG" );
end

function FlagLiberated(sourceID, targetID)
	Players[targetID]:DoMinorLiberationByMajor(sourceID);
end


--===============================================================================================
-- INPUTS
--===============================================================================================
local function OnPlayerClick(target)
	if not target.enabled then return end
	currentAction.handler(IGE.currentPlayerID, target.ID);
	LuaEvents.IGR_Update();
end

local function ApplyToAll(list)
	for _, v in ipairs(list) do
		if v.visible and v.enabled then
			currentAction.handler(IGE.currentPlayerID, v.ID);
		end
	end
	LuaEvents.IGR_Update();
end

-------------------------------------------------------------------------------------------------
local function TriggerGoldenAge(turns)
	local player = IGE.currentPlayer;
	player:ChangeGoldenAgeTurns(turns - player:GetGoldenAgeTurns());
end

local function GiveFreeTech()
	local player = IGE.currentPlayer;
	player:SetNumFreeTechs(player:GetNumFreeTechs() + 1);
	player:AddNotification(NotificationTypes.NOTIFICATION_FREE_TECH, L("TXT_KEY_IGR_FREE_TECH_BUTTON"), L("TXT_KEY_IGR_FREE_TECH_BUTTON_HELP"));
end

local function GiveFreePolicy()
	local player = IGE.currentPlayer;
	player:SetNumFreePolicies(player:GetNumFreePolicies() + 1);
	player:AddNotification(NotificationTypes.NOTIFICATION_FREE_POLICY, L("TXT_KEY_IGR_FREE_POLICY_BUTTON"), L("TXT_KEY_IGR_FREE_POLICY_BUTTON_HELP"));
end

local function KillCivilization()
	-- The game cannot go on with a dead active player, so another civilization has to take over first.
	-- In safe mode the editor never changes the active player.
	local playerID, player = IGE.currentPlayerID, IGE.currentPlayer;
	for i = 0, GameDefines.MAX_MAJOR_CIVS - 1 do
		if i ~= playerID and Players[i] and Players[i]:IsAlive() then
			if Game.GetActivePlayer() == playerID then
				LuaEvents.IGR_SelectPlayer(i);
				if Game.GetActivePlayer() == playerID then break end
			end
			player:KillUnits();
			player:KillCities();
			return;
		end
	end
	LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_CANNOT_KILL"));
end

-------------------------------------------------------------------------------------------------
-- Pantheon, religion and enhancement come one after the other, so only the next one is offered
-- FoundPantheon crashes the game without a capital. Religions belong to a city, and only major civilizations have them.
local function GetReligionAction()
	local player = IGE.currentPlayer;
	local noCapital = player:GetCapitalCity() == nil or player:IsMinorCiv() or player:IsBarbarian();
	local toolTip = noCapital and L("TXT_KEY_IGR_NEEDS_CAPITAL") or nil;
	if not player:HasCreatedPantheon() and not player:HasCreatedReligion() then
		return { key = "pantheon", label = L("TXT_KEY_IGR_FOUND_PANTHEON"), toolTip = toolTip, disabled = noCapital,
			onClick = function() LuaEvents.IGR_ChoosePantheonPopup(player) end };
	elseif not player:HasCreatedReligion() then
		return { key = "religion", label = L("TXT_KEY_IGR_FOUND_RELIGION"), toolTip = toolTip,
			disabled = Game.GetNumReligionsStillToFound() == 0 or noCapital,
			onClick = function() LuaEvents.IGR_ChooseReligionPopup(player, player:GetCapitalCity(), true) end };
	end
	local beliefs = #Game.GetBeliefsInReligion(player:GetReligionCreatedByPlayer());
	return { key = "enhance", label = L("TXT_KEY_IGR_ENHANCE_RELIGION"), toolTip = toolTip, disabled = beliefs >= 5 or noCapital,
		onClick = function() LuaEvents.IGR_ChooseReligionPopup(player, player:GetCapitalCity(), false) end };
end

--===============================================================================================
-- UPDATE
--===============================================================================================
-- What a click would change, below the name of each leader
local function GetRelation(targetID)
	local team, targetTeamID = GetTeam(IGE.currentPlayerID), GetTeamID(targetID);
	if GetTeamID(IGE.currentPlayerID) == targetTeamID then return L("TXT_KEY_IGR_SAME_TEAM") end
	if not team:IsHasMet(targetTeamID) then return L("TXT_KEY_IGR_NOT_MET") end
	return L(team:IsAtWar(targetTeamID) and "TXT_KEY_IGR_AT_WAR" or "TXT_KEY_IGR_AT_PEACE");
end

-- Whether anybody can be chosen for an action
local function HasTarget(action)
	for _, v in ipairs(data.allPlayers) do
		if v.ID ~= IGE.currentPlayerID and not v.isBarbarians then
			local isListed, isPossible = action.filter(IGE.currentPlayerID, v.ID);
			if isListed and isPossible then return true end
		end
	end
	return false;
end

-------------------------------------------------------------------------------------------------
local UpdateGold = HookNumericBox("Gold",
	function() return IGE.currentPlayer:GetGold() end,
	function(amount) IGE.currentPlayer:SetGold(amount) end, 0, nil, 100);
local UpdateCulture = HookNumericBox("Culture",
	function() return IGE.currentPlayer:GetJONSCulture() end,
	function(amount) IGE.currentPlayer:SetJONSCulture(amount) end, 0, nil, 100);
local UpdateFaith = HookNumericBox("Faith",
	function() return IGE.currentPlayer:GetFaith() end,
	function(amount) IGE.currentPlayer:SetFaith(amount) end, 0, nil, 100);

-------------------------------------------------------------------------------------------------
local function CreateAction(name, onClick, confirm, disabled)
	local text = "TXT_KEY_IGR_"..name.."_BUTTON";
	return { key = name, label = L(text), toolTip = L(text.."_HELP"), confirm = confirm, disabled = disabled,
		onClick = function() onClick(); LuaEvents.IGR_Update(); end };
end

-------------------------------------------------------------------------------------------------
local function GetSections()
	LuaEvents.IGR_SetMouseMode(IGR_MODE_NONE);
	local player = IGE.currentPlayer;
	UpdateGold(player:GetGold());
	UpdateCulture(player:GetJONSCulture());
	Controls.FaithArea:SetHide(not IGR_HasGodsAndKings);
	if IGR_HasGodsAndKings then UpdateFaith(player:GetFaith()) end

	local gifts = {
		CreateAction("FREE_TECH", GiveFreeTech),
		CreateAction("FREE_POLICY", GiveFreePolicy),
		CreateAction("GOLDEN_AGE_10", function() TriggerGoldenAge(10) end),
		CreateAction("GOLDEN_AGE_250", function() TriggerGoldenAge(250) end),
	};
	if IGR_HasGodsAndKings then table.insert(gifts, GetReligionAction()) end

	local diplomacy = {};
	for _, action in ipairs(player:IsBarbarian() and {} or actions) do
		local hasTarget = HasTarget(action);
		table.insert(diplomacy, { key = action.text, label = L(action.text), toolTip = L(hasTarget and action.text or action.none), dimmed = not hasTarget, selected = (action == currentAction),
			onClick = function() currentAction = action; panel:Refresh(); end });
	end

	local anyVisible = false;
	local anyEnabled = {};			-- in the list of the major civilizations, and in that of the city-states
	for _, v in ipairs(data.allPlayers) do
		if v.ID ~= IGE.currentPlayerID and not v.isBarbarians then
			v.visible, v.enabled, v.note = currentAction.filter(IGE.currentPlayerID, v.ID);
			v.visible = v.visible or false;
		else
			v.visible, v.enabled = false, false;
		end
		v.blocked = not v.enabled;
		if v.visible then v.label = v.name.."[NEWLINE]"..GetRelation(v.ID) end
		anyVisible = anyVisible or v.visible;
		if v.visible and v.enabled then anyEnabled[v.isCityState or false] = true end
	end
	table.sort(data.majorPlayers, DefaultSort);
	table.sort(data.minorPlayers, DefaultSort);

	-- Only for the row that it stands in
	local function CreateApplyToAll(isCityState, list)
		return { label = L("TXT_KEY_IGR_APPLY_TO_ALL"), toolTip = L(isCityState and "TXT_KEY_IGR_APPLY_TO_ALL_MINORS" or "TXT_KEY_IGR_APPLY_TO_ALL_MAJORS"),
			confirm = true, disabled = not anyEnabled[isCityState], onClick = function() ApplyToAll(list) end };
	end
	local filter = panel.filter;
	local sections = {};
	if filter ~= "diplomacy" then
		table.insert(sections, { key = "treasury", title = L("TXT_KEY_IGR_TREASURY"), control = Controls.TreasuryBlock, height = 34 });
		table.insert(sections, { key = "gifts", title = L("TXT_KEY_IGR_GIFTS"), actions = gifts, columns = 2 });
		table.insert(sections, { key = "map", title = L("TXT_KEY_IGR_MAP"), columns = 3, actions = {
			CreateAction("REVEAL_MAP", function() LuaEvents.IGR_ForceRevealMap(true, true) end),
			CreateAction("EXPLORE_MAP", function() LuaEvents.IGR_ForceRevealMap(true, false) end),
			CreateAction("UNEXPLORE_MAP", function() LuaEvents.IGR_ForceRevealMap(false) end, true),
		} });
		table.insert(sections, { key = "civilization", title = L("TXT_KEY_IGR_CIVILIZATION"), columns = 3, actions = {
			CreateAction("TAKE_SEAT", function() LuaEvents.IGR_ForceQuit(true) end, true),
			CreateAction("KILL_UNITS", function() player:KillUnits() end, true),
			CreateAction("KILL_CIV", KillCivilization, true),
		} });
	end
	if filter ~= "economy" and player:IsBarbarian() then
		table.insert(sections, { key = "diplomacy", title = L("TXT_KEY_IGR_DIPLOMACY"), text = L("TXT_KEY_IGR_NO_DIPLOMACY") });
	elseif filter ~= "economy" then
		table.insert(sections, { key = "diplomacy", title = L("TXT_KEY_IGR_DIPLOMACY"), actions = diplomacy, columns = 2 });
		if not anyVisible then
			table.insert(sections, { key = "nobody", title = L(currentAction.text), text = L(currentAction.none) });
		end
		table.insert(sections, { key = "major", named = true, title = L(currentAction.text)..": "..L("TXT_KEY_IGR_CIVILIZATIONS"), items = data.majorPlayers, onClick = OnPlayerClick, button = CreateApplyToAll(false, data.majorPlayers) });
		table.insert(sections, { key = "minor", named = true, title = L(currentAction.text)..": "..L("TXT_KEY_IGR_CITY_STATES"), items = data.minorPlayers, onClick = OnPlayerClick, button = CreateApplyToAll(true, data.minorPlayers) });
	end
	return sections;
end

-------------------------------------------------------------------------------------------------
panel = CreatePanel({
	ids = { "PLAYERS" },
	filters = {
		{ key = "all",			label = "TXT_KEY_IGR_ALL_BUTTON" },
		{ key = "economy",		label = "TXT_KEY_IGR_CIVILIZATION" },
		{ key = "diplomacy",	label = "TXT_KEY_IGR_DIPLOMACY" },
	},
	init = function()
		SetPlayersData(data, {});
		local function Add(name, filter, handler, none)
			table.insert(actions, { text = "TXT_KEY_IGR_"..name, filter = filter, handler = handler, none = "TXT_KEY_IGR_"..(none or name).."_NONE" });
		end
		actions = {};
		Add("MEET",					CanMeet,			Meet);
		Add("MAKE_PEACE",			CanMakePeace,		MakePeace);
		Add("DECLARE_WAR",			CanDeclareWar,		DeclareWar,		"TWO_SIDES");
		Add("DECLARE_WAR_BY",		CanBeDeclaredWar,	MakeDeclaredWar, "TWO_SIDES");
		Add("SIGN_DOF",				CanMakeDoF,			MakeDoF);
		Add("FORM_TEAM",			CanFormTeam,		FormTeam);
		Add("DENOUNCE",				CanDenounce,		Denounce);
		Add("DENOUNCED_BY",			CanBeDenounced,		MakeDenounced);
		Add("MAX_MINOR_INFLUENCE",	CanAllyMinor,		AllyMinor);
		Add("FLAG_STATE_LIBERATED",	CanFlagLiberated,	FlagLiberated);
		-- Vox Populi has no such function
		if Players[Game.GetActivePlayer()].StopTradingWithTeam then
			Add("SET_EMBARGO",		CanSetEmbargo,		SetEmbargo,		"TWO_SIDES");
		end
		currentAction = actions[1];
	end,
	update = GetSections,
});
