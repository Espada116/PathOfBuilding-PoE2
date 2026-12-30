-- Path of Building
--
-- Class: Stat Picker
-- Part of the Upgrades tab: which stats a search looks for, and what an item must have.
--
local ipairs = ipairs
local m_abs = math.abs
local m_max = math.max
local m_min = math.min
local s_format = string.format
local t_insert = table.insert

local upgradeStats = LoadModule("Modules/UpgradeStats")

local padding = 12
local controlsTop, bodyTop = 92, 146
local rowHeight = 28
local gainCode = "^x55B36A"
-- With less room than this, what an item must have takes the place of the list
local minWidth = 760

---@class StatPicker
local StatPickerClass = newClass("StatPicker")

--- The controls live in the tab, below the ones that every slot has
function StatPickerClass:StatPicker(tab)
	self.tab = tab
	self.x, self.y, self.width, self.sideX = 0, 0, 0, 0
	self.mode = "ALL"
	local controls = tab.controls
	local function place(control, getX, getY, isShown)
		control.x = function()
			return self.x - tab.x + getX()
		end
		control.y = function()
			return self.y - tab.y + getY()
		end
		control.shown = function()
			return self:IsShown() and self:IsReady() and (not isShown or isShown())
		end
	end
	local function isList()
		return not self:IsMustOnly()
	end
	local function isSide()
		return not self.isNarrow or self:IsMustOnly()
	end
	local function atTop()
		return controlsTop
	end

	controls.statFilter = new("EditControl"):EditControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 0, 22 }, "", nil, "^%C\t\n", 40, function()
		controls.statScroll:SetOffset(0)
	end, nil, nil, true)
	controls.statFilter:SetPlaceholder("Find a stat")
	controls.statFilter.width = function()
		return m_max(120, m_min(220, self.width - (self.isNarrow and 450 or self.width - self.sideX + 380)))
	end
	place(controls.statFilter, function()
		return padding
	end, atTop, isList)
	for index, view in ipairs({ { id = "ALL", label = "All" }, { id = "TICKED", label = "Ticked" }, { id = "MUST", label = "Musts" } }) do
		local button = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 62, 22 }, view.label, function()
			self.mode = view.id
			controls.statScroll:SetOffset(0)
		end)
		button.textHeight = 14
		button.locked = function()
			return (not self.isNarrow and self.mode == "MUST" and "ALL" or self.mode) == view.id
		end
		place(button, function()
			return padding + controls.statFilter.width() + 10 + (index - 1) * 65
		end, atTop, function()
			return view.id ~= "MUST" or self.isNarrow
		end)
		controls["statView" .. index] = button
	end
	controls.statBest = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 100, 22 }, "Tick the best", function()
		tab.row.ticks = nil
	end)
	controls.statBest.textHeight = 14
	controls.statBest.tooltipText = "^7Ticks the stats that help you most, by what you picked at the top"
	place(controls.statBest, function()
		return padding + controls.statFilter.width() + 10 + (self.isNarrow and 195 or 130) + 10
	end, atTop, isList)
	controls.statNone = new("ButtonControl"):ButtonControl({ "LEFT", controls.statBest, "RIGHT" }, { 4, 0, 74, 22 }, "Tick none", function()
		for _, stat in ipairs(tab.row.stats) do
			upgradeStats.SetTicked(tab.row, stat, false)
		end
	end)
	controls.statNone.textHeight = 14
	controls.statNone.shown = controls.statBest.shown

	-- What an item must have
	controls.mustAdd = new("DropDownControl"):DropDownControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 200, 22 }, { }, function(index, property)
		if property.get then
			upgradeStats.AddMust(tab.row, property)
		end
		controls.mustAdd.selIndex = 1
	end)
	controls.mustAdd.enabled = function()
		return #(tab.row.musts or { }) < upgradeStats.maxMusts
	end
	place(controls.mustAdd, function()
		return self.sideX + padding
	end, function()
		return self:GetMustY(#(tab.row.musts or { }) + 1)
	end, function()
		return isSide() and upgradeStats.GetProperties(tab.row)[1] ~= nil
	end)
	controls.mustMatch = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 200, 22 }, "At least what my item has", function()
		upgradeStats.MatchWorn(tab.row)
	end)
	controls.mustMatch.textHeight = 14
	controls.mustMatch.tooltipText = "^7Asks for every useful stat of your item, at least as high.\nFew items have all of that, so remove some or lower the numbers if nothing is found."
	place(controls.mustMatch, function()
		return self.sideX + padding
	end, function()
		return self:GetMustY(#(tab.row.musts or { }) + 1) + (upgradeStats.GetProperties(tab.row)[1] and 30 or 0)
	end, function()
		return isSide() and tab.row.wornItem ~= nil and not tab.row.wearsUnique
	end)
	for index = 1, upgradeStats.maxMusts do
		local function getMust()
			return tab.row and tab.row.musts and tab.row.musts[index]
		end
		local edit = new("EditControl"):EditControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 82, 22 }, "", nil, "%-%d%.", 7, function(buf)
			local must = getMust()
			if must then
				must.min = tonumber(buf)
			end
		end)
		edit:SetPlaceholder("Any")
		place(edit, function()
			return self.width - padding - 26 - 82
		end, function()
			return self:GetMustY(index) + 17
		end, function()
			return isSide() and getMust() ~= nil
		end)
		local remove = new("ButtonControl"):ButtonControl({ "LEFT", edit, "RIGHT" }, { 4, 0, 22, 22 }, "x", function()
			upgradeStats.RemoveMust(tab.row, getMust().id)
		end)
		remove.tooltipText = "^7Items don't need this"
		remove.shown = function()
			return edit:IsShown()
		end
		controls["mustMin" .. index], controls["mustRemove" .. index] = edit, remove
	end
	controls.statScroll = new("ScrollBarControl"):ScrollBarControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 14, 0 }, rowHeight, "VERTICAL", true)
	place(controls.statScroll, function()
		return self.sideX - 16
	end, function()
		return bodyTop
	end, isList)
	return self
