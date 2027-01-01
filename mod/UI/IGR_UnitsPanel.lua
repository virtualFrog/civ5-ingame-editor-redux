-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_UnitsPanel");
IGE = nil;

local CIVILIANS = { UNITCLASS_WORKER = true, UNITCLASS_WORKBOAT = true, UNITCLASS_ARCHAEOLOGIST = true, UNITCLASS_CARAVAN = true, UNITCLASS_CARGO_SHIP = true };

local data = {};
local index = {};
local groups = {};
local currentUnit = nil;		-- the type in the hand
local tileUnit = nil;			-- the chosen unit on the selected tile: { owner, ID }
local moving = nil;				-- the unit that is being moved, the same way
local currentPlot = nil;
local remover = nil;			-- the tool that takes units away
local currentLevel = 1;
local panel = nil;

--===============================================================================================
-- INITIALIZATION
--===============================================================================================
local function BuildGroups()
	local special = {
		civilian	= { key = "civilian",	filter = "civilian",	title = "TXT_KEY_IGR_CIVILIAN_UNITS",		items = {} },
		great		= { key = "great",		filter = "great",		title = "TXT_KEY_IGR_GREAT_PEOPLE",	items = {} },
		diplomacy	= { key = "diplomacy",	filter = "civilian",	title = "TXT_KEY_IGR_DIPLOMACY_UNITS",		items = {} },
		religious	= { key = "religious",	filter = "religious",	title = "TXT_KEY_IGR_RELIGIOUS_UNITS",		items = {}, help = "TXT_KEY_IGR_RELIGIOUS_UNITS_HELP" },
		space		= { key = "space",		filter = "civilian",	title = "TXT_KEY_IGR_SPACESHIP",		items = {} },
	};
	local eraGroups = {};

	for _, era in ipairs(data.eras) do
		local military = {};
		for _, unit in ipairs(era.units) do
			if unit.religious then
				-- These need a religion, so there is one of them for each
				if not unit.isGreatPeople then
					for _, religion in ipairs(data.religions) do
						if religion.ID > 0 then
							local copy = clone(unit);
							copy.religion = religion.ID;
							copy.key = nil;
							copy.type = unit.type.."_"..religion.type;
							copy.subtitle = L(Game.GetReligionName(religion.ID));
							copy.name = (religion.iconString or "").." "..unit.name;
							copy.note = L("TXT_KEY_IGR_RELIGIOUS_UNITS_WARNING");
							copy.priority = -religion.ID;
							table.insert(special.religious.items, copy);
						end
					end
				end
			elseif unit.diplomacy then
				table.insert(special.diplomacy.items, unit);
			elseif unit.isGreatPeople then
				table.insert(special.great.items, unit);
			elseif unit.settlingunits or CIVILIANS[unit.class] then
				unit.priority = unit.settlingunits and 100 or 0;
				table.insert(special.civilian.items, unit);
			elseif unit.spaceshipunits then
				table.insert(special.space.items, unit);
			else
				unit.priority = unit.landunits and 80 or (unit.seaunits and 70 or 60);
				table.insert(military, unit);
			end
		end
		table.insert(eraGroups, { key = "era"..era.ID, filter = "military", title = era.name, items = military });
	end

	for _, key in ipairs({ "civilian", "great", "religious", "diplomacy" }) do table.insert(groups, special[key]) end
	for _, group in ipairs(eraGroups) do table.insert(groups, group) end
	-- Without the science victory these are of no use
	if IGR_ScienceVictory then table.insert(groups, special.space) end

	for _, group in ipairs(groups) do
		if group.key == "religious" then
			table.sort(group.items, DefaultSort);
		else
			SortWithUniques(group.items);
		end
		IndexItems(index, "unit", group.items);
	end

	-- A tool like the empty items of the terrain
	remover = { ID = -1, type = "REMOVE", name = L("TXT_KEY_IGR_REMOVE_UNITS"), subtitle = L("TXT_KEY_IGR_REMOVE_UNITS_HELP"), visible = true, enabled = true };
	IndexItems(index, "unit", { remover });
	table.insert(special.civilian.items, 1, remover);
end

--===============================================================================================
-- UNITS ON THE SELECTED TILE
--===============================================================================================
-- A unit object must not be kept, because the unit may die at any time. Owner and ID are looked up
-- again for every click.
local function FindUnit(reference)
	local player = reference and Players[reference.owner];
	return player and player:GetUnitByID(reference.ID) or nil;
end

