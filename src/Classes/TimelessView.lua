-- Path of Building
--
-- Class: Timeless View
-- Part of the Upgrades tab: the numbers of a timeless jewel as a chart or a list, and what the picked ones do.
--
local ipairs = ipairs
local pairs = pairs
local m_abs = math.abs
local m_floor = math.floor
local m_max = math.max
local m_min = math.min
local s_format = string.format
local t_insert = table.insert

local itemArt = LoadModule("Modules/ItemArt")
local itemSlotHelper = LoadModule("Modules/ItemSlotHelper")
local upgradeSearch = LoadModule("Modules/UpgradeSearch")

local padding = 12
-- From the top of the results: the controls, then what's asked for, then the chart
local controlsTop, chipHeight = 92, 28
local rowHeight = 50
local dotSize = 11
local gainCode = "^x55B36A"

---@class TimelessView
local TimelessViewClass = newClass("TimelessView")

--- The controls live in the tab, below the ones that every slot has
function TimelessViewClass:TimelessView(tab)
	self.tab = tab
	self.mode = "CHART"
	self.dot = NewImageHandle()
	self.dot:Load("Assets/dot.png", "CLAMP")
	self.cells = { }
	local search, controls = tab.search, tab.controls
	-- Places relative to the tab, from where the results are drawn
	local function place(control, getX, getY, isShown)
		control.x = function()
			return (self.x or 0) - tab.x + getX()
		end
		control.y = function()
			return (self.y or 0) - tab.y + getY()
		end
		control.shown = function()
			return self:IsShown() and (not isShown or isShown())
		end
	end
	local function isIdle()
		return tab.row ~= search.current and tab.row.state ~= "WAITING"
	end

	for index, mode in ipairs({ { id = "CHART", label = "Chart" }, { id = "LIST", label = "List" }, { id = "STATS", label = "Pick stats" } }) do
		local button = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, mode.id == "STATS" and 82 or 58, 22 }, mode.label, function()
			self.mode = mode.id
		end)
		button.textHeight = 14
		button.locked = function()
			return self.mode == mode.id
		end
		place(button, function()
			return padding + (index - 1) * 61
		end, function()
			return controlsTop
		end)
		controls["timeless" .. mode.id] = button
	end
	controls.timelessName = new("DropDownControl"):DropDownControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 200, 22 }, { }, function(_, name)
		if tab.row.leaderKey ~= name.key then
			tab.row.leaderKey = name.key
			self:Rank()
		end
	end)
	controls.timelessName.enableDroppedWidth = true
	controls.timelessName.maxDroppedWidth = 320
	controls.timelessName.enabled = isIdle
	controls.timelessName.tooltipFunc = function(tooltip, mode, _, name)
		tooltip:Clear()
		if mode == "OUT" then
			return
		end
		tooltip.maxWidth = 420
		if name and name.keystone then
			tooltip:AddLine(16, "^7With this name on it, the jewel turns a keystone around it into " .. Theme.accentCode .. name.keystone.dn)
			for _, line in ipairs(name.keystone.sd or { }) do
				tooltip:AddLine(14, colorCodes.MAGIC .. line)
			end
		else
			tooltip:AddLine(16, "^7The name on the jewel only changes the keystone around it. If you don't have that keystone, any name will do.")
		end
	end
	place(controls.timelessName, function()
		return padding + 222
	end, function()
		return controlsTop
	end)
	controls.timelessFilter = new("EditControl"):EditControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 0, 22 }, "", nil, "^%C\t\n", 40, function()
		controls.timelessScroll:SetOffset(0)
	end, nil, nil, true)
	controls.timelessFilter:SetPlaceholder("Find a stat")
	controls.timelessFilter.width = function()
		return m_max(90, m_min(200, self.width - padding * 2 - 222 - 208))
	end
	place(controls.timelessFilter, function()
		return padding + 222 + 208
	end, function()
		return controlsTop
	end, function()
		return self.mode == "STATS"
	end)

	-- For what's picked
	controls.timelessPrices = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 112, 26 }, function()
		return search:IsSignedIn() and "See prices" or "Search site"
	end, function()
		self:SeePrices()
	end)
	controls.timelessPrices.style = "PRIMARY"
	controls.timelessPrices.textHeight = 16
	controls.timelessPrices.enabled = function()
		return search.league ~= nil
	end
	controls.timelessPrices.tooltipText = function()
		local picked = self:GetPicked()
		if picked[2] then
			local _, count = upgradeSearch.JoinOptions(search:GetUnique(tab.row), picked)
			return "^7Looks for copies with any of the numbers you picked" .. (count < self:CountSeeds(picked) and s_format(".\nThe trade site only takes %d at a time, so it's the first ones of each.", count) or "")
		end
		return "^7A single number is seldom for sale, so this looks for this one and the next best ones together"
	end
	place(controls.timelessPrices, function()
		return self.detailX + padding
	end, function()
		return self.buttonsY
	end)
	controls.timelessTry = new("ButtonControl"):ButtonControl({ "LEFT", controls.timelessPrices, "RIGHT" }, { 6, 0, 86, 26 }, function()
		return self:IsWorn(self:GetPicked()[1]) and "On" or "Try it on"
	end, function()
		local option = self:GetPicked()[1]
		search:TryOn(tab.row, { item_string = option.item.raw })
	end)
	controls.timelessTry.textHeight = 16
	controls.timelessTry.tooltipText = function()
		local option = self:GetPicked()[1]
		return "^7Puts a jewel with this number into the socket here, so every page shows your numbers with it. You can put your own item back."
			.. (option and option.takeNames[1] and "\nThe passives to take are up to you: they aren't allocated for you." or "")
	end
	controls.timelessTry.locked = function()
		return self:IsWorn(self:GetPicked()[1])
	end
	controls.timelessTry.shown = function()
		local picked = self:GetPicked()
		return self:IsShown() and picked[1] ~= nil and not picked[2]
	end
	controls.timelessAny = new("ButtonControl"):ButtonControl({ "TOPLEFT", controls.timelessPrices, "BOTTOMLEFT" }, { 0, 6, 204, 22 }, "See what's cheap, any number", function()
		search:PickOption(tab.row, tab.row.options[1])
		controls.resultScroll:SetOffset(0)
	end)
	controls.timelessAny.textHeight = 14
	controls.timelessAny.tooltipText = "^7Tries the cheapest copies that are for sale right now, each with its own number"
	controls.timelessAny.enabled = controls.timelessPrices.enabled
	controls.timelessAny.shown = function()
		return self:IsShown() and self:GetPicked()[1] ~= nil and tab.row.options[1].isAny
	end
	controls.timelessPrices.shown = function()
		return self:IsShown() and self:GetPicked()[1] ~= nil
	end

	controls.timelessScroll = new("ScrollBarControl"):ScrollBarControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 14, 0 }, rowHeight, "VERTICAL", true)
	place(controls.timelessScroll, function()
		return self.detailX - 16
	end, function()
		return self.bodyY
	end, function()
		return self.mode ~= "CHART"
	end)
	controls.detailScroll = new("ScrollBarControl"):ScrollBarControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 14, 0 }, 40, "VERTICAL", true)
	place(controls.detailScroll, function()
		return self.width - 15
	end, function()
		return self.gridY
	end, function()
		return controls.detailScroll.enabled
	end)
	self.detailX, self.buttonsY, self.bodyY, self.gridY, self.width = 0, 0, 0, 0, 0
	return self
