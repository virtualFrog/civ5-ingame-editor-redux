-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_PlayerSelection");
IGE = nil;
local data = {};

local function SelectPlayer(player)
	LuaEvents.IGR_SelectPlayer(player.ID);
end

CreatePanel({
	ids = { "PLAYER_SELECTION" },
	init = function() SetPlayersData(data, {}) end,
	update = function()
		LuaEvents.IGR_SetMouseMode(IGR_MODE_NONE);
		for _, v in ipairs(data.allPlayers) do
			v.visible = Players[v.ID]:IsAlive();
			v.selected = (v.ID == IGE.currentPlayerID);
			v.priority = (v.ID == IGE.initialPlayerID) and 10 or (v.isBarbarians and 1 or 2);
			if v.isBarbarians then v.name = L("TXT_KEY_IGR_BARBARIANS") end
			v.label = (v.ID == IGE.initialPlayerID) and L("TXT_KEY_YOU") or nil;
		end
		table.sort(data.majorPlayers, DefaultSort);
		table.sort(data.minorPlayers, DefaultSort);
		return {
			{ key = "major", named = true, title = L("TXT_KEY_IGR_CIVILIZATIONS"), items = data.majorPlayers, onClick = SelectPlayer },
			{ key = "minor", named = true, title = L("TXT_KEY_IGR_CITY_STATES"), items = data.minorPlayers, onClick = SelectPlayer },
		};
	end,
});
