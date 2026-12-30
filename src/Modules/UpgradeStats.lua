-- Path of Building
--
-- Module: Upgrade Stats
-- Every stat that items for a slot can have, what each would do for the character, and the search made from the ticked ones.
--
local ipairs = ipairs
local pairs = pairs
local m_ceil = math.ceil
local m_max = math.max
local m_min = math.min
local t_insert = table.insert
local t_remove = table.remove
local t_sort = table.sort

local tradeHelpers = require("Classes.TradeHelpers")

local UpgradeStats = { }

-- As many stats as are ticked without the user's doing. The trade site takes a few more.
UpgradeStats.maxTicked = 24
UpgradeStats.maxMusts = 8

-- What the trade site can filter by that isn't a stat of its own: 'id' is the site's name for it
local weaponProperties = {
	{ id = "dps", label = "Total DPS", get = function(item) return item.weaponData[1].TotalDPS end },
	{ id = "pdps", label = "Physical DPS", get = function(item) return item.weaponData[1].PhysicalDPS end },
	{ id = "edps", label = "Elemental DPS", get = function(item) return item.weaponData[1].ElementalDPS end },
	{ id = "aps", label = "Attacks per second", isExact = true, get = function(item) return item.weaponData[1].AttackRate end },
	{ id = "crit", label = "Critical hit chance", isExact = true, get = function(item) return item.weaponData[1].CritChance end },
}
local armourProperties = {
	{ id = "ar", label = "Armour", get = function(item) return item.armourData.Armour end },
	{ id = "ev", label = "Evasion", get = function(item) return item.armourData.Evasion end },
	{ id = "es", label = "Energy shield", get = function(item) return item.armourData.EnergyShield end },
}

--- Whether the search for a row can be made of stats that the user picks
function UpgradeStats.IsAvailable(search, row)
	if row.isJewel then
		return row.kind == "BASE" or row.kind == "RADIUS"
	end
	local _, category = tradeHelpers.getTradeCategory(row.slotName, row.item)
	return category ~= nil
end

function UpgradeStats.GetProperties(row)
	local item = row.wornItem or row.item
	if not item then
		return { }
	end
	return item.weaponData and item.base.weapon and weaponProperties or item.armourData and item.base.armour and armourProperties or { }
end

-- The same for the text of the trade site and of an item, however they write it
local function getKey(text)
	return (text:lower():gsub("%s*%(local%)", ""):gsub("[%+%-]?%d+%.?%d*", "#"):gsub("%+#", "#"))
end

--- How much of each stat an item has, in all and by kind. Runes don't count, as they can be put into any item.
local function getWornValues(item)
	local values, byKind = { }, { Corrupted = { }, Implicit = { }, Explicit = { } }
	for kind, list in pairs(item and { Corrupted = item.enchantModLines, Implicit = item.implicitModLines, Explicit = item.explicitModLines } or { }) do
		for _, modLine in ipairs(list) do
			local line = item:CheckModLineVariant(modLine) and itemLib.formatModLine(modLine)
			if line then
				line = StripEscapes(line)
				local key = getKey(line)
				local value = tradeHelpers.modLineValue(line) or 1
				values[key] = (values[key] or 0) + value
				byKind[kind][key] = (byKind[kind][key] or 0) + value
			end
		end
	end
	return values, byKind
end

-- A stat that can be an explicit modifier and an implicit one is listed once
local function collect(modData, category)
	local list, byText = { }, { }
	for _, source in ipairs({ "Explicit", "Implicit", "Corrupted" }) do
		local found = { }
		for _, entry in pairs(modData[source]) do
			local range = entry[category]
			if range and (category ~= "RadiusJewel" or source ~= "Explicit" or entry.RadiusJewel) then
				t_insert(found, entry)
			end
		end
		t_sort(found, function(a, b)
			return a.tradeMod.id < b.tradeMod.id
		end)
		for _, entry in ipairs(found) do
			local text = entry.tradeMod.text:gsub("%s*%(Local%)", "")
			local stat = byText[text:lower()]
			if stat then
				if not isValueInArray(stat.ids, entry.tradeMod.id) then
					t_insert(stat.ids, entry.tradeMod.id)
				end
			else
				stat = { text = text, key = getKey(text), entry = entry, ids = { entry.tradeMod.id }, source = source, min = entry[category].min, max = entry[category].max }
				byText[text:lower()] = stat
				t_insert(list, stat)
			end
		end
	end
	return list
end

