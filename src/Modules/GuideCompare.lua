-- Path of Building
--
-- Module: Guide Compare
-- Finds what a character still needs to match one stage of a build guide.
-- Every row has a state: "missing", "change" (something else is used), "improve" (right, but weaker) or "done".
--
local ipairs = ipairs
local pairs = pairs
local m_abs = math.abs
local m_max = math.max
local t_insert = table.insert
local t_sort = table.sort

local tradeHelpers = LoadModule("Classes/TradeHelpers")

local GuideCompare = { }

-- A roll this close to the one in the guide counts as the same
local closeEnough = 0.9

local stateOrder = { missing = 1, change = 2, improve = 3, done = 4 }

-- Slots whose items can be worn in any order
local swappable = {
	{ "Ring 1", "Ring 2", "Ring 3" },
	{ "Flask 1", "Flask 2" },
	{ "Charm 1", "Charm 2", "Charm 3", "Charm 4", "Charm 5", "Charm 6" },
}

local romans = { i = 1, ii = 2, iii = 3, iv = 4, v = 5 }

local function slugify(name)
	return (name:lower():gsub("['’]", ""):gsub("[^%w]+", "-"):gsub("^%-", ""):gsub("%-$", ""))
end

-- "rapid-attacks-ii" is the second tier of "rapid-attacks"
local function splitTier(slug)
	local family, tier = slug:match("^(.+)%-(%a+)$")
	if family and romans[tier] then
		return family, romans[tier]
	end
	family, tier = slug:match("^(.+)%-(%d)$")
	if family then
		return family, tonumber(tier)
	end
	return slug, 1
end

local gemsBySlug
--- The gem a guide means
function GuideCompare.FindGem(slug)
	if not gemsBySlug then
		gemsBySlug = { }
		local otherNames = { }
		for _, gem in pairs(data.gems) do
			local gemSlug = slugify(gem.name)
			if not gem.uniqueTriggered or not gemsBySlug[gemSlug] then
				gemsBySlug[gemSlug] = gem
			end
			if not gem.uniqueTriggered then
				-- Some gems were renamed, and guides can still have the old name, which lives on in the ID
				local oldName = gem.variantId:gsub("Support", ""):gsub("(%l)(%u)", "%1 %2")
				oldName = oldName:gsub(" One$", " I"):gsub(" Two$", " II"):gsub(" Three$", " III")
				otherNames[slugify(oldName)] = gem
				if gem.baseTypeName then
					otherNames[slugify(gem.baseTypeName)] = gem
				end
			end
		end
		for slug, gem in pairs(otherNames) do
			gemsBySlug[slug] = gemsBySlug[slug] or gem
		end
	end
	local family, tier = splitTier(slug)
	return gemsBySlug[slug] or (tier == 1 or slug:match("%d$")) and (gemsBySlug[family] or gemsBySlug[family .. "-i"]) or nil
end

--- The family of a gem and its tier in it, as the top tiers often have a name of their own
local function getTier(gem)
	local family, tier = splitTier(slugify(gem.name))
	if gem.gemFamily then
		family = slugify(gem.gemFamily)
	end
	return family, m_max(tier, gem.variantId:match("Three$") and 3 or gem.variantId:match("Two$") and 2 or 1)
end

local function getSlugTier(slug)
	local gem = GuideCompare.FindGem(slug)
	if gem then
		return getTier(gem)
	end
	return splitTier(slug)
end

local function nameFromSlug(slug)
	local words = { }
	for word in slug:gmatch("[^%-]+") do
		t_insert(words, romans[word] and word:upper() or word:sub(1, 1):upper() .. word:sub(2))
	end
	return table.concat(words, " ")
end

--- Keeps the order of the guide, with everything that is done at the end
local function sortRows(rows)
	for index, row in ipairs(rows) do
		row.index = index
	end
	t_sort(rows, function(a, b)
		if (a.state == "done") ~= (b.state == "done") then
			return b.state == "done"
		end
		return a.index < b.index
	end)
	rows.done = 0
	for _, row in ipairs(rows) do
		if row.state == "done" then
			rows.done = rows.done + 1
		end
	end
	return rows
