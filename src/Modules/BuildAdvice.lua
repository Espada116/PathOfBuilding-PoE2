-- Path of Building
--
-- Module: Build Advice
-- Works out what to do next with a build, from the calculated output and the state of the tabs.
-- Nothing here changes the build.
--
local ipairs = ipairs
local s_format = string.format
local t_insert = table.insert

local BuildAdvice = { }

---@class BuildAdviceEntry
---@field text string            Short line for the side bar
---@field detail string?         What it means and what to do about it
---@field mode string            Tab to open
---@field modeName string        Name of that tab
---@field problem boolean?       Something is wrong, instead of something that could be better
---@field open fun(build: table)? Extra step once the tab is open

local modeNames = { TREE = "Tree", SKILLS = "Skills", ITEMS = "Items", CONFIG = "Config" }

local elements = { "Fire", "Cold", "Lightning" }

-- Equipment every character can wear. Weapons are left out, since some builds fight without one.
local gearSlots = { "Helmet", "Body Armour", "Gloves", "Boots", "Amulet", "Ring 1", "Ring 2", "Belt" }

-- The most supports one skill can have
local maxSupports = 5

local function joinNames(names)
	if #names < 2 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1).." and "..names[#names]
end

local function count(number, singular, plural)
	return s_format("%d %s", number, number == 1 and singular or plural or singular.."s")
end

--- Finds the tab where a warning from the calculations can be solved
---@param line string
---@return string
function BuildAdvice.GetWarningMode(line)
	local lower = line:lower()
	if lower:match("passive") or lower:match("ascendancy points") then
		return "TREE"
	elseif lower:match("reserv") or lower:match("gem") or lower:match("to use:") or lower:match("dps exceeds") or lower:match("life costs") then
		return "SKILLS"
	end
	return "ITEMS"
end

--- Says the most common warnings in fewer and plainer words
---@param line string
---@return string
function BuildAdvice.ShortenWarning(line)
	local pool = line:match("^Your unreserved (%a+) is negative$")
	if pool then
		return s_format("Your skills need more %s", pool)
	end
	local attribute, name = line:match("^You do not meet the (%a+) requirement of (.+)$")
	if attribute then
		return s_format("Too little %s for %s", attribute, name)
	end
	return line
end

local function openMainSkill(build)
	local group = build.skillsTab.socketGroupList[build.mainSocketGroup]
	if group then
		build.skillsTab:SetDisplayGroup(group)
	end
end

--- Whether nothing has been put into the build yet
function BuildAdvice.IsEmpty(build)
	if build.spec:CountAllocNodes() > 0 then
		return false
	end
	for _, group in ipairs(build.skillsTab.socketGroupList) do
		if not group.source then
			return false
		end
	end
	for _, slot in ipairs(build.itemsTab.orderedSlots) do
		if slot.selItemId ~= 0 then
			return false
		end
	end
	return true
end