end

--- Whether the picked slot is a list of numbers, or one that the filters left nothing of
function TimelessViewClass:IsShown()
	local row = self.tab.row
	local unique = row and self.tab.search:GetUnique(row)
	if self.tab.view ~= "SLOT" or not unique or unique.options ~= "number" or not self.tab.search:IsRanking(row) or self.tab.search:GetOtherSocket(row) then
		return false
	end
	if row == self.tab.search.current then
		return row.optionsInfo ~= nil or self.lastInfo ~= nil and self.lastInfo.row == row
	end
	return row.options ~= nil and row.optionsInfo ~= nil and row.optionsInfo.pool[1] ~= nil and (row.options[2] ~= nil or next(row.wanted or { }) ~= nil)
end

--- The numbers without the entry for any number
function TimelessViewClass:GetOptions()
	local options = self.tab.row.options
	if self.source ~= options then
		self.source, self.options = options, { }
		for _, option in ipairs(options or { }) do
			if option.seeds and option.gain then
				t_insert(self.options, option)
			end
		end
		self.picked, self.dots = { }, nil
		if self.options[1] then
			self.picked[self.options[1]] = true
		end
		self.tab.controls.timelessScroll:SetOffset(0)
		self.tab.controls.detailScroll:SetOffset(0)
	end
	return self.options or { }
end

--- What's picked, best first
function TimelessViewClass:GetPicked()
	local list = { }
	for _, option in ipairs(self:GetOptions()) do
		if self.picked[option] then
			t_insert(list, option)
		end
	end
	return list
end

function TimelessViewClass:CountSeeds(options)
	local count = 0
	for _, option in ipairs(options) do
		count = count + #option.seeds
	end
	return count
end

--- Picks one number, or adds it to the ones that are picked
function TimelessViewClass:Pick(option, isMore)
	if isMore then
		self.picked[option] = not self.picked[option] or nil
	else
		self.picked = { [option] = true }
	end
	self.tab.controls.detailScroll:SetOffset(0)
end

function TimelessViewClass:IsWorn(option)
	local worn = self.tab.row.item
	return option ~= nil and worn ~= nil and worn.title == self.tab.row.kind and worn.jewelData ~= nil and worn.jewelData.conqueredBy ~= nil
		and isValueInArray(option.seeds, worn.jewelData.conqueredBy.id) ~= nil
end

function TimelessViewClass:SeePrices()
	local search, row = self.tab.search, self.tab.row
	local picked = self:GetPicked()
	search:PickOption(row, picked[2] and (upgradeSearch.JoinOptions(search:GetUnique(row), picked)) or picked[1])
	self.tab.controls.resultScroll:SetOffset(0)
end

--- Makes the list again. What is known about this socket is kept, so that's quick.
function TimelessViewClass:Rank()
	local row = self.tab.row
	if row == self.tab.search.current then
		self.tab.search:Stop()
	end
	row.options, row.state = nil, nil
	self.tab.search:Search({ row })
end

--- Changes how many of a notable a number has to give at least
function TimelessViewClass:Want(name, change)
	local row = self.tab.row
	local wanted = { }
	for other, count in pairs(row.wanted or { }) do
		wanted[other] = count
	end
	local count = m_max(0, m_min((wanted[name] or 0) + change, 20))
	wanted[name] = count > 0 and count or nil
	row.wanted = next(wanted) and wanted or nil
	self:Rank()
end

