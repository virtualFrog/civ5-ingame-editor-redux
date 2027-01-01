-- Released under GPL v3
-- Tooltips, numeric boxes and the sidebar's measurements.
--------------------------------------------------------------
defaultErrorTextureSheet48 = "Art\\IgrNone48.dds";
defaultErrorTextureSheet64 = "Art\\IgrNone64.dds";
nullOffset = Vector2(0, 0);
local tipControlTable = {};

--===============================================================================================
-- LAYOUT
-- One place for all sizes. Every context calls this instead of guessing what the others use.
--===============================================================================================
CELL = 56;				-- an icon with its margin
GUTTER = 112;			-- names of the rows, left of the icons
SCROLLBAR_WIDTH = 24;

function GetLayout()
	local screenX, screenY = UIManager:GetScreenSizeVal();

	local columns = 10;
	if screenX < 1600 then columns = 7;
	elseif screenX < 2400 then columns = 8;
	end

	local layout = {};
	layout.columns = columns;
	layout.bodyWidth = columns * CELL;
	layout.fieldWidth = GUTTER + layout.bodyWidth;
	layout.contentWidth = layout.fieldWidth + SCROLLBAR_WIDTH;
	layout.railWidth = 76;
	layout.margin = 14;
	layout.top = 28;					-- below the game's top bar
	layout.width = layout.margin + layout.railWidth + 8 + layout.contentWidth + layout.margin;
	layout.height = screenY - layout.top;
	layout.contentX = layout.margin + layout.railWidth + 8;
	layout.handHeight = 60;				-- what is in the hand. Only tabs that use the map have it.
	layout.panelY = 120 + layout.handHeight;	-- player and tile summary come first
	layout.toolRow = 38;				-- filters or brush at the left, search at the right
	layout.searchWidth = 190;
	layout.panelHeight = layout.height - layout.panelY - layout.margin;
	return layout;
end

--===============================================================================================
-- TOOLTIP
--===============================================================================================
-- Building the help of every unit and building at once made the editor slow to open,
-- so it is made when the tooltip is first shown.
local function MakeHelp(item)
	if item.help and item.help ~= "" then return end
	if item.buildingID then
		item.help = GetHelpTextForBuilding(item.buildingID, true, false, false).."[NEWLINE]";
		AppendIDAndTypeToHelp(item);
		AppendClassToHelp(item);
	elseif item.unitRow and item.unitActivePlayer then
		item.help = GetIGEHelpTextForUnit(item.unitRow, item.unitActivePlayer).."[NEWLINE]";
		AppendIDAndTypeToHelp(item);
		AppendClassToHelp(item);
		AppendDomainToHelp(item);
	elseif item.techData then
		item.help = GetIGEHelpTextForTech(item);
		AppendIDAndTypeToHelp(item);
	end
end

function ToolTipHandler(item)
	if item then
		MakeHelp(item);

		-- Icon
		tipControlTable.Image:SetTexture( item.texture or defaultErrorTextureSheet64 );
		tipControlTable.Image:SetTextureOffset( item.textureOffset or nullOffset );

		-- Name and subtitle
		local label = "[COLOR_POSITIVE_TEXT]"..item.name.."[ENDCOLOR]";
		local subtitle = item.subtitle;
		if subtitle and subtitle ~= "" then
			label = label.."[NEWLINE]"..subtitle;
		end
		local isLong = string.find(label, "[NEWLINE]", 1, true) ~= nil;
		tipControlTable.SmallLabel:SetHide(isLong);
		tipControlTable.LargeLabel:SetHide(not isLong);
		if isLong then
			tipControlTable.LargeLabel:SetText(label.."[NEWLINE]");
		else
			tipControlTable.SmallLabel:SetText(label);
		end

		-- Help
		local hasHelp = (item.help ~= nil) and (item.help ~= "");
		tipControlTable.Help:SetHide(not hasHelp);
		if hasHelp then
			tipControlTable.Help:SetText(item.help);
		end

		-- Note
		local note = item.note or "";
		if item.stateNote then
			note = (note ~= "") and note.."[NEWLINE]"..item.stateNote or item.stateNote;
		end
		if item.tip and item.tip ~= "" then
			note = (note ~= "") and note.."[NEWLINE]"..item.tip or item.tip;
		end
		tipControlTable.Note:SetHide(note == "");
		if note ~= "" then
			tipControlTable.Note:SetText(hasHelp and "[NEWLINE]"..note or note);
		end

		-- Resize
		tipControlTable.Frame:DoAutoSize();
		tipControlTable.Frame:DoAutoSize();
		tipControlTable.Frame:SetHide(false);
	else
		tipControlTable.Frame:SetHide(true);
	end
end
TTManager:GetTypeControlTable("IGR_ToolTip", tipControlTable);

--===============================================================================================
-- NUMERIC BOXES
--===============================================================================================
function HookNumericBox(prefix, getter, setter, min, max, step, controlsHolder)
	if not controlsHolder then controlsHolder = Controls end
	local downButton = controlsHolder[prefix.."Down"];
	local upButton = controlsHolder[prefix.."Up"];
	local editBox = controlsHolder[prefix.."EditBox"];

	local update = function(count, userInteraction)
		-- An empty box is not a number
		if not count then return end

		count = math.floor(count + 0.5);
		if min and count < min then count = min end
		if max and count > max then count = max end
		downButton:SetDisabled(min ~= nil and count <= min);
		upButton:SetDisabled(max ~= nil and count >= max);

		setter(count, userInteraction);
		local str = tostring(count);
		if editBox:GetText() ~= str then
			editBox:SetText(str);
		end
	end

	downButton:RegisterCallback(Mouse.eLClick, function() update(getter() - step, true) end);
	upButton:RegisterCallback(Mouse.eLClick, function() update(getter() + step, true) end);
	editBox:RegisterCallback(function(text) update(tonumber(text), true) end);
	return update;
end
