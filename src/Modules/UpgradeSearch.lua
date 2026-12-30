-- Path of Building
--
-- Module: Upgrade Search
-- Finds items on the official trade site for a slot, and works out what each of them would do for the character.
-- The searches themselves are made by TradeQueryGenerator and TradeQueryRequests.
--
local ipairs = ipairs
local pairs = pairs
local m_huge = math.huge
local s_format = string.format
local t_insert = table.insert
local t_remove = table.remove
local t_sort = table.sort

local dkjson = require "dkjson"
local tradeHelpers = require("Classes.TradeHelpers")

local uniqueJewels = LoadModule("Modules/UniqueJewels")
local jewelOptions = LoadModule("Modules/JewelOptions")
local upgradeStats = LoadModule("Modules/UpgradeStats")

local realm = "poe2"
-- Items looked at for each search
local itemsPerSearch = 20
-- The trade site refuses searches with many more stats than this
local maxNumberFilters = 24

---@class UpgradeSearch
local UpgradeSearch = { }
UpgradeSearch.__index = UpgradeSearch

--- What counts, by focus: how much a percent of damage and a percent of hit pool are worth.
--- With 'keepDPS' something that lowers damage is never an upgrade.
UpgradeSearch.focusList = {
	{ id = "DAMAGE", label = "Damage", dps = 10, pool = 1, keepDPS = true },
	{ id = "BOTH", label = "Both", dps = 1, pool = 1 },
	{ id = "SURVIVAL", label = "Survival", dps = 0.25, pool = 1 },
}

UpgradeSearch.currencyList = {
	{ label = "Exalted Orbs", id = "exalted" },
	{ label = "Divine Orbs", id = "divine" },
	{ label = "Chaos Orbs", id = "chaos" },
}

function UpgradeSearch.New(build)
	return setmetatable({
		build = build,
		focus = "DAMAGE",
		currency = "exalted",
		leagues = nil,
		-- By slot name
		rows = { },
		queue = { },
	}, UpgradeSearch)
end

function UpgradeSearch:GetTrade()
	return self.build.itemsTab.tradeQuery
end

function UpgradeSearch:GetFocus()
	for _, focus in ipairs(self.focusList) do
		if focus.id == self.focus then
			return focus
		end
	end
	return self.focusList[1]
end

function UpgradeSearch:IsSignedIn()
	return main.api ~= nil and main.api.authToken ~= nil
end

--- The slots to find items for, in the order of the Items tab. Results stay with their row.
---@return table[] rows
function UpgradeSearch:GetRows()
	local itemsTab = self.build.itemsTab
	local list = { }
	local function add(slot, label, isJewel)
		local item = itemsTab.items[slot.selItemId]
		local row = self.rows[slot.slotName]
		if not row then
			row = { slotName = slot.slotName, isJewel = isJewel }
			self.rows[slot.slotName] = row
		end
		row.slot, row.label, row.item = slot, label, item
		if isJewel and not row.kind then
			local worn = uniqueJewels.GetName(item)
			row.kind = worn and not uniqueJewels.Get(worn).options and worn or item and item.baseName and item.baseName:match("^Time%-Lost") and "RADIUS" or "BASE"
		end
		t_insert(list, row)
	end
	for _, slot in ipairs(itemsTab.orderedSlots) do
		local name = slot.slotName
		if not slot.nodeId and slot:IsShown() then
			if name:match("Jewel Socket") then
				add(slot, slot.parentSlot.label .. ", " .. slot.label:gsub("#", ""), true)
			elseif itemsTab.items[slot.selItemId] or not name:match("^Weapon 2") then
				local item = itemsTab.items[slot.selItemId]
				local _, category = tradeHelpers.getTradeCategory(name, item)
				-- Flasks and charms hardly show in the numbers, so searching for them would find nothing
				if category and not name:match("Flask") then
					add(slot, name:gsub("Weapon 1.*", "Main hand"):gsub("Weapon 2.*", "Off hand"), false)
				end
			end
		end
	end
	-- The Items tab only looks up its sockets when it's drawn
	local sockets = { }
	for nodeId in pairs(itemsTab.sockets) do
		if self.build.spec.allocNodes[nodeId] then
			t_insert(sockets, nodeId)
		end
	end
	t_sort(sockets)
	for index, nodeId in ipairs(sockets) do
		add(itemsTab.sockets[nodeId], "Jewel socket " .. index, true)
	end
	return list
