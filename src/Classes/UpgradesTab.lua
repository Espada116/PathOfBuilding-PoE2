-- Path of Building
--
-- Class: Upgrades Tab
-- Finds gear and jewels on the trade site that raise the character's numbers, one slot at a time.
--
local ipairs = ipairs
local m_floor = math.floor
local m_max = math.max
local s_format = string.format
local t_insert = table.insert

local upgradeSearch = LoadModule("Modules/UpgradeSearch")
local guideGains = LoadModule("Modules/GuideGains")
local jewelOptions = LoadModule("Modules/JewelOptions")
local uniqueJewels = LoadModule("Modules/UniqueJewels")
local itemSlotHelper = LoadModule("Modules/ItemSlotHelper")
local itemArt = LoadModule("Modules/ItemArt")
local upgradeStats = LoadModule("Modules/UpgradeStats")

local margin, padding = 16, 12
local bodyTop = 152
local listWidth, rowHeight = 316, 44
-- Above the results: what's worn now and the buttons
local titleHeight = 92
local resultHeight = 62
local optionHeight = 80
local maxResults = 20
local gainCode = "^x55B36A"

---@class UpgradesTab: ControlHost, Control
local UpgradesTabClass = newClass("UpgradesTab", "ControlHost", "Control")

function UpgradesTabClass:UpgradesTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.search = upgradeSearch.New(build)
	self.tooltip = new("Tooltip"):Tooltip()
	-- What's on the right: "OVERVIEW" of all items, one "SLOT", the "STATS" to look for there, or the "CHECK" of a pasted item
	self.view = "OVERVIEW"
	local search = self.search
	local controls = self.controls

	-- What to look for
	controls.leagueLabel = new("LabelControl"):LabelControl({ "TOPLEFT", self, "TOPLEFT" }, { margin, 80, 0, 14 }, "^7League")
	controls.league = new("DropDownControl"):DropDownControl({ "LEFT", controls.leagueLabel, "RIGHT" }, { 8, 0, 180, 22 }, { "Loading..." }, function(_, league)
		if search.league ~= league then
			search.league = league
			self:ForgetResults(true)
		end
	end)
	controls.league.enabled = function()
		return search.leagues ~= nil and #search.leagues > 1
	end
	controls.budgetLabel = new("LabelControl"):LabelControl({ "LEFT", controls.league, "RIGHT" }, { 18, 0, 0, 14 }, "^7Pay at most")
	controls.budget = new("EditControl"):EditControl({ "LEFT", controls.budgetLabel, "RIGHT" }, { 8, 0, 92, 22 }, "", nil, "%D", 6, function(buf)
		local budget = tonumber(buf)
		search.budget = budget and budget > 0 and budget or nil
		self.modFlag = true
		self:ForgetResults(true)
	end)
	controls.budget:SetPlaceholder("Any")
	controls.currency = new("DropDownControl"):DropDownControl({ "LEFT", controls.budget, "RIGHT" }, { 4, 0, 124, 22 }, search.currencyList, function(_, currency)
		search.currency = currency.id
		self.modFlag = true
		if search.budget then
			self:ForgetResults(true)
		end
	end)
	controls.focusLabel = new("LabelControl"):LabelControl({ "LEFT", controls.currency, "RIGHT" }, { 18, 0, 0, 14 }, "^7I want more")
	local lastControl = controls.focusLabel
	for _, focus in ipairs(search.focusList) do
		local button = new("ButtonControl"):ButtonControl({ "LEFT", lastControl, "RIGHT" }, { lastControl == controls.focusLabel and 8 or 3, 0, 74, 22 }, focus.label, function()
			if search.focus ~= focus.id then
				search.focus = focus.id
				self.modFlag = true
				self:ForgetResults()
			end
		end)
		button.textHeight = 14
		button.locked = function()
			return search.focus == focus.id
		end
		controls["focus" .. focus.id] = button
		lastControl = button
	end
	controls.focusDAMAGE.tooltipText = "^7Ranks by your main skill's DPS. Nothing that lowers it is listed as an upgrade.\nHit pool only decides between items with about the same DPS."
	controls.focusBOTH.tooltipText = "^7A percent of DPS counts as much as a percent of hit pool"
	controls.focusSURVIVAL.tooltipText = "^7Mostly your hit pool: how much damage you can take. DPS still counts for a quarter."

	-- Doing it
	controls.signIn = new("ButtonControl"):ButtonControl({ "TOPLEFT", self, "TOPLEFT" }, { margin, 112, 210, 26 }, function()
		local left = search.signInUntil and search.signInUntil - os.time() or 0
		return left > 0 and "Waiting for your browser (" .. left .. ")" or "Sign in to Path of Exile"
	end, function()
		search:SignIn()
	end)
	controls.signIn.style = "PRIMARY"
	controls.signIn.textHeight = 16
	controls.signIn.tooltipText = "^7Opens pathofexile.com in your browser. It's the same sign-in as for importing your character."
	controls.signIn.shown = function()
		return not search:IsSignedIn()
	end
	controls.searchAll = new("ButtonControl"):ButtonControl({ "TOPLEFT", self, "TOPLEFT" }, { margin, 112, 210, 26 }, function()
		return self:IsBusy() and "Stop" or "Check every slot"
	end, function()
		if self:IsBusy() then
			search:Stop()
		else
			search:Search(search:GetRows())
		end
	end)
	controls.searchAll.textHeight = 16
	controls.searchAll.tooltipText = "^7Looks for upgrades for all your gear and jewels, one after the other. The trade site limits how fast that goes, so it can take some minutes.\nYou can use the other tabs in the meantime."
	controls.searchAll.shown = function()
		return search:IsSignedIn()
	end
	controls.searchAll.enabled = function()
		return search.league ~= nil
	end
	local function isTimeless()
		local unique = self.row and search:GetUnique(self.row)
		return unique ~= nil and unique.options == "number"
	end
	controls.advanced = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -margin, 16, 130, 22 }, "Advanced search", function()
		if isTimeless() then
			self.build.treeTab:FindTimelessJewel()
			return
		end
		search:Stop()
		self.build.itemsTab.tradeQuery:PriceItem()
	end)
	controls.advanced.textHeight = 14
	controls.advanced.tooltipText = function()
		if isTimeless() then
			return "^7The full timeless jewel finder: pick the passives you want and what each is worth, for any socket on the tree"
		end
		return "^7The full trade window: your own stat weights, required and unwanted stats, searches you paste from the trade site, and unique jewels such as Megalomaniac"
	end

	controls.check = new("ButtonControl"):ButtonControl({ "RIGHT", controls.advanced, "LEFT" }, { -6, 0, 120, 22 }, "Check an item", function()
		self.check.preferred = (self.view == "SLOT" or self.view == "STATS") and self.row or nil
		self.view = "CHECK"
	end)
	controls.check.textHeight = 14
	controls.check.tooltipText = "^7Paste an item from the game to see your numbers with it"
	controls.check.locked = function()
		return self.view == "CHECK"
	end

	-- The picked slot
	local resultsX = margin + listWidth + 14
	controls.find = new("ButtonControl"):ButtonControl({ "TOPLEFT", self, "TOPLEFT" }, { resultsX + padding, bodyTop + 58, 150, 24 }, function()
		if search:IsRanking(self.row) then
			local options = search:GetUnique(self.row).options
			return "Show best " .. (options == "number" and "numbers" or options)
		elseif self.row.option then
			return search:IsSignedIn() and "Search again" or "Search in browser"
		end
		return not search:IsSignedIn() and "Search in browser" or search:GetUnique(self.row) and "Find best copies" or "Find upgrades"
	end, function()
		if self.view == "STATS" then
			self.view = "SLOT"
			controls.resultScroll:SetOffset(0)
		end
		if self.row.option then
			search:PickOption(self.row, self.row.option)
		else
			search:Search({ self.row })
		end
	end)
	controls.find.style = "PRIMARY"
	controls.find.textHeight = 16
	controls.find.shown = function()
		return self.row ~= nil
	end
	controls.find.enabled = function()
		return (search.league ~= nil or search:IsRanking(self.row)) and self.row.state ~= "WAITING" and self.row ~= search.current
	end
	self.kindList = {
		{ label = "Regular jewels", id = "BASE", note = "Rubies, Emeralds, Sapphires and Diamonds with stats of their own" },
		{ label = "Time-Lost jewels", id = "RADIUS", note = "Jewels that make the passives around their socket better" },
	}
	for _, jewel in ipairs(uniqueJewels.list) do
		t_insert(self.kindList, { label = colorCodes.UNIQUE .. jewel.name, id = jewel.name, note = jewel.note })
	end
	controls.jewelKind = new("DropDownControl"):DropDownControl({ "LEFT", controls.find, "RIGHT" }, { 14, 0, 210, 22 }, self.kindList, function(_, kind)
		self:SetKind(kind.id)
	end)
	controls.jewelKind.width = function()
		return self.width < 1100 and 160 or 210
	end
	controls.jewelKind.shown = function()
		return self.row ~= nil and self.row.isJewel
	end
	controls.jewelKind.tooltipFunc = function(tooltip, mode, _, kind)
		tooltip:Clear()
		if mode ~= "OUT" and kind then
			tooltip:AddLine(16, "^7" .. kind.note)
		end
	end
	local takeMoreText = "Count passives I could still take"
	controls.takeMore = new("CheckBoxControl"):CheckBoxControl({ "LEFT", controls.jewelKind, "RIGHT" }, { 24 + DrawStringWidth(16, "VAR", takeMoreText), 0, 20 }, takeMoreText, function(state)
		local row = self.row
		row.takeMore = state
		row.options, row.optionsInfo, row.state = nil, nil, nil
		controls.resultScroll:SetOffset(0)
		search:Search({ row })
	end)
	controls.takeMore.tooltipText = s_format("^7Also uses up to %d more points on notables and the keystone around this socket, whichever go best with each number.\nThe gains then include what those passives give.", jewelOptions.points)
	controls.takeMore.shown = function()
		return isTimeless() and not self.row.option and not search:IsTriedOn(self.row)
	end
	controls.takeMore.enabled = function()
		return self.row ~= search.current and self.row.state ~= "WAITING"
	end
	controls.putBack = new("ButtonControl"):ButtonControl({ "LEFT", controls.find, "RIGHT" }, { 14, 0, 130, 22 }, "Put my item back", function()
		search:PutBack(self.row)
	end)
	controls.putBack.x = function()
		return self.row.isJewel and 28 + controls.jewelKind.width() or 14
	end
	controls.putBack.textHeight = 14
	controls.putBack.shown = function()
		return self.row ~= nil and search:IsTriedOn(self.row)
	end
	controls.back = new("ButtonControl"):ButtonControl({ "LEFT", controls.jewelKind, "RIGHT" }, { 14, 0, 130, 22 }, "Back to the list", function()
		search:PickOption(self.row, nil)
		controls.resultScroll:SetOffset(0)
	end)
	controls.back.x = function()
		return search:IsTriedOn(self.row) and 14 + 130 + 6 or 14
	end
	controls.back.textHeight = 14
	controls.back.shown = function()
		return self.row ~= nil and self.row.option ~= nil
	end
	controls.sort = new("DropDownControl"):DropDownControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -margin - padding, bodyTop + 59, 130, 22 }, {
		{ label = "Biggest gain", id = "GAIN" }, { label = "Best value", id = "VALUE" }, { label = "Cheapest", id = "PRICE" },
	})
	controls.sort.shown = function()
		return self.row ~= nil and self.row.better ~= nil and self.row.better[2] ~= nil
	end
	controls.sort.tooltipText = "Best value weighs the gain against the price"

	controls.stats = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -margin - padding, bodyTop + 10, 130, 24 }, function()
		return self.view == "STATS" and "Back to results" or "Choose stats"
	end, function()
		self.view = self.view == "STATS" and "SLOT" or "STATS"
		controls.resultScroll:SetOffset(0)
	end)
	controls.stats.textHeight = 14
	controls.stats.tooltipText = "^7See what every stat would do for you, tick the ones to look for, and set what an item must have"
	controls.stats.shown = function()
		return (self.view == "SLOT" or self.view == "STATS" and self.row.state ~= nil) and self.row ~= nil and upgradeStats.IsAvailable(search, self.row)
	end
	-- These are about one slot
	for _, name in ipairs({ "find", "jewelKind", "takeMore", "putBack", "back", "sort" }) do
		local control = controls[name]
		local isShown = control.shown
		control.shown = function()
			return (self.view == "SLOT" or self.view == "STATS" and name ~= "sort") and isShown()
		end
	end

	-- The buttons of each result
	for index = 1, maxResults do
		local function getResult()
			return self.row and self.row.better and self.row.better[index]
		end
		local function isShown()
			local y = self:GetResultY(index)
			return self.view == "SLOT" and getResult() ~= nil and y >= bodyTop + titleHeight - 14 and y + self:GetResultHeight() <= self.height - margin + 14
		end
		local buy = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { 0, 0, 96, 24 }, function()
			local result = getResult()
			return result.whisper and result.priceType ~= "~b/o" and "Copy message" or "Buy on site"
		end, function()
			if search:Buy(self.row, getResult()) == "WHISPER" then
				self.notice = "Copied the message to the seller. Paste it in the game's chat."
			else
				self.notice = "Opened the item on the trade site in your browser."
			end
			self.noticeUntil = GetTime() + 8000
		end)
		buy.x = function()
			return -margin - padding - (self.controls.resultScroll:IsShown() and 14 or 0)
		end
		buy.y = function()
			return self:GetResultY(index) + 18
		end
		buy.textHeight = 14
		buy.shown = isShown
		local try = new("ButtonControl"):ButtonControl({ "RIGHT", buy, "LEFT" }, { -6, 0, 72, 24 }, function()
			return search:IsTriedOn(self.row, getResult()) and "On" or "Try it on"
		end, function()
			search:TryOn(self.row, getResult())
		end)
		try.textHeight = 14
		try.tooltipText = "^7Puts it on your character here, so every page shows your numbers with it. You can put your own item back."
		try.locked = function()
			return search:IsTriedOn(self.row, getResult())
		end
		try.shown = isShown
		controls["buy" .. index], controls["try" .. index] = buy, try
	end
	-- The versions of a jewel
	for index = 1, 40 do
		local function getOption()
			return self.row and search:IsRanking(self.row) and self.row.options and self.row.options[index]
		end
		local prices = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { 0, 0, 96, 24 }, function()
			return search:IsSignedIn() and "See prices" or "Search site"
		end, function()
			search:PickOption(self.row, getOption())
			controls.resultScroll:SetOffset(0)
		end)
		prices.x = function()
			return -margin - padding - (self.controls.resultScroll:IsShown() and 14 or 0)
		end
		prices.y = function()
			return self:GetResultY(index) + 18
		end
		prices.textHeight = 14
		prices.tooltipText = function()
			local option = getOption()
			if option and option.seeds then
				return "^7A single number is seldom for sale, so this looks for this one and the next best ones together"
			end
			return "^7The cheapest copies " .. (option and option.isAny and "" or "of this version ") .. "on the trade site"
		end
		prices.enabled = function()
			return search.league ~= nil
		end
		prices.shown = function()
			local option = getOption()
			local y = self:GetResultY(index)
			return self.view == "SLOT" and not self.timeless:IsShown() and option and (option.entry ~= nil or option.isAny) and option.order > -math.huge and y >= bodyTop + titleHeight - 14 and y + optionHeight <= self.height - margin + 14
		end
		controls["prices" .. index] = prices
	end

	self.timeless = new("TimelessView"):TimelessView(self)
	self.overview = new("GearOverview"):GearOverview(self)
	self.picker = new("StatPicker"):StatPicker(self)
	self.check = new("ItemCheck"):ItemCheck(self)
	controls.listScroll = new("ScrollBarControl"):ScrollBarControl({ "TOPLEFT", self, "TOPLEFT" }, { margin + listWidth - 15, bodyTop + 1, 14, 0 }, rowHeight, "VERTICAL", true)
	controls.resultScroll = new("ScrollBarControl"):ScrollBarControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -margin - 1, bodyTop + titleHeight, 14, 0 }, resultHeight, "VERTICAL", true)
	return self
