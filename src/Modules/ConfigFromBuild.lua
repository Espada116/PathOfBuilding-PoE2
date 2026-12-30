-- Path of Building
--
-- Module: Config From Build
-- Works out which Config checkboxes a build backs up by itself, from its passives, items and skills.
-- An imported character says nothing about what happens in a fight, so this only answers what the
-- build keeps going on its own against the enemy set in Config. Anything that depends on the moment,
-- such as kills, being hit or standing still, is left to the player.
-- Nothing here changes the build.
--
local ipairs = ipairs
local m_max = math.max
local m_min = math.min
local s_format = string.format
local t_insert = table.insert

local ConfigFromBuild = { }

-- Something has to be active for at least this share of the time to be ticked
local minUptime = 0.75
-- "Recently" means in the past 4 seconds
local recently = 4
-- Shortest usual duration of Onslaught, Blind, Maim and Intimidate
local effectDuration = 4
local chargeDuration = 15
-- For chances that don't happen on every hit, so that the rate is unknown
local minUnknownChance = 20

-- Parts of a line that make it depend on the moment, or give the effect to something else
local situational = {
	"kill", "cull", "slain", "corpse", "devour", "destroyed", "dies?%f[%A]", "revive", "when hit%f[%A]", "hits? you", "you are hit", "block",
	"take a critical", "deflect", "low life", "full life", "would gain", "when you gain", "gained", "gaining", "generat", "instead", "lose",
	"cannot", "minion", "companion", "allies", "shade", "while at max", "socketed", "vaal", "shapeshift", "increased", "reduced", "raven",
}

local function isSituational(sentence)
	for _, pattern in ipairs(situational) do
		if sentence:match("%f[%a]" .. pattern) then
			return true
		end
	end
	return false
end

--- How much of the time something is active
---@param chance number Chance on each hit, from 0 to 1
---@param rate number Hits per second
---@param duration number Seconds
---@return number
function ConfigFromBuild.GetUptime(chance, rate, duration)
	return 1 - (1 - m_max(m_min(chance, 1), 0)) ^ (rate * duration)
end

--- The hits of the main skill, or of its minions
---@param output table
---@return table
local function getHits(output)
	return {
		rate = (output.HitSpeed or output.Speed or 0) * (output.HitChance or 100) / 100,
		crit = (output.CritChance or 0) / 100,
		output = output,
	}
end

-- Whether an effect described in a line stays active
local function staysActive(sentence, hits, duration)
	local chance = tonumber(sentence:match("([%d%.]+)%% chance") or sentence:match("([%d%.]+)%% global chance"))
	if sentence:match("on critical hit") or sentence:match("deal a critical hit") then
		return ConfigFromBuild.GetUptime((chance or 100) / 100 * hits.crit, hits.rate, duration) >= minUptime
	elseif sentence:match("on hit") or sentence:match("on melee hit") then
		return ConfigFromBuild.GetUptime((chance or 100) / 100, hits.rate, duration) >= minUptime
	end
	return not chance or chance >= minUnknownChance
end

--- Whether a sentence says that you gain a charge
---@param sentence string In lower case
---@param charge string "power", "frenzy" or "endurance"
---@return boolean
function ConfigFromBuild.GivesCharge(sentence, charge)
	if isSituational(sentence) then
		return false
	end
	for _, verb in ipairs({ "gain", "gains", "grant", "grants", "granting", "granted" }) do
		-- "a", "you a", "at least one", but not a longer text about something else
		local amount = sentence:match("%f[%a]" .. verb .. "%s+([%a%d%s]-)%s*" .. charge .. " charge")
		if amount and #amount <= 16 then
			return true
		end
	end
	return false
end