end

--- The passive points a stage spends, without ascendancy points.
--- Points in the second weapon set are the same points as those in the first.
function GuideCompare.CountPoints(passives, spec)
	local shared, sets = 0, { 0, 0, 0 }
	for id, mode in pairs(passives) do
		local node = spec.nodes[id]
		if node and not node.ascendancyName and not node.isFreeAllocate and node.type ~= "ClassStart" then
			if mode == 0 then
				shared = shared + 1
			else
				sets[mode] = sets[mode] + 1
			end
		end
	end
	return shared + m_max(sets[1], sets[2], sets[3])
end

--- The stage that fits a character best
---@param guide table
---@param level integer
---@param getShare fun(stage: table): number How much of a stage the character has, from 0 to 1
---@return integer index
---@return boolean byLevel Whether the guide says which levels the stage is for
function GuideCompare.PickStage(guide, level, getShare)
	local first = 1
	for index, stage in ipairs(guide.stages) do
		if stage.minLevel then
			if level >= stage.minLevel and level <= (stage.maxLevel or stage.minLevel) then
				return index, true
			elseif level > (stage.maxLevel or stage.minLevel) then
				first = index
			elseif index == 1 then
				-- Not there yet, so the start of the guide is next
				return index, true
			end
		end
	end
	-- No title says so, so go by what the character has already
	local best, bestShare = first, -1
	for index = first, #guide.stages do
		local stage = guide.stages[index]
		if stage.minLevel and stage.minLevel > level then
			break
		end
		local share = getShare(stage)
		if share > bestShare then
			best, bestShare = index, share
		end
	end
	return best, false
end

function GuideCompare.Passives(stage, spec)
	local result = { missing = { }, extra = { }, missingSmall = 0, extraSmall = 0, unknown = 0, total = 0, have = 0 }
	local function isStart(node)
		return node.type == "ClassStart" or node.type == "AscendClassStart"
	end
	local function isNamed(node)
		return node.type == "Notable" or node.type == "Keystone" or node.type == "Socket"
	end
	for id in pairs(stage.passives) do
		local node = spec.nodes[id]
		if not node then
			result.unknown = result.unknown + 1
		elseif not isStart(node) then
			result.total = result.total + 1
			if spec.allocNodes[id] then
				result.have = result.have + 1
			elseif isNamed(node) then
				t_insert(result.missing, node)
			else
				result.missingSmall = result.missingSmall + 1
			end
		end
	end
	for id, node in pairs(spec.allocNodes) do
		if not stage.passives[id] and not isStart(node) then
			if isNamed(node) then
				t_insert(result.extra, node)
			else
				result.extraSmall = result.extraSmall + 1
			end
		end
	end
	-- The ones that take the fewest points to reach first
	t_sort(result.missing, function(a, b)
		local distA, distB = a.pathDist or 1000, b.pathDist or 1000
		if distA ~= distB then
			return distA < distB
		end
		return a.dn < b.dn
	end)
	t_sort(result.extra, function(a, b)
		return a.dn < b.dn
	end)
	result.toDo = result.total - result.have
	return result
end

local function getGemLevelRequirement(gem, level)
	local levels = gem and gem.grantedEffect and gem.grantedEffect.levels
	local entry = levels and levels[level or 1]
	return entry and entry.levelRequirement or 0
end

