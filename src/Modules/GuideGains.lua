-- Path of Building
--
-- Module: Guide Gains
-- Tries the changes a guide asks for on the character, one at a time, to find out which ones matter most.
-- Nothing in the build is changed: whatever is touched for a calculation is put back right after it.
--
local ipairs = ipairs
local pairs = pairs
local m_max = math.max
local s_format = string.format
local t_insert = table.insert
local t_remove = table.remove
local t_sort = table.sort

local guideCompare = LoadModule("Modules/GuideCompare")

local GuideGains = { }

-- Smaller changes than this, in percent, aren't worth a mention
local noticeable = 0.1

local function getDPS(output)
	return m_max(output.CombinedDPS or 0, output.Minion and output.Minion.CombinedDPS or 0)
end

---@return {dps: number, pool: number, score: number}
local function getGain(base, output)
	local function change(old, new)
		return old > 0 and (new / old - 1) * 100 or 0
	end
	local gain = { dps = change(getDPS(base), getDPS(output)), pool = change(base.TotalEHP or 0, output.TotalEHP or 0) }
	gain.score = gain.dps + gain.pool
	return gain
end

--- "+5.2% DPS, +1% hit pool"
---@return string? text Nothing if the change makes no difference
function GuideGains.Describe(gain)
	local parts = { }
	for _, part in ipairs({ { gain.dps, "DPS" }, { gain.pool, "hit pool" } }) do
		if part[1] >= noticeable or part[1] <= -noticeable then
			t_insert(parts, (s_format("%+.1f%% %s", part[1], part[2]):gsub("%.0%%", "%%")))
		end
	end
	return parts[1] and table.concat(parts, ", ") or nil
end

local function makeGem(gemData, level)
	return {
		level = level, quality = 0, count = 1, enabled = true, enableGlobal1 = true, enableGlobal2 = true,
		gemId = gemData.id, gemData = gemData, nameSpec = gemData.name, skillId = gemData.grantedEffectId, statSet = { }, statSetCalcs = { },
	}
end

--- The supports of a skill as the guide has them, for as far as they're known
local function getSupports(skill)
	local gems = { }
	for _, slug in ipairs(skill.supports) do
		local gemData = guideCompare.FindGem(slug)
		if gemData and gemData.grantedEffect.support then
			t_insert(gems, makeGem(gemData, 1))
		end
	end
	return gems
end

local function calcWithSupports(calcFunc, group, skill)
	local ownGems, ownDisplay = group.gemList, group.displayGemList
	group.gemList = { }
	for _, gem in ipairs(ownGems) do
		if not (gem.gemData and gem.gemData.grantedEffect.support) then
			t_insert(group.gemList, gem)
		end
	end
	for _, gem in ipairs(getSupports(skill)) do
		t_insert(group.gemList, gem)
	end
	local output = calcFunc()
	group.gemList, group.displayGemList = ownGems, ownDisplay
	return output
end

local function calcWithSkill(calcFunc, build, skill)
	local gemData = guideCompare.FindGem(skill.slug)
	local groups = build.skillsTab.socketGroupList
	-- As good as the best gem the character has now
	local level = 1
	for _, group in ipairs(groups) do
		for _, gem in ipairs(group.gemList) do
			if gem.gemData and not gem.gemData.grantedEffect.support then
				level = m_max(level, gem.level or 1)
			end
		end
	end
	local group = { label = "", enabled = true, set1 = true, set2 = true, set3 = true, gemList = { makeGem(gemData, level) } }
	for _, gem in ipairs(getSupports(skill)) do
		t_insert(group.gemList, gem)
	end
	t_insert(groups, group)
	local output = calcFunc()
	t_remove(groups)
	return output
end

--- The line that takes a stat on an item from what it is to what the guide has
local function getMissingPart(stat)
	if not stat.own then
		return stat.line
	end
	local values = { stat.low - stat.own.low, stat.high - stat.own.high }
	local index = 0
	return (stat.line:gsub("%d+%.?%d*", function(number)
		index = index + 1
		local isRange = stat.high ~= stat.low
		if index == 1 or index == 2 and isRange then
			return s_format("%d", m_max(values[index], 0))
		end
		return number
	end))
end

local function calcWithStat(calcFunc, row, stat)
	local item = new("Item"):Item(row.item:BuildRaw() .. "\n" .. getMissingPart(stat))
	item:BuildModList()
	return calcFunc({ repSlotName = row.ownSlot, repItem = item })
