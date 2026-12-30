-- Path of Building
--
-- Class: Home Tab
-- The whole character on one page: their class art with the gear around it, the numbers, skills, jewels and notables.
--
local ipairs = ipairs
local pairs = pairs
local m_floor = math.floor
local m_max = math.max
local m_min = math.min
local t_insert = table.insert
local t_sort = table.sort

local itemArt = LoadModule("Modules/ItemArt")
local gemTooltip = LoadModule("Classes/GemTooltip")

local setNames = { "I", "II", "III" }

-- Where equipment goes on either side of the character, from top to bottom: height, and the slots that share it
local slotWidth, slotGap = 96, 10
local gearHeight = 528
local gearColumns = {
	{
		{ 96, { "Helmet", "Helmet" } },
		{ 152, { "Body Armour", "Body" } },
		{ 96, { "Gloves", "Gloves" } },
		{ 96, { "Boots", "Boots" } },
		{ 48, { "Belt", "Belt" } },
	},
	{
		{ 176, { "Weapon 1", "Main hand" } },
		{ 176, { "Weapon 2", "Off hand" } },
		{ 44, { "Ring 1", "Ring" }, { "Ring 2", "Ring" } },
		{ 44, { "Flask 1", "Life" }, { "Flask 2", "Mana" } },
		{ 48, { "Amulet", "Amulet" } },
	},
}
-- Drawn in rows below, when there is something in them
local extraSlots = { "Ring 3", "Charm 1", "Charm 2", "Charm 3", "Charm 4", "Charm 5", "Charm 6", "Arm 1", "Arm 2", "Leg 1", "Leg 2", "Prospero's Coin 1", "Prospero's Coin 2" }

---@class HomeTab: ControlHost, Control
local HomeTabClass = newClass("HomeTab", "ControlHost", "Control")

function HomeTabClass:HomeTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.tooltip = new("Tooltip"):Tooltip()
	-- What the mouse can point at or click, found again each time the page is drawn
	self.cells = { }

	-- The list on the right
	self.list = "SKILLS"

	self.controls.upgrades = new("ButtonControl"):ButtonControl(nil, { 0, 0, 0, 24 }, "Find better gear", function()
		build.viewMode = "UPGRADES"
	end)
	self.controls.upgrades.y = function()
		return self:GetLayout().listTop - 36
	end
	self.controls.guide = new("ButtonControl"):ButtonControl(nil, { 0, 0, 0, 24 }, "Compare with a guide", function()
		build.viewMode = "GUIDE"
	end)
	self.controls.guide.x = function()
		return self:GetLayout().listX
	end
	self.controls.guide.y = function()
		return main.screenH - 38
	end
	for _, name in ipairs({ "guide", "upgrades" }) do
		local control = self.controls[name]
		control.style = "LINK"
		control.textHeight = 16
		control.width = function()
			return DrawStringWidth(16, "VAR", control.label)
		end
		control.shown = function()
			return not self.isEmpty
		end
	end
	self.controls.upgrades.x = function(control)
		local layout = self:GetLayout()
		return layout.listX + layout.listWidth - control:width()
	end
	self.controls.import = new("ButtonControl"):ButtonControl(nil, { 0, 0, 210, 38 }, "Bring in your character", function()
		build:OpenImportTab()
	end)
	self.controls.import.x = function()
		return self:GetLayout().margin
	end
	self.controls.import.y = function()
		return self:GetLayout().summaryY + 70
	end
	self.controls.import.style = "PRIMARY"
	self.controls.import.textHeight = 18
	self.controls.import.shown = function()
		return self.isEmpty
	end
	self.controls.scrollBar = new("ScrollBarControl"):ScrollBarControl(nil, { 0, 0, 14, 0 }, 60, "VERTICAL", true)
	self.controls.scrollBar.x = function()
		local layout = self:GetLayout()
		return layout.listX + layout.listWidth + 4
	end
	self.controls.scrollBar.y = function()
		return self:GetLayout().listTop
	end
	self.controls.scrollBar.height = function()
		return self:GetLayout().listHeight
	end
	return self
