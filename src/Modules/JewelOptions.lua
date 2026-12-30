-- Path of Building
--
-- Module: Jewel Options
-- Ranks the versions of unique jewels that are only as good as the passives they let the character take,
-- such as the keystones of From Nothing. Every version gets the passives that suit the character best.
--
local ipairs = ipairs
local pairs = pairs
local s_format = string.format
local t_insert = table.insert
local t_remove = table.remove
local t_sort = table.sort

local JewelOptions = { }

-- Passives that each version may take, so that versions can be compared
JewelOptions.points = 5
-- Behind the start of another class the good ones are further away
JewelOptions.startPoints = 10

local smallRadius, veryLargeRadius = 1, 4

local function yieldNow(state)
	if GetTime() - state.start > 25 then
		coroutine.yield()
		state.start = GetTime()
	end
end

local function isCandidate(spec, node)
	return node and not spec.allocNodes[node.id] and not node.ascendancyName and not node.isAttribute
		and (node.type == "Normal" or node.type == "Notable" or node.type == "Keystone") and node.modList ~= nil
end

--- What one passive adds to the character with the socket empty
local function getNodeScore(state, node)
	local score = state.scores[node.id]
	if not score then
		score = state.measure(state.empty, state.calcFunc({ repSlotName = state.slotName, addNodes = { [node] = true } })).score
		state.scores[node.id] = score
		yieldNow(state)
	end
	return score
end

--- The best passives out of a set that can be taken in any order
local function pickBest(state, nodes)
	local list = { }
	for id in pairs(nodes) do
		local node = state.spec.nodes[id]
		if isCandidate(state.spec, node) and getNodeScore(state, node) > 0.05 then
			t_insert(list, node)
		end
	end
	t_sort(list, function(a, b)
		local scoreA, scoreB = state.scores[a.id], state.scores[b.id]
		if scoreA ~= scoreB then
			return scoreA > scoreB
		end
		return a.id < b.id
	end)
	while list[JewelOptions.points + 1] do
		t_remove(list)
	end
	return list
end

--- The best passives that can be reached from the start of a class
local function pickFromStart(state, startNode)
	local spec = state.spec
	local taken, picked, left = { [startNode.id] = true }, { }, JewelOptions.startPoints
	while left > 0 do
		-- Shortest ways from what's taken. Passives that the character has already are free.
		local reached, queue = { }, { }
		for id in pairs(taken) do
			reached[id] = { cost = 0, score = 0 }
			t_insert(queue, id)
		end
		t_sort(queue)
		local best
		local index = 1
		while queue[index] do
			local id = queue[index]
			local from = reached[id]
			index = index + 1
			for _, other in ipairs(spec.nodes[id].linked or { }) do
				if not reached[other.id] and from.cost < left and not other.ascendancyName and other.type ~= "ClassStart" and other.type ~= "AscendClassStart" and other.type ~= "Mastery" and not spec.allocNodes[other.id] then
					local score = isCandidate(spec, other) and getNodeScore(state, other) or 0
					local way = { cost = from.cost + 1, score = from.score + score, from = id }
					reached[other.id] = way
					t_insert(queue, other.id)
					if way.score > 0.05 and (not best or way.score / way.cost > best.score / best.cost) then
						best, way.id = way, other.id
					end
				end
			end
		end
		if not best then
			break
		end
		left = left - best.cost
		local id = best.id
		while id and not taken[id] do
			taken[id] = true
			t_insert(picked, spec.nodes[id])
			id = reached[id].from
		end
	end
	return picked
end

local function getNames(state, nodes)
	local notables, small = { }, 0
	t_sort(nodes, function(a, b)
		local scoreA, scoreB = state.scores[a.id] or 0, state.scores[b.id] or 0
		if scoreA ~= scoreB then
			return scoreA > scoreB
		end
		return a.id < b.id
	end)
	for _, node in ipairs(nodes) do
		if node.type == "Notable" or node.type == "Keystone" then
			t_insert(notables, node.dn)
		else
			small = small + 1
		end
	end
	if small > 0 then
		t_insert(notables, small .. (notables[1] and " small" or small == 1 and " small passive" or " small passives"))
	end
	return table.concat(notables, ", ")
end

local kinds = { }

kinds["From Nothing"] = function(state, option)
	local keystone = state.spec.tree.keystoneMap[option.key]
	return keystone and keystone.nodesInRadius and pickBest(state, keystone.nodesInRadius[smallRadius]) or { }