end

--- The unique jewel that a row looks for copies of
---@return table? jewel From UniqueJewels
function UpgradeSearch:GetUnique(row)
	return row.kind and uniqueJewels.Get(row.kind)
end

--- Whether a row first has to find out which version of its jewel is best. That needs no trade site.
function UpgradeSearch:IsRanking(row)
	local unique = self:GetUnique(row)
	return unique ~= nil and unique.options ~= nil and not row.option
end

--- Another socket that already has the unique jewel that a row looks for. All of these can only be worn once,
--- and of the timeless jewels only one at all.
---@return table? row
function UpgradeSearch:GetOtherSocket(row)
	local unique = self:GetUnique(row)
	if not unique then
		return
	end
	for _, other in ipairs(self:GetRows()) do
		local worn = other ~= row and other.isJewel and uniqueJewels.Get(uniqueJewels.GetName(other.item))
		if worn and (worn == unique or worn.base == "Timeless Jewel" and unique.base == "Timeless Jewel") then
			return other
		end
	end
end

function UpgradeSearch:GetOtherSocketNote(row, other)
	local name = uniqueJewels.GetName(other.item)
	return s_format("You already have %s in %s, and you can only wear one%s. Pick that socket to find a better one.", name == row.kind and "it" or name, other.label, name == row.kind and "" or " timeless jewel")
end

--- The league to search in: the character's, unless another one was picked
function UpgradeSearch:PickLeague()
	if not self.leagues then
		return
	end
	if self.league and isValueInArray(self.leagues, self.league) then
		return
	end
	-- Trading happens in the league without "SSF"
	local own = (self.build.importTab.lastLeague or ""):gsub("^SSF ", ""):gsub("^HC SSF ", "HC ")
	self.league = isValueInArray(self.leagues, own) and own or self.leagues[1]
end

function UpgradeSearch:FetchLeagues()
	if self.leaguesRequested then
		return
	end
	self.leaguesRequested = true
	self:GetTrade().tradeQueryRequests:FetchLeagues(realm, function(leagues, errMsg)
		if errMsg then
			-- Try again the next time it matters
			self.leaguesRequested = false
			self.leaguesFailed = true
		else
			self.leaguesFailed = false
		end
		self.leagues = leagues
		self:PickLeague()
	end)
end

--- Prices of currencies, to sort by price
function UpgradeSearch:FetchRates()
	local trade = self:GetTrade()
	trade.pbRealm = realm
	trade:PullCXData()
end

function UpgradeSearch:GetDivines(result)
	local rates = self:GetTrade().pbCurrencyConversion[realm]
	local rate = rates and rates[self.league] and rates[self.league][result.currency]
	return rate and result.amount and result.amount * rate
end

--- Works through whatever is going on. To be called every frame.
function UpgradeSearch:OnFrame()
	if self.ranking then
		self:ContinueRanking()
	elseif self.statsRow then
		if upgradeStats.Update(self, self.statsRow, 25) then
			local row = self.statsRow
			self.statsRow = nil
			self:Generate(row, upgradeStats.GetQueryOptions(row))
		end
	elseif self.generator then
		self.generator:OnFrame()
	end
	self:GetTrade().tradeQueryRequests:ProcessQueue(function(seconds)
		self.waitUntil = os.time() + seconds
	end)
	if self.waitUntil and os.time() >= self.waitUntil then
		self.waitUntil = nil
	end
	if not self.current and self.queue[1] and (self:IsRanking(self.queue[1]) or not self.validating and self.league) then
		self:Begin(t_remove(self.queue, 1))
	end