end

function StatPickerClass:IsShown()
	return self.tab.view == "STATS" and self.tab.row ~= nil
end

function StatPickerClass:GetSideY()
	return controlsTop + (self.isNarrow and 36 or 0)
end

function StatPickerClass:IsReady()
	return self.tab.row.stats ~= nil and self.tab.row.statsWork == nil
end

--- Whether there's only room for what an item must have
function StatPickerClass:IsMustOnly()
	return self.isNarrow == true and self.mode == "MUST"
end

function StatPickerClass:GetMustY(index)
	return self:GetSideY() + 62 + (index - 1) * 48
end

--- The stats that the filters leave
function StatPickerClass:GetList()
	local row = self.tab.row
	local filter = self.tab.controls.statFilter.buf:lower()
	local list = { }
	for _, stat in ipairs(row.stats) do
		if (filter == "" or stat.text:lower():find(filter, 1, true)) and (self.mode ~= "TICKED" or upgradeStats.IsTicked(row, stat)) then
			t_insert(list, stat)
		end
	end
	return list
end

-- Shows the numbers of the picked slot in the edit fields
function StatPickerClass:SyncMusts()
	local row = self.tab.row
	for index = 1, upgradeStats.maxMusts do
		local must = row.musts and row.musts[index]
		local edit = self.tab.controls["mustMin" .. index]
		if edit.must ~= must then
			edit.must = must
			edit:SetText(must and must.min or "")
		end
	end
end

local function describe(value)
	if m_abs(value) < 0.05 then
		return Theme.mutedCode .. "-"
	end
	return (value > 0 and gainCode or Theme.badCode) .. s_format("%+.1f%%", value)
end

function StatPickerClass:Draw(x, y, width, height)
	local tab, row = self.tab, self.tab.row
	self.x, self.y, self.width = x, y, width
	self.isNarrow = width < minWidth
	if self:IsMustOnly() then
		self.sideX = 0
	else
		self.sideX = self.isNarrow and width or width - m_max(270, m_min(360, math.floor(width * 0.28)))
	end
	self.hovered = nil
	if not upgradeStats.Update(tab.search, row, 25) then
		DrawString(x + padding, y + controlsTop + 8, "LEFT", 16, "VAR", s_format("^7Trying every stat on your character... %d%%", upgradeStats.GetProgress(row) * 100))
		return
	end
	self:SyncMusts()
	if not self:IsMustOnly() then
		self:DrawList(x, y, width, height)
	end
	if not self.isNarrow or self:IsMustOnly() then
		self:DrawMusts(x, y)
	end