end

kinds["Controlled Metamorphosis"] = function(state, option)
	local socket = state.spec.nodes[state.nodeId]
	local radii = socket and socket.nodesInRadius
	return radii and option.item.jewelRadiusIndex and pickBest(state, radii[option.item.jewelRadiusIndex]) or { }
end

kinds["Split Personality"] = function(state, option)
	local spec = state.spec
	local startNode = spec.nodes[spec.tree.classStartNodeNameMap[option.key]]
	if not startNode or spec.allocNodes[startNode.id] then
		option.text = "You start there already"
		return
	end
	return pickFromStart(state, startNode)
end

kinds["Voices"] = function(_, option)
	option.text = s_format("Room for %s more jewels. Only jewels that aren't unique fit.", option.key)
	option.order = tonumber(option.key)
end

-- Numbers tried in full, and numbers listed
local seedsTried, seedsListed = 120, 120

local function measureItem(state, item, take)
	local addNodes, removeNodes = state.spec:GetConquest(state.nodeId, item, take)
	local output = state.calcFunc({ repSlotName = state.slotName, repItem = item, addNodes = addNodes, removeNodes = removeNodes })
	local gain = state.measure(state.base, output)
	gain.tribute = state.jewel.name == "Undying Hate" and output.Tribute or nil
	return gain
end

--- The name on a timeless jewel only matters for a keystone around the socket. Picks the best one if there is one.
---@return table? leader option, keystone, gain, isTaken
local function pickLeader(state, options, seed)
	local socket = state.spec.nodes[state.nodeId]
	local keystone
	for id in pairs(socket.nodesInRadius[veryLargeRadius]) do
		local node = state.spec.nodes[id]
		if node and node.type == "Keystone" and not node.ascendancyName and (not keystone or state.spec.allocNodes[id]) then
			keystone = node
		end
	end
	if not keystone then
		return
	end
	local isTaken = state.spec.allocNodes[keystone.id] ~= nil
	local best
	for _, option in ipairs(options) do
		local item = new("Item"):Item(option.makeRaw(seed))
		local conqueror = item.jewelData.conqueredBy.conqueror
		local legionNode = state.spec.tree.legion.nodesById[conqueror.type .. "_keystone_" .. conqueror.id]
		local gain
		if isTaken then
			gain = measureItem(state, item)
		else
			-- What the keystone adds on its own, in case the character takes it
			gain = state.measure(state.empty, state.calcFunc({ repSlotName = state.slotName, addNodes = { [legionNode] = true } }))
		end
		if not best or gain.score > best.gain.score then
			best = { option = option, node = keystone, keystone = legionNode, gain = gain, isTaken = isTaken }
		end
		yieldNow(state)
	end
	return best
end

