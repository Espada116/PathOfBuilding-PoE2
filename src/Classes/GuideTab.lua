-- Path of Building
--
-- Class: Guide Tab
-- Compares the current build with a build guide from mobalytics.gg, one stage of the guide at a time.
--
local ipairs = ipairs
local m_floor = math.floor
local m_max = math.max
local s_format = string.format
local t_insert = table.insert

local mobalytics = LoadModule("Modules/Mobalytics")
local guideCompare = LoadModule("Modules/GuideCompare")
local guideGains = LoadModule("Modules/GuideGains")

local headerHeight = 158
local columnGap = 14
local columnPadding = 12
local doneCode = "^x55B36A"
-- The list of changes that help most
local bestLimit = 5
local bestHeight = 60 + bestLimit * 22
-- How long to spend on trying changes each frame, in milliseconds
local gainTime = 25

---@class GuideTab: ControlHost, Control
local GuideTabClass = newClass("GuideTab", "ControlHost", "Control")

function GuideTabClass:GuideTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.tooltip = new("Tooltip"):Tooltip()

	self.controls.link = new("EditControl"):EditControl({ "TOPLEFT", self, "TOPLEFT" }, { 16, 16, 0, 24 }, "", nil, "^%C\t\n", nil, nil, nil, nil, true)
	self.controls.link:SetPlaceholder("Paste the link of a Mobalytics guide")
	self.controls.link.width = function()
		return m_floor(math.min(640, self.width - 32 - 120 - 8 - (self.link and 150 or 0)))
	end
	self.controls.link.enterFunc = function()
		self:GetGuide()
	end
	self.controls.get = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.link, "RIGHT" }, { 8, 0, 120, 24 }, function()
		return self.loading and "Getting it..." or self:IsLinkNew() and "Get guide" or "Refresh"
	end, function()
		self:GetGuide()
	end)
	self.controls.get.textHeight = 16
	self.controls.get.enabled = function()
		return not self.loading and self.controls.link.buf:match("%S") ~= nil
	end
	self.controls.open = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.get, "RIGHT" }, { 8, 0, 142, 24 }, "Open in browser", function()
		OpenURL(self.link.url)
	end)
	self.controls.open.textHeight = 16
	self.controls.open.shown = function()
		return self.link ~= nil
	end

	self.controls.stage = new("DropDownControl"):DropDownControl({ "TOPLEFT", self, "TOPLEFT" }, { 16, 118, 0, 24 }, nil, function(index)
		-- The stage that fits the level keeps following the level
		self.stageId = index ~= self.fittingStage and self.guide.stages[index].id or nil
		self.compared = nil
		self.modFlag = true
	end)
	self.controls.stage.shown = function()
		return self.guide ~= nil
	end
	self.controls.stage.tooltipFunc = function(tooltip)
		tooltip:Clear()
		if self.controls.stage.dropped then
			return
		end
		tooltip.maxWidth = 420
		tooltip:AddLine(16, "^7The part of the guide to compare with. The one that fits your level is picked for you. If the guide doesn't say which levels a stage is for, it's the one you have the most of.")
	end
	self.controls.showOnTree = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.stage, "RIGHT" }, { 8, 0, 190, 24 }, "Show it on my tree", function()
		self:ShowOnTree()
	end)
	self.controls.showOnTree.textHeight = 16
	self.controls.showOnTree.tooltipText = "^7Opens the passive tree with the guide on top: green passives are still to take, red ones aren't in the guide."
	self.controls.showOnTree.shown = function()
		return self.guide ~= nil and next(self:GetStage().passives) ~= nil
	end

	self.controls.useSkill = new("ButtonControl"):ButtonControl({ "LEFT", self.controls.showOnTree, "RIGHT" }, { 8, 0, 0, 24 }, function()
		return self.otherMainSkill and "Use " .. self.otherMainSkill.name .. " as main skill" or ""
	end, function()
		local build = self.build
		build.mainSocketGroup = isValueInArray(build.skillsTab.socketGroupList, self.otherMainSkill.group) or build.mainSocketGroup
		build.modFlag = true
		build.buildFlag = true
	end)
	self.controls.useSkill.width = function(control)
		return DrawStringWidth(16, "VAR", control:GetProperty("label")) + 24
	end
	self.controls.useSkill.textHeight = 16
	self.controls.useSkill.style = "PRIMARY"
	self.controls.useSkill.tooltipText = "^7The guide is built around this skill, but your build counts the damage of another one."
	self.controls.useSkill.shown = function()
		return self.guide ~= nil and self.otherMainSkill ~= nil
	end

	self.controls.scrollBar = new("ScrollBarControl"):ScrollBarControl({ "TOPRIGHT", self, "TOPRIGHT" }, { 0, headerHeight, 18, 0 }, 60, "VERTICAL", true)
	self.controls.scrollBar.height = function()
		return self.height - headerHeight
	end
	return self
