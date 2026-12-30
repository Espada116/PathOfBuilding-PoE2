-- Path of Building
--
-- Module: Mobalytics
-- Reads build guides from mobalytics.gg. A guide is a list of stages, such as "Level 15-28" or
-- "Endgame", and each stage has its own passives, skills and equipment.
-- The site has no documented way to do this, so every field may be missing.
--
local ipairs = ipairs
local pairs = pairs
local t_insert = table.insert

local dkjson = require("dkjson")

local Mobalytics = { }

local endpoint = "https://mobalytics.gg/api/poe-2/v1/graphql/query"

local slots = {
	{ "helmet", "Helmet" }, { "body", "Body Armour" }, { "gloves", "Gloves" }, { "boots", "Boots" },
	{ "amulet", "Amulet" }, { "leftRing", "Ring 1" }, { "rightRing", "Ring 2" }, { "extraRing", "Ring 3" }, { "belt", "Belt" },
	{ "flask1", "Flask 1" }, { "flask2", "Flask 2" }, { "charm1", "Charm 1" }, { "charm2", "Charm 2" }, { "charm3", "Charm 3" },
}
local weaponSlots = {
	{ "mainHand", "set1", "Weapon 1" }, { "offHand", "set1", "Weapon 2" },
	{ "mainHand", "set2", "Weapon 1 Swap" }, { "offHand", "set2", "Weapon 2 Swap" },
	{ "mainHand", "set3", "Weapon 1 Set 3" }, { "offHand", "set3", "Weapon 2 Set 3" },
}

local function getQueryFields()
	local equipment = "mainHand { set1 { ...Slot } set2 { ...Slot } set3 { ...Slot } } offHand { set1 { ...Slot } set2 { ...Slot } set3 { ...Slot } }"
	equipment = equipment:gsub("%.%.%.Slot", "commonItem { ...Item }")
	for _, slot in ipairs(slots) do
		equipment = equipment .. " " .. slot[1] .. " { commonItem { ...Item } }"
	end
	return "id tags { data { groupSlug name } }"
		.. " content { ... on NgfDocumentCmWidgetContentVariantsV1 { data { childrenVariants { id title } } } }"
		.. " data { name buildVariants { values { id"
		.. " passiveTree { mainTree { selectedSlugs } set1Tree { selectedSlugs } set2Tree { selectedSlugs } set3Tree { selectedSlugs } ascendancyTree { selectedSlugs } }"
		.. " skillGems { gems { activeSkill { name gemSlug level } subSkills { gemSlug } } }"
		.. " equipment { " .. equipment .. " } } } }"
end

--- Reads a link to a guide
---@param text string
---@return {slug: string, author: string?, id: string?, url: string}?
function Mobalytics.ParseLink(text)
	local path = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^https?://", ""):gsub("^www%.", ""):gsub("[?#].*$", ""):gsub("/+$", "")
	path = path:match("^mobalytics%.gg/(.+)$")
	if not path then
		return
	end
	-- Translated pages have the language in front, e.g. /de/poe-2/builds/...
	path = path:gsub("^%l%l/", ""):gsub("^%l%l_%l%l/", "")
	local slugPattern = "([%w%-_%.~%%]+)$"
	local slug = path:match("^poe%-2/builds/" .. slugPattern)
	if slug then
		return { slug = slug, url = "https://mobalytics.gg/" .. path }
	end
	local author, authorSlug = path:match("^poe%-2/profile/([%w%-_%.~%%]+)/builds/" .. slugPattern)
	if author then
		local id = authorSlug:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")
		return { slug = authorSlug, author = author, id = id, url = "https://mobalytics.gg/" .. path }
	end
end

local function decodeUrl(text)
	return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