function GuideCompare.Skills(stage, socketGroupList, level)
	local rows, extra = { }, { }
	-- Every skill the character has, with the gems next to it by family
	local owned = { }
	for _, group in ipairs(socketGroupList) do
		local supports, actives = { }, { }
		for _, gem in ipairs(group.gemList) do
			local gemData = gem.gemData
			if gemData then
				local slug = slugify(gemData.name)
				-- Some skills use another skill the way others use a support, so those count too
				local family, tier = getTier(gemData)
				if not supports[family] or tier > supports[family].tier then
					supports[family] = { name = gemData.name, tier = tier }
				end
				if not gemData.grantedEffect.support then
					t_insert(actives, { slug = slug, gem = gem, group = group, supports = supports })
				end
			end
		end
		for _, active in ipairs(actives) do
			t_insert(owned, active)
		end
	end

	-- Two copies of a skill can have different supports, so pick the copy with the most in common
	local function takeOwned(slug, wanted)
		local best, bestCount
		for _, active in ipairs(owned) do
			if active.slug == slug and not active.used then
				local count = 0
				for _, support in ipairs(wanted) do
					if active.supports[(getSlugTier(support))] then
						count = count + 1
					end
				end
				if not best or count > bestCount then
					best, bestCount = active, count
				end
			end
		end
		if best then
			best.used = true
			-- Skills used by this one aren't there for their own sake
			for _, active in ipairs(owned) do
				if active.group == best.group and isValueInArray(wanted, active.slug) then
					active.used = true
				end
			end
		end
		return best
	end

	for _, skill in ipairs(stage.skills) do
		local gem = skill.slug and GuideCompare.FindGem(skill.slug)
		local slug = gem and slugify(gem.name) or skill.slug or slugify(skill.name)
		local row = { name = gem and gem.name or skill.name ~= "" and skill.name or nameFromSlug(slug), state = "done", supports = { }, needLevel = getGemLevelRequirement(gem, 1) }
		if row.needLevel <= level then
			row.needLevel = nil
		end
		-- The guide can use the name a gem had before
		if skill.name ~= "" and slugify(skill.name) ~= slug then
			row.guideName = skill.name
		end
		local active = takeOwned(slug, skill.supports)
		row.group = active and active.group
		if not active then
			row.state = "missing"
		elseif skill.level and active.gem.level and active.gem.level < skill.level then
			row.state = "improve"
			row.level, row.wantedLevel = active.gem.level, skill.level
			local needLevel = getGemLevelRequirement(gem, skill.level)
			row.wantedNeedsLevel = needLevel > level and needLevel or nil
		end
		for _, support in ipairs(skill.supports) do
			local supportGem = GuideCompare.FindGem(support)
			local family, tier = getSlugTier(support)
			local own = active and active.supports[family]
			local entry = { name = supportGem and supportGem.name or nameFromSlug(support), state = "done" }
			if not own then
				entry.state = "missing"
				if row.state == "done" or row.state == "improve" then
					row.state = "change"
				end
			elseif own.tier < tier then
				entry.state = "improve"
				entry.own = own.name
				if row.state == "done" then
					row.state = "improve"
				end
			end
			row.supportsDiffer = row.supportsDiffer or entry.state ~= "done"
			t_insert(row.supports, entry)
		end
		t_insert(rows, row)
	end
	for _, active in ipairs(owned) do
		if not active.used and not active.group.source then
			t_insert(extra, active.gem.gemData.name)
		end
	end
	sortRows(rows)
	rows.extra = extra
	return rows
end

-- Stats that stand for several others
local combinedStats = {
	["# to all attributes"] = { "# to strength", "# to dexterity", "# to intelligence" },
	["#% to all elemental resistances"] = { "#% to fire resistance", "#% to cold resistance", "#% to lightning resistance" },
}
for _, element in ipairs({ "fire", "cold", "lightning" }) do
	combinedStats["#% to " .. element .. " and chaos resistances"] = { "#% to " .. element .. " resistance", "#% to chaos resistance" }
end
for _, pair in ipairs({ { "fire", "cold" }, { "fire", "lightning" }, { "cold", "lightning" } }) do
	combinedStats["#% to " .. pair[1] .. " and " .. pair[2] .. " resistances"] = { "#% to " .. pair[1] .. " resistance", "#% to " .. pair[2] .. " resistance" }
end