end

--- Adds rows to the line
function UpgradeSearch:Search(rows)
	for _, row in ipairs(rows) do
		if row ~= self.current and not isValueInArray(self.queue, row) then
			row.state = "WAITING"
			row.errMsg = nil
			t_insert(self.queue, row)
		end
	end
	-- Keeps going while another tab is open
	main.onFrameFuncs["UpgradeSearch"] = function()
		if main.mode ~= "BUILD" or self.build.upgradesTab.search ~= self then
			main.onFrameFuncs["UpgradeSearch"] = nil
			return
		end
		self:OnFrame()
	end
	if self:IsSignedIn() then
		self.validating = true
		main.api:ValidateAuth(function(valid, updateSettings)
			self.validating = false
			if updateSettings then
				self:SaveSignIn()
			end
			if not valid then
				main.api:ResetDetails()
				local row = self.current or self.queue[1]
				self:Stop()
				if row then
					row.state, row.errMsg = "FAILED", "Path of Exile wants you to sign in again."
				end
			end
		end)
	end
end

function UpgradeSearch:SaveSignIn()
	main.lastToken = main.api.authToken
	main.lastRefreshToken = main.api.refreshToken
	main.tokenExpiry = main.api.tokenExpiry
	main:SaveSettings()
end

--- Opens the Path of Exile sign-in page in the browser
function UpgradeSearch:SignIn()
	self.signInUntil = os.time() + 60
	main.api:FetchAuthToken(function()
		self.signInUntil = nil
		if self:IsSignedIn() then
			self:SaveSignIn()
		end
	end)
end

function UpgradeSearch:Stop()
	for _, row in ipairs(self.queue) do
		row.state = row.results and "DONE" or nil
	end
	self.queue = { }
	self.ranking = nil
	self.statsRow = nil
	if self.current then
		self.current.state = self.current.results and "DONE" or nil
		self.current = nil
	end
	if self.generator then
		self.generator.calcContext = { }
	end
	-- Answers to what was already asked are ignored
	self.runId = (self.runId or 0) + 1
end

function UpgradeSearch:Finish(row, errMsg)
	row.state = errMsg and "FAILED" or "DONE"
	row.errMsg = errMsg
	self.current = nil
	-- What stops one search stops the others too
	if errMsg and row.stopsAll then
		row.stopsAll = nil
		self:Stop()
		row.state = "FAILED"
	end
end

function UpgradeSearch:GetStatWeights()
	local focus = self:GetFocus()
	return {
		{ stat = "FullDPS", label = "Full DPS", weightMult = focus.dps },
		{ stat = "TotalEHP", label = "Effective Hit Pool", weightMult = focus.pool },
	}
end

function UpgradeSearch:GetGenerator()
	if not self.generator then
		self.generator = new("TradeQueryGenerator"):TradeQueryGenerator(self:GetTrade())
	end
	return self.generator
end

function UpgradeSearch:Begin(row)
	self.current = row
	self.runId = (self.runId or 0) + 1
	local runId = self.runId
	row.state = "WEIGHTS"
	row.results = nil
	row.key = nil
	local unique = self:GetUnique(row)
	local other = self:GetOtherSocket(row)
	row.byPrice = false
	if other then
		self:Finish(row, self:GetOtherSocketNote(row, other))
		return
	end
	if self:IsRanking(row) then
		row.options, row.optionsInfo = nil, nil
		self.ranking = coroutine.create(function()
			local calcFunc, base = self:GetCalculator(row)
			return jewelOptions.Rank(self.build, calcFunc, base, row, unique, uniqueJewels.GetOptions(unique.name), function(base, output)
				return self:Measure(base, output)
			end, self:GetNodeScores(row))
		end)
		return
	end
	if row.option then
		row.byPrice = true
		self:Send(row, self:GetOptionQuery(unique, row.option, row.options), runId)
		return
	end
	if not unique and upgradeStats.IsAvailable(self, row) then
		self.statsRow = row
		return
	end
	self:Generate(row, { })
