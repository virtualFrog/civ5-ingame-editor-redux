-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_TechsPanel");
IGE = nil;

local data = {};
local panel = nil;

local function IsKnown(tech)
	return IGE.currentTeam:IsHasTech(tech.ID);
end
local function SetKnown(tech, value)
	IGE.currentTeam:SetHasTech(tech.ID, value, IGE.currentPlayerID, true, true);
end

--===============================================================================================
-- INPUTS
--===============================================================================================
local function AddWithPrerequisites(tech)
	if IsKnown(tech) then return end
	-- Set first, so that a loop in the data of a mod cannot trap us
	SetKnown(tech, true);
	for _, prereq in ipairs(tech.prereqs) do
		AddWithPrerequisites(prereq);
	end
end

local function RemoveWithDependents(tech)
	if not IsKnown(tech) then return end
	SetKnown(tech, false);
	for _, other in ipairs(data.techs) do
		for _, prereq in ipairs(other.prereqs) do
			if prereq == tech then RemoveWithDependents(other) end
		end
	end
end

-------------------------------------------------------------------------------------------------
local function OnItemClick(tech)
	if not UIManager:GetShift() then
		SetKnown(tech, not IsKnown(tech));
	elseif IsKnown(tech) then
		RemoveWithDependents(tech);
	else
		AddWithPrerequisites(tech);
	end
	Events.SerialEventGameDataDirty();
	panel:Refresh();
end

local function LearnEra(era)
	for _, tech in ipairs(era.techs) do
		if tech.visible and not IsKnown(tech) then SetKnown(tech, true) end
	end
	Events.SerialEventGameDataDirty();
	panel:Refresh();
end

--===============================================================================================
-- UPDATE
--===============================================================================================
panel = CreatePanel({
	ids = { "TECHS" },
	tool = "TECHS",
	search = function() return { data.techs } end,
	filters = {
		{ key = "all",		label = "TXT_KEY_IGR_ALL_BUTTON" },
		{ key = "known",	label = "TXT_KEY_IGR_KNOWN" },
		{ key = "missing",	label = "TXT_KEY_IGR_MISSING" },
	},
	init = function()
		SetTechnologiesData(data);
		SetBuildingsData(data);
		SetUnitsData(data);
		for _, tech in ipairs(data.techs) do
			tech.techData = true;
			tech.tip = L("TXT_KEY_IGR_TECH_TIP");
		end
	end,
	update = function()
		LuaEvents.IGR_SetMouseMode(IGR_MODE_NONE);
		local sections = {};
		for _, era in ipairs(data.eras) do
			local count, known = 0, 0;
			for _, tech in ipairs(era.techs) do
				tech.owned = IsKnown(tech);
				-- Mods switch technologies off with this flag. Known ones stay visible so they can be removed.
				local exists = not tech.disable or tech.owned;
				if exists then
					count = count + 1;
					if tech.owned then known = known + 1 end
				end
				tech.visible = exists and (panel.filter == "all" or (panel.filter == "known") == tech.owned);
				tech.enabled = true;
				for _, prereq in ipairs(tech.prereqs) do
					if not IsKnown(prereq) then tech.enabled = false end
				end
				tech.stateNote = not tech.enabled and not tech.owned and L("TXT_KEY_IGR_TECH_NOT_YET") or nil;
			end
			if count > 0 then
				table.insert(sections, {
					key = "era"..era.ID, title = era.name, items = era.techs, onClick = OnItemClick, count = known.." / "..count,
					button = { label = L("TXT_KEY_IGR_LEARN_ALL"), toolTip = L("TXT_KEY_IGR_TECHS_ERA_HEADER_HELP"), disabled = (known == count), onClick = function() LearnEra(era) end },
				});
			end
		end
		return sections;
	end,
});