--- What the notables that a number can give are worth in a socket, and which passives there are around it
local function prepareNumbers(state, options, jewelType, seedMin)
	local spec, row = state.spec, state.row
	local legionNodesById = spec.tree.legion.nodesById
	local known = { notables = { }, worth = { }, boosts = { }, matters = { }, gains = { }, pool = { }, names = { } }
	local item = new("Item"):Item(options[1].makeRaw(seedMin))
	for _, option in ipairs(options) do
		local conqueror = new("Item"):Item(option.makeRaw(seedMin)).jewelData.conqueredBy.conqueror
		t_insert(known.names, { key = option.key, keystone = legionNodesById[conqueror.type .. "_keystone_" .. conqueror.id] })
	end
	-- Anything conquered has the same notables behind it
	local without, around = { }, { }
	for node in pairs((spec:GetConquest(state.nodeId, item))) do
		if node.type == "Notable" and data.readLUT(seedMin, state.nodeId, node.id, jewelType) then
			t_insert(known.notables, node.id)
		else
			around[node] = true
		end
		without[node.id] = true
		without[spec.nodes[node.id]] = true
	end
	t_sort(known.notables)
	-- What the character could still take around the socket, with the way to it
	local ways = { }
	for id in pairs(row.takeMore and spec.nodes[state.nodeId].nodesInRadius[veryLargeRadius] or { }) do
		local node = spec.nodes[id]
		if node and not spec.allocNodes[id] and not node.ascendancyName and (node.type == "Notable" or node.type == "Keystone") and not (state.build.calcsTab.mainEnv.grantedPassives or { })[id]
			and node.path and node.path[1] and #node.path <= JewelOptions.points then
			t_insert(ways, { node = node, path = { unpack(node.path) } })
		end
	end
	t_sort(ways, function(a, b)
		return a.node.id < b.node.id
	end)
	known.ways = ways
	if not known.notables[1] and not ways[1] then
		return known
	end

	-- What each notable that a number can give is worth, once the ones that are lost anyway are gone. The other passives
	-- around the socket are already changed, because the Tribute they give is what the notables of Undying Hate use.
	local stripped = state.calcFunc({ repSlotName = state.slotName, addNodes = around, removeNodes = without })
	local pool = data.readLUTPool(jewelType)
	local isListed = { }
	row.optionCount = #pool + seedsTried
	for index, id in ipairs(pool) do
		row.optionIndex = index
		local node = legionNodesById[id]
		around[node] = true
		local gain = state.measure(stripped, state.calcFunc({ repSlotName = state.slotName, addNodes = around, removeNodes = without }))
		around[node] = nil
		known.worth[id] = gain.score
		-- More Tribute does nothing by itself, but it does together with others
		known.boosts[id] = node.modList:Sum("INC", nil, "Tribute") / 100
		known.matters[id] = math.abs(gain.dps) >= 0.02 or math.abs(gain.pool) >= 0.02
		if not isListed[node.dn] then
			isListed[node.dn] = true
			t_insert(known.pool, { name = node.dn, node = node, gain = gain })
		end
		yieldNow(state)
	end
	t_sort(known.pool, function(a, b)
		if a.gain.score ~= b.gain.score then
			return a.gain.score > b.gain.score
		end
		return a.name < b.name
	end)

	-- What the small passives on the way to each one are worth
	for _, way in ipairs(ways) do
		local small, add = { }, { }
		for _, node in ipairs(way.path) do
			if node ~= way.node then
				small[node] = true
			end
		end
		for node in pairs(around) do
			add[node] = true
		end
		for node in pairs((spec:GetConquest(state.nodeId, item, small))) do
			if not without[node.id] then
				add[node] = true
			end
		end
		way.worth = state.measure(stripped, state.calcFunc({ repSlotName = state.slotName, addNodes = add, removeNodes = without })).score
		yieldNow(state)
	end
	return known
end

