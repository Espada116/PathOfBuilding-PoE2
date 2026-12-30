-- Path of Building
--
-- Module: Unique Jewels
-- The unique jewels that differ from one copy to the next in ways that show in the character's numbers.
-- Knows what each can have, so that the trade site can be asked for the best copy.
--
local ipairs = ipairs
local t_insert = table.insert

local tradeHelpers = require("Classes.TradeHelpers")

local UniqueJewels = { }

-- With 'options' there are versions to pick from first, ranked by JewelOptions.
-- With 'own' the trade query generator already knows the stats
UniqueJewels.list = {
	{ name = "Against the Darkness", base = "Time-Lost Diamond", own = true, note = "Gives two bonuses to the passives around its socket" },
	{ name = "Controlled Metamorphosis", base = "Diamond", options = "ring", note = "Lets you take passives in a ring around its socket without a path. Shows which ring is best." },
	{ name = "Flesh Crucible", base = "Diamond", downsides = true, note = "Gives a keystone, at the price of less of something" },
	{ name = "From Nothing", base = "Diamond", options = "keystone", note = "Lets you take passives around a keystone without a path. Shows which keystone is best." },
	{ name = "Heart of the Well", base = "Diamond", own = true, note = "Has four modifiers that no other jewel can have" },
	{ name = "Heroic Tragedy", base = "Timeless Jewel", options = "number", note = "Changes the passives around its socket by the number on it. Shows which numbers are best for you." },
	{ name = "Megalomaniac", base = "Diamond", own = true, note = "Gives notable passives from anywhere on the tree" },
	{ name = "Pale Sovereign's Demand", base = "Diamond", own = true, note = "Grants affinities" },
	{ name = "Prism of Belief", base = "Diamond", note = "Gives levels to one skill. Looks for the skills that raise your numbers." },
	{ name = "Split Personality", base = "Ruby", options = "class", note = "Lets you take passives from another class's start. Shows which class is best." },
	{ name = "The Adorned", base = "Diamond", note = "Makes your corrupted magic jewels stronger. Only helps if you have some." },
	{ name = "Undying Hate", base = "Timeless Jewel", options = "number", note = "Changes the passives around its socket by the number on it. Shows which numbers are best for you." },
	{ name = "Voices", base = "Sapphire", options = "version", note = "Gives you more jewel sockets" },
}

local byName = { }
for _, jewel in ipairs(UniqueJewels.list) do
	byName[jewel.name] = jewel
end

function UniqueJewels.Get(name)
	return byName[name]
end

--- The unique jewel in the list that an item is a copy of
---@return string? name
function UniqueJewels.GetName(item)
	return item and item.rarity == "UNIQUE" and byName[item.title] and item.title or nil
end

local function getKey(text)
	return (text:gsub("%(%-?[%d%.]+%-%-?[%d%.]+%)", "#"):gsub("%d+%.?%d*", "#"):gsub("%+", ""):lower())
end

local entriesByKey
local function findEntry(line)
	if not entriesByKey then
		entriesByKey = { }
		for _, category in ipairs(tradeHelpers.getTradeStats()) do
			if category.id == "explicit" then
				for _, entry in ipairs(category.entries) do
					local key = getKey(entry.text)
					-- Stats of these jewels are options of one stat, e.g. explicit.stat_448592698|61
					if not entriesByKey[key] or entry.id:find("|", 1, true) then
						entriesByKey[key] = entry
					end
				end
			end
		end
	end
	return entriesByKey[getKey(line)]
end

local function getLines(name)
	if name == "The Adorned" then
		-- Its text is split over two lines in the item data
		return {
			"(13-127)% increased Effect of Jewel Socket Passive Skills containing Corrupted Magic Jewels",
			"(3-29)% increased Effect of Jewel Socket Passive Skills containing Corrupted Rare Jewels",
		}
	end
	local lines = { }
	for _, uniques in ipairs({ data.uniques.generated, data.uniques.jewel }) do
		for _, raw in ipairs(uniques) do
			if raw:match("^%s*([^\n]+)") == name then
				for line in raw:gmatch("[^\n]+") do
					if line:match("^{variant:") then
						t_insert(lines, (line:gsub("%b{}", "")))
					end
				end
				return lines
			end
		end
	end
	return lines