end

function GuideTabClass:Load(xml)
	local url = xml.attrib and xml.attrib.link
	self.link = url and mobalytics.ParseLink(url)
	if self.link then
		self.controls.link:SetText(self.link.url)
		self.stageId = xml.attrib.stage
	end
end

function GuideTabClass:Save(xml)
	xml.attrib = {
		link = self.link and self.link.url,
		stage = self.stageId,
	}
end

--- Whether the box holds another link than the guide that is shown
function GuideTabClass:IsLinkNew()
	local link = mobalytics.ParseLink(self.controls.link.buf)
	return not self.link or not link or link.url ~= self.link.url
end

function GuideTabClass:GetGuide()
	if self.loading then
		return
	end
	local text = self.controls.link.buf
	local link = mobalytics.ParseLink(text)
	if not link then
		if text:match("mobalytics%.gg/poe[/?]") then
			self.errMsg = "That is a guide for the first Path of Exile. This program needs one for Path of Exile 2."
		elseif text:match("mobalytics%.gg") then
			self.errMsg = "That page isn't a build guide. The link should look like mobalytics.gg/poe-2/builds/name-of-the-build."
		elseif text:match("^%s*https?://") then
			self.errMsg = "Only guides from mobalytics.gg can be read here. For a Path of Building link, use the Compare tab."
		else
			self.errMsg = "That isn't a link. Copy it from the address bar while the guide is open in your browser."
		end
		return
	end
	self.errMsg = nil
	self.loading = true
	self.requested = true
	mobalytics.Download(link, function(guide, errMsg)
		self.loading = false
		if not guide then
			self.errMsg = errMsg
			return
		end
		self:SetGuide(guide, link)
	end)
end

function GuideTabClass:SetGuide(guide, link)
	if not self.link or self.link.url ~= link.url then
		self.stageId = nil
		self.modFlag = true
	end
	self.link = link
	self.controls.link:SetText(link.url)
	self.guide = guide
	self.compared = nil
	self.fittingStage = nil
	self.controls.scrollBar:SetOffset(0)
	self.build.treeTab.guideSpec = nil
end

--- The stage to compare with, and its place in the guide
function GuideTabClass:GetStage()
	local build = self.build
	local key = build.outputRevision .. ":" .. build.characterLevel
	if not self.fittingStage or self.fittingKey ~= key then
		self.fittingKey = key
		self.fittingStage, self.fittingByLevel = guideCompare.PickStage(self.guide, build.characterLevel, function(stage)
			return guideCompare.GetShare(stage, build)
		end)
	end
	for index, stage in ipairs(self.guide.stages) do
		if stage.id == self.stageId then
			return stage, index
		end
	end
	return self.guide.stages[self.fittingStage], self.fittingStage
end

function GuideTabClass:ShowOnTree()
	local stage = self:GetStage()
	local build = self.build
	local spec = new("PassiveSpec"):PassiveSpec(build, build.spec.treeVersion)
	local ids, weaponSets = { }, { }
	for id, mode in pairs(stage.passives) do
		t_insert(ids, id)
		weaponSets[id] = mode
	end
	local own = build.spec
	local className = self.guide.class
	if className and className ~= "" and spec.tree.classNameMap[className] then
		local ascendancy = spec.tree.ascendNameMap[self.guide.ascendancy or ""]
		spec:ImportFromNodeList(nil, spec.tree.classNameMap[className], ascendancy and ascendancy.ascendClassId or 0, 0, ids, weaponSets, { }, { })
	else
		spec:ImportFromNodeList(nil, own.curClassId, own.curAscendClassId, own.curSecondaryAscendClassId or 0, ids, weaponSets, { }, { })
	end
	build.treeTab.guideSpec = spec
	build.viewMode = "TREE"