end

local rarityColors = { }
local function setRarityColor(rarity, alpha)
	local color = rarityColors[rarity]
	if not color then
		local red, green, blue = (colorCodes[rarity] or colorCodes.NORMAL):match("^%^x(%x%x)(%x%x)(%x%x)")
		color = { tonumber(red or "C8", 16) / 255, tonumber(green or "C8", 16) / 255, tonumber(blue or "C8", 16) / 255 }
		rarityColors[rarity] = color
	end
	SetDrawColor(color[1], color[2], color[3], alpha)
end

--- Where the parts of the page go in a window of this size
function HomeTabClass:GetLayout()
	local width, height = main.screenW, main.screenH
	if self.layout and self.layout.width == width and self.layout.height == height then
		return self.layout
	end
	local layout = { width = width, height = height, margin = self.build:GetPageMargin() }
	self.layout = layout
	layout.isSmall = height < 820
	layout.top = Theme.headerHeight + (layout.isSmall and 18 or 40)
	-- Left: the name and the numbers
	layout.leftWidth = m_max(290, m_min(400, m_floor(width * 0.25)))
	layout.nameSize = layout.isSmall and 36 or 48
	layout.summaryY = layout.top + layout.nameSize + (layout.isSmall and 84 or 118)
	-- Right: the skills or the notables
	layout.listWidth = m_max(310, m_min(460, m_floor(width * 0.253)))
	layout.listX = width - layout.margin - layout.listWidth
	layout.listTop = layout.top + 44
	layout.listHeight = height - 52 - layout.listTop
	-- Middle: the character with the gear
	local left, right = layout.margin + layout.leftWidth + 16, layout.listX - 24
	layout.gearWidth = m_min(700, right - left)
	layout.centerX = m_floor((left + right) / 2)
	layout.gearX = layout.centerX - m_floor(layout.gearWidth / 2)
	layout.gearTop = layout.top + 44
	return layout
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
	-- The main skill comes first
	for index, card in ipairs(cards) do
		if card.isMain then
			t_insert(cards, 1, table.remove(cards, index))
			break
		end
	end
	return cards
end

--- Shows a message in the header for a while
function HomeTabClass:ShowNotice(text)
	self.notice, self.noticeEnd = text, GetTime() + 20000
end

local function getGemName(gem)
	local grantedEffect = gem.gemData and gem.gemData.grantedEffect or gem.grantedEffect
	return gem.nameSpec and gem.nameSpec ~= "" and gem.nameSpec or grantedEffect and grantedEffect.name or ""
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

-- The glass that everything on top of the art sits on
local function drawGlass(x, y, width, height, hovered)
	Theme:Set(hovered and "hover" or "raised", hovered and 0.92 or 0.72)
	Theme:Round(x, y, width, height, height > 60 and 8 or 6)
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
	Theme:Set(hovered and "hover" or "panel", 0.82)
	Theme:Round(x, y, width, height, 6)
	if not item then
		if emptyName and DrawStringWidth(14, "VAR", emptyName) <= width then
			DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", Theme.mutedCode .. emptyName)
		end
		return
	end
	-- The rarity shows as a line along the bottom
	setRarityColor(item.rarity, hovered and 1 or 0.75)
	DrawImage(nil, x + 6, y + height - 2, width - 12, 2)
	if not itemArt.DrawItem(item, x + 5, y + 5, width - 10, height - 10) then
		DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", colorCodes[item.rarity] .. fit(item.baseName or item.name, 14, "VAR", width - 6))
	end
	-- Runes, in a row at the bottom so that the item stays visible
	local sockets = item.itemSocketCount or 0
	if sockets > 0 and width >= 60 then
		local size = m_min(22, m_floor((width - 6) / sockets) - 2)
		local runeX = m_floor(x + (width - sockets * (size + 2) + 2) / 2)
		for index = 1, sockets do
			local rune = item.runes and item.runes[index]
			Theme:Set("canvas", 0.7)
			Theme:Round(runeX, y + height - size - 5, size, size, 4)
			if rune and rune ~= "None" then
				itemArt.DrawRune(rune, runeX + 1, y + height - size - 4, size - 2)
			end
			runeX = runeX + size + 2
		end
	end