--- Lists what to do next, most important first
---@param build table
---@param warnings string[]? @warnings already found by the calculations
---@return BuildAdviceEntry[] advice
---@return boolean started @false while a basic part of the build is still missing
function BuildAdvice.List(build, warnings)
	local advice, hints = { }, { }
	local output = build.calcsTab.mainOutput
	local mainSkill = build.calcsTab.mainEnv.player.mainSkill
	local function add(list, mode, text, detail, open)
		t_insert(list, { mode = mode, modeName = modeNames[mode], text = text, detail = detail, open = open, problem = list == advice })
	end

	for _, line in ipairs(warnings or { }) do
		local points, set = line:match("^You have (%d+) Weapon set (%d) passives available$")
		if points then
			add(hints, "TREE", s_format("%s left for weapon set %s", count(tonumber(points), "point"), set), "Your other weapon set already uses these points, so spending them here costs nothing extra.", function()
				build.spec.allocMode = tonumber(set)
			end)
		else
			local short = BuildAdvice.ShortenWarning(line)
			add(advice, BuildAdvice.GetWarningMode(line), short, short ~= line and line.."." or nil)
		end
	end

	-- What is still missing altogether
	local passives = build.spec:CountAllocNodes()
	local mainGroup = build.skillsTab.socketGroupList[build.mainSocketGroup]
	local hasSkill = false
	for _, group in ipairs(build.skillsTab.socketGroupList) do
		hasSkill = hasSkill or not group.source and group.gemList[1] ~= nil
	end
	local emptySlots, wornSlots = { }, 0
	for _, slotName in ipairs(gearSlots) do
		local slot = build.itemsTab.slots[slotName]
		if slot and slot.selItemId ~= 0 then
			wornSlots = wornSlots + 1
		elseif slot then
			t_insert(emptySlots, slotName)
		end
	end
	if not hasSkill then
		add(hints, "SKILLS", "Choose your main skill", "Every damage number depends on it. Add a skill, then pick its gem and supports.")
	end
	if passives == 0 then
		add(hints, "TREE", "Spend your first passive points", "Click a passive to take it along with the path to it.")
	end
	if wornSlots == 0 then
		add(hints, "ITEMS", "Add your equipment", "Paste items you copied in the game, or pick from the lists of uniques and rares.")
	end
	local started = hasSkill and passives > 0 and wornSlots > 0

	-- Damage
	local skillFlags = mainSkill.activeEffect.statSet and mainSkill.activeEffect.statSet.skillFlags or { }
	if hasSkill and skillFlags.disable then
		t_insert(advice, 1, { mode = "SKILLS", modeName = modeNames.SKILLS, problem = true, open = openMainSkill,
			text = "Your main skill can't be used",
			detail = (mainSkill.disableReason or "It doesn't work with what you have equipped")..".",
		})
	end

	if started then
		local low, gaps = { }, { }
		for _, element in ipairs(elements) do
			local missing = output["Missing"..element.."Resist"] or 0
			if missing > 0 then
				t_insert(low, element)
				t_insert(gaps, s_format("%s needs %d%% more", element, missing))
			end
		end
		if #low == 1 then
			local resist, missing = output[low[1].."Resist"], output["Missing"..low[1].."Resist"]
			add(hints, "ITEMS", s_format("%s resistance is %d%% short", low[1], missing), s_format("It is %d%% and can go up to %d%%. Look for it on armour, rings, amulets and belts.", resist, resist + missing))
		elseif #low > 1 then
			add(hints, "ITEMS", (#low == 3 and "Elemental" or joinNames(low)).." resistances are low", joinNames(gaps).." to reach the maximum. Look for them on armour, rings, amulets and belts.")
		end
		if not output.ChaosInoculation and (output.ChaosResist or 0) < 0 then
			add(hints, "ITEMS", "Chaos resistance is below zero", s_format("At %d%% you take extra Chaos damage. Look for it on armour, rings, amulets and belts.", output.ChaosResist))
		end

		if not build.characterLevelAutoMode then
			-- Quests give more points than this, so it is the least that can be left
			local left = build.characterLevel - 1 + (output.ExtraPoints or 0) - (build.passivesSpent or passives)
			if left > 0 then
				add(hints, "TREE", s_format("%s left to spend", count(left, "passive point")), s_format("Level %d alone gives you %d. Points from quests come on top of that.", build.characterLevel, build.characterLevel - 1))
			end
		end

		if mainGroup and not mainGroup.source then
			local supports, skills = 0, 0
			for _, gem in ipairs(mainGroup.gemList) do
				if gem.gemData and gem.enabled then
					if gem.gemData.grantedEffect.support then
						supports = supports + 1
					else
						skills = skills + 1
					end
				end
			end
			if skills == 1 and supports < maxSupports then
				add(hints, "SKILLS", s_format("Main skill has %d of %d supports", supports, maxSupports), "Each support gem you add makes the skill stronger. You need a free support socket on the skill gem in the game.", openMainSkill)
			end
		end
		if skillFlags.attack and skillFlags.hit and output.HitChance and output.HitChance > 0 and output.HitChance < 90 then
			add(hints, "ITEMS", s_format("%d%% of your attacks miss", 100 - output.HitChance), "More accuracy fixes this. Look for it on gloves, rings, amulets and your weapon.")
		end
		if #emptySlots > 0 then
			add(hints, "ITEMS", #emptySlots == 1 and "Nothing worn as "..emptySlots[1] or s_format("%d equipment slots are empty", #emptySlots), "Still empty: "..joinNames(emptySlots)..".")
		end
		if (output.SpiritUnreserved or 0) >= 30 then
			add(hints, "SKILLS", s_format("%d Spirit is not being used", output.SpiritUnreserved), "Spirit pays for skills that stay on, such as heralds, auras and minions.")
		end
	end

	for _, hint in ipairs(hints) do
		hint.problem = false
		t_insert(advice, hint)
	end
	return advice, started
end

return BuildAdvice