end

local function findUnique(name)
	for _, unique in pairs(main.uniqueDB.loading and { } or main.uniqueDB.list) do
		if unique.title == name then
			return unique
		end
	end
end

--- The changes to try. Each one gives its result to a part of the comparison, as `gain`.
---@param compared table From GuideCompare.Compare
---@param stage table
---@return {target: table, title: string, run: fun(calcFunc: function): table?}[]
function GuideGains.GetTasks(compared, stage, build)
	local tasks = { }
	local mainGroup = build.skillsTab.socketGroupList[build.mainSocketGroup]
	local weaponSet = mainGroup and build.skillsTab:GetSocketGroupWeaponSet(mainGroup) or 1
	for _, row in ipairs(compared.skills) do
		local skill = stage.skills[row.index]
		if row.state == "missing" then
			if skill.slug and guideCompare.FindGem(skill.slug) and not row.needLevel then
				t_insert(tasks, { target = row, title = "Add " .. row.name, run = function(calcFunc)
					return calcWithSkill(calcFunc, build, skill)
				end })
			end
		elseif row.group and row.supportsDiffer then
			t_insert(tasks, { target = row, title = row.name .. ": use the guide's supports", run = function(calcFunc)
				return calcWithSupports(calcFunc, row.group, skill)
			end })
		end
	end
	for _, row in ipairs(compared.items) do
		if row.unique and row.state ~= "done" and not row.needLevel then
			local unique = findUnique(row.name)
			if unique then
				t_insert(tasks, { target = row, title = row.slot .. ": " .. row.name, run = function(calcFunc)
					return calcFunc({ repSlotName = row.ownSlot or row.slot, repItem = unique })
				end })
			end
		-- Stats can't be put on a unique item, so there's nothing to add to one
		elseif row.item and not row.unique and row.item.rarity ~= "UNIQUE" and row.item.rarity ~= "RELIC" then
			for _, stat in ipairs(row.stats) do
				if stat.state ~= "done" then
					t_insert(tasks, { target = stat, title = row.slot .. ": " .. stat.line, run = function(calcFunc)
						return calcWithStat(calcFunc, row, stat)
					end })
				end
			end
		end
	end
	for _, node in ipairs(compared.passives.missing) do
		local mode = stage.passives[node.id]
		-- Passives for the other weapon set don't help the main skill
		if node.path and node.path[1] and (mode == 0 or mode == weaponSet) then
			local points = #node.path
			compared.passives.gains = compared.passives.gains or { }
			compared.passives.gains[node.id] = { }
			t_insert(tasks, { target = compared.passives.gains[node.id], title = s_format("Take %s (%d %s)", node.dn, points, points == 1 and "point" or "points"), run = function(calcFunc)
				local nodes = { }
				for _, step in ipairs(node.path) do
					nodes[step] = true
				end
				return calcFunc({ addNodes = nodes })
			end })
		end
	end
	return tasks
end

--- Works through the tasks for a moment
---@param tasks table
---@param milliseconds number
---@return boolean finished
function GuideGains.Run(tasks, calcFunc, base, milliseconds)
	local start = GetTime()
	tasks.nextIndex = tasks.nextIndex or 1
	while tasks[tasks.nextIndex] do
		local task = tasks[tasks.nextIndex]
		tasks.nextIndex = tasks.nextIndex + 1
		local output = task.run(calcFunc)
		local spirit = output.SpiritUnreserved or 0
		if spirit < 0 and spirit < (base.SpiritUnreserved or 0) then
			task.target.needSpirit = -spirit
		else
			task.target.gain = getGain(base, output)
			task.gain = task.target.gain
		end
		if GetTime() - start >= milliseconds then
			break
		end
	end
	return tasks[tasks.nextIndex] == nil
end

--- The tasks that help most, best first
function GuideGains.GetBest(tasks, limit)
	local best = { }
	for _, task in ipairs(tasks) do
		if task.gain and task.gain.score >= 0.5 then
			t_insert(best, task)
		end
	end
	t_sort(best, function(a, b)
		if a.gain.score ~= b.gain.score then
			return a.gain.score > b.gain.score
		end
		return a.title < b.title
	end)
	while #best > limit do
		t_remove(best)
	end
	return best
end

return GuideGains