-------------------------------------------------------------------------------------------------
local function ReadUnits()
	local units = {};
	for i = 0, currentPlot:GetNumUnits() - 1 do
		local unit = currentPlot:GetUnit(i);
		local unitData = data.unitsByID[unit:GetUnitType()];
		if unitData then
			local owner = Players[unit:GetOwner()];
			local item = clone(unitData);
			item.key, item.tip, item.isForeign, item.amount = nil, nil, nil, nil;
			item.reference = { owner = unit:GetOwner(), ID = unit:GetID() };
			item.visible = true;
			item.enabled = true;
			item.selected = tileUnit ~= nil and tileUnit.owner == item.reference.owner and tileUnit.ID == item.reference.ID;
			if unit:HasName() then item.name = unit:GetNameNoDesc() end

			local note = L("TXT_KEY_PLOTROLL_UNIT_DESCRIPTION_CIV", owner:GetCivilizationAdjectiveKey(), unit:GetNameKey());
			if unit:GetBaseCombatStrength() > 0 then
				note = note..", "..unit:GetBaseCombatStrength().."[ICON_STRENGTH]";
			end
			if unit:GetDamage() > 0 then
				local maxHitPoints = unit.GetMaxHitPoints and unit:GetMaxHitPoints() or GameDefines.MAX_HIT_POINTS;
				note = note..", "..L("TXT_KEY_PLOTROLL_UNIT_HP", maxHitPoints - unit:GetDamage());
			end
			item.subtitle = note;
			table.insert(units, item);
		end
	end
	local isChosen = false;
	for _, item in ipairs(units) do isChosen = isChosen or item.selected end
	if not isChosen then
		tileUnit = units[1] and units[1].reference or nil;
		if units[1] then units[1].selected = true end
	end
	return units;
end

-------------------------------------------------------------------------------------------------
-- Without the second value, Vox Populi would take the first player for the one who killed it
local function KillUnit(unit)
	unit:Kill(false, -1);
end

local function CreateUnitAction(name, onClick, confirm)
	return { key = name, label = L("TXT_KEY_IGR_"..name), confirm = confirm, onClick = function()
		local unit = FindUnit(tileUnit);
		if unit then onClick(unit) end
		Events.SerialEventGameDataDirty();
		LuaEvents.IGR_Update();
	end };
end

local function GetUnitActions()
	local actions = {
		CreateUnitAction("HEAL_UNIT_BUTTON", function(unit) unit:SetDamage(0) end),
		CreateUnitAction("PROMOTE_UNIT_BUTTON", function(unit)
			unit:SetExperience(GetXPForLevelScaled(GetLevelFromXPScaled(unit:GetExperience()) + 1));
			unit:SetPromotionReady(true);
		end),
		CreateUnitAction("RESTORE_MOVES_UNIT_BUTTON", function(unit)
			unit:SetMoves(math.max(unit:MovesLeft(), unit:MaxMoves()));
		end),
		CreateUnitAction("RESET_ATTACK_UNIT_BUTTON", function(unit)
			unit:SetMadeAttack(false);
			if unit:MovesLeft() <= 0 then unit:SetMoves(GameDefines.MOVE_DENOMINATOR) end
		end),
	};
	-- The Community Patch limits units to their normal moves
	if not IGR_HasCommunityPatch then
		table.insert(actions, CreateUnitAction("ADD_MOVE_UNIT_BUTTON", function(unit) unit:SetMoves(unit:MovesLeft() + GameDefines.MOVE_DENOMINATOR) end));
	end
	table.insert(actions, { key = "teleport", label = L("TXT_KEY_IGR_MOVE_UNIT"), toolTip = L("TXT_KEY_IGR_MOVE_UNIT_TIP"), selected = moving ~= nil, onClick = function()
		if moving then moving = nil else moving = tileUnit end
		panel:Refresh();
	end });
	table.insert(actions, CreateUnitAction("DISBAND_UNIT_BUTTON", function(unit) KillUnit(unit) end, true));
	return actions;
end

-------------------------------------------------------------------------------------------------
-- Always there and at the top, because nobody would guess that the units on the map can be changed
local function AddTileUnits(sections)
	local units = currentPlot and ReadUnits() or {};
	if #units == 0 then
		tileUnit = nil;
		table.insert(sections, { key = "tileunits", title = L("TXT_KEY_IGR_UNITS_HERE"), items = {},
			emptyText = L(currentPlot and "TXT_KEY_IGR_NO_UNITS_HERE" or "TXT_KEY_IGR_UNITS_CHOOSE_TILE") });
		return;
	end
	table.insert(sections, { key = "tileunits", named = true, title = L("TXT_KEY_IGR_UNITS_HERE"), items = units, isShortcut = true, onClick = function(item)
		tileUnit = item.reference;
		moving = nil;
		panel:Refresh();
	end });
	table.insert(sections, { key = "unitactions", actions = GetUnitActions(), columns = (panel.layout.columns >= 10) and 4 or 3 });
