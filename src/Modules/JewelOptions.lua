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
	if GetTime() - state.start > 50 then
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

local function rankTimeless(state, option)
	local conqueror = option.item.jewelData and option.item.jewelData.conqueredBy and option.item.jewelData.conqueredBy.conqueror
	local keystone
	for _, node in ipairs(state.spec.tree.legion.nodes) do
		if conqueror and node.id == conqueror.type .. "_keystone_" .. conqueror.id then
			keystone = node
		end
	end
	if not keystone then
		return
	end
	option.text = keystone.dn .. ": " .. table.concat(keystone.sd, ". "):gsub(":%. ", ": ")
	option.reachable = false
	local socket = state.spec.nodes[state.nodeId]
	local radii = socket and socket.nodesInRadius
	for id in pairs(radii and radii[veryLargeRadius] or { }) do
		local node = state.spec.nodes[id]
		if node and node.type == "Keystone" then
			option.reachable = true
		end
	end
	return { keystone }
end
kinds["Heroic Tragedy"] = rankTimeless
kinds["Undying Hate"] = rankTimeless

--- Works out what every version of a jewel would do in a socket. Runs in a coroutine.
---@param build table
---@param calcFunc fun(override: table): table
---@param base table What the character has now
---@param row table The socket, from UpgradeSearch:GetRows
---@param jewel table From UniqueJewels, with options
---@param measure fun(base: table, output: table): table Gives a gain with a score
---@param scores table Results for single passives to use again, for as long as the build doesn't change
---@return table[] options Best first: label, text, gain, nodes, entry
function JewelOptions.Rank(build, calcFunc, base, row, jewel, options, measure, scores)
	local state = {
		spec = build.spec, slotName = row.slotName, nodeId = row.slot.nodeId, calcFunc = calcFunc, measure = measure, scores = scores,
		empty = calcFunc({ repSlotName = row.slotName }), start = GetTime(),
	}
	local list = { }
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
	return list
end

return JewelOptions
