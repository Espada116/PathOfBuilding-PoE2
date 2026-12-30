-- Path of Building
--
-- Class: Home Tab
-- The whole character on one page, in cards: the numbers, gear, skills, what to improve and the passives.
--
local ipairs = ipairs
local pairs = pairs
local m_floor = math.floor
local m_ceil = math.ceil
local m_max = math.max
local m_min = math.min
local s_format = string.format
local t_insert = table.insert
local t_sort = table.sort

local itemArt = LoadModule("Modules/ItemArt")
local gemTooltip = LoadModule("Classes/GemTooltip")
local PlainTerms = LoadModule("Modules/PlainTerms")

local setNames = { "I", "II", "III" }

-- Where equipment goes, laid out like the inventory in the game: x, y, width, height, slot and what an empty one says
local dollWidth, dollHeight = 340, 264
local doll = {
	{ 0, 0, 84, 174, "Weapon 1", "Main hand" },
	{ 128, 0, 84, 84, "Helmet", "Helmet" },
	{ 256, 0, 84, 174, "Weapon 2", "Off hand" },
	{ 87, 136, 38, 38, "Ring 1", "Ring" },
	{ 128, 90, 84, 130, "Body Armour", "Body" },
	{ 215, 90, 38, 38, "Amulet", "Amulet" },
	{ 215, 136, 38, 38, "Ring 2", "Ring" },
	{ 0, 180, 38, 84, "Flask 1", "Life" },
	{ 41, 180, 84, 84, "Gloves", "Gloves" },
	{ 128, 226, 84, 38, "Belt", "Belt" },
	{ 215, 180, 84, 84, "Boots", "Boots" },
	{ 302, 180, 38, 84, "Flask 2", "Mana" },
}
-- Drawn in rows below, when there is something in them
local extraSlots = { "Ring 3", "Charm 1", "Charm 2", "Charm 3", "Charm 4", "Charm 5", "Charm 6", "Arm 1", "Arm 2", "Leg 1", "Leg 2", "Prospero's Coin 1", "Prospero's Coin 2" }

-- Where the face is in the art of each class, in 300ths of its size
local faces = {
	["Acolyte of Chayula"] = { 128, 128 }, ["Amazon"] = { 144, 106 }, ["Blood Mage"] = { 160, 105 }, ["Chronomancer"] = { 142, 90 },
	["Deadeye"] = { 150, 84 }, ["Disciple of Varashta"] = { 150, 157 }, ["Druid"] = { 160, 72 }, ["Duelist"] = { 157, 73 },
	["Gemling Legionnaire"] = { 148, 74 }, ["Huntress"] = { 148, 86 }, ["Infernalist"] = { 152, 90 }, ["Invoker"] = { 154, 78 },
	["Knight"] = { 150, 84 }, ["Abyssal Lich"] = { 148, 97 }, ["Lich"] = { 150, 97 }, ["Martial Artist"] = { 151, 90 },
	["Mercenary"] = { 146, 77 }, ["Monk"] = { 150, 98 }, ["Oracle"] = { 150, 127 }, ["Pathfinder"] = { 142, 105 },
	["Ritualist"] = { 158, 87 }, ["Ranger"] = { 146, 93 }, ["Assassin"] = { 116, 100 }, ["Shadow"] = { 136, 98 },
	["Infiltrator"] = { 135, 84 }, ["Shaman"] = { 147, 87 }, ["Smith of Kitava"] = { 138, 64 }, ["Sorceress"] = { 156, 88 },
	["Stormweaver"] = { 150, 100 }, ["Tactician"] = { 146, 74 }, ["Titan"] = { 140, 90 }, ["Warbringer"] = { 166, 80 },
	["Warrior"] = { 150, 70 }, ["Master at Arms"] = { 155, 80 }, ["Spirit Walker"] = { 150, 122 }, ["Witch"] = { 150, 90 },
	["Witchhunter"] = { 148, 82 },
}

local cardGap, cardPadding = 20, 22

---@class HomeTab: ControlHost, Control
local HomeTabClass = newClass("HomeTab", "ControlHost", "Control")