end

--- The stats a jewel can have, the way the trade query generator wants them
---@return table[]? modData nil if the generator has its own
function UniqueJewels.GetModData(name)
	local jewel = byName[name]
	if jewel.own or jewel.options then
		return nil
	end
	if not jewel.modData then
		jewel.modData = { }
		for _, line in ipairs(getLines(name)) do
			local entry = findEntry(line)
			if entry then
				local low, high = line:match("%(([%d%.]+)%-([%d%.]+)%)")
				low = tonumber(low or line:match("%d+%.?%d*")) or 1
				t_insert(jewel.modData, {
					tradeMod = entry,
					specialCaseData = { },
					usePositiveSign = line:match("^%+") ~= nil,
					AnyJewel = { min = low, max = tonumber(high) or low },
				})
			end
		end
	end
	return jewel.modData
end

-- What to call the version that a line stands for
local optionPatterns = {
	["Controlled Metamorphosis"] = "^Only affects Passives in (.+) Ring$",
	["From Nothing"] = "^Passives in radius of (.+) can be Allocated",
	["Heroic Tragedy"] = "by the line of (%a+)$",
	["Split Personality"] = "from the (%a+)'s starting point$",
	["Undying Hate"] = "in tribute to (%a+)$",
	["Voices"] = "^Allocates (%d+) Sinister",
}
local optionLabels = {
	["Controlled Metamorphosis"] = "%s Ring",
	["Split Personality"] = "%s's start",
	["Voices"] = "%s jewel sockets",
}
-- What every copy has besides the line that differs
local commonLines = {
	["Controlled Metamorphosis"] = "\nPassives in Radius can be Allocated without being connected to your tree\n-12% to all Elemental Resistances",
	["Heroic Tragedy"] = "\nPassives in radius are Conquered by the Kalguur\nHistoric",
	["Undying Hate"] = "\nPassives in radius are Conquered by the Abyssals\nHistoric",
}
local radii = { ["Controlled Metamorphosis"] = "Variable", ["From Nothing"] = "Small", ["Heroic Tragedy"] = "Very Large", ["Undying Hate"] = "Very Large" }

--- The versions of a jewel to pick from
---@return table[] options key, label, raw for an item, and entry: the stat of the trade site
function UniqueJewels.GetOptions(name)
	local jewel = byName[name]
	if not jewel.optionList then
		jewel.optionList = { }
		for _, line in ipairs(getLines(name)) do
			local key = line:match(optionPatterns[name])
			if key then
				local entry = findEntry(line)
				if not entry and jewel.base == "Timeless Jewel" then
					entry = findEntry(line .. (commonLines[name]:match("^(.-)\nHistoric"):gsub("\n", " ")) .. (name == "Undying Hate" and " Desecration makes this item unstable" or ""))
				end
				t_insert(jewel.optionList, {
					key = key,
					label = (optionLabels[name] or "%s"):format(key),
					line = line,
					entry = entry,
					-- Jewels with more sockets have the same stat with a higher number
					value = name == "Voices" and { min = tonumber(key), max = tonumber(key) } or nil,
					-- The same jewel with a number of choice
					makeRaw = jewel.options == "number" and function(seed)
						return "Rarity: UNIQUE\n" .. name .. "\nTimeless Jewel\nRadius: Very Large\nImplicits: 0\n" .. line:gsub("%(%d+%-%d+%)", seed) .. commonLines[name]
					end or nil,
					raw = "Rarity: UNIQUE\n" .. name .. "\n" .. jewel.base .. "\n" .. (radii[name] and "Radius: " .. radii[name] .. "\n" or "") .. "Implicits: 0\n"
						.. line:gsub("%((%d+)%-%d+%)", "%1") .. (commonLines[name] or ""),
				})
			end
		end
	end
	return jewel.optionList
end

return UniqueJewels