--- Splits a stat into its wording and its numbers. A range such as "1 to 30" has a low and a high number.
---@return string template
---@return number low
---@return number high
local function readStat(line)
	line = line:gsub("%^x%x%x%x%x%x%x", ""):gsub("%^%d", ""):gsub("\n", " "):lower()
	local template = tradeHelpers.modLineTemplate(line):gsub("%+", "")
	local low, high = line:match("(%-?%d+%.?%d*) to (%-?%d+%.?%d*)")
	low = tonumber(low or line:match("%-?%d+%.?%d*")) or 0
	-- Which defences an item increases follows from its base
	local defences = template:match("^#%% increased ([%a, ]+)$")
	if defences and defences:gsub("evasion rating", ""):gsub("evasion", ""):gsub("energy shield", ""):gsub("armour", ""):gsub("and", ""):gsub("[ ,]", "") == "" then
		template = "#% increased defences"
	end
	return template, low, tonumber(high) or low
end

--- The total of every stat on an item
local function getItemStats(item)
	local stats = { }
	local function add(template, low, high)
		local total = stats[template] or { low = 0, high = 0 }
		total.low, total.high = total.low + low, total.high + high
		stats[template] = total
	end
	for _, listName in ipairs({ "enchantModLines", "runeModLines", "implicitModLines", "explicitModLines" }) do
		for _, modLine in ipairs(item[listName] or { }) do
			local line = item:CheckModLineVariant(modLine) and itemLib.formatModLine(modLine)
			if line then
				local template, low, high = readStat(line)
				add(template, low, high)
				for _, part in ipairs(combinedStats[template] or { }) do
					add(part, low, high)
				end
			end
		end
	end
	return stats
end

local function isUnique(item)
	return item.rarity == "UNIQUE" or item.rarity == "RELIC"
end

--- The level needed to wear what the guide asks for
local function getItemLevel(wanted)
	if wanted.unique then
		for _, unique in pairs(main.uniqueDB.loading and { } or main.uniqueDB.list) do
			if unique.title == wanted.name then
				return unique.requirements.level or 0
			end
		end
		return 0
	end
	local base = data.getItemBase(wanted.name)
	return base and base.req and base.req.level or 0
end

local function compareItem(wanted, item, level)
	local row = { slot = wanted.slot, name = wanted.name, unique = wanted.unique, item = item, state = "done", stats = { }, have = 0 }
	local needLevel = getItemLevel(wanted)
	row.needLevel = needLevel > level and needLevel or nil
	local own = item and getItemStats(item) or { }
	-- The rolls of a unique item are its own, so only the item itself matters
	for _, line in ipairs(wanted.unique and { } or wanted.stats) do
		local stat = { line = line, state = "missing" }
		local template, low, high = readStat(line)
		local value = own[template]
		if value then
			stat.state = "done"
			stat.low, stat.high = low, high
			if m_abs(value.low + value.high) < m_abs(low + high) * closeEnough then
				stat.state = "improve"
				stat.own = value
			end
			row.have = row.have + 1
		end
		t_insert(row.stats, stat)
		if stat.state ~= "done" and row.state ~= "change" then
			row.state = stat.state == "missing" and "change" or "improve"
		end
	end
	if not item then
		row.state = "missing"
	elseif wanted.unique then
		if not isUnique(item) or item.title ~= wanted.name then
			row.state = "change"
		end
	else
		row.otherBase = item.base ~= data.getItemBase(wanted.name) and item.baseName ~= wanted.name or nil
		-- A base without stats, such as a flask, is all there is to compare
		if row.otherBase and not wanted.stats[1] then
			row.state = "change"
		end
	end
	return row
end

local function scoreRow(row)
	return (5 - stateOrder[row.state]) + (row.state ~= "missing" and row.have * 0.1 or 0) + (not row.otherBase and row.state ~= "missing" and 0.5 or 0) + (row.state == "done" and 10 or 0)
end