local function cutText(text, size, width)
	if DrawStringWidth(size, "VAR", text) <= width then
		return text
	end
	return text:sub(1, DrawStringCursorIndex(size, "VAR", text, width - 14, 0) - 1) .. "..."
end

local function shorten(line)
	return line and (line:gsub("increased", "inc."))
end

local function formatPercent(value)
	return (s_format("%+.1f%%", value):gsub("%.0%%", "%%"):gsub("^[+-]0%%$", "0%%"))
end

local function colorPercent(value)
	return (value >= 0.05 and gainCode or value <= -0.05 and Theme.badCode or Theme.mutedCode) .. formatPercent(value)
end

local function formatDPS(value)
	return formatNumSep(s_format("%.0f", value))
end

-- Better in both, better in one, or worse
local function getColor(gain)
	if gain.dps > -0.05 and gain.pool > -0.05 and (gain.dps >= 0.05 or gain.pool >= 0.05) then
		return "drop"
	elseif gain.dps < 0.05 and gain.pool < 0.05 then
		return "bad"
	end
	return "accent"
end

function TimelessViewClass:AddCell(x, y, width, height, options)
	local cursorX, cursorY = GetCursorPos()
	if cursorX >= x and cursorX < x + width and cursorY >= y and cursorY < y + height then
		options.x, options.y, options.width, options.height = x, y, width, height
		self.hovered = options
		return true
	end
	return false
end

--- Steps for an axis at round numbers
local function getStep(range, count)
	local rough = range / count
	local base = 10 ^ m_floor(math.log10(rough))
	for _, factor in ipairs({ 1, 2, 5, 10 }) do
		if base * factor >= rough then
			return base * factor
		end
	end
end

--- Places a dot for every version. Dots for about the same result go next to each other instead of on top.
function TimelessViewClass:PlaceDots(options, width, height)
	local key = width .. "x" .. height
	if self.dots and self.dotsKey == key then
		return
	end
	self.dotsKey = key
	local minX, maxX, minY, maxY = 0, 0, 0, 0
	for _, option in ipairs(options) do
		minX, maxX = m_min(minX, option.gain.pool), m_max(maxX, option.gain.pool)
		minY, maxY = m_min(minY, option.gain.dps), m_max(maxY, option.gain.dps)
	end
	local function widen(low, high)
		local range = m_max(high - low, 2)
		return low - range * 0.09, low + range * 1.09
	end
	minX, maxX = widen(minX, maxX)
	minY, maxY = widen(minY, maxY)
	local axes = { minX = minX, maxX = maxX, minY = minY, maxY = maxY, stepX = getStep(maxX - minX, m_max(2, width / 90)), stepY = getStep(maxY - minY, m_max(2, height / 60)) }
	axes.getX = function(value)
		return (value - minX) / (maxX - minX) * width
	end
	axes.getY = function(value)
		return height - (value - minY) / (maxY - minY) * height
	end
	self.axes = axes
	self.dots = { }
	local gap = dotSize + 1
	local grid = { }
	local function isFree(x, y)
		local column, row = m_floor(x / gap), m_floor(y / gap)
		for nextColumn = column - 1, column + 1 do
			for nextRow = row - 1, row + 1 do
				for _, dot in ipairs(grid[nextColumn .. ":" .. nextRow] or { }) do
					if (dot.x - x) ^ 2 + (dot.y - y) ^ 2 < gap * gap - 0.01 then
						return false
					end
				end
			end
		end
		return true
	end
	for _, option in ipairs(options) do
		local x, y = axes.getX(option.gain.pool), axes.getY(option.gain.dps)
		local dotX, dotY = x, y
		local ring = 0
		while not isFree(dotX, dotY) and ring < 12 do
			ring = ring + 1
			for index = 0, ring * 6 - 1 do
				local angle = math.pi * 2 * index / (ring * 6)
				dotX, dotY = x + math.cos(angle) * ring * gap, y + math.sin(angle) * ring * gap
				dotX, dotY = m_max(dotSize, m_min(dotX, width - dotSize)), m_max(dotSize, m_min(dotY, height - dotSize))
				if isFree(dotX, dotY) then
					break
				end
			end
		end
		local dot = { option = option, x = dotX, y = dotY }
		local cell = m_floor(dotX / gap) .. ":" .. m_floor(dotY / gap)
		grid[cell] = grid[cell] or { }
		t_insert(grid[cell], dot)
		t_insert(self.dots, dot)
	end
end

function TimelessViewClass:DrawDot(x, y, size, color, alpha)
	Theme:Set(color, alpha)
	DrawImage(self.dot, x - size / 2, y - size / 2, size, size)
end

