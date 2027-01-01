-- Released under GPL v3
-- What all tabs share: a panel that shows rows of icons, buttons and fixed controls,
-- with search, filters and nine quick slots.
--
-- Every group is one row: its name at the left, its content at the right. That is what makes
-- a whole tab fit on the screen, so think twice before adding anything that takes a line.
--
-- Two marks mean the same in all tabs:
--   item.selected	gold frame	this is in the hand, or chosen
--   item.owned		check mark	this is already there
-- And three levels of brightness:
--   bright						normal
--   dim (enabled = false)		the rules of the game are against it, but a click does it anyway
--   dark (blocked = true)		a click does nothing here. item.stateNote says why in the tooltip.
--
-- A tab only supplies a list of sections:
--   { key, title, items = {...}, onClick }			icons. named = true shows the names beside them.
--   { key, title, actions = {...}, columns }		text buttons
--   { key, title, control = Controls.X, height }	a control from the tab's own XML
--   { key, text }									a line of text
-- items may have emptyText, for a row that would be missing without an explanation.
-- actions with searchable = true are found by a search, by the name or label of each action.
-- Without a title, a section continues the one above it.
-- Optional: button = { label, toolTip, onClick } below the title, sideAction = an action beside the icons.
--------------------------------------------------------------
local ACTION_HEIGHT = 30;
local SECTION_GAP = 4;
local QUICK_SLOTS = 9;

--===============================================================================================
-- QUICK SLOTS
-- The keys 1 to 9. A slot holds a pinned item or one that was used lately. An item never changes
-- its slot by itself, so that the numbers can be learned.
-- Kept in the user data of the mod, so they are the same in every game.
--===============================================================================================
local function CreateMemory(name, maxSlots)
	local db = Modding.OpenUserData("Ingame Editor Redux", 1);
	local memory = { slots = {} };
	local clock = 0;

	local function Save()
		local list = {};
		for i, slot in ipairs(memory.slots) do list[i] = (slot.pinned and "*" or "")..slot.key end
		db.SetValue("slots_"..name, table.concat(list, ";"));
	end
	local function Find(key)
		for _, slot in ipairs(memory.slots) do
			if slot.key == key then return slot end
		end
	end
	-- A free slot, or the one that has not been used for the longest time
	local function Put(key, pinned)
		clock = clock + 1;
		if #memory.slots < maxSlots then
			table.insert(memory.slots, { key = key, pinned = pinned, time = clock });
			return true;
		end
		local oldest = nil;
		for _, slot in ipairs(memory.slots) do
			if not slot.pinned and (not oldest or slot.time < oldest.time) then oldest = slot end
		end
		if not oldest then return false end
		oldest.key, oldest.pinned, oldest.time = key, pinned, clock;
		return true;
	end

	local stored = db.GetValue("slots_"..name);
	if stored then
		for mark, key in string.gmatch(tostring(stored), "(%*?)([^;*]+)") do
			if #memory.slots < maxSlots then Put(key, mark == "*") end
		end
	else
		-- Favourites of version 1
		for key in string.gmatch(tostring(db.GetValue("favorites_"..name) or ""), "[^;]+") do
			if #memory.slots < maxSlots then Put(key, true) end
		end
	end

	function memory:TogglePin(key)
		local slot = Find(key);
		if slot then
			slot.pinned = not slot.pinned;
		elseif not Put(key, true) then
			LuaEvents.IGR_FloatingMessage(L("TXT_KEY_IGR_SLOTS_FULL"));
			return;
		end
		Save();
	end

	function memory:Use(key)
		local slot = Find(key);
		if slot then
			clock = clock + 1;
			slot.time = clock;
		elseif Put(key, false) then
			Save();
		end
	end
	return memory;
end