function HomeTabClass:HomeTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.tooltip = new("Tooltip"):Tooltip()
	-- What the mouse can point at or click, found again each time the page is drawn
	self.cells = { }

	self.controls.upgrades = new("ButtonControl"):ButtonControl(nil, { 0, 0, 0, 0 }, "Find better gear", function()
		build.viewMode = "UPGRADES"
	end)
	self.controls.upgrades.style = "PRIMARY"
	self.controls.guide = new("ButtonControl"):ButtonControl(nil, { 0, 0, 0, 0 }, "Compare with a guide", function()
		build.viewMode = "GUIDE"
	end)
	for _, name in ipairs({ "guide", "upgrades" }) do
		local control = self.controls[name]
		control.textHeight = 16
		control.x = function()
			return self:GetButtonX(name)
		end
		control.y = function()
			return self:GetLayout().buttonY
		end
		control.width = function()
			return self:GetButtonWidth(name)
		end
		control.height = 42
		control.shown = function()
			return not self.isEmpty
		end
	end
	self.controls.import = new("ButtonControl"):ButtonControl(nil, { 0, 0, 220, 42 }, "Bring in your character", function()
		build:OpenImportTab()
	end)
	self.controls.import.x = function()
		return self:GetLayout().gear.x + cardPadding
	end
	self.controls.import.y = function()
		return self:GetLayout().cardY + 112
	end
	self.controls.import.style = "PRIMARY"
	self.controls.import.textHeight = 16
	self.controls.import.shown = function()
		return self.isEmpty
	end
	self.controls.scrollBar = new("ScrollBarControl"):ScrollBarControl(nil, { 0, 0, 12, 0 }, 60, "VERTICAL", true)
	self.controls.scrollBar.x = function()
		local card = self:GetLayout().skills
		return card.x + card.width - 16
	end
	self.controls.scrollBar.y = function()
		return self:GetLayout().cardY + 50
	end
	self.controls.scrollBar.height = function()
		return self:GetLayout().cardHeight - 66
	end
	return self
end

--- Where the parts of the page go in a window of this size
function HomeTabClass:GetLayout()
	local width, height = main.screenW, main.screenH
	local isEmpty = self.isEmpty or false
	if self.layout and self.layout.width == width and self.layout.height == height and self.layout.isEmpty == isEmpty then
		return self.layout
	end
	local isSmall = height < 820
	local margin = isSmall and 20 or 28
	local left = self.build:GetNavWidth() + margin
	local contentWidth = width - left - margin
	local layout = { width = width, height = height, isEmpty = isEmpty, isSmall = isSmall, margin = margin, x = left, contentWidth = contentWidth }
	self.layout = layout
	layout.top = isSmall and 16 or 24
	layout.buttonY = layout.top + 7
	-- The numbers
	layout.stripY = layout.top + 56 + (isSmall and 14 or 20)
	layout.stripHeight = isSmall and 84 or 94
	-- The cards
	layout.cardY = isEmpty and layout.stripY or layout.stripY + layout.stripHeight + cardGap
	layout.cardHeight = height - layout.cardY - (isSmall and 16 or 24)
	local gearWidth = m_max(380, m_min(620, m_floor(contentWidth * 0.356)))
	local sideWidth = m_max(280, m_min(460, m_floor(contentWidth * 0.261)))
	layout.gear = { x = left, width = gearWidth }
	layout.skills = { x = left + gearWidth + cardGap, width = contentWidth - gearWidth - sideWidth - cardGap * 2 }
	-- With only two cards to show, they sit side by side
	layout.side = { x = isEmpty and layout.skills.x or left + contentWidth - sideWidth, width = sideWidth }
	return layout
end

--- The buttons at the top, from right to left
function HomeTabClass:GetButtons()
	local controls = self.build.controls
	return {
		{ "upgrades", self.controls.upgrades },
		{ "guide", self.controls.guide },
		{ "updateCharacter", controls.updateCharacter },
		{ "save", controls.save },
	}
end

function HomeTabClass:GetButtonWidth(name)
	for _, entry in ipairs(self:GetButtons()) do
		if entry[1] == name then
			return DrawStringWidth(16, "VAR BOLD", entry[2]:GetProperty("label")) + (self:GetLayout().contentWidth < 1200 and 28 or 36)
		end
	end
	return 0
end

function HomeTabClass:GetButtonX(name)
	local layout = self:GetLayout()
	local x = layout.x + layout.contentWidth
	for _, entry in ipairs(self:GetButtons()) do
		if entry[2]:IsShown() then
			x = x - self:GetButtonWidth(entry[1])
			if entry[1] == name then
				return x
			end
			x = x - 12
		end
	end
	return x
end

-- Cuts text off so that it fits a width
local function fit(text, height, font, width)
	if DrawStringWidth(height, font, text) <= width then
		return text
	end
	while #text > 1 and DrawStringWidth(height, font, text .. "...") > width do
		text = text:sub(1, -2)
	end
	return text:gsub("%s+$", "") .. "..."
end

-- A five-pointed star, which no font here has
local function drawStar(x, y, size)
	local points = { }
	local centerX, centerY = x + size / 2, y + size / 2
	for index = 0, 9 do
		local radius = index % 2 == 0 and size / 2 or size / 4.6
		local angle = math.pi * index / 5
		points[index] = { centerX + math.sin(angle) * radius, centerY - math.cos(angle) * radius }
	end
	for index = 0, 8, 2 do
		local before, tip, after = points[(index + 9) % 10], points[index], points[index + 1]
		DrawImageQuad(nil, centerX, centerY, before[1], before[2], tip[1], tip[2], after[1], after[2])
	end
end