end

function UpgradesTabClass:HasSettings()
	local search = self.search
	return search.focus ~= "DAMAGE" or search.budget ~= nil or search.currency ~= "exalted"
end

function UpgradesTabClass:Load(xml)
	local search = self.search
	local attrib = xml.attrib or { }
	-- "Both" used to be the default, so in 'focus' it says nothing about what the user wants
	local wanted = attrib.rankBy or attrib.focus ~= "BOTH" and attrib.focus
	for _, focus in ipairs(search.focusList) do
		if focus.id == wanted then
			search.focus = focus.id
		end
	end
	for index, currency in ipairs(search.currencyList) do
		if currency.id == attrib.currency then
			search.currency = currency.id
			self.controls.currency.selIndex = index
		end
	end
	search.budget = tonumber(attrib.budget)
	self.controls.budget:SetText(attrib.budget or "")
	self.modFlag = false
end

function UpgradesTabClass:Save(xml)
	local search = self.search
	xml.attrib = { rankBy = search.focus, currency = search.currency, budget = search.budget and tostring(search.budget) }
end

--- Whether the main skill has no DPS that items could raise
function UpgradesTabClass:HasNoDamage()
	local output = self.build.calcsTab.mainOutput
	return (output.CombinedDPS or 0) + (output.Minion and output.Minion.CombinedDPS or 0) <= 0