end

--- Makes the search and sends it
---@param choice table What the user picked, from UpgradeStats
function UpgradeSearch:Generate(row, choice)
	local generator = self:GetGenerator()
	local unique = self:GetUnique(row)
	local runId = self.runId
	generator.lastMaxPrice = self.budget
	generator.lastMaxPriceTypeIndex = nil
	-- No use for items that can't be worn yet
	generator.lastMaxLevel = self.build.characterLevel
	generator.tradeTypeIndex = 1
	generator.requesterContext = row
	generator.requesterCallback = function(_, query, errMsg)
		if runId ~= self.runId then
			return
		end
		if errMsg and unique then
			-- No copy is better than another, as far as the numbers show
			self:SendByPrice(row, query, runId)
			return
		elseif errMsg and not (row.musts and row.musts[1]) then
			self:Finish(row, choice.modWeights and row.ticks and "Tick at least one stat to search for." or "No stat on this slot would raise your numbers. Try another focus above.")
			return
		end
		if errMsg then
			-- Nothing to sort by except the price
			t_remove(query.stats, 1)
			row.byPrice = true
		end
		upgradeStats.AddProperties(row, query)
		-- The generator knows its currencies by place in a list
		if self.budget then
			query.filters.trade_filters.filters.price.option = self.currency
		end
		self:Send(row, query, runId)
	end
	generator:StartQuery(row.slot, {
		quiet = true,
		statWeights = self:GetStatWeights(),
		includeCorrupted = true,
		includeMirrored = true,
		includeRunes = false,
		jewelType = row.isJewel and not unique and (row.kind == "RADIUS" and "Radius" or "Base") or nil,
		special = unique and { itemName = unique.name, itemType = unique.base, modData = uniqueJewels.GetModData(unique.name) },
		-- The best copies on sale, also if they aren't better than what the character wears
		minWeight = choice.minWeight or unique and (not unique.downsides and 0.1),
		modWeights = choice.modWeights,
		requiredMods = choice.requiredMods,
	})
	if not generator.calcContext.co then
		self:Finish(row, "The trade site can't search for this kind of item by stats.")
	end
end

function UpgradeSearch:ContinueRanking()
	local row = self.current
	local ok, options, info = coroutine.resume(self.ranking)
	if not ok then
		self.ranking = nil
		self:Finish(row, "Couldn't compare the versions of this jewel.")
		if launch.devMode then
			error(options)
		end
	elseif coroutine.status(self.ranking) == "dead" then
		self.ranking = nil
		row.options, row.optionsInfo = options, info
		row.optionsRevision = self.build.outputRevision
		self:Finish(row)
	end
end

--- What single passives are worth to the character without the jewel in a socket. Kept until the build changes.
function UpgradeSearch:GetNodeScores(row)
	local key = self.build.outputRevision .. ":" .. self.focus .. ":" .. row.slotName
	if self.nodeScoresKey ~= key then
		self.nodeScoresKey, self.nodeScores = key, { }
	end
	return self.nodeScores
end

--- The stats to search for the numbers of a timeless jewel: those of the version, and of the ones listed after it for
--- as many as fit, because a single number is seldom for sale. Without a keystone around, any name on the jewel will do.
local function getNumberFilters(unique, option, options)
	local filters, seeds = { }, { }
	local entries = option.entries
	if not entries then
		entries = { }
		for _, version in ipairs(uniqueJewels.GetOptions(unique.name)) do
			t_insert(entries, version.entry)
		end
	end
	if option.isPicked then
		options = { option }
	end
	for index = isValueInArray(options, option), #options do
		for _, seed in ipairs(options[index].seeds) do
			if #filters + #entries > maxNumberFilters then
				return filters, seeds
			end
			t_insert(seeds, seed)
			for _, entry in ipairs(entries) do
				t_insert(filters, { id = entry.id, value = { min = seed, max = seed } })
			end
		end
	end
	return filters, seeds