function TimelessViewClass:DrawChart(options, x, y, width, height)
	-- Room for the numbers along the sides
	local left, bottom = 50, 58
	local areaX, areaY, areaWidth, areaHeight = x + left, y + 8, width - left - 8, height - bottom - 8
	self:PlaceDots(options, areaWidth, areaHeight)
	local axes = self.axes
	Theme:Box(areaX, areaY, areaWidth, areaHeight, "field", "lineSoft")
	for value = math.ceil(axes.minY / axes.stepY) * axes.stepY, axes.maxY, axes.stepY do
		local lineY = m_floor(areaY + axes.getY(value))
		Theme:Set("lineSoft", 0.6)
		DrawImage(nil, areaX + 1, lineY, areaWidth - 2, 1)
		DrawString(areaX - 6, lineY - 7, "RIGHT_X", 14, "VAR", Theme.mutedCode .. formatPercent(value))
	end
	for value = math.ceil(axes.minX / axes.stepX) * axes.stepX, axes.maxX, axes.stepX do
		local lineX = m_floor(areaX + axes.getX(value))
		Theme:Set("lineSoft", 0.6)
		DrawImage(nil, lineX, areaY + 1, 1, areaHeight - 2)
		DrawString(lineX, areaY + areaHeight + 4, "CENTER_X", 14, "VAR", Theme.mutedCode .. formatPercent(value))
	end
	-- What the character has now is where the lines cross
	local zeroX, zeroY = m_floor(areaX + axes.getX(0)), m_floor(areaY + axes.getY(0))
	Theme:Set("muted", 0.8)
	DrawImage(nil, areaX + 1, zeroY, areaWidth - 2, 1)
	DrawImage(nil, zeroX, areaY + 1, 1, areaHeight - 2)

	local cursorX, cursorY = GetCursorPos()
	local inside = cursorX >= areaX and cursorX < areaX + areaWidth and cursorY >= areaY and cursorY < areaY + areaHeight
	local nearest, distance
	for _, dot in ipairs(self.dots) do
		local away = (areaX + dot.x - cursorX) ^ 2 + (areaY + dot.y - cursorY) ^ 2
		if inside and away < 12 ^ 2 and (not distance or away < distance) then
			nearest, distance = dot, away
		end
	end
	for index = #self.dots, 1, -1 do
		local dot = self.dots[index]
		if not self.picked[dot.option] and dot ~= nearest then
			self:DrawDot(areaX + dot.x, areaY + dot.y, dotSize, getColor(dot.option.gain), 0.75)
		end
	end
	for _, dot in ipairs(self.dots) do
		if self.picked[dot.option] or dot == nearest then
			self:DrawDot(areaX + dot.x, areaY + dot.y, dotSize + 7, self.picked[dot.option] and "text" or "muted")
			self:DrawDot(areaX + dot.x, areaY + dot.y, dotSize + 3, "field")
			self:DrawDot(areaX + dot.x, areaY + dot.y, dotSize, getColor(dot.option.gain))
		end
	end
	Theme:Set("field", 0.85)
	DrawImage(nil, areaX + 4, areaY + 4, 34, 18)
	DrawImage(nil, areaX + areaWidth - 62, areaY + areaHeight - 22, 58, 18)
	DrawString(areaX + 8, areaY + 6, "LEFT", 14, "VAR", "^7DPS")
	DrawString(areaX + areaWidth - 8, areaY + areaHeight - 20, "RIGHT_X", 14, "VAR", "^7Hit pool")
	-- Names of the ones that are picked, as long as those are few
	local count = 0
	for _ in pairs(self.picked) do
		count = count + 1
	end
	for _, dot in ipairs(self.dots) do
		if self.picked[dot.option] and count <= 3 then
			local label = dot.option.key .. (dot.option.seeds[2] and " +" .. #dot.option.seeds - 1 or "")
			local labelWidth = DrawStringWidth(14, "VAR", label) + 10
			local isRight = dot.x + 14 + labelWidth < areaWidth
			local labelX, labelY = m_floor(areaX + dot.x + (isRight and 13 or -13 - labelWidth)), m_floor(areaY + dot.y - 9)
			Theme:Box(labelX, labelY, labelWidth, 18, "raised", "line")
			DrawString(labelX + 5, labelY + 2, "LEFT", 14, "VAR", "^7" .. label)
		end
	end
	if nearest then
		local option = nearest.option
		self.hovered = { x = m_floor(areaX + nearest.x - 8), y = m_floor(areaY + nearest.y - 8), width = 16, height = 16, option = option }
	elseif inside then
		self.hovered = { isChart = true }
	end
	if inside and self.dragX and IsKeyDown("LEFTBUTTON") and m_abs(cursorX - self.dragX) + m_abs(cursorY - self.dragY) > 8 then
		local boxX, boxY = m_min(cursorX, self.dragX), m_min(cursorY, self.dragY)
		Theme:Set("text", 0.12)
		DrawImage(nil, boxX, boxY, m_abs(cursorX - self.dragX), m_abs(cursorY - self.dragY))
		self.hovered = { isChart = true }
	end
	self.area = { x = areaX, y = areaY }

	-- What the colours mean
	local legendX, legendY = areaX, y + height - 30
	for _, entry in ipairs({ { "drop", "Better" }, { "accent", "One up, one down" }, { "bad", "Worse" } }) do
		self:DrawDot(legendX + 6, legendY + 7, dotSize, entry[1])
		DrawString(legendX + 16, legendY, "LEFT", 14, "VAR", "^7" .. entry[2])
		legendX = legendX + 30 + DrawStringWidth(14, "VAR", entry[2])
	end
	local tip = "Drag a box or Ctrl+click to pick several"
	if legendX + DrawStringWidth(14, "VAR", tip) < x + width - 6 then
		DrawString(x + width - 8, legendY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. tip)
	end
end

function TimelessViewClass:DrawList(options, x, y, width, height)
	local scroll = self.tab.controls.timelessScroll
	scroll.height = height
	scroll:SetContentDimension(#options * rowHeight, height)
	width = width - 18
	local cursorX, cursorY = GetCursorPos()
	SetViewport(x, y, width, height)
	for index, option in ipairs(options) do
		local top = (index - 1) * rowHeight - scroll.offset
		if top > -rowHeight and top < height then
			local hovered = cursorX >= x and cursorX < x + width and cursorY >= m_max(y, y + top) and cursorY < m_min(y + height, y + top + rowHeight)
			if hovered then
				self.hovered = { x = x, y = m_max(y, y + top), width = width, height = rowHeight, option = option }
			end
			if self.picked[option] or hovered then
				Theme:Set(self.picked[option] and "lineSoft" or "bar")
				DrawImage(nil, 0, top, width, rowHeight - 1)
			end
			if self.picked[option] then
				Theme:Set("accent")
				DrawImage(nil, 0, top, 3, rowHeight - 1)
			end
			Theme:Set("lineSoft")
			DrawImage(nil, 0, top + rowHeight - 1, width, 1)
			local gains = "DPS " .. colorPercent(option.gain.dps) .. Theme.mutedCode .. "   Hit pool " .. colorPercent(option.gain.pool)
			local gainsWidth = DrawStringWidth(16, "VAR", gains) + 12
			DrawString(padding, top + 6, "LEFT", 16, "VAR", colorCodes.UNIQUE .. cutText(option.label .. (self:IsWorn(option) and "  (on)" or ""), 16, width - gainsWidth - padding))
			DrawString(width - 6, top + 6, "RIGHT_X", 16, "VAR", Theme.mutedCode .. gains)
			DrawString(padding, top + 27, "LEFT", 14, "VAR", "^7" .. cutText(option.text, 14, width - padding * 2))
		end
	end
	SetViewport()
end

--- Everything the jewel can turn a notable into, to pick from by what it does
function TimelessViewClass:DrawStats(pool, x, y, width, height)
	local scroll = self.tab.controls.timelessScroll
	local filter = self.tab.controls.timelessFilter.buf:lower()
	local shown = { }
	for _, entry in ipairs(pool) do
		local text = (entry.name .. " " .. table.concat(entry.node.sd or { }, " ")):lower()
		if text:find(filter, 1, true) then
			t_insert(shown, entry)
		end
	end
	local columns = width >= 480 and 2 or 1
	local cellHeight = 54
	scroll.height = height
	scroll:SetContentDimension(math.ceil(#shown / columns) * cellHeight + 8, height)
	width = width - 18
	local cellWidth = m_floor(width / columns)
	local cursorX, cursorY = GetCursorPos()
	local inside = cursorX >= x and cursorX < x + width and cursorY >= y and cursorY < y + height
	SetViewport(x, y, width, height)
	for index, entry in ipairs(shown) do
		local left = (index - 1) % columns * cellWidth + 6
		local top = m_floor((index - 1) / columns) * cellHeight + 6 - scroll.offset
		if top > -cellHeight and top < height then
			local count = self.tab.row.wanted and self.tab.row.wanted[entry.name]
			local boxWidth, boxHeight = cellWidth - 6, cellHeight - 6
			local hovered = inside and self:AddCell(x + left, y + top, boxWidth, boxHeight, { entry = entry, onClick = function()
				self:Want(entry.name, 1)
			end })
			Theme:Box(left, top, boxWidth, boxHeight, count and "accentFill" or hovered and "bar" or "field", count and "accent" or hovered and "line" or "lineSoft")
			itemArt.DrawPassive(self.tab.build.spec.tree, entry.node, left + 5, top + 5, 38)
			local right = left + boxWidth - 8
			if count then
				local text = "at least " .. count
				DrawString(right - 24, top + 16, "RIGHT_X", 14, "VAR", Theme.accentCode .. text)
				local isMinus = inside and self:AddCell(x + right - 20, y + top + 12, 24, 24, { tip = count > 1 and "One less" or "Don't ask for it", onClick = function()
					self:Want(entry.name, -1)
				end })
				Theme:Set(isMinus and "text" or "muted")
				DrawImage(nil, right - 13, top + 23, 10, 2)
				right = right - 24 - DrawStringWidth(14, "VAR", text) - 6
			else
				-- The one that matters most to the numbers
				local gain = entry.gain
				local isPool = m_abs(gain.dps) < 0.05 and m_abs(gain.pool) >= 0.05
				if m_abs(gain.dps) >= 0.05 or isPool then
					local value = colorPercent(isPool and gain.pool or gain.dps)
					local name = isPool and "Hit pool" or "DPS"
					DrawString(right, top + 7, "RIGHT_X", 16, "VAR", value)
					DrawString(right, top + 26, "RIGHT_X", 14, "VAR", Theme.mutedCode .. name)
					right = right - m_max(DrawStringWidth(16, "VAR", value), DrawStringWidth(14, "VAR", name)) - 8
				end
			end
			local lines = entry.node.sd or { }
			local first, second = shorten(lines[1]), shorten(lines[2])
			DrawString(left + 50, top + 7, "LEFT", 16, "VAR", "^7" .. cutText(first or entry.name, 16, right - left - 50))
			DrawString(left + 50, top + 26, "LEFT", 14, "VAR", Theme.mutedCode .. cutText(second or entry.name, 14, right - left - 50))
		end
	end
	SetViewport()
	if not shown[1] then
		DrawString(x + padding, y + 12, "LEFT", 16, "VAR", Theme.mutedCode .. "This jewel can't give anything like that.")
	end
end

--- The notables that were asked for, with buttons to ask for more or less
function TimelessViewClass:DrawWanted(x, y, width)
	local names = { }
	for name in pairs(self.tab.row.wanted or { }) do
		t_insert(names, name)
	end
	table.sort(names)
	local chipX = x + DrawStringWidth(14, "VAR", "Gives at least") + 10
	DrawString(x, y + 4, "LEFT", 14, "VAR", Theme.mutedCode .. "Gives at least")
	for _, name in ipairs(names) do
		local count = self.tab.row.wanted[name]
		local text = count .. "x " .. name
		local textWidth = DrawStringWidth(14, "VAR", text)
		local chipWidth = textWidth + 16 + 22 * 2
		if chipX + chipWidth > x + width then
			return
		end
		Theme:Box(chipX, y, chipWidth, 22, "accentFill", "accent")
		DrawString(chipX + 8, y + 4, "LEFT", 14, "VAR", "^7" .. text)
		for index, change in ipairs({ -1, 1 }) do
			local buttonX = chipX + textWidth + 14 + (index - 1) * 22
			local hovered = self:AddCell(buttonX, y, 22, 22, { onClick = function()
				self:Want(name, change)
			end, tip = change > 0 and "One more" or count > 1 and "One less" or "Don't ask for it" })
			Theme:Set(hovered and "text" or "muted")
			DrawImage(nil, buttonX + 6, y + 10, 10, 2)
			if change > 0 then
				DrawImage(nil, buttonX + 10, y + 6, 2, 10)
			end
		end
		chipX = chipX + chipWidth + 6
	end
end

--- What the picked numbers do, next to the chart
function TimelessViewClass:DrawDetail(x, y, width, height)
	local tab = self.tab
	Theme:Set("line")
	DrawImage(nil, x, y, 1, height)
	local picked = self:GetPicked()
	local option = picked[1]
	local left, textWidth = x + padding, width - padding * 2
	if not option then
		DrawString(left, y + 12, "LEFT", 16, "VAR", Theme.mutedCode .. "Pick a number to see what it does.")
		return
	end
	local lineY = y + 8
	local function addLine(text, size, gap)
		DrawString(left, lineY, "LEFT", size or 16, "VAR", text)
		lineY = lineY + (size or 16) + (gap or 4)
	end
	if picked[2] then
		DrawString(left, lineY, "LEFT", 20, Theme.headingFont, colorCodes.UNIQUE .. #picked .. " picked")
		lineY = lineY + 28
		addLine("^7" .. formatNumSep(tostring(self:CountSeeds(picked))) .. " numbers to look for", 16, 4)
		local low, high = option.gain.dps, option.gain.dps
		for _, other in ipairs(picked) do
			low, high = m_min(low, other.gain.dps), m_max(high, other.gain.dps)
		end
		addLine(Theme.mutedCode .. "DPS " .. colorPercent(low) .. Theme.mutedCode .. " to " .. colorPercent(high), 16, 10)
	else
		DrawString(left, lineY, "LEFT", 20, Theme.headingFont, colorCodes.UNIQUE .. "Number " .. option.key)
		if option.leaderKey then
			local numberWidth = DrawStringWidth(20, Theme.headingFont, "Number " .. option.key) + 10
			DrawString(left + numberWidth, lineY + 4, "LEFT", 16, "VAR", "^7" .. cutText("by " .. option.leaderKey, 16, textWidth - numberWidth))
		end
		lineY = lineY + 27
		if option.seeds[2] then
			addLine(Theme.mutedCode .. cutText("Same for you: " .. table.concat(option.seeds, ", ", 2, m_min(#option.seeds, 12)) .. (option.seeds[13] and ", ..." or ""), 14, textWidth), 14, 6)
		end
		addLine(Theme.mutedCode .. "DPS " .. formatDPS(option.gain.oldDPS) .. " to " .. (option.gain.dps >= 0.05 and gainCode or option.gain.dps <= -0.05 and Theme.badCode or "^7") .. formatDPS(option.gain.newDPS) .. " (" .. formatPercent(option.gain.dps) .. ")")
		addLine(Theme.mutedCode .. "Hit pool " .. colorPercent(option.gain.pool) .. (option.gain.tribute and Theme.mutedCode .. "    Tribute ^7" .. option.gain.tribute or ""), 16, 6)
		if option.takeNames[1] then
			for _, part in ipairs(main:WrapString("Take " .. table.concat(option.takeNames, ", ") .. s_format(" (%d point%s)", option.points, option.points == 1 and "" or "s"), 16, textWidth)) do
				addLine("^7" .. part, 16, 3)
			end
			lineY = lineY + 5
		end
	end
	self.buttonsY = lineY - self.y
	lineY = lineY + 26 + (tab.controls.timelessAny:IsShown() and 28 or 0) + 12
	Theme:Set("lineSoft")
	DrawImage(nil, left, lineY, textWidth, 1)
	lineY = lineY + 6

	local scroll = tab.controls.detailScroll
	local areaHeight = y + height - lineY
	self.gridY = lineY - self.y
	scroll.height = areaHeight - 2
	local entries = { }
	if picked[2] then
		for _, other in ipairs(picked) do
			t_insert(entries, { option = other })
		end
	else
		for _, notable in ipairs(option.notables) do
			t_insert(entries, { notable = notable })
		end
	end
	-- Where the socket is, if there is room below
	local entryHeight = picked[2] and 40 or 56
	local mapSize = m_min(areaHeight - #entries * entryHeight - 34, textWidth, 260)
	local listHeight = mapSize >= 110 and #entries * entryHeight or areaHeight
	scroll:SetContentDimension(#entries * entryHeight, listHeight)
	local cursorX, cursorY = GetCursorPos()
	SetViewport(x + 1, lineY, width - 16, listHeight)
	for index, entry in ipairs(entries) do
		local top = (index - 1) * entryHeight - scroll.offset
		if top > -entryHeight and top < listHeight then
			local hovered = cursorX >= x and cursorX < x + width - 16 and cursorY >= m_max(lineY, lineY + top) and cursorY < m_min(lineY + listHeight, lineY + top + entryHeight)
			if hovered then
				Theme:Set("bar")
				DrawImage(nil, 0, top, width - 16, entryHeight - 1)
			end
			local cell = { x = x, y = m_max(lineY, lineY + top), width = width - 16, height = entryHeight }
			if entry.option then
				cell.option, cell.isEntry = entry.option, true
				DrawString(padding, top + 4, "LEFT", 16, "VAR", colorCodes.UNIQUE .. cutText(entry.option.label, 16, width - 44))
				DrawString(padding, top + 22, "LEFT", 14, "VAR", Theme.mutedCode .. "DPS " .. colorPercent(entry.option.gain.dps) .. Theme.mutedCode .. "   Hit pool " .. colorPercent(entry.option.gain.pool))
			else
				local notable = entry.notable
				cell.notable = notable
				itemArt.DrawPassive(tab.build.spec.tree, notable.to, padding - 4, top + 8, 38)
				DrawString(padding + 40, top + 4, "LEFT", 16, "VAR", (notable.isNew and "^7" or Theme.accentCode) .. cutText(notable.to.dn, 16, width - 80))
				DrawString(padding + 40, top + 21, "LEFT", 14, "VAR", "^7" .. cutText(notable.to.sd and notable.to.sd[1] or "", 14, width - 72))
				DrawString(padding + 40, top + 37, "LEFT", 14, "VAR", Theme.mutedCode .. cutText((notable.isNew and "take " or "was ") .. notable.from, 14, width - 80))
				if notable.to.type == "Notable" and tab.row ~= tab.search.current then
					cell.onClick = function()
						self:Want(notable.to.dn, 1)
					end
				end
			end
			if hovered then
				self.hovered = cell
			end
		end
	end
	SetViewport()
	if mapSize >= 110 then
		local mapY = lineY + listHeight + 26
		DrawString(left, mapY - 20, "LEFT", 14, "VAR", Theme.mutedCode .. "Where this socket is")
		itemSlotHelper.DrawViewer(tab.build.itemsTab, tab.row.slot.nodeId, m_floor(x + (width - mapSize) / 2), mapY, mapSize - 2, mapSize - 2, 4)
	end
end

--- What is known about the socket, also while the list is made again
function TimelessViewClass:GetInfo()
	local row = self.tab.row
	return row.optionsInfo or self.lastInfo and self.lastInfo.row == row and self.lastInfo.info or nil
end

--- Fills the dropdown
function TimelessViewClass:UpdateControls()
	local row, controls = self.tab.row, self.tab.controls
	local info = self:GetInfo()
	if row.optionsInfo then
		self.lastInfo = { row = row, info = row.optionsInfo }
	end
	if not info or self.namesOf == info then
		return
	end
	self.namesOf = info
	local names = { { label = "Any name that's best" } }
	for _, name in ipairs(info.names) do
		t_insert(names, { label = name.key .. (name.keystone and Theme.mutedCode .. "  " .. name.keystone.dn or ""), key = name.key, keystone = name.keystone })
	end
	controls.timelessName:SetList(names)
	controls.timelessName.selIndex = 1
	for index, name in ipairs(names) do
		if name.key and name.key == row.leaderKey then
			controls.timelessName.selIndex = index
		end
	end
end

function TimelessViewClass:GetSummary()
	local row = self.tab.row
	local info = row.optionsInfo
	if row == self.tab.search.current or not info then
		return Theme.mutedCode .. self.tab:GetMessage(row)
	elseif row.optionsRevision ~= self.tab.build.outputRevision then
		return Theme.badCode .. "Your build changed since this was made. Press " .. '"Show best numbers"' .. " to make it again."
	end
	local shown = self:CountSeeds(self:GetOptions())
	local text = s_format("%s of the %s numbers", shown < info.total and "Best " .. formatNumSep(tostring(shown)) or "All " .. formatNumSep(tostring(shown)), formatNumSep(tostring(info.seedMax - info.seedMin + 1)))
	if row.wanted and shown < info.total then
		text = text .. s_format(" (%s fit)", formatNumSep(tostring(info.total)))
	end
	return Theme.mutedCode .. text .. (self.mode == "CHART" and ". Each dot is what a number does for you." or self.mode == "STATS" and ". Click what the jewel has to give, twice for two of them." or ".")
end

function TimelessViewClass:Draw(x, y, width, height)
	local tab = self.tab
	self.x, self.y, self.width, self.height = x, y, width, height
	self.hovered = nil
	self:UpdateControls()
	local options = self:GetOptions()
	local top = y + controlsTop + 30
	-- The stats show it themselves, and shouldn't move away from under the mouse
	if tab.row.wanted and self.mode ~= "STATS" then
		self:DrawWanted(x + padding, top, width - padding * 2)
		top = top + chipHeight
	end
	DrawString(x + padding, top, "LEFT", 14, "VAR", self:GetSummary())
	top = top + 22
	local detailWidth = width >= 800 and 326 or 262
	self.detailX = width - detailWidth
	self.bodyY = top - y
	local bodyHeight = y + height - top
	Theme:Set("line")
	DrawImage(nil, x + 1, top - 1, width - 2, 1)
	if self.mode == "STATS" and self:GetInfo() then
		self:DrawStats(self:GetInfo().pool, x + 1, top, width - detailWidth - 2, bodyHeight - 1)
		if options[1] then
			self:DrawDetail(x + width - detailWidth, top, detailWidth, bodyHeight)
		elseif tab.row ~= tab.search.current then
			for index, part in ipairs(main:WrapString("No number gives all of that to the passives you have around this socket.", 16, detailWidth - padding * 2)) do
				DrawString(x + width - detailWidth + padding, top + 12 + (index - 1) * 19, "LEFT", 16, "VAR", "^7" .. part)
			end
		end
	elseif options[1] then
		if self.mode == "CHART" then
			self:DrawChart(options, x, top, width - detailWidth, bodyHeight)
		else
			self:DrawList(options, x + 1, top, width - detailWidth - 2, bodyHeight - 1)
		end
		self:DrawDetail(x + width - detailWidth, top, detailWidth, bodyHeight)
	elseif tab.row ~= tab.search.current then
		DrawString(x + padding, top + 12, "LEFT", 16, "VAR", "^7No number gives all of that to the passives you have around this socket.")
	end
end

--- Clicks on what this view draws itself. Runs after drawing, when it's known what is under the mouse.
function TimelessViewClass:ProcessInput(inputEvents)
	local hovered = self.hovered
	for _, event in ipairs(inputEvents) do
		if event.key == "LEFTBUTTON" and event.type == "KeyDown" then
			self.pressed = hovered ~= nil
			self.dragX, self.dragY = nil, nil
			if hovered and self.mode == "CHART" and (hovered.isChart or hovered.option and not hovered.isEntry) then
				self.dragX, self.dragY = GetCursorPos()
			end
		elseif event.key == "LEFTBUTTON" and event.type == "KeyUp" then
			local cursorX, cursorY = GetCursorPos()
			local dragX, dragY = self.dragX, self.dragY
			self.dragX, self.dragY = nil, nil
			if dragX and m_abs(cursorX - dragX) + m_abs(cursorY - dragY) > 8 then
				self:PickBox(m_min(cursorX, dragX), m_min(cursorY, dragY), m_max(cursorX, dragX), m_max(cursorY, dragY), IsKeyDown("CTRL"))
			elseif self.pressed and hovered then
				if hovered.onClick then
					hovered.onClick()
				elseif hovered.option then
					self:Pick(hovered.option, not hovered.isEntry and (IsKeyDown("CTRL") or IsKeyDown("SHIFT")))
				end
			end
			self.pressed = nil
		end
	end
end

--- Picks all dots inside a box on the screen
function TimelessViewClass:PickBox(left, top, right, bottom, isMore)
	local picked = isMore and self.picked or { }
	for _, dot in ipairs(self.dots or { }) do
		local x, y = self.area.x + dot.x, self.area.y + dot.y
		if x >= left and x <= right and y >= top and y <= bottom then
			picked[dot.option] = true
		end
	end
	if next(picked) then
		self.picked = picked
		self.tab.controls.detailScroll:SetOffset(0)
	end
end

function TimelessViewClass:DrawTooltip(tooltip, viewPort)
	local hovered = self.hovered
	if not hovered or self.dragX and IsKeyDown("LEFTBUTTON") then
		return
	end
	tooltip:Clear()
	tooltip.maxWidth = 420
	if hovered.tip then
		tooltip:AddLine(16, "^7" .. hovered.tip)
	elseif hovered.entry then
		tooltip:AddLine(16, Theme.accentCode .. hovered.entry.name)
		for _, line in ipairs(hovered.entry.node.sd or { }) do
			tooltip:AddLine(14, colorCodes.MAGIC .. line)
		end
		tooltip:AddSeparator(6)
		tooltip:AddLine(14, Theme.mutedCode .. "One of these for your character: DPS " .. colorPercent(hovered.entry.gain.dps) .. Theme.mutedCode .. ", hit pool " .. colorPercent(hovered.entry.gain.pool))
		tooltip:AddLine(14, Theme.mutedCode .. "Click to only show numbers that give it")
	elseif hovered.notable then
		local notable = hovered.notable
		tooltip:AddLine(16, Theme.accentCode .. notable.to.dn)
		for _, line in ipairs(notable.to.sd or { }) do
			tooltip:AddLine(14, colorCodes.MAGIC .. line)
		end
		tooltip:AddSeparator(6)
		tooltip:AddLine(14, Theme.mutedCode .. (notable.isNew and "Take " .. notable.from .. " to get it" or "Replaces " .. notable.from))
		if hovered.onClick then
			local count = self.tab.row.wanted and self.tab.row.wanted[notable.to.dn]
			tooltip:AddLine(14, Theme.mutedCode .. "Click to only show numbers that give " .. (count and "one more of these" or "this"))
		end
	elseif hovered.option and not hovered.isEntry and self.mode == "CHART" then
		local option = hovered.option
		tooltip:AddLine(16, colorCodes.UNIQUE .. option.label)
		tooltip:AddLine(16, Theme.mutedCode .. "DPS " .. colorPercent(option.gain.dps) .. Theme.mutedCode .. "   Hit pool " .. colorPercent(option.gain.pool))
		tooltip:AddLine(14, "^7" .. option.text)
	else
		return
	end
	SetDrawLayer(nil, 100)
	tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
	SetDrawLayer(nil, 0)
end

return TimelessViewClass