end

function StatPickerClass:DrawList(x, y, width, height)
	local tab, row = self.tab, self.tab.row
	local controls = tab.controls
	local list = self:GetList()
	local scroll = controls.statScroll
	scroll.height = height - bodyTop - 1
	scroll:SetContentDimension(#list * rowHeight, scroll.height)

	-- Columns
	local mustX = self.sideX - 24
	local poolX = mustX - 44
	local dpsX = poolX - 64
	local wornX = dpsX - 66
	local titleY = y + bodyTop - 21
	DrawString(x + padding, titleY, "LEFT", 14, "VAR", s_format("%s%d of %d stats ticked", Theme.mutedCode, upgradeStats.CountTicked(row), #row.stats))
	if not row.wearsUnique and row.wornItem then
		DrawString(x + wornX, titleY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Yours")
	end
	DrawString(x + dpsX, titleY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "DPS")
	DrawString(x + poolX, titleY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Hit pool")
	if not self.isNarrow then
		Theme:Set("line")
		DrawImage(nil, x + self.sideX, y + controlsTop - 6, 1, height - controlsTop + 5)
	end

	local cursorX, cursorY = GetCursorPos()
	local areaY = y + bodyTop
	local inside = cursorX >= x and cursorX < x + self.sideX - 18 and cursorY >= areaY and cursorY < areaY + scroll.height
	SetViewport(x + 1, areaY, self.sideX - 18, scroll.height)
	for index, stat in ipairs(list) do
		local top = (index - 1) * rowHeight - scroll.offset
		if top > -rowHeight and top < scroll.height then
			local hovered = inside and cursorY >= areaY + top and cursorY < areaY + top + rowHeight
			local ticked = upgradeStats.IsTicked(row, stat)
			local canTick = stat.score >= 0.01
			local isMust = upgradeStats.GetMust(row, stat.ids[1]) ~= nil
			local overMust = hovered and cursorX >= x + mustX - 44
			if hovered then
				self.hovered = { stat = stat, isMust = overMust or not canTick, x = x + padding, y = areaY + top }
				Theme:Set("bar")
				DrawImage(nil, 0, top, self.sideX - 18, rowHeight - 1)
			end
			if canTick then
				Theme:Set(hovered and not overMust and "lineHover" or "line")
				DrawImage(nil, padding, top + 6, 16, 16)
				Theme:Set(ticked and "accent" or "field")
				DrawImage(nil, padding + 1, top + 7, 14, 14)
				if ticked then
					Theme:Set("canvas")
					DrawImageQuad(nil, padding + 3, top + 13, padding + 5, top + 11, padding + 9, top + 15, padding + 7, top + 18)
					DrawImageQuad(nil, padding + 6, top + 16, padding + 11, top + 9, padding + 13, top + 11, padding + 7, top + 18)
				end
			end
			local textWidth = wornX - 38 - padding - 26
			local text = upgradeStats.GetText(stat)
			local source = stat.source == "Implicit" and " (implicit)" or stat.source == "Corrupted" and " (corrupted)" or ""
			DrawString(padding + 26, top + 6, "LEFT", 16, "VAR", (canTick and "^7" or Theme.mutedCode) .. tab.CutText(text, 16, textWidth - DrawStringWidth(14, "VAR", source)))
			if hovered then
				self.hovered.needsTooltip = overMust or source ~= "" or DrawStringWidth(16, "VAR", text) > textWidth
			end
			if source ~= "" then
				local textEnd = m_min(DrawStringWidth(16, "VAR", text), textWidth - DrawStringWidth(14, "VAR", source))
				DrawString(padding + 26 + textEnd, top + 7, "LEFT", 14, "VAR", Theme.mutedCode .. source)
			end
			if stat.worn and not row.wearsUnique then
				DrawString(wornX, top + 6, "RIGHT_X", 16, "VAR", "^7" .. s_format("%g", stat.worn))
			end
			DrawString(dpsX, top + 6, "RIGHT_X", 16, "VAR", describe(stat.gain.dps))
			DrawString(poolX, top + 6, "RIGHT_X", 16, "VAR", describe(stat.gain.pool))
			if isMust or hovered then
				DrawString(mustX, top + 7, "RIGHT_X", 14, "VAR", (overMust and "^7" or isMust and Theme.accentCode or Theme.mutedCode) .. "Must")
			end
		end
	end
	if not list[1] then
		DrawString(padding, 8, "LEFT", 16, "VAR", "^7" .. (self.mode == "TICKED" and "Nothing ticked." or "No stat with that name on this kind of item."))
	end
	SetViewport()
end

--- What an item must have
function StatPickerClass:DrawMusts(x, y)
	local tab, row, controls = self.tab, self.tab.row, self.tab.controls
	local sideX, sideY = x + self.sideX + padding, y + self:GetSideY()
	DrawString(sideX, sideY, "LEFT", 18, Theme.headingFont, Theme.headingCode .. "Must have")
	local musts = row.musts or { }
	DrawString(sideX, sideY + 24, "LEFT", 14, "VAR", Theme.mutedCode .. (musts[1] and "Only items with at least this much" or "Click Must next to a stat to require it"))
	local labelWidth = self.width - self.sideX - padding * 2 - 26 - 82 - 10
	for index, must in ipairs(musts) do
		local mustY = y + self:GetMustY(index)
		DrawString(sideX, mustY, "LEFT", 14, "VAR", "^7" .. tab.CutText(must.label, 14, self.width - self.sideX - padding * 2))
		DrawString(sideX, mustY + 20, "LEFT", 14, "VAR", Theme.mutedCode .. (must.worn and tab.CutText(s_format("Yours has %g", must.worn), 14, labelWidth) or "Yours has none"))
	end
	local properties = upgradeStats.GetProperties(row)
	if properties[1] and self.propertiesOf ~= properties then
		self.propertiesOf = properties
		local options = { { label = "Add a minimum..." } }
		for _, property in ipairs(properties) do
			t_insert(options, property)
		end
		controls.mustAdd:SetList(options)
		controls.mustAdd.selIndex = 1
	end
end

--- What the hovered stat would do, in full
function StatPickerClass:DrawTooltip(tooltip, viewPort)
	local hovered, row = self.hovered, self.tab.row
	local stat = hovered.stat
	tooltip:Clear()
	tooltip.maxWidth = 460
	tooltip:AddLine(16, "^7" .. upgradeStats.GetText(stat))
	if stat.source ~= "Explicit" then
		tooltip:AddLine(14, Theme.mutedCode .. (stat.source == "Implicit" and "Only as an implicit modifier, on some item types" or "Only from corrupting an item"))
	end
	tooltip:AddSeparator(8)
	tooltip:AddLine(14, s_format("^7An average roll (%g) %s what you have gives %s DPS^7 and %s hit pool^7.", stat.value, row.wearsUnique and "on an otherwise empty one instead of" or "on top of", describe(stat.gain.dps):gsub("%-$", "no"), describe(stat.gain.pool):gsub("%-$", "no")))
	if hovered.isMust then
		tooltip:AddLine(14, Theme.accentCode .. (upgradeStats.GetMust(row, stat.ids[1]) and "Click to no longer require it" or "Click to only list items that have it"))
	end
	tooltip:Draw(hovered.x, hovered.y, self.sideX - 40, rowHeight, viewPort)
end

--- Ticks what was clicked
function StatPickerClass:Click()
	local hovered, row = self.hovered, self.tab.row
	if not hovered then
		return
	end
	local stat = hovered.stat
	if hovered.isMust then
		if upgradeStats.GetMust(row, stat.ids[1]) then
			upgradeStats.RemoveMust(row, stat.ids[1])
		else
			upgradeStats.AddMust(row, stat)
		end
	else
		upgradeStats.SetTicked(row, stat, not upgradeStats.IsTicked(row, stat))
	end
end

return StatPickerClass