end

--- Asks for the cheapest copies of one version of a unique jewel
---@param options table[]? The list that the version is from
function UpgradeSearch:GetOptionQuery(unique, option, options)
	local filters = { }
	if self.budget then
		filters.trade_filters = { filters = { price = { option = self.currency, max = self.budget } } }
	end
	local stats = { type = "and", filters = { } }
	if option.seeds then
		stats = { type = "count", filters = getNumberFilters(unique, option, options), value = { min = 1 } }
	elseif not option.isAny then
		stats.filters[1] = { id = option.entry.id, value = option.value }
	end
	return {
		name = unique.name,
		type = unique.base,
		status = { option = "securable" },
		filters = next(filters) and filters or nil,
		stats = { stats },
	}
end

--- Puts several numbers together, to look for all of them at once
---@param picked table[] Versions with seeds
---@return table option
---@return integer count How many numbers fit into one search
function UpgradeSearch.JoinOptions(unique, picked)
	local joined = { isPicked = true, seeds = { }, label = #picked .. " numbers picked", notables = { }, entries = { } }
	-- One of each before the second of any, because there may not be room for all
	local place, isMore = 1, true
	while isMore do
		isMore = false
		for _, option in ipairs(picked) do
			if option.seeds[place] then
				isMore = true
				t_insert(joined.seeds, option.seeds[place])
			end
		end
		place = place + 1
	end
	local isAdded = { }
	for _, option in ipairs(picked) do
		if not option.entries then
			joined.entries = nil
			break
		end
		for _, entry in ipairs(option.entries) do
			if not isAdded[entry] then
				isAdded[entry] = true
				t_insert(joined.entries, entry)
			end
		end
	end
	local _, seeds = getNumberFilters(unique, joined, nil)
	return joined, #seeds
end

--- Goes on to the copies of one version that are for sale, or with nil back to the list of versions
function UpgradeSearch:PickOption(row, option)
	if row == self.current then
		self:Stop()
	end
	row.option = option
	row.state, row.results, row.better, row.best, row.key, row.errMsg, row.byPrice = nil, nil, nil, nil, nil, nil, nil
	row.nextResult = nil
	if option then
		self:Search({ row })
	end
end

--- Looks for the cheapest copies of a unique jewel, when none has stats that help
function UpgradeSearch:SendByPrice(row, query, runId)
	row.byPrice = true
	query.stats = { { type = "and", filters = { } } }
	self:Send(row, query, runId)
end

function UpgradeSearch:Send(row, query, runId, swapped)
	local trade = self:GetTrade()
	local requests = trade.tradeQueryRequests
	if not self:IsSignedIn() then
		-- The trade site only answers programs of players who signed in, but the browser can always open a search
		local url = requests:buildUrl(trade.hostName .. "trade2/search", realm, self.league) .. "/" .. tradeHelpers.B64GzipEncode(dkjson.encode(query))
		row.url = url
		OpenURL(url)
		self:Finish(row)
		row.state = "OPENED"
		return
	end
	row.state = "SEARCHING"
	requests.maxFetchPerSearch = itemsPerSearch
	local queryText = dkjson.encode({ query = query, sort = row.byPrice and { price = "asc" } or { ["statgroup.0"] = "desc" } })
	local search = row.byPrice and requests.SearchWithQuery or requests.SearchWithQueryWeightAdjusted
	search(requests, realm, self.league, queryText, function(items, errMsg, finalQuery)
		if runId ~= self.runId then
			return
		end
		if errMsg then
			if errMsg:match("No Matching Results") then
				if row.kind == "Megalomaniac" and not row.byPrice and not swapped then
					-- The trade site has two stats for each notable, one for enchantments. Without any match it has to be the other.
					for _, filter in ipairs(query.stats[1].filters) do
						filter.id = filter.id:gsub("^%a+", { enchant = "explicit", explicit = "enchant" })
					end
					self:Send(row, query, runId, true)
					return
				elseif self:GetUnique(row) and not row.byPrice then
					self:SendByPrice(row, query, runId)
					return
				end
				row.results = { }
				self:Finish(row)
				return
			end
			if errMsg:match("40[13]") or errMsg:match("uthoriz") then
				main.api:ResetDetails()
				row.stopsAll = true
				errMsg = "Path of Exile wants you to sign in again."
			else
				errMsg = "The trade site didn't answer as expected: " .. errMsg:gsub("%s+$", "")
			end
			self:Finish(row, errMsg)
			return
		end
		row.query = finalQuery or queryText
		row.results = trade:PrepareItems(trade:FilterToSafeItems(items, row.slotName), row.slotName, "Copy Current", "Copy Current")
		self:Finish(row)
	end, {
		keepWeight = row.kind ~= nil and self:GetUnique(row) ~= nil,
		callbackQueryId = function(queryId)
			row.url = requests:buildUrl(trade.hostName .. "trade2/search", realm, self.league, queryId)
		end,
	})
end

local function getDPS(output)
	return data.powerStatList.GetFromOutput(output, { stat = "FullDPS" }, true)
end

local function getPercent(base, output, stat)
	local old, new = data.powerStatList.GetFromOutput(base, stat, true), data.powerStatList.GetFromOutput(output, stat, true)
	if old <= 0 or old == m_huge or new == m_huge then
		return 0
	end
	return (new / old - 1) * 100
end

--- What the calculator needs to try an item on. A timeless jewel, or taking one out, changes the passives around the socket.
---@param nodes table<table, boolean>? Passives to count as taken
function UpgradeSearch:GetOverride(row, item, nodes)
	local override = { repSlotName = row.slotName, repItem = item, addNodes = nodes }
	if row.slot.nodeId then
		local addNodes, removeNodes = self.build.spec:GetConquest(row.slot.nodeId, item, nodes)
		if next(addNodes) then
			override.addNodes, override.removeNodes = addNodes, removeNodes
		end
	end
	return override
end

--- The calculator, and what the character has now
function UpgradeSearch:GetCalculator(row)
	local calcFunc, base = self.build.calcsTab:GetMiscCalculator()
	if self:IsTriedOn(row) then
		-- Keep comparing with the item that the character really wears
		base = calcFunc(self:GetOverride(row, self.build.itemsTab.items[row.previousItemId]))
	end
	return calcFunc, base
end

--- The item that the character really has in a slot, also while trying one on
function UpgradeSearch:GetWornItem(row)
	return self.build.itemsTab.items[self:IsTriedOn(row) and row.previousItemId or row.slot.selItemId]
end

--- What a gain is worth with the focus
function UpgradeSearch:Score(gain)
	local focus = self:GetFocus()
	local score = (gain.dps * focus.dps + gain.pool * focus.pool) / math.max(focus.dps, focus.pool)
	if focus.keepDPS and gain.dps <= -0.05 then
		score = math.min(score, gain.dps)
	end
	return score
end

--- How much damage and hit pool change, weighed by the focus
function UpgradeSearch:Measure(base, output)
	local gain = { dps = getPercent(base, output, { stat = "FullDPS" }), pool = getPercent(base, output, { stat = "TotalEHP" }) }
	gain.score = self:Score(gain)
	gain.oldDPS, gain.newDPS = getDPS(base), getDPS(output)
	return gain
end

--- What each worn item gives: how much the character would lose without it. Worked out again when the build changes.
---@param rows table[] From GetRows
---@param milliseconds number? How long to spend on it now
---@return boolean isDone
function UpgradeSearch:UpdateWorth(rows, milliseconds)
	local revision = self.build.outputRevision
	local start = GetTime()
	local calcFunc, base
	for _, row in ipairs(rows) do
		if row.worthRevision ~= revision then
			if milliseconds and GetTime() - start >= milliseconds then
				return false
			end
			row.worthRevision, row.worth = revision, nil
			if row.item then
				if not calcFunc then
					calcFunc, base = self.build.calcsTab:GetMiscCalculator()
				end
				local without = self:Measure(base, calcFunc(self:GetOverride(row, nil)))
				row.worth = { dps = -without.dps, pool = -without.pool }
			end
		end
	end
	return true
end

--- The rows with the ones that give least first, and empty slots before those
function UpgradeSearch:SortByWorth(rows)
	local list, place = { }, { }
	for index, row in ipairs(rows) do
		t_insert(list, row)
		place[row] = index
		if row.worth then
			row.worth.score = self:Score(row.worth)
		end
	end
	t_sort(list, function(a, b)
		local worthA, worthB = a.worth and a.worth.score or -m_huge, b.worth and b.worth.score or -m_huge
		if worthA ~= worthB then
			return worthA < worthB
		end
		return place[a] < place[b]
	end)
	return list
end

--- Reads an item that was copied in the game, and finds the slot where it does most
---@param text string
---@param preferred table? The row to try it in, if it fits there
---@return table? checked
---@return string? errMsg
function UpgradeSearch:CheckItem(text, preferred)
	text = (text or ""):gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if not text:find("Rarity:") and not text:find("\n") then
		return nil, "There's no item to paste. Hold the mouse over one in the game and press Ctrl+C first."
	end
	local ok, item = pcall(function()
		return new("Item"):Item(text)
	end)
	if not ok or not item.base then
		return nil, "That isn't an item this program knows. Copy it in the game with Ctrl+C, then paste it here."
	end
	item:NormaliseQuality()
	item:BuildModList()
	local checked
	for _, row in ipairs(self:GetRows()) do
		if self.build.itemsTab:IsItemValidForSlot(item, row.slotName) and (not checked or row == preferred or checked.row ~= preferred) then
			local calcFunc, base = self:GetCalculator(row)
			local output = calcFunc(self:GetOverride(row, item))
			local gain = self:GetGain({ slotName = row.slotName, slot = row.slot }, item, calcFunc, base)
			if not checked or row == preferred or gain.score > checked.gain.score then
				checked = { row = row, item = item, item_string = item:BuildRaw(), gain = gain, base = base, output = output, worn = self:GetWornItem(row) }
			end
		end
	end
	if not checked then
		return nil, "None of your slots can take " .. item.name .. "."
	end
	return checked
end

--- What wearing an item in a row's slot would do. With a version of a jewel picked, that includes the passives for it.
function UpgradeSearch:GetGain(row, item, calcFunc, base)
	local nodes = row.option and row.option.nodes
	if row.option and row.optionsInfo and row.optionsInfo.getTake and item.jewelData and item.jewelData.conqueredBy then
		-- The passives that go best with the number on this copy
		nodes = row.optionsInfo.getTake(item.jewelData.conqueredBy.id)
	end
	local output = calcFunc(self:GetOverride(row, item, nodes))
	local gain = self:Measure(base, output)
	for _, attr in ipairs({ "Str", "Dex", "Int" }) do
		local short = (output["Req" .. attr] or 0) - (output[attr] or 0)
		if short > 0 and short > (base["Req" .. attr] or 0) - (base[attr] or 0) then
			gain.short = gain.short or { }
			t_insert(gain.short, short .. " more " .. attr)
		end
	end
	return gain
end

--- Works out the gains of the results again if the build or the focus changed, and sorts them
---@param sortBy string "GAIN", "VALUE" or "PRICE"
---@return table[] better The results that beat what the character wears, or all of them for a unique jewel
---@param milliseconds number? How long to spend on it now. The list is as it was until all are done.
function UpgradeSearch:GetBetter(row, sortBy, milliseconds)
	if not row.results then
		return { }
	end
	local key = self.build.outputRevision .. ":" .. self.focus
	if row.key ~= key then
		-- Gains are about the item that the character really has, so trying one on doesn't change them
		if not (row.sameGains and row.keyFocus == self.focus and not row.nextResult) then
			row.nextResult = 1
			row.calcFunc, row.calcBase = self:GetCalculator(row)
		end
		row.key, row.keyFocus, row.sameGains = key, self.focus, nil
	end
	if row.nextResult then
		local start = GetTime()
		while row.results[row.nextResult] do
			local result = row.results[row.nextResult]
			result.item = result.item or new("Item"):Item(result.item_string)
			result.gain = self:GetGain(row, result.item, row.calcFunc, row.calcBase)
			row.nextResult = row.nextResult + 1
			if milliseconds and GetTime() - start >= milliseconds and row.results[row.nextResult] then
				return row.better or { }
			end
		end
		row.nextResult, row.calcFunc, row.calcBase, row.better = nil, nil, nil, nil
	end
	local rates = self:GetTrade().pbCurrencyConversion[realm]
	if not row.better or row.sortedBy ~= sortBy or row.sortedRates ~= rates then
		row.better, row.sortedBy, row.sortedRates = { }, sortBy, rates
		row.noRates = false
		for _, result in ipairs(row.results) do
			if result.gain.score >= 0.1 or self:GetUnique(row) then
				t_insert(row.better, result)
				result.divines = self:GetDivines(result)
				row.noRates = row.noRates or not result.divines
			end
		end
		local function getOrder(result)
			if sortBy == "PRICE" and not row.noRates then
				return -result.divines
			elseif sortBy == "VALUE" and not row.noRates then
				-- Ten times the price has to be worth ten more percent
				return result.gain.score - 10 * math.log(math.max(result.divines, 0.0001), 10)
			end
			return result.gain.score
		end
		t_sort(row.better, function(a, b)
			local orderA, orderB = getOrder(a), getOrder(b)
			if orderA ~= orderB then
				return orderA > orderB
			end
			return a.gain.score > b.gain.score
		end)
		row.best = nil
		for _, result in ipairs(row.better) do
			if result.gain.score >= 0.1 and (not row.best or result.gain.score > row.best.gain.score) then
				row.best = result
			end
		end
	end
	return row.better
end

--- Puts an item on the character in this program, to see it in all the numbers
function UpgradeSearch:TryOn(row, result)
	local itemsTab = self.build.itemsTab
	if self:IsTriedOn(row) then
		self:PutBack(row)
	end
	row.previousItemId = row.slot.selItemId
	local item = new("Item"):Item(result.item_string)
	itemsTab:AddItem(item, true)
	row.triedOn = { result = result, itemId = item.id }
	self:Equip(row, item.id)
	row.sameGains, row.sameOptions, row.sameStats = true, true, true
end

function UpgradeSearch:Equip(row, itemId)
	local itemsTab = self.build.itemsTab
	itemsTab:PopulateSlots()
	row.slot:SetSelItemId(itemId)
	itemsTab:PopulateSlots()
	itemsTab:AddUndoState()
	self.build.buildFlag = true
end

--- Whether the tried item is still the one in the slot
function UpgradeSearch:IsTriedOn(row, result)
	return row.triedOn ~= nil and row.slot.selItemId == row.triedOn.itemId and (not result or row.triedOn.result == result)
end

function UpgradeSearch:PutBack(row)
	local itemsTab = self.build.itemsTab
	local tried = itemsTab.items[row.triedOn.itemId]
	self:Equip(row, itemsTab.items[row.previousItemId] and row.previousItemId or 0)
	if tried then
		itemsTab:DeleteItem(tried)
	end
	row.triedOn = nil
	row.sameGains, row.sameOptions, row.sameStats = true, true, true
end

--- Opens the trade site on this one item, or copies the message to its seller
function UpgradeSearch:Buy(row, result)
	local trade = self:GetTrade()
	trade.pbRealm, trade.pbLeague = realm, self.league
	return trade:OpenPurchase(result, row.query)
end

return UpgradeSearch