end

function UpgradesTabClass:IsBusy()
	return self.search.current ~= nil or self.search.queue[1] ~= nil
end

--- What was found no longer answers the question
---@param keepOptions boolean? Whether the ranking of versions still holds
function UpgradesTabClass:ForgetResults(keepOptions)
	self.search:Stop()
	for _, row in pairs(self.search.rows) do
		row.state, row.results, row.better, row.best, row.key, row.errMsg, row.byPrice = nil, nil, nil, nil, nil, nil, nil
		row.nextResult = nil
		if not keepOptions then
			row.options, row.option, row.optionsInfo = nil, nil, nil
		end
	end
end

--- Changes what kind of jewel to look for in the picked socket: "BASE", "RADIUS" or the name of a unique
function UpgradesTabClass:SetKind(kind)
	local row = self.row
	if row.kind ~= kind then
		if row == self.search.current then
			self.search:Stop()
		end
		row.kind = kind
		row.options, row.option, row.optionsInfo = nil, nil, nil
		row.leaderKey, row.wanted = nil, nil
		row.stats, row.statsWork, row.statsKey, row.ticks, row.musts = nil, nil, nil, nil, nil
		row.state, row.results, row.better, row.best, row.key, row.errMsg, row.byPrice = nil, nil, nil, nil, nil, nil, nil
		row.nextResult = nil
		self.controls.resultScroll:SetOffset(0)
	end