end

local function count(number, one, many)
	return number .. " " .. (number == 1 and one or many)
end

--- Breaks text into lines that all fit a width
local function wrapText(text, size, font, width)
	local parts, line = { }, nil
	for word in text:gmatch("%S+") do
		local longer = line and line .. " " .. word or word
		if line and DrawStringWidth(size, font, longer) > width then
			t_insert(parts, line)
			line = word
		else
			line = longer
		end
	end
	t_insert(parts, line)
	return parts
end

--- Adds text to a column, over as many lines as it takes
local function addText(lines, text, options)
	options = options or { }
	local size, indent = options.size or 16, options.indent or 0
	local color = options.color or "^7"
	local tagWidth = options.tag and DrawStringWidth(14, "VAR", options.tag) + 10 or 0
	for index, part in ipairs(wrapText(text, size, options.font or "VAR", lines.width - indent - tagWidth)) do
		t_insert(lines, {
			y = lines.height, height = size + 3, size = size, indent = indent, font = options.font or "VAR",
			text = color .. part, tag = index == 1 and options.tag or nil, tooltipFunc = options.tooltipFunc,
		})
		lines.height = lines.height + size + 3
	end
end

local function addGap(lines, height)
	lines.height = lines.height + height
end

-- What a change would do, for next to it. Losses are only for what you'd swap out yourself.
local function describeGain(target)
	if target and target.needSpirit then
		return Theme.badCode .. s_format("needs %d more Spirit", target.needSpirit)
	end
	local text = target and target.gain and guideGains.Describe(target.gain)
	return text and (target.gain.score > 0 and doneCode or Theme.badCode) .. text or nil
end

local function formatNumber(value)
	return (s_format("%.1f", value):gsub("%.0$", ""))
end