end


--===============================================================================================
-- CREATION
--===============================================================================================
-- Lua cannot set the religion of a unit, so these are bought in a city of that religion
-- and moved to the tile. The faith is given beforehand.
local function PurchaseReligiousUnit(player, unit, plot, firstCity)
	-- Units that enter a tile with foreigners can be killed or captured on the way
	for j = 0, plot:GetNumUnits() - 1 do
		if plot:GetUnit(j):GetOwner() ~= player:GetID() then
			LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_FOREIGN_UNITS"));
			return;
		end
	end

	local faith = player:GetFaith();
	local i = -1;
	for city in player:Cities() do
		i = i + 1;
		if i >= firstCity and city:GetReligiousMajority() == unit.religion then
			player:SetFaith(faith + city:GetUnitFaithPurchaseCost(unit.ID, true));

			-- The city must be empty. Backwards, because some units do not move and would be found forever.
			local cityPlot = city:Plot();
			local movedUnits = {};
			for j = cityPlot:GetNumUnits() - 1, 0, -1 do
				local movedUnit = cityPlot:GetUnit(j);
				table.insert(movedUnits, movedUnit:GetID());
				movedUnit:SetXY(plot:GetX(), plot:GetY());
			end

			local success = city:IsCanPurchase(false, false, unit.ID, -1, -1, YieldTypes.YIELD_FAITH)
						and city:IsCanPurchase(true, true, unit.ID, -1, -1, YieldTypes.YIELD_FAITH);
			if success then
				local nextCity = i + 1;
				Game.CityPurchaseUnit(city, unit.ID, YieldTypes.YIELD_FAITH);

				-- The game may still refuse, which only shows a few frames later in the faith
				LuaEvents.IGR_Schedule(5, nil, function()
					if player:GetFaith() ~= faith then
						player:SetFaith(faith);
						PurchaseReligiousUnit(player, unit, plot, nextCity);
						return;
					end
					for j = 0, cityPlot:GetNumUnits() - 1 do
						local newUnit = cityPlot:GetUnit(j);
						if newUnit and newUnit:GetUnitType() == unit.ID and newUnit:GetReligion() == unit.religion then
							newUnit:SetXY(plot:GetX(), plot:GetY());
							break;
						end
					end
				end);
			end

			for _, unitID in ipairs(movedUnits) do
				local movedUnit = player:GetUnitByID(unitID);
				if movedUnit then movedUnit:SetXY(cityPlot:GetX(), cityPlot:GetY()) end
			end
			if success then return end
		end
	end

	player:SetFaith(faith);
	LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_RELIGIOUS_UNITS_ERROR"));
end

-------------------------------------------------------------------------------------------------
local function CreateUnit(plot)
	local player = IGE.currentPlayer;
	if currentUnit.religion then
		if player:IsHuman() then
			PurchaseReligiousUnit(player, currentUnit, plot, 0);
			LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_PLACED", currentUnit.name));
		end
		return;
	end

	local unit = player:InitUnit(currentUnit.ID, plot:GetX(), plot:GetY());
	if unit and currentLevel > 1 then
		unit:SetExperience(GetXPForLevelScaled(currentLevel > 2 and currentLevel + 1 or currentLevel));
		unit:SetPromotionReady(true);
	end
	if unit then LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_PLACED", currentUnit.name)) end
end

-------------------------------------------------------------------------------------------------
local function RemoveTopUnit(plot)
	local count = plot:GetNumUnits();
	if count == 0 then
		LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_NO_UNIT"));
		return;
	end
	local unit = plot:GetUnit(count - 1);
	local name = L(unit:GetNameKey());
	KillUnit(unit);
	LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_REMOVED", name));
end

local function MoveUnit(plot)
	local unit = FindUnit(moving);
	moving = nil;
	if not unit then return end
	if plot:GetX() ~= unit:GetX() or plot:GetY() ~= unit:GetY() then
		unit:SetXY(plot:GetX(), plot:GetY());
	end
	LuaEvents.IGR_SelectPlot(plot);
	LuaEvents.IGR_Result(L("TXT_KEY_IGR_RESULT_MOVED"));