end

--- The class art, fading into the page at its edges
function HomeTabClass:DrawArt()
	local layout = self:GetLayout()
	local spec = self.build.spec
	local class = spec.tree.classes[spec.curClassId]
	local ascendClass = spec.curAscendClassId ~= 0 and class and class.classes[spec.curAscendClassId]
	local background = ascendClass and ascendClass.background or class and class.background
	local size = m_floor(m_max(layout.height * 1.36, layout.gearWidth * 1.9))
	local x, y = layout.centerX - m_floor(size / 2), m_floor(layout.height * 0.475 - size / 2)
	SetDrawLayer(nil, -90)
	if itemArt.DrawTreeAsset(background and spec.tree:GetAssetByName(background.image), x, y, size) then
		if not self.vignette then
			self.vignette = NewImageHandle()
			self.vignette:Load("Assets/ui/vignette.png", "CLAMP")
		end
		Theme:Set("canvas")
		DrawImage(self.vignette, x, y, size, size)
	end
	SetDrawLayer(nil, 0)
	return ascendClass and ascendClass.name or class and class.name or ""
end

function HomeTabClass:DrawGear()
	local layout = self:GetLayout()
	-- Charms, jewels and other small things go in rows at the bottom
	local extras = { }
	for _, slotName in ipairs(extraSlots) do
		local item, slot = self:GetEquipped(slotName)
		if item then
			t_insert(extras, { item = item, slot = slot })
		end
	end
	for _, jewel in ipairs(self:GetJewels()) do
		t_insert(extras, jewel)
	end
	local cellSize = #extras > 18 and 40 or layout.isSmall and 48 or 58
	local perRow = m_floor((layout.gearWidth + slotGap) / (cellSize + slotGap))
	local rows = m_floor((#extras + perRow - 1) / perRow)
	local extrasTop = layout.height - 36 - rows * (cellSize + slotGap) + slotGap
	for index, entry in ipairs(extras) do
		local row = m_floor((index - 1) / perRow)
		local count = m_min(perRow, #extras - row * perRow)
		local left = layout.centerX - m_floor((count * (cellSize + slotGap) - slotGap) / 2)
		self:DrawItemCell(left + (index - 1) % perRow * (cellSize + slotGap), extrasTop + row * (cellSize + slotGap), cellSize, cellSize, entry.item, entry.slot)
	end

	local scale = m_max(0.6, m_min(1.25, (extrasTop - 24 - layout.gearTop) / gearHeight, layout.gearWidth / 480))
	local width = m_floor(slotWidth * scale)
	for index, column in ipairs(gearColumns) do
		local x, y = index == 1 and layout.gearX or layout.gearX + layout.gearWidth - width, layout.gearTop
		for _, row in ipairs(column) do
			local count = #row - 1
			local cellWidth = m_floor((width - (count - 1) * 8) / count)
			for place = 1, count do
				local item, slot = self:GetEquipped(row[place + 1][1])
				self:DrawItemCell(x + (place - 1) * (width - cellWidth), y, cellWidth, row[1] * scale, item, slot, row[place + 1][2])
			end
			y = y + m_floor(row[1] * scale) + m_floor(slotGap * scale)
		end
		if index == 2 then
			self:DrawWeaponSets(x, layout.gearTop - 30, width)
		end
	end
end

--- Buttons above the weapons that switch between the sets
function HomeTabClass:DrawWeaponSets(x, y, width)
	local count = self.build.itemsTab:GetWeaponSetCount()
	local shownSet = self:GetShownSet()
	local buttonWidth = m_floor((width - (count - 1) * 6) / count)
	for set = 1, count do
		local active = set == shownSet
		local buttonX = x + (set - 1) * (buttonWidth + 6)
		local hovered = self:AddCell(buttonX, y, buttonWidth, 24, { onClick = function()
			self.shownSet = set
		end, tooltipFunc = function(tooltip)
			tooltip:AddLine(16, "^7Show the weapons of set " .. setNames[set])
		end })
		drawGlass(buttonX, y, buttonWidth, 24, hovered)
		if active then
			Theme:Set("accent")
			DrawImage(nil, buttonX + 6, y + 22, buttonWidth - 12, 2)
		end
		DrawString(m_floor(buttonX + buttonWidth / 2), y + 4, "CENTER_X", 16, "VAR", (active and "^7" or Theme.mutedCode) .. setNames[set])
	end
end

function HomeTabClass:DrawPassiveIcon(node, x, y, size)
	itemArt.DrawPassive(self.build.spec.tree, node, x, y, size)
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

---@return number height
function HomeTabClass:DrawNotables(notables, top, width)
	if not notables[1] then
		DrawString(0, 6, "LEFT", 16, "VAR", Theme.mutedCode .. "None allocated yet.")
		return 40
	end
	local rowHeight = 38
	local cellWidth = m_floor(width / 2)
	for index, node in ipairs(notables) do
		local x, y = (index - 1) % 2 * cellWidth, top + m_floor((index - 1) / 2) * rowHeight
		if self:AddCell(x, y, cellWidth - 4, rowHeight - 2, passiveCell(self, node)) then
			drawGlass(x, y, cellWidth - 4, rowHeight - 2, true)
		end
		self:DrawPassiveIcon(node, x + 2, y + 1, 34)
		DrawString(x + 42, y + 10, "LEFT", 16, "VAR", (node.type == "Keystone" and Theme.accentCode or "^7") .. fit(node.dn, 16, "VAR", cellWidth - 48))
	end
	return m_floor((#notables + 1) / 2) * rowHeight
end

local function drawGem(gem, x, y, size)
	if not itemArt.DrawGem(gem, x, y, size) then
		SetDrawColor(gem.color and gem.color ~= "^8" and gem.color or "^7")
		local centerX, centerY = m_floor(x + size / 2), m_floor(y + size / 2)
		DrawImageQuad(nil, centerX, centerY - 6, centerX + 6, centerY, centerX, centerY + 6, centerX - 6, centerY)
	end
end

--- One line of the skill list: the skill, its supports and its level
function HomeTabClass:DrawSkillRow(card, y, width, height)
	local skill = card.skills[1]
	local function gemTip(gem)
		return gem and gem.gemData and function(tooltip)
			gemTooltip.AddGemTooltip(tooltip, self.build, gem)
		end or function(tooltip)
			self.build.skillsTab:AddSocketGroupTooltip(tooltip, card.group)
		end
	end
	local function open()
		self:OpenSkill(card.group)
	end
	local hovered = self:AddCell(0, y, width, height, { tooltipFunc = gemTip(skill), onClick = open })
	if card.isMain then
		Theme:Set("accentFill", hovered and 1 or 0.9)
	else
		Theme:Set(hovered and "hover" or "panel", 0.86)
	end
	Theme:Round(0, y, width, height, 6)
	local middle = y + m_floor(height / 2)
	local iconSize = height - 10
	if skill then
		drawGem(skill, 7, y + 5, iconSize)
	end

	-- From the right: the level, the weapon set, then the supports
	local right = width - 12
	if hovered and skill and not card.isMain and not card.isOff then
		-- The star takes the place of the level
		local starHovered = self:AddCell(right - 24, y, 36, height, { tooltipFunc = function(tooltip)
			tooltip:AddLine(16, "^7Make this your main skill")
		end, onClick = function()
			self:SetMainSkill(card.index)
		end })
		Theme:Set(starHovered and "accent" or "muted")
		drawStar(right - 17, middle - 8, 16)
	elseif skill and skill.level and skill.level > 1 then
		DrawString(right, middle - 8, "RIGHT_X", 16, "VAR", Theme.mutedCode .. skill.level)
	end
	right = right - 26
	if card.set then
		DrawString(right, middle - 7, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Set " .. card.set)
		right = right - DrawStringWidth(14, "VAR", "Set " .. card.set) - 8
	end
	local gemSize = m_min(24, height - 12)
	local supportsLeft = right - #card.supports * (gemSize + 2)
	for index, gem in ipairs(card.supports) do
		local x = supportsLeft + (index - 1) * (gemSize + 2)
		if self:AddCell(x, y, gemSize + 2, height, { tooltipFunc = gemTip(gem), onClick = open }) then
			Theme:Set("raised")
			Theme:Round(x - 1, middle - gemSize / 2 - 2, gemSize + 4, gemSize + 4, 4)
		end
		drawGem(gem, x, middle - m_floor(gemSize / 2), gemSize)
	end
	right = supportsLeft - 6
	-- The item that a skill comes with
	if card.item then
		local slot = card.group.slot and self.build.itemsTab.slots[card.group.slot]
		right = right - gemSize - 2
		self:AddCell(right, y, gemSize + 2, height, { tooltipFunc = function(tooltip)
			self.build.itemsTab:AddItemTooltip(tooltip, card.item, slot)
		end, onClick = function()
			self:OpenItems(slot)
		end })
		itemArt.DrawItem(card.item, right, middle - m_floor(gemSize / 2), gemSize, gemSize)
		right = right - 4
	end

	local textSize = height >= 42 and 18 or 16
	local textX = iconSize + 18
	local name = skill and getGemName(skill) or card.title or card.supports[1] and "No skill gem" or ""
	local color = card.isOff and Theme.disabledCode or "^7"
	DrawString(textX, middle - textSize / 2, "LEFT", textSize, "VAR", color .. fit(name, textSize, "VAR", right - textX))
	-- What a triggering or meta skill uses
	if card.skills[2] then
		local other = getGemName(card.skills[2])
		local otherX = textX + DrawStringWidth(textSize, "VAR", name) + 8
		if otherX + DrawStringWidth(14, "VAR", other) <= right then
			DrawString(otherX, middle - 6, "LEFT", 14, "VAR", Theme.mutedCode .. other)
		end
	end
end

---@return number height
function HomeTabClass:DrawSkills(cards, top, width)
	if not cards[1] then
		DrawString(0, 6, "LEFT", 16, "VAR", Theme.mutedCode .. "No skill gems yet.")
		return 40
	end
	local gap = 6
	local rowHeight = m_max(36, m_min(46, m_floor((self:GetLayout().listHeight + gap) / #cards) - gap))
	for index, card in ipairs(cards) do
		self:DrawSkillRow(card, top + (index - 1) * (rowHeight + gap), width, rowHeight)
	end
	return #cards * (rowHeight + gap) - gap
end

--- The skills or the notables, whichever is chosen
function HomeTabClass:DrawList(cards, notables)
	local layout = self:GetLayout()
	local x, scrollBar = layout.listX, self.controls.scrollBar
	for _, entry in ipairs({ { "SKILLS", "Skills" }, { "NOTABLES", "Notables" } }) do
		local width = DrawStringWidth(28, Theme.headingFont, entry[2])
		local hovered = self:AddCell(x - 4, layout.listTop - 42, width + 8, 34, { onClick = function()
			self.list = entry[1]
			scrollBar:SetOffset(0)
		end })
		DrawString(x, layout.listTop - 40, "LEFT", 28, Theme.headingFont, ((hovered or self.list == entry[1]) and Theme.headingCode or Theme.disabledCode) .. entry[2])
		x = x + width + 20
	end
	self.area = { x = layout.listX, y = layout.listTop, width = layout.listWidth, height = layout.listHeight }
	SetViewport(self.area.x, self.area.y, self.area.width, self.area.height)
	local height
	if self.list == "SKILLS" then
		height = self:DrawSkills(cards, -scrollBar.offset, layout.listWidth)
	else
		height = self:DrawNotables(notables, -scrollBar.offset, layout.listWidth)
	end
	SetViewport()
	self.area = nil
	scrollBar:SetContentDimension(height, layout.listHeight)

	local points = self.build.controls.pointDisplay.pools[1]
	if points then
		DrawString(layout.listX + layout.listWidth, layout.height - 34, "RIGHT_X", 16, "VAR", Theme.mutedCode .. string.format("%d of %d passive points", points.used, points.max))
	end
end

--- The name, level and ascendancy above the numbers
function HomeTabClass:DrawTitle(className, ascendancy)
	local layout, build = self:GetLayout(), self.build
	local x, y = layout.margin, layout.top
	DrawString(x, y, "LEFT", layout.nameSize, Theme.headingFont, Theme.headingCode .. fit(build.buildName or "Unnamed build", layout.nameSize, Theme.headingFont, layout.leftWidth + 40))
	y = y + layout.nameSize + 2
	local text = "Level " .. (build.characterLevel or 1) .. " " .. className
	local hovered = self:AddCell(x, y, DrawStringWidth(20, "VAR", text), 24, { onClick = function()
		build.viewMode = "TREE"
	end, tooltipFunc = function(tooltip)
		tooltip:AddLine(16, "^7Change the level, class or ascendancy on the Tree page")
	end })
	DrawString(x, y + 2, "LEFT", 20, "VAR", (hovered and "^7" or Theme.mutedCode) .. text)
	local size = layout.isSmall and 40 or 48
	local iconX = x
	for _, node in ipairs(ascendancy) do
		if iconX + size > x + layout.leftWidth then
			break
		end
		self:AddCell(iconX, y + 28, size, size, passiveCell(self, node))
		self:DrawPassiveIcon(node, iconX, y + 28, size)
		iconX = iconX + size + 6
	end
	if self.notice then
		DrawString(x, layout.summaryY - 16, "LEFT", 14, "VAR", self.notice)
		if GetTime() > self.noticeEnd then
			self.notice = nil
		end
	end
end

-- Places for the parts of the side bar that this page shows instead of it
function HomeTabClass:GetSummaryRect()
	local layout = self:GetLayout()
	return layout.margin, layout.summaryY, layout.leftWidth, layout.isSmall and 304 or 382
end

function HomeTabClass:GetDetailsRect()
	local layout = self:GetLayout()
	return layout.margin, layout.summaryY + (layout.isSmall and 98 or 124), DrawStringWidth(16, "VAR", "What does this DPS count?"), 20
end

function HomeTabClass:GetAdviceRect()
	local layout = self:GetLayout()
	local height = self.build.controls.warnings:GetProperty("height")
	return layout.margin, layout.height - 48 - height, m_min(layout.leftWidth, 340), height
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
	local className = self:DrawArt()
	self:DrawTitle(className, ascendancy)
	if self.isEmpty then
		scrollBar:SetContentDimension(0, 1)
		DrawString(layout.margin, layout.summaryY, "LEFT", 18, "VAR", "^7Your gear, skills, jewels and notables\nshow up here once you bring in a character.")
	else
		self:DrawGear()
		self:DrawList(self:GetSkillCards(), notables)
	end
	self:DrawControls(viewPort)

	local hovered = self.hovered
	if clicked and hovered and hovered.onClick then
		hovered.onClick()
	elseif hovered and hovered.tooltipFunc and not main.popups[1] then
		SetDrawLayer(nil, 100)
		self.tooltip:Clear()
		self.tooltip.maxWidth = nil
		hovered.tooltipFunc(self.tooltip)
		self.tooltip:Draw(hovered.x, hovered.y, hovered.width, hovered.height, viewPort)
		SetDrawLayer(nil, 0)
	end
end

return HomeTabClass