function GuideTabClass:AddItems(lines, items)
	for _, row in ipairs(items) do
		local tooltipFunc = row.item and function(tooltip)
			self.build.itemsTab:AddItemTooltip(tooltip, row.item, self.build.itemsTab.slots[row.ownSlot])
		end
		local nameColor = row.unique and colorCodes.UNIQUE or "^7"
		if row.state == "done" then
			addText(lines, row.slot, { tag = doneCode .. "Done", color = Theme.mutedCode, tooltipFunc = tooltipFunc })
		else
			local tag
			if row.state == "missing" then
				tag = Theme.badCode .. "Empty"
			elseif row.unique or not row.stats[1] then
				tag = Theme.badCode .. "Replace"
			elseif row.state == "improve" then
				tag = "^7Low rolls"
			else
				tag = "^7" .. s_format("%d of %s", row.have, count(#row.stats, "stat", "stats"))
			end
			addText(lines, row.slot, { tag = tag, color = Theme.mutedCode, size = 14, tooltipFunc = tooltipFunc })
			addText(lines, row.name, { color = nameColor, tooltipFunc = tooltipFunc })
			if row.needLevel then
				addText(lines, "Needs level " .. row.needLevel, { size = 14, color = Theme.badCode })
			end
			if row.state ~= "missing" and (row.unique or row.otherBase) then
				addText(lines, "You have " .. (row.unique and row.item.title or row.item.baseName or row.item.name), { size = 14, color = Theme.mutedCode, tooltipFunc = tooltipFunc })
			end
			if row.unique and describeGain(row) then
				addText(lines, "Swapping it in", { indent = 12, size = 14, tag = describeGain(row) })
			end
			for _, stat in ipairs(row.stats) do
				if stat.state == "missing" then
					addText(lines, stat.line, { indent = 12, size = 14, tag = describeGain(stat) })
				elseif stat.state == "improve" then
					addText(lines, stat.line .. " (you have " .. formatNumber(stat.own.low) .. (stat.own.high ~= stat.own.low and " to " .. formatNumber(stat.own.high) or "") .. ")", { indent = 12, size = 14, tag = describeGain(stat) })
				end
			end
		end
		addGap(lines, row.state == "done" and 4 or 10)
	end
	if not items[1] then
		addText(lines, "This stage doesn't list any items.", { color = Theme.mutedCode })
	end
end

function GuideTabClass:AddSkills(lines, skills)
	for _, row in ipairs(skills) do
		if row.state == "done" then
			addText(lines, row.name, { tag = doneCode .. "Done", color = Theme.mutedCode })
		else
			addText(lines, row.name, { tag = row.state == "missing" and Theme.badCode .. "Missing" or "^7Change" })
			if row.guideName then
				addText(lines, "Called " .. row.guideName .. " in the guide", { size = 14, color = Theme.mutedCode })
			end
			if row.needLevel then
				addText(lines, "Needs level " .. row.needLevel, { size = 14, color = Theme.badCode })
			end
			if row.wantedLevel then
				addText(lines, s_format("Gem level %d, the guide has %d", row.level, row.wantedLevel) .. (row.wantedNeedsLevel and s_format(" (needs level %d)", row.wantedNeedsLevel) or ""), { indent = 12, size = 14 })
			end
			for _, support in ipairs(row.supports) do
				if support.state == "missing" then
					addText(lines, "Add " .. support.name, { indent = 12, size = 14 })
				elseif support.state == "improve" then
					-- "Upgrade Ice Bite I to II"
					local family, tier = support.name:match("^(.+) (%u+)$")
					local sameName = family and support.own:match("^(.+) %u+$") == family
					addText(lines, s_format("Upgrade %s to %s", support.own, sameName and tier or support.name), { indent = 12, size = 14 })
				end
			end
			if describeGain(row) then
				addText(lines, "All together", { indent = 12, size = 14, color = Theme.mutedCode, tag = describeGain(row) })
			end
		end
		addGap(lines, row.state == "done" and 4 or 10)
	end
	if not skills[1] then
		addText(lines, "This stage doesn't list any skills.", { color = Theme.mutedCode })
	end
	if skills.extra[1] then
		addGap(lines, 8)
		addText(lines, "Yours, but not in the guide", { size = 14, color = Theme.mutedCode })
		addText(lines, table.concat(skills.extra, ", "), { size = 14 })
	end
end

function GuideTabClass:AddPassives(lines, passives)
	local function addNode(node, tag)
		addText(lines, node.dn, { tag = tag, tooltipFunc = function(tooltip)
			tooltip:AddLine(16, "^7" .. node.dn)
			for _, line in ipairs(node.sd or { }) do
				tooltip:AddLine(14, colorCodes.MAGIC .. line)
			end
		end })
		addGap(lines, 2)
	end
	if passives.total == 0 then
		addText(lines, "This stage doesn't list any passives.", { color = Theme.mutedCode })
		return
	end
	if passives.toDo == 0 then
		addText(lines, "You have all of them.", { color = doneCode })
	else
		addText(lines, "Still to take, closest first", { size = 14, color = Theme.mutedCode })
		addGap(lines, 2)
		for _, node in ipairs(passives.missing) do
			local distance = node.pathDist and node.pathDist < 1000 and node.pathDist
			local gain = describeGain(passives.gains and passives.gains[node.id])
			addNode(node, distance and Theme.mutedCode .. count(distance, "point", "points") .. " away" or node.ascendancyName and Theme.mutedCode .. node.ascendancyName or nil)
			if gain then
				addText(lines, "With the way there", { indent = 12, size = 14, color = Theme.mutedCode, tag = gain })
				addGap(lines, 4)
			end
		end
		if passives.missingSmall > 0 then
			addText(lines, (passives.missing[1] and "and " or "") .. count(passives.missingSmall, "small passive", "small passives"), { color = Theme.mutedCode })
		end
	end
	if passives.extra[1] or passives.extraSmall > 0 then
		addGap(lines, 14)
		addText(lines, "Yours, but not in the guide", { size = 14, color = Theme.mutedCode })
		addGap(lines, 2)
		for _, node in ipairs(passives.extra) do
			addNode(node)
		end
		if passives.extraSmall > 0 then
			addText(lines, (passives.extra[1] and "and " or "") .. count(passives.extraSmall, "small passive", "small passives"), { color = Theme.mutedCode })
		end
	end
	if passives.unknown > 0 then
		addGap(lines, 14)
		addText(lines, count(passives.unknown, "passive", "passives") .. " in the guide can't be found in this version of the tree.", { size = 14, color = Theme.badCode })
	end
end

--- Works out the comparison again if the build, the stage or the size of the window changed
function GuideTabClass:UpdateComparison(columnWidth)
	local build = self.build
	local key = s_format("%d:%d:%d", build.outputRevision, build.characterLevel, columnWidth)
	if self.compared and self.comparedKey == key then
		return
	end
	self.comparedKey = key
	local stage, index = self:GetStage()
	local list = { }
	for i, entry in ipairs(self.guide.stages) do
		t_insert(list, entry.title .. (i == self.fittingStage and #self.guide.stages > 1 and Theme.mutedCode .. (self.fittingByLevel and "  for your level" or "  closest to you") or ""))
	end
	self.controls.stage:SetList(list)
	self.controls.stage.selIndex = index

	local result = guideCompare.Compare(self.guide, stage, build)
	result.stage = stage
	self.compared = result
	self:FindOtherMainSkill()
	local calcFunc, calcBase = build.calcsTab:GetMiscCalculator()
	self.gains = { tasks = guideGains.GetTasks(result, stage, build), calcFunc = calcFunc, base = calcBase }
	self:BuildColumns(columnWidth)
end

--- The skill the guide is built around, if the character has it but it isn't the main skill
function GuideTabClass:FindOtherMainSkill()
	self.otherMainSkill = nil
	local mainGroup = self.build.skillsTab.socketGroupList[self.build.mainSocketGroup]
	for _, row in ipairs(self.compared.skills) do
		if row.group == mainGroup and row.group then
			return
		elseif row.index == 1 and row.group then
			self.otherMainSkill = row
		end
	end
	if self.otherMainSkill and self.otherMainSkill.group == mainGroup then
		self.otherMainSkill = nil
	end
end

function GuideTabClass:BuildColumns(columnWidth)
	local result = self.compared
	local columns = {
		{ title = "Items", done = result.items.done, total = #result.items },
		{ title = "Skills", done = result.skills.done, total = #result.skills },
		{ title = "Passives", done = result.passives.have, total = result.passives.total },
	}
	for i, column in ipairs(columns) do
		column.lines = { width = columnWidth - columnPadding * 2, height = 0 }
		if i == 1 then
			self:AddItems(column.lines, result.items)
		elseif i == 2 then
			self:AddSkills(column.lines, result.skills)
		else
			self:AddPassives(column.lines, result.passives)
		end
	end
	result.columns = columns
end

--- Tries some more changes, and shows the results once all of them are in
function GuideTabClass:UpdateGains(columnWidth)
	local gains = self.gains
	if not gains.best and guideGains.Run(gains.tasks, gains.calcFunc, gains.base, gainTime) then
		gains.best = guideGains.GetBest(gains.tasks, bestLimit)
		self:BuildColumns(columnWidth)
	end
end

function GuideTabClass:DrawBest(x, y, width)
	Theme:Box(x, y, width, bestHeight - 14, "panel", "line")
	DrawString(x + columnPadding, y + 9, "LEFT", 20, Theme.headingFont, Theme.headingCode .. "Biggest gains")
	local group = self.build.skillsTab.socketGroupList[self.build.mainSocketGroup]
	local skill = group and group.displaySkillList and group.displaySkillList[group.mainActiveSkill or 1]
	local note = "Each change on its own, on top of what you have now" .. (skill and ". DPS is for " .. skill.activeEffect.grantedEffect.name .. "." or ".")
	local noteX = x + columnPadding + DrawStringWidth(20, Theme.headingFont, "Biggest gains") + 14
	if noteX + DrawStringWidth(14, "VAR", note) < x + width - columnPadding then
		DrawString(noteX, y + 14, "LEFT", 14, "VAR", Theme.mutedCode .. note)
	end
	local best = self.gains.best
	if not best or not best[1] then
		DrawString(x + columnPadding, y + 38, "LEFT", 16, "VAR", best and "^7None of the changes left would raise your DPS or hit pool." or "^7Trying each change on your character...")
		return
	end
	local gainX = 0
	for _, task in ipairs(best) do
		gainX = m_max(gainX, DrawStringWidth(16, "VAR", describeGain(task)))
	end
	for index, task in ipairs(best) do
		local lineY = y + 38 + (index - 1) * 22
		DrawString(x + columnPadding, lineY, "LEFT", 16, "VAR", describeGain(task))
		DrawString(x + columnPadding + gainX + 18, lineY, "LEFT", 16, "VAR", "^7" .. task.title)
	end
end

--- One or two sentences on how far along the character is
function GuideTabClass:GetSummary()
	local compared = self.compared
	local stage = compared.stage
	local text = s_format("You're level %d", compared.level)
	if stage.minLevel and compared.level < stage.minLevel then
		text = text .. s_format(", and this stage starts at level %d.", stage.minLevel)
	elseif stage.maxLevel and compared.level > stage.maxLevel then
		text = text .. s_format(", past this stage, which ends at level %d.", stage.maxLevel)
	elseif stage.maxLevel then
		text = text .. s_format(", in this stage's range of %d to %d.", stage.minLevel, stage.maxLevel)
	else
		text = text .. "."
	end
	if compared.wantedPoints > 0 then
		text = text .. s_format(" You've spent %d passive points, and the guide spends %d here", compared.points, compared.wantedPoints)
		local toMove = #compared.passives.extra + compared.passives.extraSmall
		if compared.points >= compared.wantedPoints and compared.passives.toDo > 0 and toMove > 0 then
			text = text .. ", so you can match its passives by moving points."
		else
			text = text .. "."
		end
	end
	return text
end

function GuideTabClass:DrawHeader()
	local x, y = self.x + 16, self.y + 50
	if self.guide then
		local name = self.guide.name ~= "" and self.guide.name or "Build guide"
		DrawString(x, y, "LEFT", 24, Theme.headingFont, Theme.headingCode .. name)
		local class = self.guide.ascendancy or self.guide.class
		if class then
			DrawString(x + DrawStringWidth(24, Theme.headingFont, name) + 12, y + 7, "LEFT", 16, "VAR", Theme.mutedCode .. class)
		end
	end
	if self.errMsg then
		DrawString(x, y + (self.guide and 34 or 0), "LEFT", 16, "VAR", Theme.badCode .. self.errMsg)
	elseif self.compared and self.guide then
		if self.compared.otherClass then
			DrawString(x, y + 34, "LEFT", 16, "VAR", Theme.badCode .. "This guide is for " .. self.compared.otherClass .. ", which isn't what you're playing, so expect a lot of differences.")
		else
			DrawString(x, y + 34, "LEFT", 16, "VAR", "^7" .. self:GetSummary())
		end
	end
end

function GuideTabClass:DrawIntro()
	local x, y = self.x + 16, self.y + (self.errMsg and 96 or 62)
	if self.loading then
		DrawString(x, y, "LEFT", 16, "VAR", "^7Getting the guide from Mobalytics...")
		return
	end
	DrawString(x, y, "LEFT", 24, Theme.headingFont, Theme.headingCode .. "Following a guide?")
	y = y + 36
	for _, line in ipairs({
		"Paste its link above to see what your character still needs: items and their stats, skills and supports, and passives.",
		"If the guide has several stages, it picks the one that fits your character.",
	}) do
		for _, part in ipairs(wrapText(line, 16, "VAR", math.min(760, self.width - 32))) do
			DrawString(x, y, "LEFT", 16, "VAR", "^7" .. part)
			y = y + 20
		end
		y = y + 6
	end
	DrawString(x, y, "LEFT", 16, "VAR", Theme.mutedCode .. "To compare with a Path of Building link instead, use the Compare tab.")
end

function GuideTabClass:DrawColumns(viewPort)
	local top = headerHeight
	local areaHeight = self.height - top
	local areaWidth = self.width - 18
	local columnWidth = m_floor((areaWidth - 32 + 16 - columnGap * 2) / 3)
	self:UpdateComparison(columnWidth)
	self:UpdateGains(columnWidth)
	local columns = self.compared.columns
	local contentHeight = 0
	for _, column in ipairs(columns) do
		contentHeight = m_max(contentHeight, column.lines.height)
	end
	local titleHeight = 40
	contentHeight = contentHeight + titleHeight + 28
	local columnHeight = m_max(contentHeight, areaHeight - bestHeight) - 14
	contentHeight = contentHeight + bestHeight
	local scrollBar = self.controls.scrollBar
	scrollBar:SetContentDimension(contentHeight, areaHeight)

	local cursorX, cursorY = GetCursorPos()
	cursorX, cursorY = cursorX - self.x, cursorY - self.y - top
	local inArea = cursorX >= 0 and cursorX < areaWidth and cursorY >= 0 and cursorY < areaHeight
	local hovered
	SetViewport(self.x, self.y + top, areaWidth, areaHeight)
	self:DrawBest(16, -scrollBar.offset, columnWidth * 3 + columnGap * 2)
	local y = bestHeight - scrollBar.offset
	for index, column in ipairs(columns) do
		local x = 16 + (index - 1) * (columnWidth + columnGap)
		Theme:Box(x, y, columnWidth, columnHeight, "panel", "line")
		DrawString(x + columnPadding, y + 9, "LEFT", 20, Theme.headingFont, Theme.headingCode .. column.title)
		if column.total > 0 then
			local finished = column.done == column.total
			DrawString(x + columnWidth - columnPadding, y + 12, "RIGHT_X", 16, "VAR", (finished and doneCode or "^7") .. s_format("%d of %d done", column.done, column.total))
		end
		Theme:Set("line")
		DrawImage(nil, x + 1, y + titleHeight - 6, columnWidth - 2, 1)
		if column.total > 0 and column.done > 0 then
			Theme:Set("drop")
			DrawImage(nil, x + 1, y + titleHeight - 7, m_floor((columnWidth - 2) * column.done / column.total), 3)
		end
		local textX, textY = x + columnPadding, y + titleHeight + 6
		for _, line in ipairs(column.lines) do
			local lineY = textY + line.y
			if lineY + line.height > 0 and lineY < areaHeight then
				if line.tooltipFunc and inArea and cursorX >= x and cursorX < x + columnWidth and cursorY >= lineY and cursorY < lineY + line.height then
					Theme:Set("raised")
					DrawImage(nil, x + 4, lineY - 1, columnWidth - 8, line.height)
					hovered = { line = line, x = self.x + x, y = self.y + top + lineY, width = columnWidth, height = line.height }
				end
				DrawString(textX + line.indent, lineY, "LEFT", line.size, line.font, line.text)
				if line.tag then
					DrawString(x + columnWidth - columnPadding, lineY + (line.size - 14) / 2, "RIGHT_X", 14, "VAR", line.tag)
				end
			end
		end
	end
	SetViewport()
	return hovered
end

function GuideTabClass:Draw(viewPort, inputEvents)
	self.x = viewPort.x
	self.y = viewPort.y
	self.width = viewPort.width
	self.height = viewPort.height
	self.controls.stage.width = m_floor(math.min(420, self.width * 0.45))

	-- Guides change, so a saved build only remembers the link
	if self.link and not self.guide and not self.requested then
		self:GetGuide()
	end

	self:ProcessControlsInput(inputEvents, viewPort)
	for _, event in ipairs(inputEvents) do
		if event.type == "KeyUp" and isMouseInRegion(viewPort) then
			if self.controls.scrollBar:IsScrollDownKey(event.key) then
				self.controls.scrollBar:Scroll(1)
			elseif self.controls.scrollBar:IsScrollUpKey(event.key) then
				self.controls.scrollBar:Scroll(-1)
			end
		end
	end

	main:DrawBackground(viewPort)
	local hovered
	if self.guide then
		hovered = self:DrawColumns(viewPort)
	else
		self.controls.scrollBar:SetContentDimension(0, 1)
		self:DrawIntro()
	end
	self:DrawHeader()
	self:DrawControls(viewPort)
	if hovered and not self.controls.stage.dropped then
		SetDrawLayer(nil, 100)
		self.tooltip:Clear()
		hovered.line.tooltipFunc(self.tooltip)
		self.tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
		SetDrawLayer(nil, 0)
	end
end

return GuideTabClass