--- The request for the guide behind a link
---@return string body
---@return string header
function Mobalytics.GetRequest(link)
	local field, inputType, input
	if link.id then
		field, inputType, input = "userGeneratedDocumentById", "Poe2UserGeneratedDocumentInputById", { id = link.id }
	elseif link.author then
		field, inputType = "userGeneratedDocumentBySlugifiedNameV2", "NgfUserGeneratedDocumentInputBySlugifiedNameV2"
		input = { authorProfileName = decodeUrl(link.author), slugifiedName = decodeUrl(link.slug), type = "builds" }
	else
		field, inputType, input = "userGeneratedDocumentBySlug", "Poe2UserGeneratedDocumentInputBySlug", { slug = decodeUrl(link.slug), type = "builds" }
	end
	local query = "query GetGuide($input: " .. inputType .. "!) { poe2 { documents { " .. field .. "(input: $input) { error errorMessage data { " .. getQueryFields() .. " } } } } }"
		.. " fragment Item on Poe2DocumentUgWidgetEquipmentCommonV1 { name isUnique explicitDescriptions { description } }"
	local body = dkjson.encode({ operationName = "GetGuide", variables = { input = input }, query = query })
	return body, "Content-Type: application/json\nAccept: application/json\nOrigin: https://mobalytics.gg\nReferer: " .. link.url
end