end

LuaEvents.IGR_Plop.Add(function(button, plot)
	if not panel.visible or not plot then return end
	if moving then
		MoveUnit(plot);
	elseif currentUnit == remover then
		RemoveTopUnit(plot);
	elseif currentUnit then
		CreateUnit(plot);
	end
	Events.SerialEventGameDataDirty();
	LuaEvents.IGR_Update();
end);

LuaEvents.IGR_CanPlace.Add(function(plot, answer)
	if panel.visible and not moving and currentUnit == remover then answer.ok = plot:GetNumUnits() > 0 end
end);

LuaEvents.IGR_SelectedPlot.Add(function(plot)
	currentPlot = plot;
	tileUnit = nil;
	moving = nil;
end);

LuaEvents.IGR_Closing.Add(function() moving = nil end);

ContextPtr:SetInputHandler(function(uiMsg, wParam)
	if panel.visible and moving and uiMsg == KeyEvents.KeyDown and wParam == Keys.VK_ESCAPE then
		moving = nil;
		panel:Refresh();
		return true;
	end
	return false;
end);

local UpdateLevel = HookNumericBox("Level", function() return currentLevel end, function(amount) currentLevel = amount end, 1, nil, 1);

--===============================================================================================
-- UPDATE
--===============================================================================================
local function OnItemClick(unit)
	currentUnit = unit;
	moving = nil;
	panel:Refresh();
end

-- Ctrl + click on the map: take the unit that stands on top
LuaEvents.IGR_PickUp.Add(function(plot)
	if not panel.visible or not plot then return end
	local count = plot:GetNumUnits();
	local unit = count > 0 and data.unitsByID[plot:GetUnit(count - 1):GetUnitType()];
	if unit then OnItemClick(unit) end
end);

LuaEvents.IGR_EmptyHand.Add(function()
	if not panel.visible then return end
	if moving then moving = nil else currentUnit = nil end
	panel:Refresh();
end);

local function GetHint()
	local unit = FindUnit(moving);
	if unit then
		local item = data.unitsByID[unit:GetUnitType()];
		return { name = item.name, texture = item.texture, textureOffset = item.textureOffset }, L("TXT_KEY_IGR_HINT_MOVE_UNIT");
	end
	if not currentUnit then return nil, L("TXT_KEY_IGR_HINT_PICK_UNIT") end
	return currentUnit, L(currentUnit == remover and "TXT_KEY_IGR_HINT_REMOVE_UNITS" or "TXT_KEY_IGR_HINT_UNITS");
end

-------------------------------------------------------------------------------------------------
panel = CreatePanel({
	ids = { "UNITS" },
	map = true,
	onSelected = function() moving = nil end,
	memory = "units",
	tool = "UNITS",
	search = function()
		local lists = {};
		for i, group in ipairs(groups) do lists[i] = group.items end
		return lists;
	end,
	init = function()
		SetUnitsData(data);
		SetReligionsData(data);
		data.religions = data.religions or {};
		BuildGroups();
	end,
	update = function()
		LuaEvents.IGR_SetMouseMode((currentUnit or moving) and IGR_MODE_PLOP or IGR_MODE_EDIT);
		UpdateLevel(currentLevel);
		LuaEvents.IGR_ShowHand(GetHint());

		local religions = {};
		if IGR_HasGodsAndKings and IGE.currentPlayer:IsHuman() then
			for city in IGE.currentPlayer:Cities() do
				religions[city:GetReligiousMajority()] = true;
			end
		end

		local sections = {};
		AddTileUnits(sections);
		table.insert(sections, panel.browser:GetQuickRow(index, OnItemClick));
		for _, group in ipairs(groups) do
			for _, unit in ipairs(group.items) do
				unit.selected = (unit == currentUnit);
				if unit.religion then unit.visible = religions[unit.religion] or false end
			end
			MarkForeign(group.items, IGE.currentPlayer);
			local isAvailable = group.key ~= "religious";
			for _, unit in ipairs(group.items) do isAvailable = isAvailable or unit.visible end
			if isAvailable then
				table.insert(sections, { key = group.key, title = L(group.title), items = group.items, onClick = OnItemClick });
			elseif #group.items > 0 then
				table.insert(sections, { key = group.key, title = L(group.title), text = L("TXT_KEY_IGR_RELIGIOUS_UNITS_WHEN") });
			end
		end
		table.insert(sections, GetForeignSection());
		return sections;
	end,
});