end

--- What to show of a slot when it's opened
function UpgradesTabClass:GetFirstView(row)
	return not row.state and upgradeStats.IsAvailable(self.search, row) and not self.search:GetOtherSocket(row) and "STATS" or "SLOT"
end

--- Shows the results of one slot, or what to look for if there are none
function UpgradesTabClass:OpenRow(row)
	self.row = row
	self.view = self:GetFirstView(row)
	self.controls.resultScroll:SetOffset(0)
	self.controls.statScroll:SetOffset(0)
end

--- Opens this page on a jewel socket to look for timeless jewels
---@return boolean hasSocket
function UpgradesTabClass:ShowTimeless()
	local function getName(name)
		local unique = uniqueJewels.Get(name)
		return unique and unique.base == "Timeless Jewel" and name
	end
	-- Only one can be worn, so the socket that has one comes first
	local picked, name, worn
	for _, row in ipairs(self.search:GetRows()) do
		local wornName = getName(uniqueJewels.GetName(row.item))
		if row.slot.nodeId and not worn and (wornName or not picked or row == self.row) then
			picked, name, worn = row, getName(row.kind) or wornName or "Heroic Tragedy", wornName
		end
	end
	if not picked then
		return false
	end
	self:OpenRow(picked)
	self:SetKind(name)
	self.build.viewMode = "UPGRADES"
	return true
end

--- What tells copies of a unique jewel apart
local function getModLines(item)
	local lines = { }
	for _, list in ipairs({ item.enchantModLines, item.implicitModLines, item.explicitModLines }) do
		for _, modLine in ipairs(list) do
			local line = itemLib.formatModLine(modLine)
			if line and #lines < 6 then
				t_insert(lines, colorCodes.MAGIC .. StripEscapes(line):gsub("\n", " "))
			end
		end
	end
	return lines
end