--===============================================================================================
-- BROWSER
--===============================================================================================
local function CreateBrowser(layout, memoryName)
	local browser = { folded = {}, blocks = {}, fitted = {}, search = "", armed = nil };
	local sections = InstanceManager:new("SectionInstance", "Root", Controls.Field);
	local tiles = InstanceManager:new("TileInstance", "Button", Controls.Field);
	local actions = InstanceManager:new("ActionInstance", "Button", Controls.Field);
	local texts = InstanceManager:new("TextInstance", "Text", Controls.Field);
	local width = layout.fieldWidth;
	local bodyWidth = layout.bodyWidth;
	browser.memory = memoryName and CreateMemory(memoryName, math.min(QUICK_SLOTS, layout.columns)) or nil;

	---------------------------------------------------------------------------------------------
	function browser:Matches(item)
		if self.search == "" then return true end
		if not item.searchText then
			local text = item.name;
			if item.civilizationName then text = text.." "..item.civilizationName end
			item.searchText = Locale.ToLower(text);
		end
		return string.find(item.searchText, self.search, 1, true) ~= nil;
	end

	---------------------------------------------------------------------------------------------
	-- rowHeight: the name stands beside the middle of the first row
	local function DrawTitle(section, y, count, rowHeight)
		local instance = sections:GetInstance();
		local isFolded = (browser.folded[section.key] and browser.search == "") or false;
		instance.Root:SetOffsetVal(0, y);
		instance.Line:SetSizeX(width);
		instance.Line:SetHide(y == 0);
		instance.Title:SetText(section.title);
		local _, height = instance.Title:GetSizeVal();

		-- How many there are is plain to see, unless the row is folded
		local countText = section.count or (isFolded and "+ "..tostring(count or "")) or "";
		local isCentered = not section.button and not isFolded;
		local top = isCentered and math.max(math.floor((rowHeight - height - (countText ~= "" and 16 or 0)) / 2), 0) + 3 or 4;
		instance.Title:SetOffsetVal(2, top);
		height = height + top;
		instance.Count:SetText(countText);
		instance.Count:SetOffsetVal(2, height - 1);
		if countText ~= "" then height = height + 16 end
		height = height + 3;
		instance.FoldButton:SetSizeVal(GUTTER - 6, height);
		instance.FoldHover:SetSizeVal(GUTTER - 6, height);
		instance.FoldButton:RegisterCallback(Mouse.eLClick, function()
			browser.folded[section.key] = not browser.folded[section.key];
			browser:Redraw();
		end);

		local button = section.button;
		instance.ExtraButton:SetHide(button == nil);
		if button then
			instance.ExtraButton:SetOffsetVal(0, height + 2);
			height = height + 28;
			local key = section.key..".button";
			local isArmed = button.confirm and browser.armed == key;
			TruncateString(instance.ExtraLabel, GUTTER - 18, isArmed and "[COLOR_NEGATIVE_TEXT]"..L("TXT_KEY_IGR_SURE").."[ENDCOLOR]" or button.label);
			instance.ExtraButton:SetToolTipString(button.toolTip or button.label);
			instance.ExtraButton:SetDisabled(button.disabled or false);
			instance.ExtraLabel:SetAlpha(button.disabled and 0.5 or 1);
			instance.ExtraButton:RegisterCallback(Mouse.eLClick, function()
				if button.confirm and browser.armed ~= key then
					browser.armed = key;
					browser:Redraw();
				else
					browser.armed = nil;
					button.onClick();
				end
			end);
		end
		return height, isFolded;
	end

	---------------------------------------------------------------------------------------------
	local function FitName(label, name, maxWidth)
		local key = maxWidth..name;
		if not browser.fitted[key] then
			local text = name;
			local length = Locale.Length(name);
			label:SetText(text);
			local labelWidth, labelHeight = label:GetSizeVal();
			while (labelHeight > 52 or labelWidth > maxWidth) and length > 6 do
				length = length - 2;
				text = Locale.Substring(name, 1, length).."...";
				label:SetText(text);
				labelWidth, labelHeight = label:GetSizeVal();
			end
			browser.fitted[key] = text;
		end
		label:SetText(browser.fitted[key]);
	end

	---------------------------------------------------------------------------------------------
	local function OnTileClick(item, section)
		browser.armed = nil;
		if browser.memory and item.key then browser.memory:Use(item.key) end
		section.onClick(item);
	end

	---------------------------------------------------------------------------------------------
	local function DrawTile(item, section, x, y, tileWidth, isNamed)
		local instance = tiles:GetInstance();
		instance.Button:SetOffsetVal(x, y);
		instance.Button:SetSizeX(tileWidth);
		instance.Hover:SetSizeX(tileWidth);
		instance.SelectionFrame:SetSizeX(tileWidth);

		-- The pictures have an empty border of six pixels
		local offset = item.textureOffset or nullOffset;
		instance.Icon:SetTexture(item.texture or defaultErrorTextureSheet64);
		instance.Icon:SetTextureOffset(Vector2(offset.x + 6, offset.y + 6));

		instance.NameLabel:SetHide(not isNamed);
		if isNamed then
			instance.NameLabel:SetWrapWidth(tileWidth - CELL - 4);
			FitName(instance.NameLabel, item.label or item.name, tileWidth - CELL - 4);
		end

		local alpha = (item.owned or item.selected) and 1 or (item.blocked and 0.4) or (item.enabled and 1) or 0.7;
		instance.Icon:SetAlpha(alpha);
		instance.NameLabel:SetAlpha(alpha);
		instance.SelectionFrame:SetHide(not item.selected);
		instance.Owned:SetHide(not item.owned);
		instance.Amount:SetText(item.amount or "");
		local slot = section.slots and section.slots[item];
		instance.Slot:SetText(slot and (slot.pinned and "[COLOR_YELLOW]"..slot.number.."[ENDCOLOR]" or tostring(slot.number)) or "");

		instance.Button:SetToolTipType("IGR_ToolTip");
		instance.Button:SetToolTipCallback(function() ToolTipHandler(item) end);
		instance.Button:RegisterCallback(Mouse.eLClick, function() OnTileClick(item, section) end);
		instance.Button:RegisterCallback(Mouse.eRClick, function()
			if section.onRemove and UIManager:GetShift() then
				section.onRemove(item);
			elseif browser.memory and item.key then
				browser.memory:TogglePin(item.key);
				browser.onChanged();
			end
		end);
	end

	---------------------------------------------------------------------------------------------
	local function DrawAction(action, x, y, actionWidth)
		local instance = actions:GetInstance();
		local isArmed = action.confirm and browser.armed == action.key;
		instance.Button:SetOffsetVal(x, y);
		instance.Button:SetSizeX(actionWidth);
		instance.Selected:SetSizeX(actionWidth);
		instance.Selected:SetHide(not action.selected);

		local label = action.label;
		if isArmed then
			label = "[COLOR_NEGATIVE_TEXT]"..L(actionWidth < 200 and "TXT_KEY_IGR_SURE" or "TXT_KEY_IGR_REALLY").."[ENDCOLOR]";
		end
		TruncateString(instance.Label, actionWidth - 14, label);
		instance.Label:SetAlpha(action.disabled and 0.4 or (action.dimmed and 0.6) or 1);
		instance.Button:SetDisabled(action.disabled or false);
		instance.Button:SetToolTipString(action.toolTip or action.label);		-- labels may be cut
		instance.Button:RegisterCallback(Mouse.eLClick, function()
			-- Whatever cannot be undone takes a second click
			if action.confirm and browser.armed ~= action.key then
				browser.armed = action.key;
				browser:Redraw();
			else
				browser.armed = nil;
				action.onClick();
			end
		end);
	end

	---------------------------------------------------------------------------------------------
	function browser:Draw(list)
		self.list = list;
		sections:ResetInstances();
		tiles:ResetInstances();
		actions:ResetInstances();
		texts:ResetInstances();
		for control in pairs(self.blocks) do control:SetHide(true) end

		local y = 0;
		local isSearching = self.search ~= "";
		local anyMatch = false;

		local function DrawText(text, x, top)
			local instance = texts:GetInstance();
			instance.Text:SetWrapWidth(width - x - 10);
			instance.Text:SetText(text);
			instance.Text:SetOffsetVal(x, top);
			local _, textHeight = instance.Text:GetSizeVal();
			return textHeight;
		end

		for _, section in ipairs(list) do
			local visible = {};
			for _, item in ipairs(section.items or {}) do
				-- What only other civilizations can have is left out, but a search finds it
				local isShown = item.visible and (isSearching or item.owned or section.isShortcut or not item.isForeign);
				if isShown and self:Matches(item) then table.insert(visible, item) end
			end

			local actionList = section.actions;
			if actionList and isSearching and section.searchable then
				actionList = {};
				for _, action in ipairs(section.actions) do
					if self:Matches({ name = action.name or action.label }) then table.insert(actionList, action) end
				end
			end

			-- Other buttons and controls have no names to search for, and the slots would repeat what is found
			local isShown = not isSearching;
			local isExplained = section.items and #visible == 0 and section.emptyText and not isSearching;
			if section.items then isShown = isExplained or (#visible > 0 and not (isSearching and section.isShortcut)) end
			if section.searchable and isSearching then isShown = #actionList > 0 end
			if isShown then
				if section.items or section.searchable then anyMatch = true end
				local top = y;
				local titleHeight, isFolded = 0, false;
				local rowHeight = (section.items and CELL) or (section.control and math.min(section.height, 28)) or 26;
				if section.title then titleHeight, isFolded = DrawTitle(section, y, section.items and #visible, rowHeight) end

				local bodyHeight = 0;
				if isFolded then
					-- only the name
				elseif isExplained then
					-- As high as a row of icons, so that nothing moves when the first one appears
					DrawText(section.emptyText, GUTTER + 4, top + 12);
					bodyHeight = 3 + CELL;
				elseif section.items then
					local isNamed = section.named or isSearching or IGE.showNames or false;
					local columns = isNamed and math.max(math.floor(bodyWidth / 138), 1) or layout.columns;
					local tileWidth = math.floor(bodyWidth / columns);
					for i, item in ipairs(visible) do
						DrawTile(item, section, GUTTER + (i - 1) % columns * tileWidth, top + 3 + math.floor((i - 1) / columns) * CELL, tileWidth, isNamed);
					end
					bodyHeight = 3 + math.ceil(#visible / columns) * CELL;

					-- A single button fits beside a short row
					if section.sideAction then
						local x = (#visible + 1) * tileWidth;
						if x + 120 <= bodyWidth and not isSearching then
							DrawAction(section.sideAction, GUTTER + x, top + 18, math.min(bodyWidth - x - 2, 200));
						elseif not isSearching then
							DrawAction(section.sideAction, GUTTER + 2, top + bodyHeight + 1, bodyWidth - 4);
							bodyHeight = bodyHeight + ACTION_HEIGHT;
						end
					end
				elseif section.control then
					self.blocks[section.control] = true;
					section.control:SetHide(false);
					section.control:SetOffsetVal(GUTTER, top + 3);
					bodyHeight = 3 + section.height;
				elseif section.actions then
					local columns = section.columns or 3;
					local actionWidth = math.floor(bodyWidth / columns);
					for i, action in ipairs(actionList) do
						DrawAction(action, GUTTER + (i - 1) % columns * actionWidth + 2, top + 4 + math.floor((i - 1) / columns) * ACTION_HEIGHT, actionWidth - 4);
					end
					bodyHeight = 4 + math.ceil(#actionList / columns) * ACTION_HEIGHT;
				elseif section.text then
					bodyHeight = 6 + DrawText(section.text, (section.title or section.isBody) and GUTTER + 4 or 4, top + 6);
				end
				y = top + math.max(titleHeight, bodyHeight) + SECTION_GAP;
			end
		end

		if isSearching and not anyMatch then
			y = 20 + DrawText(L("TXT_KEY_IGR_NO_MATCH"), 4, 10);
		end

		-- The new height may be smaller, so the position is only restored within its range
		local scroll = Controls.ScrollPanel:GetScrollValue();
		Controls.Field:SetSizeVal(width, math.max(y, 1));
		Controls.ScrollPanel:CalculateInternalSize();
		Controls.ScrollPanel:ReprocessAnchoring();
		Controls.ScrollPanel:SetScrollValue(self.scrollToTop and 0 or scroll);
		-- A bar beside a list that fits looks as if something were missing below
		local fits = y <= self.panelHeight;
		Controls.ScrollBar:SetHide(fits);
		Controls.ScrollUp:SetHide(fits);
		Controls.ScrollDown:SetHide(fits);
		self.scrollToTop = false;
	end

	---------------------------------------------------------------------------------------------
	function browser:Redraw()
		if self.list then self:Draw(self.list) end
	end

	---------------------------------------------------------------------------------------------
	-- The row of the quick slots. index leads from the keys to the items of the tab.
	function browser:GetQuickRow(index, onClick)
		local row = { key = "quick", title = L("TXT_KEY_IGR_QUICK"), items = {}, slots = {}, onClick = onClick, isShortcut = true, emptyText = L("TXT_KEY_IGR_QUICK_EMPTY") };
		self.quickRow = row;
		for i, slot in ipairs(self.memory.slots) do
			local item = index[slot.key];
			if item then
				table.insert(row.items, item);
				row.slots[item] = { number = i, pinned = slot.pinned };
			end
		end
		return row;
	end

	function browser:UseSlot(number)
		if not self.quickRow then return end
		for item, slot in pairs(self.quickRow.slots) do
			if slot.number == number and item.visible then
				OnTileClick(item, self.quickRow);
				return;
			end
		end
	end
	return browser;
end

--===============================================================================================
-- PANEL
-- def.ids				the tabs this panel belongs to
-- def.tool				the button that leads to this panel, for the number of matches shown on it
-- def.memory			name under which the quick slots are kept
-- def.map				the tab uses the map, so the bar with the hand is above it
-- def.search()			lists of items that a search looks through
-- def.filters			{ { key, label } }, the first one is the default
-- def.init(panel), def.update(panel) -> sections
--===============================================================================================
function CreatePanel(def)
	local panel = { visible = false, filter = def.filters and def.filters[1].key or nil };
	local ids = {};
	for _, id in ipairs(def.ids) do ids[id] = true end

	LuaEvents.IGR_SharingGlobalAndOptions.Add(function(_IGE) IGE = _IGE end);

	LuaEvents.IGR_Initialize.Add(function()
		if not IGE then LuaEvents.IGR_ShareGlobalAndOptions() end
		local layout = GetLayout();
		local top = layout.toolRow;
		local extra = def.map and 0 or layout.handHeight;
		local height = layout.panelHeight + extra - top;
		panel.layout = layout;
		Controls.Container:SetSizeVal(layout.contentWidth, layout.panelHeight + extra);
		Controls.ScrollPanel:SetOffsetVal(0, top);
		Controls.ScrollPanel:SetSizeVal(layout.fieldWidth, height);
		Controls.ScrollBar:SetSizeY(height - 36);
		Controls.ScrollPanel:ReprocessAnchoring();

		panel.browser = CreateBrowser(layout, def.memory);
		panel.browser.panelHeight = height;
		panel.browser.onChanged = function() panel:Refresh() end;
		if def.init then def.init(panel) end
	end);

	LuaEvents.IGR_SelectedPanel.Add(function(id)
		panel.visible = ids[id] or false;
		panel.id = panel.visible and id or nil;
		if panel.browser then
			panel.browser.armed = nil;
			panel.browser.scrollToTop = true;
		end
		if def.onSelected then def.onSelected(panel) end
	end);

	LuaEvents.IGR_SearchChanged.Add(function(text)
		if not panel.browser then return end
		panel.browser.search = Locale.ToLower(text);
		panel.browser.scrollToTop = true;
		if def.search then
			local count = 0;
			for _, list in ipairs(text ~= "" and def.search() or {}) do
				for _, item in ipairs(list) do
					if item.visible and panel.browser:Matches(item) then count = count + 1 end
				end
			end
			LuaEvents.IGR_SearchCount(def.tool, count);
		end
		if panel.visible then panel:Refresh() end
	end);

	LuaEvents.IGR_FilterSelected.Add(function(key)
		if not panel.visible then return end
		panel.filter = key;
		panel.browser.scrollToTop = true;
		panel:Refresh();
	end);

	LuaEvents.IGR_QuickKey.Add(function(number)
		if panel.visible and panel.browser and panel.browser.memory then panel.browser:UseSlot(number) end
	end);

	function panel:Refresh()
		Controls.Container:SetHide(not self.visible);
		if not self.visible or not self.browser then return end
		LuaEvents.IGR_ShowFilters(def.filters or {}, self.filter);
		self.browser:Draw(def.update(self));
	end
	LuaEvents.IGR_Update.Add(function() panel:Refresh() end);
	return panel;
end

-------------------------------------------------------------------------------------------------
-- Marks what belongs to other civilizations
function MarkForeign(items, player)
	local civilization = GameInfo.Civilizations[player:GetCivilizationType()];
	local civilizationType = civilization and civilization.Type;
	for _, item in ipairs(items) do
		item.isForeign = not IGE.showUniques and item.civilizationType ~= nil and item.civilizationType ~= civilizationType;
	end
end

-- The switch for them, at the end of a tab
function GetForeignSection()
	return { key = "foreign", columns = 1, actions = { {
		key = "foreign", label = L("TXT_KEY_IGR_SHOW_UNIQUES"), toolTip = L("TXT_KEY_IGR_SHOW_UNIQUES_HELP"), selected = IGE.showUniques,
		onClick = function()
			LuaEvents.IGR_UpdateOptions({ showUniques = not IGE.showUniques });
			LuaEvents.IGR_Update();
		end } } };
end

-------------------------------------------------------------------------------------------------
-- Names items for the quick slots, and collects them in an index
function IndexItems(index, group, items)
	for _, item in ipairs(items) do
		item.key = group..":"..tostring(item.type or item.ID);
		item.tip = L("TXT_KEY_IGR_FAVORITE_TIP");
		index[item.key] = item;
	end
end

-------------------------------------------------------------------------------------------------
-- Units and buildings of a single civilization follow the one they replace
function SortWithUniques(items)
	local originals = {};
	for _, v in ipairs(items) do
		if not v.civilizationType and v.class then originals[v.class] = v end
	end
	table.sort(items, function(a, b)
		local originalA = originals[a.class] or a;
		local originalB = originals[b.class] or b;
		if originalA ~= originalB then
			local priorityA, priorityB = originalA.priority or 0, originalB.priority or 0;
			if priorityA ~= priorityB then return priorityA > priorityB end
			if originalA.name ~= originalB.name then return Locale.Compare(originalA.name, originalB.name) == -1 end
			return originalA.ID < originalB.ID;
		end
		if a == originalA or b == originalB then return a == originalA and b ~= originalB end
		if a.name ~= b.name then return Locale.Compare(a.name, b.name) == -1 end
		return a.ID < b.ID;
	end);
end