-- Every sentence that describes the build: { text, name of its source, whether it's about the main skill }
local function getSentences(env)
	local sentences = { }
	local function add(text, name, isMain)
		for line in StripEscapes(text):lower():gmatch("[^\n]+") do
			-- Split at full stops, but not at decimal points
			for sentence in (line .. " "):gsub("%.%s", "\n"):gmatch("[^\n]+") do
				t_insert(sentences, { text = sentence, name = name, isMain = isMain })
			end
		end
	end
	for _, node in pairs(env.allocNodes) do
		for _, line in ipairs(node.sd or { }) do
			add(line, node.dn, true)
		end
	end
	for _, item in pairs(env.player.itemList) do
		if item.type ~= "Flask" and item.type ~= "Charm" then
			for _, key in ipairs({ "implicitModLines", "enchantModLines", "runeModLines", "explicitModLines" }) do
				for _, modLine in ipairs(item[key] or { }) do
					local text = item:CheckModLineVariant(modLine) and itemLib.formatModLine(modLine)
					if text then
						add(text, item.title or item.name, true)
					end
				end
			end
		end
	end
	for _, activeSkill in ipairs(env.player.activeSkillList) do
		for _, effect in ipairs(activeSkill.effectList) do
			if effect.grantedEffect.description then
				add(effect.grantedEffect.description, effect.grantedEffect.name, activeSkill == env.player.mainSkill)
			end
		end
	end
	return sentences
end

--- Finds the checkboxes that the build backs up
---@param build table
---@return table<string, string> @Why each option can be ticked, by option name
function ConfigFromBuild.GetOptions(build)
	local options = { }
	local env = build.calcsTab.mainEnv
	local mainSkill = env and env.player.mainSkill
	if not mainSkill then
		return options
	end
	local playerHits = getHits(env.player.output)
	local minionHits = env.minion and env.minion.output and getHits(env.minion.output)
	local skillName = mainSkill.activeEffect.grantedEffect.name

	-- Charges and effects that the passives, items and gems describe
	-- Sorted, so that the same source is named every time
	local sentences = getSentences(env)
	table.sort(sentences, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.text < b.text
	end)
	local function tickFrom(var, what, duration, mainOnly, matches)
		for _, sentence in ipairs(sentences) do
			if (sentence.isMain or not mainOnly) and matches(sentence.text) and staysActive(sentence.text, playerHits, duration) then
				options[var] = s_format("%s %s", sentence.name, what)
				return
			end
		end
	end
	for _, charge in ipairs({ "Power", "Frenzy", "Endurance" }) do
		tickFrom("use" .. charge .. "Charges", "gives you " .. charge .. " Charges", chargeDuration, false, function(text)
			return ConfigFromBuild.GivesCharge(text, charge:lower())
		end)
	end
	for _, buff in ipairs({ "Onslaught", "Arcane Surge" }) do
		tickFrom("buff" .. buff:gsub(" ", ""), "gives you " .. buff, effectDuration, false, function(text)
			return text:match("%f[%a]gain " .. buff:lower()) and not isSituational(text)
		end)
	end
	for _, debuff in ipairs({ { "Blind", "Blinded", "Blinds" }, { "Maim", "Maimed", "Maims" }, { "Intimidate", "Intimidated", "Intimidates" } }) do
		local verb = debuff[1]:lower()
		tickFrom("conditionEnemy" .. debuff[2], debuff[3] .. " the enemies you hit", effectDuration, true, function(text)
			if isSituational(text) or text:match("against") then
				return false
			end
			return text:match("%f[%a]" .. verb .. "%f[%A].*on hit") or text:match("%f[%a]" .. verb .. " on critical hit") or text:match("causing them to " .. verb .. " targets")
		end)
	end

	-- Ailments that the main skill keeps on the enemy
	for _, ailment in ipairs({
		{ name = "Ignite", state = "Ignited", "conditionEnemyIgnited", "conditionEnemyBurning", recent = "conditionIgnitedEnemyRecently" },
		{ name = "Shock", state = "Shocked", "conditionEnemyShocked", recent = "conditionShockedEnemyRecently" },
		{ name = "Chill", state = "Chilled", "conditionEnemyChilled", "conditionEnemyChilledByYourHits", recent = "conditionChilledEnemyRecently" },
		{ name = "Bleed", state = "Bleeding", "conditionEnemyBleeding" },
		{ name = "Poison", state = "Poisoned", "conditionEnemyPoisoned" },
	}) do
		for hitsOwner, hits in pairs({ player = playerHits, minion = minionHits }) do
			local chance = (hits.output[ailment.name .. "Chance"] or 0) / 100
			local duration = hits.output[ailment.name .. "Duration"] or 0
			local uptime = ConfigFromBuild.GetUptime(chance, hits.rate, duration)
			if uptime >= minUptime then
				for _, var in ipairs(ailment) do
					options[var] = s_format("%s keeps the enemy %s about %d%% of the time", skillName, ailment.state, uptime * 100)
				end
			end
			if ailment.recent and hitsOwner == "player" and ConfigFromBuild.GetUptime(chance, hits.rate, recently) >= minUptime then
				options[ailment.recent] = s_format("%s does this nearly every %d seconds", skillName, recently)
			end
		end
	end

	-- Critical hits
	local function tickHits(var, chance, seconds, what)
		if mainSkill.activeEffect.statSet.skillFlags.hit and ConfigFromBuild.GetUptime(chance, playerHits.rate, seconds) >= minUptime then
			options[var] = s_format("%s lands a %s often enough", skillName, what)
		end
	end
	tickHits("conditionCritRecently", playerHits.crit, recently, "critical hit")
	tickHits("conditionSkillCritRecently", playerHits.crit, recently, "critical hit")
	tickHits("conditionCritInPast8Sec", playerHits.crit, 8, "critical hit")
	tickHits("conditionNonCritRecently", 1 - playerHits.crit, recently, "hit that isn't critical")

	-- What using the main skill means by itself
	local skillFlags = mainSkill.activeEffect.statSet.skillFlags
	if not mainSkill.skillData.triggered and (skillFlags.attack or skillFlags.spell) and playerHits.rate * recently >= 1 then
		options.conditionUsedSkillRecently = s_format("%s is your main skill", skillName)
		for _, element in ipairs({ "Fire", "Cold" }) do
			if mainSkill.skillTypes[SkillType[element]] then
				options["conditionUsed" .. element .. "SkillRecently"] = s_format("%s is a %s skill", skillName, element)
			end
		end
	end
	if skillFlags.attack and skillFlags.melee then
		options.conditionAtCloseRange = s_format("%s is a melee skill", skillName)
	end

	-- These are only offered when the build can apply them, see CalcPerform
	for _, element in ipairs({ "Fire", "Cold", "Lightning" }) do
		if env.player.modDB:Flag(nil, "Condition:CanApply" .. element .. "Exposure") then
			options["conditionEnemy" .. element .. "Exposure"] = s_format("Your build applies %s Exposure", element)
		end
	end
	return options
end

return ConfigFromBuild