--- Copies of a unique all have the same name, so their modifiers are listed instead
function UpgradesTabClass:GetResultHeight()
	local row = self.row
	if row and self.search:IsRanking(row) then
		return optionHeight
	elseif not row or not row.better or not self.search:GetUnique(row) then
		return resultHeight
	end
	local count = 1
	for _, result in ipairs(row.better) do
		result.lines = result.lines or getModLines(result.item)
		count = m_max(count, #result.lines)
	end
	return resultHeight + (count - 1) * 18
end

function UpgradesTabClass:GetResultY(index)
	return bodyTop + titleHeight + (index - 1) * self:GetResultHeight() - self.controls.resultScroll.offset
end

---@param size number Height of the text
function UpgradesTabClass.CutText(text, size, width)
	if DrawStringWidth(size, "VAR", text) <= width then
		return text
	end
	return text:sub(1, DrawStringCursorIndex(size, "VAR", text, width - 14, 0) - 1) .. "..."
end

local cutText = UpgradesTabClass.CutText

local function describeGain(gain)
	local text = guideGains.Describe(gain)
	return text and (gain.score >= 0 and gainCode or Theme.badCode) .. text or Theme.mutedCode .. "no change"
end

local function formatDPS(value)
	return formatNumSep(s_format("%.0f", value))
end

--- Total DPS now and after, and what happens to the hit pool
local function describeTotals(gain)
	if gain.oldDPS <= 0 and gain.newDPS <= 0 then
		return describeGain(gain)
	end
	local color = gain.dps >= 0.05 and gainCode or gain.dps <= -0.05 and Theme.badCode
	local text = Theme.mutedCode .. "DPS " .. formatDPS(gain.oldDPS) .. " to " .. (color or "^7") .. formatDPS(gain.newDPS)
	text = text .. (color and s_format(" (%+.1f%%)", gain.dps):gsub("%.0%%", "%%") or Theme.mutedCode .. " (no change)")
	if gain.pool >= 0.05 or gain.pool <= -0.05 then
		text = text .. Theme.mutedCode .. "    Hit pool " .. (gain.pool > 0 and gainCode or Theme.badCode) .. s_format("%+.1f%%", gain.pool):gsub("%.0%%", "%%")
	end
	if gain.tribute then
		text = text .. s_format("%s    Tribute %d", Theme.mutedCode, gain.tribute)
	end
	return text
end

--- The version at the top of the list, if there are numbers for it
local function getBestOption(row)
	for _, option in ipairs(row.options or { }) do
		if option.gain or not option.isAny then
			return option.gain and option
		end
	end
end

--- How the versions of a jewel were compared
function UpgradesTabClass:GetOptionsNote(row)
	local unique = self.search:GetUnique(row)
	if not row.option and row.optionsRevision ~= self.build.outputRevision then
		return "Your build changed since this list was made. Press the button below to make it again."
	elseif row.option and row.option.seeds then
		return "Copies with this number or the next best ones, each tried with its own number." .. (row.takeMore and " Gains include the passives to take." or "")
	elseif row.option then
		return "The cheapest copies" .. (row.option.nodes and ". Gains include taking the passives from the list." or ".")
	elseif unique.name == "Voices" then
		return "More sockets are better. What you gain depends on the jewels you put in."
	elseif unique.options == "number" then
		local info = row.optionsInfo
		if not info or not info.notables[1] then
			if not row.options[1] then
				return "You have no notable passives around this socket, so a number on this jewel would change nothing for you."
			end
			return s_format("Counts up to %d more points, spent around this socket.", jewelOptions.points)
		end
		if row.takeMore then
			return s_format("Tried numbers %d to %d, with up to %d more points spent around this socket.", info.seedMin, info.seedMax, jewelOptions.points)
		end
		local leader = info.leader
		if leader and not leader.isTaken and leader.gain.score >= 0.1 then
			return s_format("With the name %s on it, the keystone around this socket would add %s if you take it.", leader.option.key, StripEscapes(describeGain(leader.gain)))
		end
		return s_format("Tried numbers %d to %d on the %s you have around this socket.", info.seedMin, info.seedMax, info.notables[2] and #info.notables .. " notable passives" or "notable passive")
	end
	return s_format("Gains are with the best %d passives each one opens up, compared to what you have now.", unique.name == "Split Personality" and jewelOptions.startPoints or jewelOptions.points)
end

--- Whether the note is part of the list, where there's room for it at the top
function UpgradesTabClass:HasNoteInList(row)
	return self.search:GetUnique(row).options == "number" and row.options ~= nil and not self.timeless:IsShown() and row.optionsRevision == self.build.outputRevision
end

--- What the search is doing
function UpgradesTabClass:GetStatus()
	local search = self.search
	if self.noticeUntil and GetTime() < self.noticeUntil then
		return "^7" .. self.notice
	elseif not search:IsSignedIn() then
		return "^7Sign in to see prices and gains here. Without it, a search opens in your browser instead."
	elseif search.leaguesFailed then
		return Theme.badCode .. "Couldn't get the list of leagues from the trade site."
	elseif not self:IsBusy() and self:HasNoDamage() then
		return Theme.badCode .. "Your main skill does no damage by itself, so only hit pool counts. Pick another main skill at the top left."
	elseif not self:IsBusy() and self.row and search:GetUnique(self.row) and search:GetUnique(self.row).options and (self.row.options or self.row.option) and (self.row.option or not self.timeless:IsShown() and not self:HasNoteInList(self.row)) then
		return "^7" .. self:GetOptionsNote(self.row)
	elseif not self:IsBusy() and self.row and self.row.byPrice and self.row.results then
		return "^7Found none with modifiers that raise your DPS or hit pool, so these are the cheapest ones."
	elseif not self:IsBusy() then
		return Theme.mutedCode .. "Or pick one slot below."
	end
	local text = search.current and "Looking for: " .. search.current.label or "Getting ready"
	if #search.queue > 0 then
		text = text .. s_format(", then %d more", #search.queue)
	end
	if search.waitUntil and search.waitUntil > os.time() then
		text = text .. s_format(". The trade site asks to wait %d seconds.", search.waitUntil - os.time())
	end
	return "^7" .. text
end

function UpgradesTabClass:DrawList(rows, viewPort)
	local x, y, height = self.x + margin, self.y + bodyTop, self.height - bodyTop - margin
	Theme:Box(x, y, listWidth, height, "panel", "line")
	local scroll = self.controls.listScroll
	scroll.height = height - 2
	scroll:SetContentDimension((#rows + 1) * rowHeight, height - 2)
	local width = listWidth - (scroll:IsShown() and scroll.enabled and 16 or 2)
	local cursorX, cursorY = GetCursorPos()
	local inside = cursorX >= x and cursorX < x + width and cursorY >= y and cursorY < y + height
	self.hoveredRow, self.hoveredOverview = nil, false
	SetViewport(x + 1, y + 1, width, height - 2)
	local isSlot = self.view == "SLOT" or self.view == "STATS"
	-- All of them come first
	local topY = -scroll.offset
	self.hoveredOverview = inside and cursorY >= y + 1 and cursorY < y + 1 + topY + rowHeight
	if self.view == "OVERVIEW" or self.hoveredOverview then
		Theme:Set(self.view == "OVERVIEW" and "lineSoft" or "bar")
		DrawImage(nil, 0, topY, width, rowHeight - 1)
	end
	if self.view == "OVERVIEW" then
		Theme:Set("accent")
		DrawImage(nil, 0, topY, 3, rowHeight - 1)
	end
	DrawString(padding, topY + 13, "LEFT", 16, "VAR", "^7What each item gives you")
	Theme:Set("line")
	DrawImage(nil, 0, topY + rowHeight - 1, width, 1)
	for index, row in ipairs(rows) do
		local rowY = index * rowHeight - scroll.offset
		local hovered = inside and cursorY >= y + 1 + rowY and cursorY < y + 1 + rowY + rowHeight
		if hovered then
			self.hoveredRow = row
		end
		local picked = isSlot and row == self.row
		if picked or hovered then
			Theme:Set(picked and "lineSoft" or "bar")
			DrawImage(nil, 0, rowY, width, rowHeight - 1)
		end
		if picked then
			Theme:Set("accent")
			DrawImage(nil, 0, rowY, 3, rowHeight - 1)
		end
		local tag
		if row == self.search.current then
			tag = "^7Looking..."
		elseif row.state == "WAITING" then
			tag = Theme.mutedCode .. "Next up"
		elseif row.state == "FAILED" then
			tag = Theme.badCode .. "Didn't work"
		elseif getBestOption(row) and not row.results then
			local gain = getBestOption(row).gain
			tag = gain.score >= 0.1 and describeGain(gain) or Theme.mutedCode .. "Nothing better"
		elseif row.best then
			tag = describeGain(row.best.gain)
		elseif row.results then
			tag = Theme.mutedCode .. "Nothing better"
		elseif not row.item then
			tag = Theme.badCode .. "Empty"
		end
		if row.item then
			itemArt.DrawItem(row.item, padding - 4, rowY + 3, 36, rowHeight - 7)
		end
		local textX = padding + 40
		DrawString(textX, rowY + 5, "LEFT", 14, "VAR", Theme.mutedCode .. row.label)
		if tag then
			DrawString(width - 8, rowY + 5, "RIGHT_X", 14, "VAR", tag)
		end
		DrawString(textX, rowY + 21, "LEFT", 16, "VAR", row.item and colorCodes[row.item.rarity] .. cutText(row.item.name, 16, width - textX - 8) or Theme.mutedCode .. "Nothing")
	end
	SetViewport()
end

--- Tells what to do or what happened, where the results go
function UpgradesTabClass:GetMessage(row)
	local search = self.search
	if row == search.current then
		if self.search:IsRanking(row) and search:GetUnique(row).options == "number" then
			return s_format("Trying every number on your character... %d%%", ((row.optionIndex or 1) - 1) / (row.optionCount or 1) * 100)
		end
		return self.search:IsRanking(row) and s_format("Trying version %d of %d on your character...", row.optionIndex or 1, row.optionCount or 1) or row.state == "WEIGHTS" and "Working out which stats help you most..." or "Searching the trade site..."
	elseif row.state == "WAITING" then
		return "This one is in line."
	elseif row.state == "FAILED" then
		return row.errMsg
	elseif row.state == "OPENED" and row.option then
		return "The search for this version is open in your browser."
	elseif row.state == "OPENED" then
		return "The search is open in your browser, with the stats that help you most at the top."
	elseif row.results and not row.results[1] then
		return search.budget and "Nothing found for this price. Try to pay a bit more." or "Nothing found."
	elseif row.results and not row.better then
		return "Trying them on your character..."
	elseif row.results and not row.better[1] then
		return s_format("None of the %d best matches beats what you have.%s", #row.results, search.budget and " Try to pay a bit more." or "")
	elseif not row.results then
		local other = search:GetOtherSocket(row)
		if other then
			return search:GetOtherSocketNote(row, other)
		elseif search:IsRanking(row) then
			return not row.options and (search:GetUnique(row).options == "number" and "Tries every number that this jewel can have on your passives around this socket. You can then see what's for sale." or "Ranks the versions of this jewel for your build. You can then see prices for each.") or nil
		elseif search:GetUnique(row) then
			return "Finds the copies on sale that are best for your build, and tries each one in this socket."
		end
		return row.isJewel and "Finds jewels with the stats that help you most, and tries each one in this socket."
			or "Finds items with the stats that help you most, and tries each one on your character."
	end
end

--- The passives to take with a version, and what they do
function UpgradesTabClass:AddOptionTooltip(option)
	if option.notables then
		self.tooltip:Clear()
		if option.isSame then
			self.tooltip:AddLine(16, "^7This is number " .. option.key .. ". The others listed give the same ones that matter to your numbers.")
			self.tooltip:AddSeparator(6)
		end
		for _, notable in ipairs(option.notables) do
			self.tooltip:AddLine(16, Theme.mutedCode .. (notable.isNew and "Take " or "") .. notable.from .. ((notable.isNew and ", which" or "") .. " becomes ") .. Theme.accentCode .. notable.to.dn)
			for _, line in ipairs(notable.to.sd or { }) do
				self.tooltip:AddLine(14, colorCodes.MAGIC .. line)
			end
			self.tooltip:AddSeparator(6)
		end
		return
	end
	local nodes = { }
	for node in pairs(option.nodes) do
		t_insert(nodes, node)
	end
	table.sort(nodes, function(a, b)
		if (a.type == "Normal") ~= (b.type == "Normal") then
			return b.type == "Normal"
		elseif a.dn ~= b.dn then
			return a.dn < b.dn
		end
		return tostring(a.id) < tostring(b.id)
	end)
	self.tooltip:Clear()
	for _, node in ipairs(nodes) do
		self.tooltip:AddLine(16, (node.type == "Normal" and "^7" or Theme.accentCode) .. node.dn)
		for _, line in ipairs(node.sd or { }) do
			self.tooltip:AddLine(14, colorCodes.MAGIC .. line)
		end
		self.tooltip:AddSeparator(6)
	end
end

function UpgradesTabClass:DrawOptions(options, x, y, width)
	local scroll = self.controls.resultScroll
	scroll:SetContentDimension(#options * optionHeight, scroll.height)
	SetViewport(x + 1, y + titleHeight, width - 2, scroll.height)
	local textWidth = width - padding * 2 - 96 - 20
	local cursorX, cursorY = GetCursorPos()
	local areaY = y + titleHeight
	local note = self:HasNoteInList(self.row) and self:GetOptionsNote(self.row)
	if note and not options[1] then
		DrawString(padding, 8, "LEFT", 16, "VAR", "^7" .. note)
	end
	for index, option in ipairs(options) do
		local top = (index - 1) * optionHeight - scroll.offset
		if top > -optionHeight and top < scroll.height then
			Theme:Set("lineSoft")
			DrawImage(nil, padding, top, width - padding * 2, 1)
			if cursorX >= x and cursorX < x + padding + textWidth and cursorY >= areaY and cursorY < areaY + scroll.height and cursorY >= areaY + top and cursorY < areaY + top + optionHeight then
				self.hoveredItem = { option = option, x = x + padding, y = areaY + top, width = textWidth, height = optionHeight }
			end
			local label = colorCodes.UNIQUE .. option.label
			local worn = self.row.item
			local isWorn = worn and worn.title == self.row.kind
			if isWorn and option.seeds then
				isWorn = isValueInArray(option.seeds, worn.jewelData and worn.jewelData.conqueredBy and worn.jewelData.conqueredBy.id)
			elseif isWorn then
				isWorn = worn.raw:find(option.label, 1, true)
			end
			if isWorn then
				label = label .. Theme.mutedCode .. "  (the one you have)"
			end
			DrawString(padding, top + 10, "LEFT", 16, "VAR", label)
			DrawString(padding, top + 29, "LEFT", 16, "VAR", "^7" .. cutText(option.text or "", 16, textWidth))
			if option.gain then
				DrawString(padding, top + 51, "LEFT", 16, "VAR", describeTotals(option.gain))
			elseif option.isAny and note then
				DrawString(padding, top + 51, "LEFT", 16, "VAR", Theme.mutedCode .. cutText(note, 16, textWidth))
			end
		end
	end
	SetViewport()
end

function UpgradesTabClass:DrawResults(rows)
	local x = self.x + margin + listWidth + 14
	local y, width, height = self.y + bodyTop, self.x + self.width - margin - x, self.height - bodyTop - margin
	Theme:Box(x, y, width, height, "panel", "line")
	self.hoveredItem = nil
	local row = self.row
	local scroll = self.controls.resultScroll
	scroll.height = height - titleHeight - 1
	self.timeless.hovered, self.picker.hovered = nil, nil
	if self.view == "OVERVIEW" then
		self.overview:Draw(rows, x, y, width, height)
		return
	elseif self.view == "CHECK" then
		scroll:SetContentDimension(0, 1)
		self.check:Draw(x, y, width, height)
		return
	end
	if not row then
		scroll:SetContentDimension(0, 1)
		return
	end
	local better = self.search:GetBetter(row, self.controls.sort:GetSelValueByKey("id"), 25)
	local unique = self.search:GetUnique(row)
	local resultHeight = self:GetResultHeight()
	scroll:SetContentDimension(#better * resultHeight, scroll.height)
	DrawString(x + padding, y + 10, "LEFT", 20, Theme.headingFont, Theme.headingCode .. row.label .. (row.option and "^7  " .. row.option.label or ""))
	local worn = self.search:IsTriedOn(row) and "Trying on: " or "You have: "
	DrawString(x + padding, y + 34, "LEFT", 16, "VAR", "^7" .. worn .. (row.item and colorCodes[row.item.rarity] .. row.item.name or Theme.mutedCode .. "nothing"))
	local message = self:GetMessage(row)
	-- Trying a number on doesn't change what the numbers do
	if row.sameOptions and row.optionsRevision ~= self.build.outputRevision then
		row.optionsRevision, row.sameOptions = self.build.outputRevision, nil
	end
	if self.view == "STATS" then
		scroll:SetContentDimension(0, 1)
		self.picker:Draw(x, y, width, height)
		return
	end
	if self.timeless:IsShown() then
		scroll:SetContentDimension(0, 1)
		self.timeless:Draw(x, y, width, height)
		return
	end
	if row.options and self.search:IsRanking(row) and row ~= self.search.current then
		self:DrawOptions(row.options, x, y, width)
		return
	end
	if message then
		DrawString(x + padding, y + titleHeight + 8, "LEFT", 16, "VAR", (row.state == "FAILED" and Theme.badCode or "^7") .. message)
	end
	if not better[1] then
		return
	end

	local cursorX, cursorY = GetCursorPos()
	local areaY, areaHeight = y + titleHeight, scroll.height
	SetViewport(x + 1, areaY, width - 2, areaHeight)
	for index, result in ipairs(better) do
		local top = (index - 1) * resultHeight - scroll.offset
		Theme:Set("lineSoft")
		DrawImage(nil, padding, top, width - padding * 2, 1)
		local textWidth = width - padding * 2 - 72 - 96 - 6 - 20
		local price = result.amount and result.amount .. " " .. result.currency or "no price"
		local priceWidth = DrawStringWidth(16, "VAR", price) + 14
		if unique then
			for lineIndex, line in ipairs(result.lines) do
				DrawString(padding, top + 10 + (lineIndex - 1) * 18, "LEFT", 16, "VAR", cutText(line, 16, lineIndex == 1 and textWidth - priceWidth or textWidth))
			end
		else
			DrawString(padding, top + 10, "LEFT", 16, "VAR", colorCodes[result.item.rarity] .. cutText(result.item.name, 16, textWidth - priceWidth))
		end
		DrawString(padding + textWidth, top + 10, "RIGHT_X", 16, "VAR", colorCodes.CURRENCY .. price)
		local line = describeTotals(result.gain)
		if result.gain.short then
			line = line .. "   " .. Theme.badCode .. "needs " .. table.concat(result.gain.short, ", ")
		end
		DrawString(padding, top + resultHeight - 29, "LEFT", 16, "VAR", line)
		if cursorX >= x and cursorX < x + padding + textWidth and cursorY >= areaY and cursorY < areaY + areaHeight and cursorY >= areaY + top and cursorY < areaY + top + resultHeight then
			self.hoveredItem = { item = result.item, x = x + padding, y = areaY + top, width = textWidth, height = resultHeight }
		end
	end
	SetViewport()
end

function UpgradesTabClass:Draw(viewPort, inputEvents)
	self.x = viewPort.x
	self.y = viewPort.y
	self.width = viewPort.width
	self.height = viewPort.height
	local search = self.search
	local controls = self.controls

	search:FetchLeagues()
	if search:IsSignedIn() and not self.ratesRequested then
		self.ratesRequested = true
		search:FetchRates()
	end
	if search.leagues and controls.league.list ~= search.leagues then
		controls.league:SetList(search.leagues)
	end
	if search.league then
		controls.league.selIndex = isValueInArray(search.leagues, search.league) or 1
	end
	local rows = search:GetRows()
	if not isValueInArray(rows, self.row) then
		self.row = rows[1]
	end
	if self.row and self.row.isJewel then
		controls.jewelKind:SelByValue(self.row.kind, "id")
		controls.takeMore.state = self.row.takeMore == true
	end

	local clicked = false
	self:ProcessControlsInput(inputEvents, viewPort)
	for _, event in ipairs(inputEvents) do
		if event.type == "KeyDown" and event.key == "LEFTBUTTON" and not controls.league.dropped and not controls.currency.dropped then
			clicked = true
		elseif event.type == "KeyDown" and event.key == "v" and IsKeyDown("CTRL") then
			self.check.preferred = (self.view == "SLOT" or self.view == "STATS") and self.row or nil
			self.check:Paste(Paste())
		elseif event.type == "KeyUp" and isMouseInRegion(viewPort) then
			local scroll = GetCursorPos() < self.x + margin + listWidth and controls.listScroll or self.view == "STATS" and controls.statScroll or controls.resultScroll
			if scroll == controls.resultScroll and self.timeless:IsShown() then
				scroll = GetCursorPos() < self.timeless.x + self.timeless.detailX and controls.timelessScroll or controls.detailScroll
			end
			if scroll:IsScrollDownKey(event.key) then
				scroll:Scroll(1)
			elseif scroll:IsScrollUpKey(event.key) then
				scroll:Scroll(-1)
			end
		end
	end

	main:DrawBackground(viewPort)
	DrawString(self.x + margin, self.y + 14, "LEFT", 24, Theme.headingFont, Theme.headingCode .. "Find upgrades")
	DrawString(self.x + margin, self.y + 46, "LEFT", 16, "VAR", "^7See which of your items gives you least, then search the official trade site for one that raises your numbers.")
	DrawString(self.x + margin + 222, self.y + 117, "LEFT", 16, "VAR", self:GetStatus())
	self:DrawList(rows, viewPort)
	-- Without results, or after they were cleared by a change above, there's only what to look for
	if self.row and (self.view == "SLOT" and not self.row.state or self.view == "STATS" and not upgradeStats.IsAvailable(search, self.row)) then
		self.view = self:GetFirstView(self.row)
	end
	if clicked and not main.popups[1] then
		if self.hoveredOverview then
			self.view = "OVERVIEW"
			controls.resultScroll:SetOffset(0)
		elseif self.hoveredRow then
			self:OpenRow(self.hoveredRow)
		end
	end
	self:DrawResults(rows)
	self:DrawControls(viewPort)

	if clicked and self.view == "STATS" and not main.popups[1] and not controls.mustAdd.dropped and not controls.jewelKind.dropped then
		self.picker:Click()
	end
	if main.popups[1] or controls.mustAdd.dropped or controls.league.dropped or controls.currency.dropped or controls.sort.dropped or controls.jewelKind.dropped
		or controls.timelessName.dropped then
		return
	end
	if self.view == "STATS" and self.picker.hovered and self.picker.hovered.needsTooltip then
		SetDrawLayer(nil, 100)
		self.picker:DrawTooltip(self.tooltip, viewPort)
		SetDrawLayer(nil, 0)
		return
	end
	if self.timeless.hovered or self.timeless.dragX then
		self.timeless:DrawTooltip(self.tooltip, viewPort)
		self.timeless:ProcessInput(inputEvents)
		return
	end
	local hovered = self.hoveredItem
	if hovered and hovered.option then
		if hovered.option.notables or hovered.option.nodes and next(hovered.option.nodes) then
			SetDrawLayer(nil, 100)
			self:AddOptionTooltip(hovered.option)
			self.tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
			SetDrawLayer(nil, 0)
		end
	elseif hovered then
		SetDrawLayer(nil, 100)
		self.tooltip:Clear()
		self.build.itemsTab:AddItemTooltip(self.tooltip, hovered.item, hovered.slot or self.row.slot)
		self.tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
		SetDrawLayer(nil, 0)
	elseif self.hoveredRow and self.hoveredRow.slot.nodeId then
		-- Where on the tree this socket is
		local size = 240
		local cursorY = select(2, GetCursorPos())
		itemSlotHelper.DrawViewer(self.build.itemsTab, self.hoveredRow.slot.nodeId, self.x + margin + listWidth + 6, m_floor(math.max(self.y + 8, math.min(cursorY - size / 2, self.y + self.height - size - 8))), size, size)
	end
end

return UpgradesTabClass