local function prepare(search, row, generator)
	local worn = search:GetWornItem(row)
	local category
	if row.isJewel then
		category = row.kind == "RADIUS" and "RadiusJewel" or "BaseJewel"
	else
		category = select(2, tradeHelpers.getTradeCategory(row.slotName, worn))
	end
	local list = collect(generator.modData, category)
	local values, valuesByKind = getWornValues(worn)
	-- To show what a stat does, it's added to the item that the character has.
	-- With a unique, or a jewel of another kind, that would say little about the items to look for.
	local isRadius = worn and worn.baseName and worn.baseName:match("^Time%-Lost") ~= nil
	local blankItem
	if row.isJewel and row.kind == "RADIUS" then
		blankItem = new("Item"):Item("Rarity: RARE\nStat Tester\nTime-Lost Sapphire\nRadius: Small\nImplicits: 0")
	else
		blankItem = new("Item"):Item("Rarity: RARE\nStat Tester\n" .. (not row.isJewel and worn and worn.baseName or "Diamond") .. "\nImplicits: 0")
	end
	local testItem
	if worn and worn.rarity ~= "UNIQUE" and worn.rarity ~= "RELIC" and (not row.isJewel or isRadius == (row.kind == "RADIUS")) then
		testItem = new("Item"):Item(worn:BuildRaw())
	end
	local calcFunc, real = search:GetCalculator(row)
	local function getOutput(item)
		return calcFunc({ repSlotName = row.slotName, repItem = item })
	end
	local blankBase = getOutput(blankItem)
	return {
		list = list,
		index = 1,
		worn = worn,
		values = values,
		valuesByKind = valuesByKind,
		getOutput = getOutput,
		-- Nothing but the stat, for what it counts in a search
		blankItem = blankItem,
		blankBase = blankBase,
		blankGain = search:Measure(real, blankBase),
		real = real,
		-- With what the character has, for what to show
		testItem = testItem,
		base = testItem and getOutput(testItem),
		place = testItem and #testItem.explicitModLines + 1,
		wearsUnique = worn ~= nil and testItem == nil,
	}
end

local function test(search, row, work, generator, stat)
	-- What a decent roll does
	stat.value = m_ceil((stat.max - stat.min) * (main.defaultItemAffixQuality or 0.5) + stat.min)
	stat.worn = work.values[stat.key]
	-- The trade site doesn't add an implicit modifier to an explicit one
	stat.wornSame = work.valuesByKind[stat.source][stat.key]
	local line = generator.GetTestLine(stat.entry, stat.value)
	work.blankItem.explicitModLines[1] = { line = line, custom = true }
	work.blankItem:BuildAndParseRaw()
	local output = work.getOutput(work.blankItem)
	-- What a stat adds to an otherwise empty item says best which items are good when it's summed up over their stats
	local gain = search:Measure(work.real, output)
	stat.alone = { dps = gain.dps - work.blankGain.dps, pool = gain.pool - work.blankGain.pool }
	if work.testItem then
		work.testItem.explicitModLines[work.place] = { line = line, custom = true }
		work.testItem:BuildAndParseRaw()
		stat.gain = search:Measure(work.base, work.getOutput(work.testItem))
	else
		stat.gain = search:Measure(work.blankBase, output)
	end
end

--- Works out what every stat does, a bit at a time. The user's ticks stay when the build changes.
---@param milliseconds number? How long to spend on it now
---@return boolean isDone
function UpgradeStats.Update(search, row, milliseconds)
	local key = search.build.outputRevision .. ":" .. tostring(row.kind) .. ":" .. row.slotName
	if row.sameStats and row.stats then
		-- Trying something on doesn't change what is compared with
		row.statsKey, row.sameStats = key, nil
	end
	if row.statsKey ~= key then
		local generator = search:GetGenerator()
		row.statsKey = key
		row.statsWork = prepare(search, row, generator)
	end
	local work = row.statsWork
	if work then
		local generator = search:GetGenerator()
		local start = GetTime()
		while work.list[work.index] do
			test(search, row, work, generator, work.list[work.index])
			work.index = work.index + 1
			if milliseconds and GetTime() - start >= milliseconds and work.list[work.index] then
				return false
			end
		end
		row.stats, row.statsWork, row.statsFocus = work.list, nil, nil
		row.wearsUnique = work.wearsUnique
		row.wornItem = work.worn
	end
	if row.statsFocus ~= search.focus then
		row.statsFocus = search.focus
		for _, stat in ipairs(row.stats) do
			stat.score, stat.weight = search:Score(stat.gain), search:Score(stat.alone) / stat.value
		end
		t_sort(row.stats, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return a.text < b.text
		end)
		for index, stat in ipairs(row.stats) do
			stat.isBest = index <= UpgradeStats.maxTicked and stat.score >= 0.01
		end
	end
	return true
end

