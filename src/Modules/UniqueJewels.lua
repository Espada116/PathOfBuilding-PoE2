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

-- With 'own' the trade query generator already knows the stats
UniqueJewels.list = {
	{ name = "Against the Darkness", base = "Time-Lost Diamond", own = true, note = "Gives two bonuses to the passives around its socket" },
	{ name = "Flesh Crucible", base = "Diamond", downsides = true, note = "Gives a keystone, at the price of less of something" },
	{ name = "Heart of the Well", base = "Diamond", own = true, note = "Has four modifiers that no other jewel can have" },
	{ name = "Megalomaniac", base = "Diamond", own = true, note = "Gives notable passives from anywhere on the tree" },
	{ name = "Pale Sovereign's Demand", base = "Diamond", own = true, note = "Grants affinities" },
	{ name = "Prism of Belief", base = "Diamond", note = "Gives levels to one skill. Looks for the skills that raise your numbers." },
	{ name = "The Adorned", base = "Diamond", note = "Makes your corrupted magic jewels stronger. Only helps if you have some." },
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
	if jewel.own then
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

return UniqueJewels
