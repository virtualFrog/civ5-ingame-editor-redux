-- Released under GPL v3
--------------------------------------------------------------
include("IGR_API_All");
include("IGR_Browser");
print("IGR_OptionsPanel");
IGE = nil;

local OPTIONS = {
	{ key = "safeMode",				text = "TXT_KEY_IGR_SAFE_MODE" },
	{ key = "autoSave",				text = "TXT_KEY_IGR_AUTO_SAVE" },
	{ key = "cleanUpFiles",			text = "TXT_KEY_IGR_CLEAN_UP_FILES" },
	{ key = "showNames",			text = "TXT_KEY_IGR_SHOW_NAMES" },
	{ key = "showUniques",			text = "TXT_KEY_IGR_SHOW_UNIQUES" },
	{ key = "showYields",			text = "TXT_KEY_IGR_SHOW_YIELDS" },
	{ key = "showResources",		text = "TXT_KEY_IGR_SHOW_RESOURCES" },
	{ key = "showUnknownResources",	text = "TXT_KEY_IGR_SHOW_UNKNOWN_RESOURCES" },
	{ key = "disableStrategicView",	text = "TXT_KEY_IGR_DISABLE_STRATEGIC_VIEW" },
};

CreatePanel({
	ids = { "OPTIONS" },
	update = function(panel)
		LuaEvents.IGR_SetMouseMode(IGR_MODE_NONE);
		local actions = {};
		for _, option in ipairs(OPTIONS) do
			table.insert(actions, {
				key = option.key,
				label = L(option.text)..": "..L(IGE[option.key] and "TXT_KEY_IGR_ON" or "TXT_KEY_IGR_OFF"),
				toolTip = L(option.text.."_HELP"),
				selected = IGE[option.key],
				onClick = function()
					LuaEvents.IGR_UpdateOptions({ [option.key] = not IGE[option.key] });
					panel:Refresh();
				end,
			});
		end
		return {
			{ key = "options", actions = actions, columns = 1 },
			{ key = "credits", title = L("TXT_KEY_IGR_ABOUT"), text = L("TXT_KEY_IGR_CREDITS") },
		};
	end,
});