---@param getItem fun(slotName: string): table?
function GuideCompare.Items(stage, getItem, level)
	local rows, wantedBySlot = { }, { }
	for _, wanted in ipairs(stage.items) do
		wantedBySlot[wanted.slot] = wanted
	end
	-- Rings, flasks and charms: give each one in the guide the closest one that is worn
	local wornFor = { }
	for _, group in ipairs(swappable) do
		local pairsFound = { }
		for _, slot in ipairs(group) do
			if wantedBySlot[slot] then
				for _, ownSlot in ipairs(group) do
					local item = getItem(ownSlot)
					if item then
						t_insert(pairsFound, { slot = slot, ownSlot = ownSlot, item = item, score = scoreRow(compareItem(wantedBySlot[slot], item, level)) + (slot == ownSlot and 0.05 or 0) })
					end
				end
			end
		end
		t_sort(pairsFound, function(a, b)
			if a.score ~= b.score then
				return a.score > b.score
			end
			return a.slot .. a.ownSlot < b.slot .. b.ownSlot
		end)
		local used = { }
		for _, pair in ipairs(pairsFound) do
			if not wornFor[pair.slot] and not used[pair.ownSlot] then
				wornFor[pair.slot] = pair
				used[pair.ownSlot] = true
			end
		end
		for _, slot in ipairs(group) do
			wornFor[slot] = wornFor[slot] or { }
		end
	end
	for _, wanted in ipairs(stage.items) do
		local worn = wornFor[wanted.slot] or { item = getItem(wanted.slot), ownSlot = wanted.slot }
		local row = compareItem(wanted, worn.item, level)
		row.ownSlot = worn.ownSlot
		t_insert(rows, row)
	end
	return sortRows(rows)
end

-- The part of the wanted things a character has, from 0 to 1
local function getItemShare(items)
	local total = 0
	for _, row in ipairs(items) do
		if row.state == "done" then
			total = total + 1
		elseif row.stats[1] and row.state ~= "missing" then
			total = total + row.have / #row.stats
		end
	end
	return total / #items
end

local function getSkillShare(skills)
	local have, total = 0, 0
	for _, row in ipairs(skills) do
		total = total + 1 + #row.supports
		if row.state ~= "missing" then
			have = have + 1
			for _, support in ipairs(row.supports) do
				have = have + (support.state == "done" and 1 or support.state == "improve" and 0.5 or 0)
			end
		end
	end
	return have / total
end

local function compareStage(stage, build)
	local itemsTab = build.itemsTab
	return {
		passives = GuideCompare.Passives(stage, build.spec),
		skills = GuideCompare.Skills(stage, build.skillsTab.socketGroupList, build.characterLevel),
		items = GuideCompare.Items(stage, function(slotName)
			local slot = itemsTab.activeItemSet[slotName]
			return slot and itemsTab.items[slot.selItemId]
		end, build.characterLevel),
	}
end

--- How much of a stage a build has, from 0 to 1
function GuideCompare.GetShare(stage, build)
	local result = compareStage(stage, build)
	local shares = { }
	if result.passives.total > 0 then
		-- Passives that aren't in the guide count against it, or every tree would fit a small stage
		t_insert(shares, result.passives.have / (result.passives.total + #result.passives.extra + result.passives.extraSmall))
	end
	if result.skills[1] then
		t_insert(shares, getSkillShare(result.skills))
	end
	if result.items[1] then
		t_insert(shares, getItemShare(result.items))
	end
	local total = 0
	for _, share in ipairs(shares) do
		total = total + share
	end
	return total / #shares
end

--- Everything a build needs to match a stage
function GuideCompare.Compare(guide, stage, build)
	local spec = build.spec
	local result = compareStage(stage, build)
	local ownPassives = { }
	for id, node in pairs(spec.allocNodes) do
		ownPassives[id] = node.allocMode or 0
	end
	result.level = build.characterLevel
	result.points = GuideCompare.CountPoints(ownPassives, spec)
	result.wantedPoints = GuideCompare.CountPoints(stage.passives, spec)
	if guide.class and guide.class ~= "" and guide.class ~= spec.curClassName then
		result.otherClass = guide.class
	elseif guide.ascendancy and guide.ascendancy ~= "" and spec.curAscendClassName ~= "None" and guide.ascendancy ~= spec.curAscendClassName then
		result.otherClass = guide.ascendancy
	end
	return result
end

return GuideCompare