--- Adds something to point at or click. Inside a list, positions are those of the list.
function HomeTabClass:AddCell(x, y, width, height, options)
	local cursorX, cursorY = self.cursorX, self.cursorY
	local area = self.area
	if area then
		x, y = x + area.x, y + area.y
		if cursorX and (cursorX < area.x or cursorX >= area.x + area.width or cursorY < area.y or cursorY >= area.y + area.height) then
			cursorX = nil
		end
	end
	options.x, options.y, options.width, options.height = x, y, width, height
	t_insert(self.cells, options)
	if cursorX and cursorX >= x and cursorX < x + width and cursorY >= y and cursorY < y + height then
		self.hovered = options
		return true
	end
	return false
end

--- The weapon set that is shown, which starts out as the one in use
function HomeTabClass:GetShownSet()
	local itemsTab = self.build.itemsTab
	return m_min(self.shownSet or itemsTab.activeItemSet.weaponSet or 1, itemsTab:GetWeaponSetCount())
end

---@return Item?, ItemSlotControl?
function HomeTabClass:GetEquipped(slotName)
	local itemsTab = self.build.itemsTab
	if slotName:match("^Weapon") then
		local set = self:GetShownSet()
		slotName = slotName .. (set == 2 and " Swap" or set == 3 and " Set 3" or "")
	end
	local slot = itemsTab.slots[slotName]
	return slot and not slot.inactive and itemsTab.items[slot.selItemId] or nil, slot
end

--- The jewels in sockets that are allocated, in the order of the Items tab
function HomeTabClass:GetJewels()
	local jewels = { }
	local itemsTab, spec = self.build.itemsTab, self.build.spec
	for _, slot in ipairs(itemsTab.orderedSlots) do
		local item = itemsTab.items[slot.selItemId]
		if slot.nodeId and spec.allocNodes[slot.nodeId] and item then
			t_insert(jewels, { slot = slot, item = item })
		end
	end
	return jewels
end

--- Keystones first, then notables by name. Leaves out the ascendancy, which is at the top of the page.
function HomeTabClass:GetNotables()
	local spec = self.build.spec
	local notables, ascendancy = { }, { }
	local granted = self.build.calcsTab.mainEnv and self.build.calcsTab.mainEnv.grantedPassives or { }
	local function add(node)
		if node.type == "Notable" or node.type == "Keystone" then
			t_insert(node.ascendancyName and ascendancy or notables, node)
		end
	end
	for _, node in pairs(spec.allocNodes) do
		add(node)
	end
	for id in pairs(granted) do
		if not spec.allocNodes[id] and spec.nodes[id] then
			add(spec.nodes[id])
		end
	end
	local function sort(a, b)
		if a.type ~= b.type then
			return a.type == "Keystone"
		end
		if a.dn ~= b.dn then
			return a.dn < b.dn
		end
		return a.id < b.id
	end
	t_sort(notables, sort)
	t_sort(ascendancy, sort)
	return notables, ascendancy
end

local function getGemName(gem)
	local grantedEffect = gem.gemData and gem.gemData.grantedEffect or gem.grantedEffect
	return gem.nameSpec and gem.nameSpec ~= "" and gem.nameSpec or grantedEffect and grantedEffect.name or ""
end

