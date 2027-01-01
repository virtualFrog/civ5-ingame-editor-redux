-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_PoliciesPanel");
IGE = nil;

local data = {};
local panel = nil;

--===============================================================================================
-- INPUTS
--===============================================================================================
-- The bonus for a finished branch is a policy of its own, which the game only grants by itself
-- when a policy is bought.
local function UpdateFinisher(branch)
	if not branch.finisher then return end
	local isFinished = IGE.currentPlayer:IsPolicyBranchUnlocked(branch.ID);
	for _, policy in ipairs(branch.policies) do
		if not policy.isOpener and not policy.isFinisher then
			isFinished = isFinished and IGE.currentPlayer:HasPolicy(policy.ID);
		end
	end
	if IGE.currentPlayer:HasPolicy(branch.finisher.ID) ~= isFinished then
		IGE.currentPlayer:SetHasPolicy(branch.finisher.ID, isFinished);
	end
end

-------------------------------------------------------------------------------------------------
local function OnItemClick(policy)
	local player = IGE.currentPlayer;
	local value = not player:HasPolicy(policy.ID);
	local branch = policy.branch;
	-- A policy in a closed branch would have no effect that a player can see
	if value and not player:IsPolicyBranchUnlocked(branch.ID) then
		player:SetPolicyBranchUnlocked(branch.ID, true);
		if branch.opener then player:SetHasPolicy(branch.opener.ID, true) end
	end
	player:SetHasPolicy(policy.ID, value);
	UpdateFinisher(policy.branch);
	Events.SerialEventGameDataDirty();
	panel:Refresh();
end

-------------------------------------------------------------------------------------------------
local function ToggleBranch(branch)
	local value = not IGE.currentPlayer:IsPolicyBranchUnlocked(branch.ID);
	IGE.currentPlayer:SetPolicyBranchUnlocked(branch.ID, value);
	if branch.opener then
		IGE.currentPlayer:SetHasPolicy(branch.opener.ID, value);
	end
	UpdateFinisher(branch);
	Events.SerialEventGameDataDirty();
	panel:Refresh();
end

--===============================================================================================
-- UPDATE
--===============================================================================================
panel = CreatePanel({
	ids = { "POLICIES" },
	tool = "POLICIES",
	search = function()
		local lists = {};
		for i, branch in ipairs(data.policyBranches) do lists[i] = branch.policies end
		return lists;
	end,
	filters = {
		{ key = "all",		label = "TXT_KEY_IGR_ALL_BUTTON" },
		{ key = "known",	label = "TXT_KEY_IGR_ADOPTED" },
		{ key = "missing",	label = "TXT_KEY_IGR_MISSING" },
	},
	init = function()
		SetPoliciesData(data);
		for _, policy in pairs(data.policyByTypes) do
			policy.normalTexture, policy.normalTextureOffset = policy.texture, policy.textureOffset;
		end
		-- All policies of an ideology have the same picture, so only their names tell them apart
		for _, branch in ipairs(data.policyBranches) do
			local seen = {};
			for _, policy in ipairs(branch.policies) do
				if not policy.isOpener and not policy.isFinisher then
					local offset = policy.textureOffset or nullOffset;
					local picture = tostring(policy.texture)..offset.x..","..offset.y;
					branch.named = branch.named or seen[picture] or false;
					seen[picture] = true;
				end
			end
		end
	end,
	update = function()
		LuaEvents.IGR_SetMouseMode(IGR_MODE_NONE);
		local player = IGE.currentPlayer;
		if player:IsMinorCiv() or player:IsBarbarian() then
			return { { key = "none", text = L("TXT_KEY_IGR_NO_POLICIES") } };
		end
		local sections = {};
		for _, branch in ipairs(data.policyBranches) do
			local isUnlocked = player:IsPolicyBranchUnlocked(branch.ID);
			local count, adopted = 0, 0;
			for _, policy in ipairs(branch.policies) do
				if not policy.isOpener and not policy.isFinisher then
					policy.owned = player:HasPolicy(policy.ID);
					policy.enabled = isUnlocked;
					for _, prereq in ipairs(policy.prereqs) do
						policy.enabled = policy.enabled and player:HasPolicy(prereq.ID);
					end
					policy.tip = L("TXT_KEY_IGR_POLICY_TIP");
					policy.stateNote = not policy.enabled and not policy.owned and L(isUnlocked and "TXT_KEY_IGR_NOT_NORMAL" or "TXT_KEY_IGR_POLICY_CLOSED") or nil;
					-- Adopted policies have their own picture
					local useAchieved = policy.owned and policy.achievedTexture ~= nil;
					policy.texture = useAchieved and policy.achievedTexture or policy.normalTexture;
					policy.textureOffset = useAchieved and policy.achievedTextureOffset or policy.normalTextureOffset;
					policy.visible = panel.filter == "all" or (panel.filter == "known") == policy.owned;
					count = count + 1;
					if policy.owned then adopted = adopted + 1 end
				end
			end
			table.insert(sections, {
				key = branch.type, title = branch.name, items = branch.policies, named = branch.named, onClick = OnItemClick, count = adopted.." / "..count,
				button = { label = L(isUnlocked and "TXT_KEY_IGR_REMOVE_BRANCH" or "TXT_KEY_IGR_ADOPT_BRANCH"), toolTip = branch.help, onClick = function() ToggleBranch(branch) end },
			});
		end
		return sections;
	end,
});