-- Text from the site, without anything the program would read as a colour
local function clean(text)
	return type(text) == "string" and (text:gsub("%^", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) or ""
end

local function asTable(value)
	return type(value) == "table" and value or { }
end

--- The levels a stage is meant for, going by its title
---@param title string
---@param isFirst boolean
---@return integer? minLevel
---@return integer? maxLevel
function Mobalytics.GetLevels(title, isFirst)
	local lower = title:lower()
	-- Numbers in brackets at the end only count the stages
	lower = lower:gsub("{%d+}", "")
	for from, to in lower:gmatch("%f[%d](%d+)%s*[%-~]%s*(%d+)%f[%D]") do
		from, to = tonumber(from), tonumber(to)
		if from >= 1 and from < to and to <= 100 then
			local open = lower:match("%f[%d]" .. from .. "%s*[%-~]%s*" .. to .. "%s*%+")
			return from, open and 100 or to
		end
	end
	local from, to = lower:match("%f[%d](%d+)%s+%a+%s+(%d+)%f[%D]")
	from, to = tonumber(from), tonumber(to)
	if from and from >= 1 and from < to and to <= 100 then
		return from, to
	end
	local open = tonumber(lower:match("%f[%d](%d+)%s*%+"))
	if open and open >= 1 and open <= 100 then
		return open, 100
	end
	local single = tonumber(lower:match("%f[%a]level%s*(%d+)%f[%D]") or lower:match("%f[%a]lvl?%.?%s*(%d+)%f[%D]"))
	if single and single >= 1 and single <= 100 then
		if isFirst then
			return 1, single
		end
		return single
	end
end

local function getNodeIds(tree, mode, passives)
	for _, slug in ipairs(asTable(asTable(tree).selectedSlugs)) do
		local id = tonumber(tostring(slug):match("^node%-(%d+)$"))
		if id and not passives[id] then
			passives[id] = mode
		end
	end
end

local function addItem(items, slot, name)
	local item = asTable(asTable(slot).commonItem)
	if clean(item.name) == "" then
		return
	end
	local stats = { }
	for _, line in ipairs(asTable(item.explicitDescriptions)) do
		local text = clean(asTable(line).description)
		if text ~= "" then
			t_insert(stats, text)
		end
	end
	-- Some names say in brackets which version is meant
	t_insert(items, { slot = name, name = clean(item.name):gsub("%s*%b()$", ""), unique = item.isUnique == true, stats = stats })
end

--- Turns the answer of the site into a guide
---@param body string
---@return table? guide
---@return string? errMsg
function Mobalytics.ReadGuide(body)
	local response = dkjson.decode(body)
	if type(response) ~= "table" then
		return nil, "Mobalytics sent something that isn't a guide."
	end
	local problem = asTable(response.errors)[1]
	if problem then
		return nil, "Mobalytics couldn't answer: " .. clean(asTable(problem).message)
	end
	local _, result = next(asTable(asTable(asTable(response.data).poe2).documents))
	result = asTable(result)
	local document = asTable(result.data)
	local values = asTable(asTable(asTable(document.data).buildVariants).values)
	if not document.id then
		return nil, "Mobalytics has no guide at this link."
	end

	local guide = { name = clean(asTable(document.data).name), stages = { } }
	for _, tag in ipairs(asTable(asTable(document.tags).data)) do
		if tag.groupSlug == "class" then
			guide.class = clean(tag.name)
		elseif tag.groupSlug == "ascendancy" then
			guide.ascendancy = clean(tag.name)
		end
	end

	-- The titles and the order are kept apart from what the stages contain
	local variantById, order = { }, { }
	for _, variant in ipairs(values) do
		if variant.id and not variantById[variant.id] then
			variantById[variant.id] = variant
		end
	end
	for _, widget in ipairs(asTable(document.content)) do
		for _, entry in ipairs(asTable(asTable(asTable(widget).data).childrenVariants)) do
			if variantById[entry.id] then
				t_insert(order, { variant = variantById[entry.id], title = clean(entry.title) })
				variantById[entry.id] = nil
			end
		end
	end
	for _, variant in ipairs(values) do
		if variantById[variant.id] then
			t_insert(order, { variant = variant, title = "" })
			variantById[variant.id] = nil
		end
	end

	for index, entry in ipairs(order) do
		local variant = entry.variant
		local stage = { id = tostring(variant.id), title = entry.title:gsub("%s*{%d+}$", ""), passives = { }, skills = { }, items = { } }
		if stage.title == "" then
			stage.title = #order == 1 and "The whole guide" or "Stage " .. index
		end
		stage.minLevel, stage.maxLevel = Mobalytics.GetLevels(entry.title, index == 1)
		local tree = asTable(variant.passiveTree)
		getNodeIds(tree.set1Tree, 1, stage.passives)
		getNodeIds(tree.set2Tree, 2, stage.passives)
		getNodeIds(tree.set3Tree, 3, stage.passives)
		getNodeIds(tree.mainTree, 0, stage.passives)
		getNodeIds(tree.ascendancyTree, 0, stage.passives)
		for _, gems in ipairs(asTable(asTable(variant.skillGems).gems)) do
			local active = asTable(gems.activeSkill)
			if active.gemSlug or active.name then
				local skill = { slug = active.gemSlug, name = clean(active.name), level = tonumber(active.level), supports = { } }
				for _, support in ipairs(asTable(gems.subSkills)) do
					if type(support.gemSlug) == "string" then
						t_insert(skill.supports, support.gemSlug)
					end
				end
				t_insert(stage.skills, skill)
			end
		end
		local equipment = asTable(variant.equipment)
		for _, slot in ipairs(weaponSlots) do
			addItem(stage.items, asTable(equipment[slot[1]])[slot[2]], slot[3])
		end
		for _, slot in ipairs(slots) do
			addItem(stage.items, equipment[slot[1]], slot[2])
		end
		if next(stage.passives) or stage.skills[1] or stage.items[1] then
			t_insert(guide.stages, stage)
		end
	end
	if not guide.stages[1] then
		return nil, "This guide has no passives, skills or items to compare with."
	end
	return guide
end

--- Downloads a guide
---@param link table From ParseLink
---@param callback fun(guide: table?, errMsg: string?)
function Mobalytics.Download(link, callback)
	local body, header = Mobalytics.GetRequest(link)
	launch:DownloadPage(endpoint, function(response, errMsg)
		if errMsg then
			callback(nil, "Couldn't get the guide from Mobalytics (" .. clean(errMsg) .. "). Try again in a moment.")
			return
		end
		callback(Mobalytics.ReadGuide(response.body))
	end, { header = header, body = body })
end

return Mobalytics