--- What the skill cards show: the item a skill comes from, its skills and its supports
function HomeTabClass:GetSkillCards()
	local cards = { }
	local skillsTab = self.build.skillsTab
	for index, group in ipairs(skillsTab.socketGroupList) do
		local card = { group = group, index = index, skills = { }, supports = { }, isMain = index == self.build.mainSocketGroup, isOff = group.enabled == false }
		for _, gem in ipairs(group.gemList) do
			local grantedEffect = gem.gemData and gem.gemData.grantedEffect or gem.grantedEffect
			if grantedEffect then
				t_insert(grantedEffect.support and card.supports or card.skills, gem)
			end
		end
		local slot = group.slot and self.build.itemsTab.slots[group.slot]
		card.item = group.sourceItem or group.source and slot and self.build.itemsTab.items[slot.selItemId] or nil
		if not skillsTab:IsSocketGroupInAllWeaponSets(group) then
			local sets = { }
			for set = 1, self.build.itemsTab:GetWeaponSetCount() do
				if group["set" .. set] ~= false then
					t_insert(sets, setNames[set])
				end
			end
			card.set = sets[1] and table.concat(sets, ", ") or nil
		end
		if card.skills[1] or card.supports[1] then
			t_insert(cards, card)
		elseif group.displayLabel and not group.displayLabel:match("^<") then
			card.title = group.displayLabel
			t_insert(cards, card)
		end
	end
	-- A skill that an item gives, but that is also there with its supports, is only listed once. The same goes for what isn't a gem at all.
	local supported = { }
	for _, card in ipairs(cards) do
		if card.skills[1] and card.supports[1] then
			supported[getGemName(card.skills[1])] = true
		end
	end
	-- The main skill comes first, then the ones that use it, and those with next to no supports are last
	local main, using, others, small = { }, { }, { }, { }
	local mainName
	for _, card in ipairs(cards) do
		if card.isMain and card.skills[1] then
			mainName = getGemName(card.skills[#card.skills])
		end
	end
	for _, card in ipairs(cards) do
		if card.isMain then
			t_insert(main, card)
		elseif card.skills[2] and getGemName(card.skills[2]) == mainName then
			t_insert(using, card)
		elseif card.supports[2] then
			t_insert(others, card)
		elseif card.supports[1] or card.skills[1] and card.group.source ~= "Thorns" and not supported[getGemName(card.skills[1])] then
			t_insert(small, card)
		end
	end
	for _, list in ipairs({ using, others, small }) do
		for _, card in ipairs(list) do
			t_insert(main, card)
		end
	end
	return main
end

--- Shows a message in the header for a while
function HomeTabClass:ShowNotice(text)
	self.notice, self.noticeEnd = text, GetTime() + 20000
end

function HomeTabClass:OpenItems(slot)
	local itemsTab = self.build.itemsTab
	self.build.viewMode = "ITEMS"
	-- Leaves an item alone that is being edited
	if slot and not itemsTab.displayItem then
		itemsTab:EditEquippedItem(slot)
	end
end

function HomeTabClass:OpenSkill(group)
	self.build.skillsTab:SetDisplayGroup(group)
	self.build.viewMode = "SKILLS"
end

function HomeTabClass:OpenPassive(node)
	self.build.treeTab.jumpToNode = node
	self.build.viewMode = "TREE"
end

function HomeTabClass:SetMainSkill(index)
	self.build.mainSocketGroup = index
	self.build.modFlag = true
	self.build.buildFlag = true
end

-- A card with a heading, and a note at the other end of that line
local function drawCard(x, y, width, height, title, note)
	Theme:Set("panel")
	Theme:Round(x, y, width, height, 16)
	DrawString(x + cardPadding, y + 19, "LEFT", 18, Theme.headingFont, Theme.headingCode .. title)
	if note then
		DrawString(x + width - cardPadding, y + 21, "RIGHT_X", 14, "VAR", Theme.mutedCode .. note)
	end
end

function HomeTabClass:DrawItemCell(x, y, width, height, item, slot, emptyName)
	x, y, width, height = m_floor(x), m_floor(y), m_floor(width), m_floor(height)
	local hovered = self:AddCell(x, y, width, height, {
		tooltipFunc = item and function(tooltip)
			self.build.itemsTab:AddItemTooltip(tooltip, item, slot)
		end,
		onClick = function()
			self:OpenItems(item and slot)
		end,
	})
	Theme:Set(hovered and "hover" or "raised", item and 1 or 0.6)
	Theme:Round(x, y, width, height, m_min(width, height) > 56 and 12 or 8)
	if not item then
		if emptyName and DrawStringWidth(14, "VAR", emptyName) <= width then
			DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", Theme.disabledCode .. emptyName)
		end
		return
	end
	if not itemArt.DrawItem(item, x + 5, y + 5, width - 10, height - 10) then
		DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", colorCodes[item.rarity] .. fit(item.baseName or item.name, 14, "VAR", width - 6))
	end
end

--- The gear, charms and jewels, as large as fits
function HomeTabClass:DrawGear()
	local layout = self:GetLayout()
	local card = layout.gear
	local x, y, width = card.x + cardPadding, layout.cardY + 54, card.width - cardPadding * 2
	drawCard(card.x, layout.cardY, card.width, layout.cardHeight, "Gear")
	self:DrawWeaponSets(card.x + card.width - cardPadding, layout.cardY + 16)
	local extras = { }
	for _, slotName in ipairs(extraSlots) do
		local item, slot = self:GetEquipped(slotName)
		if item then
			t_insert(extras, { item = item, slot = slot })
		end
	end
	local jewels = self:GetJewels()

	-- Smaller until everything fits
	local space = layout.cardHeight - 54 - 18
	local scale = width / dollWidth
	local gap, headingHeight = 8, 46
	local cellSize, perRow
	local function countRows(count)
		return m_ceil(count / perRow)
	end
	local function getHeight()
		perRow = m_max(6, m_floor((width + gap) / (66 * m_min(1, scale) + gap)))
		cellSize = m_min(m_floor((width - (perRow - 1) * gap) / perRow), m_floor(72 * scale / 1.28))
		perRow = m_floor((width + gap) / (cellSize + gap))
		return dollHeight * scale + (extras[1] and 16 - gap + countRows(#extras) * (cellSize + gap) or 0)
			+ (jewels[1] and headingHeight - gap + countRows(#jewels) * (cellSize + gap) or 0)
	end
	while getHeight() > space and scale > 0.55 do
		scale = scale - 0.02
	end
	local left = x + m_floor((width - dollWidth * scale) / 2)
	for _, place in ipairs(doll) do
		local item, slot = self:GetEquipped(place[5])
		self:DrawItemCell(left + place[1] * scale, y + place[2] * scale, place[3] * scale, place[4] * scale, item, slot, place[6])
	end
	y = y + m_floor(dollHeight * scale) + 16
	local function drawRows(entries)
		for index, entry in ipairs(entries) do
			self:DrawItemCell(x + (index - 1) % perRow * (cellSize + gap), y + m_floor((index - 1) / perRow) * (cellSize + gap), cellSize, cellSize, entry.item, entry.slot)
		end
		y = y + countRows(#entries) * (cellSize + gap) - gap
	end
	if extras[1] then
		drawRows(extras)
	else
		y = y - 16
	end
	if jewels[1] then
		DrawString(x, y + 17, "LEFT", 18, Theme.headingFont, Theme.headingCode .. "Jewels")
		y = y + headingHeight
		drawRows(jewels)
	end
end

--- Switches between the weapon sets, at the end of the heading
function HomeTabClass:DrawWeaponSets(right, y)
	local count = self.build.itemsTab:GetWeaponSetCount()
	local shownSet = self:GetShownSet()
	for set = count, 1, -1 do
		local active = set == shownSet
		right = right - 28
		local hovered = self:AddCell(right, y, 28, 24, { onClick = function()
			self.shownSet = set
		end, tooltipFunc = function(tooltip)
			tooltip:AddLine(16, "^7Show the weapons of set " .. setNames[set])
		end })
		if active or hovered then
			Theme:Set(active and "raised" or "hover")
			Theme:Round(right, y, 28, 24, 8)
		end
		DrawString(right + 14, y + 5, "CENTER_X", 14, active and "VAR BOLD" or "VAR", (active and "^7" or Theme.mutedCode) .. set)
	end
	DrawString(right - 8, y + 5, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Weapon set")
end

local function passiveCell(self, node)
	return {
		tooltipFunc = function(tooltip)
			self.build.treeTab.viewer:AddNodeTooltip(tooltip, node, self.build)
		end,
		onClick = function()
			self:OpenPassive(node)
		end,
	}
end

local function drawGem(gem, x, y, size)
	if not itemArt.DrawGem(gem, x, y, size) then
		SetDrawColor(gem.color and gem.color ~= "^8" and gem.color or "^7")
		local centerX, centerY = m_floor(x + size / 2), m_floor(y + size / 2)
		DrawImageQuad(nil, centerX, centerY - 6, centerX + 6, centerY, centerX, centerY + 6, centerX - 6, centerY)
	end
end

local function getGemTip(self, card, gem)
	return gem and gem.gemData and function(tooltip)
		gemTooltip.AddGemTooltip(tooltip, self.build, gem)
	end or function(tooltip)
		self.build.skillsTab:AddSocketGroupTooltip(tooltip, card.group)
	end
end

--- The main skill, with the names of its supports
---@return number height
function HomeTabClass:DrawMainSkill(card, y, width)
	local skill = card.skills[1]
	local textX = 82
	-- Finds where the supports go first, as they decide the height
	local places, x, line = { }, textX, 0
	for _, gem in ipairs(card.supports) do
		local name = fit(getGemName(gem), 14, "VAR", width - textX - 44)
		local gemWidth = 27 + DrawStringWidth(14, "VAR", name)
		if x > textX and x + gemWidth > width - 16 then
			x, line = textX, line + 1
		end
		t_insert(places, { gem = gem, name = name, x = x, line = line, width = gemWidth })
		x = x + gemWidth + 14
	end
	local height = m_max(80, 46 + (places[1] and (line + 1) * 28 or 0) + 6)
	local function open()
		self:OpenSkill(card.group)
	end
	local hovered = self:AddCell(0, y, width, height, { tooltipFunc = getGemTip(self, card, skill), onClick = open })
	Theme:Set(hovered and "hover" or "raised")
	Theme:Round(0, y, width, height, 12)
	if skill then
		drawGem(skill, 16, y + 14, 52)
		Theme:CutCorners(16, y + 14, 52, 52, hovered and "hover" or "raised")
	end
	local right = width - 16
	if skill and skill.level and skill.level > 1 then
		local level = "Level " .. skill.level
		DrawString(right, y + 16, "RIGHT_X", 14, "VAR", Theme.mutedCode .. level)
		right = right - DrawStringWidth(14, "VAR", level) - 10
	end
	local name = skill and getGemName(skill) or card.title or "No skill gem"
	DrawString(textX, y + 14, "LEFT", 18, "VAR BOLD", (card.isOff and Theme.disabledCode or "^7") .. fit(name, 18, "VAR BOLD", right - textX))
	for _, place in ipairs(places) do
		local gemY = y + 42 + place.line * 28
		local gemHovered = self:AddCell(place.x - 2, gemY, place.width + 4, 26, { tooltipFunc = getGemTip(self, card, place.gem), onClick = open })
		if gemHovered then
			Theme:Set("line")
			Theme:Round(place.x - 4, gemY, place.width + 10, 26, 8)
		end
		drawGem(place.gem, place.x, gemY + 2, 22)
		DrawString(place.x + 27, gemY + 6, "LEFT", 14, "VAR", "^7" .. place.name)
	end
	return height
end

--- One line of the skill list: the skill, its supports and its level
function HomeTabClass:DrawSkillRow(card, y, width, height)
	local skill = card.skills[1]
	local function open()
		self:OpenSkill(card.group)
	end
	local hovered = self:AddCell(0, y, width, height, { tooltipFunc = getGemTip(self, card, skill), onClick = open })
	if hovered then
		-- Reaches a little further than the list on either side
		local area = self.area
		SetViewport(area.x - 8, area.y, area.width + 16, area.height)
		Theme:Set("raised")
		Theme:Round(0, y, width + 16, height, 10)
		SetViewport(area.x, area.y, area.width, area.height)
	end
	local middle = y + m_floor(height / 2)
	local iconSize = 30
	if skill then
		drawGem(skill, 0, middle - 15, iconSize)
		Theme:CutCorners(0, middle - 15, iconSize, iconSize, hovered and "raised" or "panel", 8)
	end

	-- From the right: the level, then the supports
	local right = width
	if hovered and skill and not card.isMain and not card.isOff then
		-- The star takes the place of the level
		local starHovered = self:AddCell(right - 24, y, 32, height, { tooltipFunc = function(tooltip)
			tooltip:AddLine(16, "^7Make this your main skill")
		end, onClick = function()
			self:SetMainSkill(card.index)
		end })
		Theme:Set(starHovered and "accent" or "muted")
		drawStar(right - 17, middle - 8, 16)
	elseif skill and skill.level and skill.level > 1 then
		DrawString(right, middle - 7, "RIGHT_X", 14, "VAR", Theme.mutedCode .. skill.level)
	end
	right = right - 26
	local gemSize = 26
	local supportsLeft = right - #card.supports * (gemSize + 2)
	for index, gem in ipairs(card.supports) do
		local x = supportsLeft + (index - 1) * (gemSize + 2)
		if self:AddCell(x, y, gemSize + 2, height, { tooltipFunc = getGemTip(self, card, gem), onClick = open }) then
			Theme:Set("line")
			Theme:Round(x - 1, middle - gemSize / 2 - 2, gemSize + 4, gemSize + 4, 8)
		end
		drawGem(gem, x, middle - m_floor(gemSize / 2), gemSize)
	end
	right = supportsLeft - 6
	local textX = iconSize + 12
	local name = skill and getGemName(skill) or card.title or card.supports[1] and "No skill gem" or ""
	local color = card.isOff and Theme.disabledCode or "^7"
	DrawString(textX, middle - 8, "LEFT", 16, "VAR", color .. fit(name, 16, "VAR", right - textX))
	-- What a triggering or meta skill uses, and the weapon set it needs
	local extra = card.skills[2] and "with " .. getGemName(card.skills[2]) or card.set and "weapon set " .. card.set
	if extra then
		local extraX = textX + DrawStringWidth(16, "VAR", name) + 8
		if extraX + DrawStringWidth(14, "VAR", extra) <= right then
			DrawString(extraX, middle - 7, "LEFT", 14, "VAR", Theme.mutedCode .. extra)
		end
	end
end

function HomeTabClass:DrawSkills(cards)
	local layout, scrollBar = self:GetLayout(), self.controls.scrollBar
	local card = layout.skills
	drawCard(card.x, layout.cardY, card.width, layout.cardHeight, "Skills", tostring(#cards))
	-- The list may be drawn on a little outside its area, for the row under the mouse
	local width = card.width - cardPadding * 2
	self.area = { x = card.x + cardPadding, y = layout.cardY + 54, width = width, height = layout.cardHeight - 54 - 12 }
	SetViewport(self.area.x, self.area.y, self.area.width, self.area.height)
	local top = -scrollBar.offset
	local y, rowHeight = top, nil
	if not cards[1] then
		DrawString(0, 0, "LEFT", 16, "VAR", Theme.mutedCode .. "No skill gems yet.")
	end
	for index, entry in ipairs(cards) do
		if index == 1 then
			y = y + self:DrawMainSkill(entry, y, width) + 8
		else
			-- Slightly closer together when that shows all of them
			rowHeight = rowHeight or m_max(34, m_min(40, m_floor((self.area.height - (y - top)) / (#cards - 1))))
			self:DrawSkillRow(entry, y, width, rowHeight)
			y = y + rowHeight
		end
	end
	SetViewport()
	local height = self.area.height
	self.area = nil
	scrollBar:SetContentDimension(y - top, height)
end

--- The biggest hits of each kind, with the elements together that are the same
function HomeTabClass:GetBiggestHits()
	local output = self.build.calcsTab.mainOutput or { }
	local rows = { }
	for _, kind in ipairs({ "Physical", "Fire", "Cold", "Lightning", "Chaos" }) do
		local value = output[kind .. "MaximumHitTaken"]
		local last = rows[#rows]
		if type(value) == "number" then
			if last and last.value == value and kind ~= "Chaos" and last.kinds[1] ~= "Physical" then
				t_insert(last.kinds, kind)
			else
				t_insert(rows, { kinds = { kind }, value = value })
			end
		end
	end
	for _, row in ipairs(rows) do
		row.label = #row.kinds == 3 and "Elemental" or #row.kinds == 2 and row.kinds[1] .. " and " .. row.kinds[2]:lower() or row.kinds[1]
	end
	return rows
end

--- The column on the right
function HomeTabClass:DrawSide(notables, ascendancy)
	local layout = self:GetLayout()
	local x, width = layout.side.x, layout.side.width
	local y, bottom = layout.cardY, layout.cardY + layout.cardHeight
	local advice = self.build.controls.warnings
	if advice:IsShown() then
		local _, height = advice:GetSize()
		y = y + height + cardGap
	end

	local hits = self:GetBiggestHits()
	local rowHeight = layout.isSmall and 22 or 27
	local hitsHeight = 54 + #hits * rowHeight + 14
	-- Goes when there would be no room left for the passives
	if hits[1] and not self.isEmpty and bottom - y - hitsHeight - cardGap >= 120 then
		drawCard(x, y, width, hitsHeight, "Biggest hit you survive")
		for index, row in ipairs(hits) do
			local rowY = y + 50 + (index - 1) * rowHeight
			local hovered = self:AddCell(x + 10, rowY, width - 20, rowHeight, { tooltipFunc = function(tooltip)
				for _, kind in ipairs(row.kinds) do
					tooltip:AddLine(16, "^7" .. PlainTerms.stats[kind .. "MaximumHitTaken"])
				end
			end })
			local text = row.value == math.huge and "No limit" or formatNumSep(s_format("%d", row.value))
			DrawString(x + cardPadding, rowY + m_floor((rowHeight - 16) / 2), "LEFT", 16, "VAR", (hovered and "^7" or Theme.mutedCode) .. row.label)
			DrawString(x + width - cardPadding, rowY + m_floor((rowHeight - 16) / 2), "RIGHT_X", 16, "VAR BOLD", "^7" .. text)
		end
		y = y + hitsHeight + cardGap
	end
	if not self.isEmpty and bottom - y >= 90 then
		self:DrawPassives(x, y, width, bottom - y, notables, ascendancy)
	end
end

--- Pictures of the ascendancy passives, keystones and notables, as many as fit
function HomeTabClass:DrawPassives(x, y, width, height, notables, ascendancy)
	local points = self.build.controls.pointDisplay.pools[1]
	drawCard(x, y, width, height, "Passives", points and s_format("%d of %d used", points.used, points.max))
	local nodes = { }
	for _, list in ipairs({ ascendancy, notables }) do
		for _, node in ipairs(list) do
			t_insert(nodes, node)
		end
	end
	if not nodes[1] then
		DrawString(x + cardPadding, y + 52, "LEFT", 16, "VAR", Theme.mutedCode .. "No notables yet.")
		return
	end
	local areaWidth, areaHeight = width - cardPadding * 2, height - 50 - 14
	local size, perRow, rows = 44, 1, 1
	local wanted = m_min(8, m_floor((areaWidth + 4) / 38))
	repeat
		size = size - 2
		perRow = m_floor((areaWidth + 4) / (size + 4))
		rows = m_floor((areaHeight + 4) / (size + 4))
	until perRow * rows >= #nodes and perRow >= wanted or size <= 30
	local step = m_floor((areaWidth - size) / m_max(1, perRow - 1))
	local room = perRow * rows
	for index, node in ipairs(nodes) do
		if index > room then
			break
		end
		local cellX, cellY = x + cardPadding + (index - 1) % perRow * step, y + 50 + m_floor((index - 1) / perRow) * (size + 4)
		if index == room and #nodes > room then
			local hovered = self:AddCell(cellX, cellY, size, size, { onClick = function()
				self.build.viewMode = "TREE"
			end, tooltipFunc = function(tooltip)
				tooltip:AddLine(16, "^7See all of them on the Tree page")
			end })
			DrawString(cellX + m_floor(size / 2), cellY + m_floor(size / 2) - 7, "CENTER_X", 14, "VAR", (hovered and "^7" or Theme.mutedCode) .. "+" .. #nodes - room + 1)
			break
		end
		local hovered
		if self:AddCell(cellX, cellY, size, size, passiveCell(self, node)) then
			Theme:Set("lineHover")
			DrawImage(nil, cellX - 3, cellY - 3, size + 6, size + 6)
			hovered = true
		end
		itemArt.DrawTreeAsset(node.icon and self.build.spec.tree:GetAssetByName(node.icon), cellX, cellY, size)
		Theme:CutCorners(cellX, cellY, size, size, hovered and "lineHover" or "panel", size / 2)
		if hovered then
			Theme:CutCorners(cellX - 3, cellY - 3, size + 6, size + 6, "panel", size / 2 + 3)
		end
	end
end

--- The face, name and level at the top
function HomeTabClass:DrawTitle()
	local layout, build = self:GetLayout(), self.build
	local spec = build.spec
	local class = spec.tree.classes[spec.curClassId]
	local ascendClass = spec.curAscendClassId ~= 0 and class and class.classes[spec.curAscendClassId]
	local background = ascendClass and ascendClass.background or class and class.background
	local className = ascendClass and ascendClass.name or class and class.name or ""
	local x, y = layout.x, layout.top
	Theme:Set("raised")
	Theme:Round(x, y, 56, 56, 12)
	if itemArt.DrawPortrait(background and spec.tree:GetAssetByName(background.image), faces[className], x, y, 56) then
		Theme:CutCorners(x, y, 56, 56, "canvas")
	end
	x = x + 72
	local room = self:GetButtonX("save") - 16 - x
	DrawString(x, y + 2, "LEFT", 28, Theme.headingFont, Theme.headingCode .. fit(build.buildName or "Unnamed build", 28, Theme.headingFont, room))
	local text = "Level " .. (build.characterLevel or 1) .. " " .. className
	local hovered = self:AddCell(x, y + 32, DrawStringWidth(16, "VAR", text), 22, { onClick = function()
		build.viewMode = "TREE"
	end, tooltipFunc = function(tooltip)
		tooltip:AddLine(16, "^7Change the level, class or ascendancy on the Tree page")
	end })
	DrawString(x, y + 34, "LEFT", 16, "VAR", (hovered and "^7" or Theme.mutedCode) .. text)
	if self.notice then
		DrawString(x + DrawStringWidth(16, "VAR", text) + 16, y + 35, "LEFT", 14, "VAR", self.notice)
		if GetTime() > self.noticeEnd then
			self.notice = nil
		end
	end
end

-- Places for the parts of the side bar that this page shows instead of it
function HomeTabClass:GetSummaryRect()
	local layout = self:GetLayout()
	return layout.x, layout.stripY, layout.contentWidth, layout.stripHeight
end

function HomeTabClass:GetDetailsRect()
	local layout = self:GetLayout()
	return layout.x + (self.build.controls.summary.detailsX or 130), layout.stripY + m_floor((layout.stripHeight - 62) / 2) - 2, 18, 18
end

function HomeTabClass:GetAdviceRect()
	local layout = self:GetLayout()
	return layout.side.x, layout.cardY, layout.side.width, self.build.controls.warnings:GetCardHeight()
end

function HomeTabClass:Draw(viewPort, inputEvents)
	self.x = viewPort.x
	self.y = viewPort.y
	self.width = viewPort.width
	self.height = viewPort.height
	local layout = self:GetLayout()
	local scrollBar = self.controls.scrollBar

	self:ProcessControlsInput(inputEvents, viewPort)
	local clicked
	for _, event in ipairs(inputEvents) do
		if event.type == "KeyUp" and isMouseInRegion(viewPort) then
			if scrollBar:IsScrollDownKey(event.key) then
				scrollBar:Scroll(1)
			elseif scrollBar:IsScrollUpKey(event.key) then
				scrollBar:Scroll(-1)
			elseif event.key == "LEFTBUTTON" then
				clicked = self.pressed
				self.pressed = nil
			end
		elseif event.type == "KeyDown" and event.key == "LEFTBUTTON" then
			self.pressed = isMouseInRegion(viewPort) and not self:GetMouseOverControl() or nil
		end
	end

	main:DrawBackground({ x = 0, y = 0, width = main.screenW, height = main.screenH })
	wipeTable(self.cells)
	self.hovered = nil
	self.cursorX, self.cursorY = GetCursorPos()
	if not isMouseInRegion(viewPort) then
		self.cursorX = nil
	end

	local notables, ascendancy = self:GetNotables()
	self.isEmpty = not notables[1] and not self.build.skillsTab.socketGroupList[1] and not next(self.build.itemsTab.items)
	layout = self:GetLayout()
	self:DrawTitle()
	if not self.isEmpty then
		Theme:Set("panel")
		Theme:Round(layout.x, layout.stripY, layout.contentWidth, layout.stripHeight, 16)
	end
	if self.isEmpty then
		scrollBar:SetContentDimension(0, 1)
		drawCard(layout.gear.x, layout.cardY, layout.gear.width, 180, "Your character")
		DrawString(layout.gear.x + cardPadding, layout.cardY + 54, "LEFT", 16, "VAR", Theme.mutedCode .. "Your gear, skills, jewels and passives show up\nhere once you bring in a character.")
	else
		self:DrawGear()
		self:DrawSkills(self:GetSkillCards())
	end
	self:DrawSide(notables, ascendancy)
	self:DrawControls(viewPort)

	local hovered = self.hovered
	if clicked and hovered and hovered.onClick then
		hovered.onClick()
	elseif hovered and hovered.tooltipFunc and not main.popups[1] then
		-- Above the numbers and buttons, which the build draws in layer 5
		SetDrawLayer(6, 100)
		self.tooltip:Clear()
		self.tooltip.maxWidth = nil
		hovered.tooltipFunc(self.tooltip)
		self.tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
		SetDrawLayer(0, 0)
	end
end

return HomeTabClass