--- Timeless jewels replace the notables around their socket by the number on them. What a number does is known, so
--- all of them are compared by what they would turn the notables into that the character has.
---@return table[] options, table info
local function rankNumbers(state, options)
	local spec, row = state.spec, state.row
	local jewelType = state.jewel.name == "Heroic Tragedy" and 6 or 7
	local legionNodesById = spec.tree.legion.nodesById
	local seedMin, seedMax = data.timelessJewelSeedMin[jewelType], data.timelessJewelSeedMax[jewelType]
	-- What doesn't depend on the name or the notables that were asked for is only worked out once
	local cache = state.scores.numbers or { }
	state.scores.numbers = cache
	local cacheKey = state.jewel.name .. (row.takeMore and "+" or "")
	local known = cache[cacheKey] or prepareNumbers(state, options, jewelType, seedMin)
	cache[cacheKey] = known
	local info = { seedMin = seedMin, seedMax = seedMax, notables = known.notables, pool = known.pool, names = known.names }
	if not known.notables[1] and not known.ways[1] then
		return { }, info
	end
	local worth, boosts, matters = known.worth, known.boosts, known.matters
	-- The name to look for, if the user picked one
	local named
	for _, option in ipairs(options) do
		if option.key == row.leaderKey then
			named = option
		end
	end
	info.leader = pickLeader(state, named and { named } or options, seedMin)
	-- How many of a notable a number has to give at least, by its name
	local wanted = row.wanted or { }
	local ways = { }
	for _, way in ipairs(known.ways) do
		local isKeystone = way.node.type == "Keystone"
		if not isKeystone then
			t_insert(ways, way)
		elseif info.leader and info.leader.node == way.node and info.leader.gain.score > 0.05 then
			t_insert(ways, { node = way.node, path = way.path, worth = way.worth + info.leader.gain.score })
		end
	end

	--- The best ones to take with a number, for up to as many points as other jewels are compared with
	local function pickWays(seed)
		local taken, picked, left = { }, { }, JewelOptions.points
		while left > 0 do
			local best, bestCost, bestValue
			for _, way in ipairs(ways) do
				if not picked[way] then
					local cost = 0
					for _, node in ipairs(way.path) do
						cost = cost + (taken[node] and 0 or 1)
					end
					local id = way.node.type == "Notable" and data.readLUT(seed, state.nodeId, way.node.id, jewelType)
					local value = way.worth + (id and matters[id] and worth[id] or 0) + (id and wanted[legionNodesById[id].dn] and 1 or 0)
					if cost <= left and value > 0.05 and (not best or value / math.max(cost, 0.5) > bestValue) then
						best, bestCost, bestValue = way, cost, value / math.max(cost, 0.5)
					end
				end
			end
			if not best then
				break
			end
			picked[best] = bestCost
			left = left - bestCost
			for _, node in ipairs(best.path) do
				taken[node] = true
			end
		end
		return picked, taken, JewelOptions.points - left
	end
	if ways[1] then
		info.getTake = function(seed)
			local _, taken = pickWays(seed)
			return taken
		end
	end

	-- Many numbers give the same ones that matter
	local groups, byKey = { }, { }
	info.total = 0
	for seed = seedMin, seedMax do
		local ids, score, boost = { }, 0, 1
		local others, extra, counts = { }, { }, { }
		local function countWanted(id)
			local name = legionNodesById[id].dn
			if wanted[name] then
				counts[name] = (counts[name] or 0) + 1
				if not matters[id] and boosts[id] <= 0 then
					t_insert(extra, id)
				end
			end
		end
		for _, nodeId in ipairs(info.notables) do
			local id = data.readLUT(seed, state.nodeId, nodeId, jewelType)
			if id then
				countWanted(id)
			end
			if id and matters[id] then
				t_insert(ids, id)
				score = score + worth[id]
			elseif id and boosts[id] > 0 then
				t_insert(others, id)
				boost = boost + boosts[id]
			end
		end
		local picked = ways[1] and pickWays(seed) or { }
		local more = ""
		for _, way in ipairs(ways) do
			if picked[way] then
				local id = way.node.type == "Notable" and data.readLUT(seed, state.nodeId, way.node.id, jewelType)
				if id then
					countWanted(id)
				end
				if id and matters[id] then
					t_insert(ids, id)
					score = score + worth[id]
				end
				score = score + way.worth
				more = more .. "+" .. way.node.id
			end
		end
		if ids[1] then
			for _, id in ipairs(others) do
				t_insert(ids, id)
			end
			score = score * boost
		end
		for _, id in ipairs(extra) do
			t_insert(ids, id)
		end
		local isEnough = true
		for name, count in pairs(wanted) do
			isEnough = isEnough and (counts[name] or 0) >= count
		end
		if isEnough then
			t_sort(ids)
			local key = table.concat(ids, " ") .. more
			local group = byKey[key]
			if not group then
				group = { key = key, score = score, ids = ids, seeds = { } }
				byKey[key] = group
				t_insert(groups, group)
			end
			t_insert(group.seeds, seed)
			info.total = info.total + 1
		end
		if seed % 200 == 0 then
			yieldNow(state)
		end
	end
	t_sort(groups, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.seeds[1] < b.seeds[1]
	end)

	local list = { }
	row.optionCount = #known.pool + math.min(seedsTried, #groups)
	for index = 1, math.min(seedsTried, #groups) do
		row.optionIndex = #known.pool + index
		local group = groups[index]
		local picked, take, points = pickWays(group.seeds[1])
		-- The name counts if the character has the keystone, or is to take it
		local needsLeader = named ~= nil or info.leader and info.leader.isTaken
		local takeNames = { }
		for _, way in ipairs(ways) do
			if picked[way] then
				needsLeader = needsLeader or way.node.type == "Keystone"
				t_insert(takeNames, spec.tree.nodes[way.node.id].dn)
			end
		end
		local source = named or needsLeader and info.leader.option or options[1]
		local item = new("Item"):Item(source.makeRaw(group.seeds[1]))
		local gainKey = group.key .. (needsLeader and source.key or "")
		local gain = known.gains[gainKey] or measureItem(state, item, take)
		known.gains[gainKey] = gain
		t_sort(group.ids, function(a, b)
			if worth[a] ~= worth[b] then
				return worth[a] > worth[b]
			end
			return a < b
		end)
		local names, counts = { }, { }
		for _, id in ipairs(group.ids) do
			local name = legionNodesById[id].dn
			if not counts[name] then
				t_insert(names, name)
			end
			counts[name] = (counts[name] or 0) + 1
		end
		for place, name in ipairs(names) do
			names[place] = counts[name] > 1 and counts[name] .. "x " .. name or name
		end
		local seeds = group.seeds
		local shown = { }
		for place = 1, math.min(#seeds, 6) do
			shown[place] = seeds[place]
		end
		local label = (seeds[2] and "Numbers " or "Number ") .. table.concat(shown, ", ") .. (seeds[7] and " and " .. #seeds - 6 .. " more" or "")
		if needsLeader then
			label = label .. " with the name " .. source.key
		end
		local text = names[1] and "Gives " .. table.concat(names, ", ") or "Gives nothing that changes your numbers"
		if takeNames[1] then
			text = s_format("%s. Take %s (%d point%s)", text, table.concat(takeNames, ", "), points, points == 1 and "" or "s")
		end
		local notables = { }
		for node in pairs((spec:GetConquest(state.nodeId, item, take))) do
			if node.type == "Notable" or node.type == "Keystone" then
				t_insert(notables, { from = spec.tree.nodes[node.id].dn, to = node, isNew = not spec.allocNodes[node.id] and take[spec.nodes[node.id]] or nil })
			end
		end
		t_sort(notables, function(a, b)
			if (a.isNew or false) ~= (b.isNew or false) then
				return b.isNew
			end
			return a.to.id < b.to.id
		end)
		t_insert(list, {
			index = index, key = tostring(seeds[1]), label = label, text = text, item = item, gain = gain, order = gain.score,
			seeds = seeds, notables = notables, isSame = seeds[2] ~= nil, entry = source.entry,
			entries = needsLeader and { source.entry } or nil, leaderKey = needsLeader and source.key or nil, takeNames = takeNames, points = points,
		})
		yieldNow(state)
	end
	return list, info
end

--- Works out what every version of a jewel would do in a socket. Runs in a coroutine.
---@param build table
---@param calcFunc fun(override: table): table
---@param base table What the character has now
---@param row table The socket, from UpgradeSearch:GetRows
---@param jewel table From UniqueJewels, with options
---@param measure fun(base: table, output: table): table Gives a gain with a score
---@param scores table Results for single passives to use again, for as long as the build doesn't change
---@return table[] options Best first: label, text, gain, nodes, entry
---@return table? info For timeless jewels: notables, leader
function JewelOptions.Rank(build, calcFunc, base, row, jewel, options, measure, scores)
	local state = {
		build = build, spec = build.spec, slotName = row.slotName, nodeId = row.slot.nodeId, calcFunc = calcFunc, measure = measure, scores = scores,
		start = GetTime(), base = base, row = row, jewel = jewel,
	}
	row.optionIndex, row.optionCount = nil, #options
	local list, info = { }, nil
	do
		local addNodes, removeNodes = state.spec:GetConquest(state.nodeId, nil)
		state.empty = calcFunc({ repSlotName = row.slotName, addNodes = addNodes, removeNodes = removeNodes })
	end
	if jewel.options == "number" then
		list, info = rankNumbers(state, options)
		options = { }
	end
	for index, source in ipairs(options) do
		row.optionIndex = index
		local option = { index = index, key = source.key, label = source.label, entry = source.entry, value = source.value, line = source.line, item = new("Item"):Item(source.raw) }
		local nodes = kinds[jewel.name](state, option)
		if nodes then
			option.nodes = { }
			for _, node in ipairs(nodes) do
				option.nodes[node] = true
			end
			option.gain = measure(base, calcFunc({ repSlotName = row.slotName, repItem = option.item, addNodes = option.nodes }))
			option.order = option.gain.score
			option.text = option.text or nodes[1] and "Take " .. getNames(state, nodes) or "Opens up nothing that helps"
			yieldNow(state)
		end
		option.order = option.order or -math.huge
		t_insert(list, option)
	end
	t_sort(list, function(a, b)
		if a.order ~= b.order then
			return a.order > b.order
		end
		return a.index < b.index
	end)
	while info and list[seedsListed + 1] do
		t_remove(list)
	end
	if list[1] and info and not list[2] then
		-- No number is better than another
		list[1].isAny, list[1].seeds, list[1].label = true, nil, "Any number"
		list[1].text = "They all do the same to your numbers"
	elseif list[1] and info then
		-- Good numbers are seldom for sale, so it helps to see what is
		t_insert(list, 1, { index = 0, key = "ANY", isAny = true, label = "Any number", order = math.huge, text = "Tries the cheapest copies that are for sale right now, each with its own number" })
	end
	return list, info
end

return JewelOptions