function UpgradeStats.GetProgress(row)
	local work = row.statsWork
	return work and (work.index - 1) / m_max(#work.list, 1) or 1
end

--- Whether a stat raises an item's place in the results. Only stats that help can.
function UpgradeStats.IsTicked(row, stat)
	if stat.score < 0.01 then
		return false
	end
	local ticked = row.ticks and row.ticks[stat.text]
	if ticked == nil then
		return stat.isBest
	end
	return ticked
end

function UpgradeStats.SetTicked(row, stat, state)
	row.ticks = row.ticks or { }
	row.ticks[stat.text] = state
end

function UpgradeStats.CountTicked(row)
	local count = 0
	for _, stat in ipairs(row.stats) do
		if UpgradeStats.IsTicked(row, stat) then
			count = count + 1
		end
	end
	return count
end

function UpgradeStats.GetMust(row, id)
	for index, must in ipairs(row.musts or { }) do
		if must.id == id then
			return must, index
		end
	end
end

local function round2(value)
	return math.floor(value * 100 + 0.5) / 100
end

--- Only lists items with at least this much of a stat, or of a property such as DPS
---@param what table A stat of the row, or one of GetProperties
---@return boolean isAdded
function UpgradeStats.AddMust(row, what, value)
	row.musts = row.musts or { }
	local id = what.id or what.ids[1]
	if UpgradeStats.GetMust(row, id) or #row.musts >= UpgradeStats.maxMusts then
		return false
	end
	local worn
	if what.get then
		local item = row.wornItem or row.item
		worn = item and what.get(item) or 0
		worn = what.isExact and round2(worn) or m_ceil(worn)
	else
		worn = what.wornSame
	end
	t_insert(row.musts, { id = id, isProperty = what.get ~= nil, label = what.label or what.text:gsub("^Adds # to # ", "Average added "):gsub("^#%%? ?", ""):gsub("^to ", ""):gsub("^%l", string.upper), min = value or worn or what.min, worn = worn })
	return true
end

function UpgradeStats.RemoveMust(row, id)
	local _, index = UpgradeStats.GetMust(row, id)
	if index then
		t_remove(row.musts, index)
	end
end

--- Asks for everything that the worn item has and that helps, best first
function UpgradeStats.MatchWorn(row)
	row.musts = { }
	for _, stat in ipairs(row.stats) do
		if stat.wornSame and stat.score >= 0.01 then
			UpgradeStats.AddMust(row, stat)
		end
	end
end

--- What the ticked stats of an item add up to, the way the trade site does it
local function getWornSum(row, weights)
	local sum = 0
	for _, stat in ipairs(row.stats) do
		if weights[stat] and stat.worn then
			sum = sum + stat.worn * weights[stat]
		end
	end
	return sum
end

--- The parts of the search that come from the ticks. The generator does the rest.
---@return table options For TradeQueryGenerator:StartQuery
function UpgradeStats.GetQueryOptions(row)
	local modWeights, weights, requiredMods = { }, { }, { }
	for _, stat in ipairs(row.stats) do
		if UpgradeStats.IsTicked(row, stat) and stat.weight > 0 then
			weights[stat] = stat.weight
			for index, id in ipairs(stat.ids) do
				-- If there's no room for all, implicit and corrupted ones go first
				t_insert(modWeights, { tradeModId = id, weight = weights[stat], meanStatDiff = index == 1 and stat.score or stat.score * 0.0001 })
			end
		end
	end
	for _, must in ipairs(row.musts or { }) do
		if not must.isProperty then
			t_insert(requiredMods, { tradeId = must.id, value = must.min })
		end
	end
	-- An item does more than the sum of its stats, so ones with a lower sum can still be better
	return { modWeights = modWeights, requiredMods = requiredMods, minWeight = m_max(getWornSum(row, weights) * 0.5, 0.01) }
end

--- Adds what isn't a stat to a search
function UpgradeStats.AddProperties(row, query)
	for _, must in ipairs(row.musts or { }) do
		if must.isProperty and must.min then
			query.filters.equipment_filters = query.filters.equipment_filters or { disabled = false, filters = { } }
			query.filters.equipment_filters.filters[must.id] = { min = must.min }
		end
	end
end

--- The range of a stat as items show it
function UpgradeStats.GetText(stat)
	if stat.key:find("# to #", 1, true) then
		return (stat.text:gsub("# to #", "(" .. round2(stat.min) .. "-" .. round2(stat.max) .. ")", 1)) .. " on average"
	end
	local low, high = stat.min, stat.max
	local text = stat.text
	if stat.entry.invertOnNegative and high < 0 then
		text = stat.entry.tradeMod.text:find("increased") and text:gsub("increased", "reduced") or text:gsub("more", "less")
		low, high = -stat.max, -stat.min
	end
	local range = low == high and tostring(round2(low)) or "(" .. round2(low) .. "-" .. round2(high) .. ")"
	local sign = stat.entry.usePositiveSign and "+" or ""
	return (text:gsub("%+?#", (text:find("+#", 1, true) and "+" or sign) .. range, 1))
end

return UpgradeStats
