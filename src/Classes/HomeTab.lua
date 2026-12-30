-- Path of Building
--
-- Class: Home Tab
-- The whole character on one page: what they wear, their skills, jewels and notables.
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

local margin = 20
local headerHeight = 116
local portraitSize = 96
local gearWidth = 340
local cardGap = 10
local cardMinWidth = 224
local skillSize, supportSize = 30, 24
local setNames = { "I", "II", "III" }

-- Where equipment goes: x, y, width and height, and a name for when it's empty
local gearLayout = {
	{ "Weapon 1", 0, 0, 84, 174, "Main hand" },
	{ "Weapon 2", 256, 0, 84, 174, "Off hand" },
	{ "Helmet", 128, 0, 84, 84, "Helmet" },
	{ "Body Armour", 128, 90, 84, 130, "Body" },
	{ "Ring 3", 87, 90, 38, 38, nil },
	{ "Amulet", 215, 90, 38, 38, "Amulet" },
	{ "Ring 1", 87, 136, 38, 38, "Ring" },
	{ "Ring 2", 215, 136, 38, 38, "Ring" },
	{ "Gloves", 41, 180, 84, 84, "Gloves" },
	{ "Boots", 215, 180, 84, 84, "Boots" },
	{ "Belt", 128, 226, 84, 38, "Belt" },
	{ "Flask 1", 0, 180, 38, 84, "Life" },
	{ "Flask 2", 302, 180, 38, 84, "Mana" },
}
local gearHeight = 264
-- Drawn in rows below, when there is something in them
local extraSlots = { "Charm 1", "Charm 2", "Charm 3", "Charm 4", "Charm 5", "Charm 6", "Arm 1", "Arm 2", "Leg 1", "Leg 2", "Prospero's Coin 1", "Prospero's Coin 2" }
local cellSize, cellGap = 50, 8

---@class HomeTab: ControlHost, Control
local HomeTabClass = newClass("HomeTab", "ControlHost", "Control")

function HomeTabClass:HomeTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.tooltip = new("Tooltip"):Tooltip()
	-- What the mouse can point at or click, found again each time the page is drawn
	self.cells = { }

	self.controls.guide = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -margin - 18, 24, 170, 26 }, "Compare with a guide", function()
		build.viewMode = "GUIDE"
	end)
	self.controls.upgrades = new("ButtonControl"):ButtonControl({ "TOPLEFT", self.controls.guide, "BOTTOMLEFT" }, { 0, 8, 170, 26 }, "Find better gear", function()
		build.viewMode = "UPGRADES"
	end)
	self.controls.import = new("ButtonControl"):ButtonControl({ "TOPLEFT", self, "TOPLEFT" }, { margin, headerHeight + 44, 200, 28 }, "Bring in your character", function()
		build:OpenImportTab()
	end)
	self.controls.import.style = "PRIMARY"
	self.controls.import.shown = function()
		return self.isEmpty
	end
	for _, name in ipairs({ "guide", "upgrades" }) do
		self.controls[name].textHeight = 16
		self.controls[name].shown = function()
			return not self.isEmpty
		end
	end
	self.controls.import.textHeight = 16
	self.controls.scrollBar = new("ScrollBarControl"):ScrollBarControl({ "TOPRIGHT", self, "TOPRIGHT" }, { 0, headerHeight, 18, 0 }, 60, "VERTICAL", true)
	self.controls.scrollBar.height = function()
		return self.height - headerHeight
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

--- Adds something to point at or click. Positions are inside the scrolled area.
function HomeTabClass:AddCell(x, y, width, height, options)
	options.x, options.y, options.width, options.height = x, y, width, height
	t_insert(self.cells, options)
	local cursorX, cursorY = self.cursorX, self.cursorY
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

function HomeTabClass:DrawItemCell(x, y, width, height, item, slot, emptyName)
	local hovered = self:AddCell(x, y, width, height, {
		tooltipFunc = item and function(tooltip)
			self.build.itemsTab:AddItemTooltip(tooltip, item, slot)
		end,
		onClick = function()
			self:OpenItems(item and slot)
		end,
	})
	if not item then
		Theme:Box(x, y, width, height, "canvas", hovered and "lineHover" or "lineSoft")
		if emptyName and DrawStringWidth(14, "VAR", emptyName) <= width then
			DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", "^x5C6875" .. emptyName)
		end
		return
	end
	setRarityColor(item.rarity, hovered and 1 or 0.6)
	DrawImage(nil, x, y, width, height)
	Theme:Set("field")
	DrawImage(nil, x + 1, y + 1, width - 2, height - 2)
	setRarityColor(item.rarity, hovered and 0.2 or 0.1)
	DrawImage(nil, x + 1, y + 1, width - 2, height - 2)
	if not itemArt.DrawItem(item, x + 3, y + 3, width - 6, height - 6) then
		DrawString(m_floor(x + width / 2), m_floor(y + height / 2 - 7), "CENTER_X", 14, "VAR", colorCodes[item.rarity] .. fit(item.baseName or item.name, 14, "VAR", width - 6))
	end
	-- Runes, in a row at the bottom so that the item stays visible
	local sockets = item.itemSocketCount or 0
	if sockets > 0 and width >= 60 then
		local size = m_min(24, m_floor((width - 6) / sockets) - 2)
		local runeX = m_floor(x + (width - sockets * (size + 2) + 2) / 2)
		for index = 1, sockets do
			local rune = item.runes and item.runes[index]
			Theme:Box(runeX, y + height - size - 4, size, size, "canvas", rune and rune ~= "None" and "line" or "lineSoft")
			if rune and rune ~= "None" then
				itemArt.DrawRune(rune, runeX + 1, y + height - size - 3, size - 2)
			end
			runeX = runeX + size + 2
		end
	end
end

local function drawHeading(x, y, text, note)
	DrawString(x, y, "LEFT", 22, "FONTIN SC", Theme.giltCode .. text)
	if note then
		DrawString(x + DrawStringWidth(22, "FONTIN SC", text) + 10, y + 5, "LEFT", 16, "VAR", Theme.mutedCode .. note)
	end
end

-- A small button inside the scrolled area
function HomeTabClass:DrawToggle(x, y, width, label, active, onClick, tip)
	local hovered = self:AddCell(x, y, width, 22, { onClick = onClick, tooltipFunc = tip and function(tooltip)
		tooltip:AddLine(16, "^7" .. tip)
	end })
	Theme:Box(x, y, width, 22, active and "giltFill" or hovered and "hover" or "raised", active and "gilt" or hovered and "lineHover" or "line")
	DrawString(m_floor(x + width / 2), y + 3, "CENTER_X", 16, "VAR", "^7" .. label)
end

-- Rows of small item boxes in the middle of the gear column
function HomeTabClass:DrawItemRows(x, y, entries)
	local perRow = m_floor((gearWidth + cellGap) / (cellSize + cellGap))
	for first = 1, #entries, perRow do
		local count = m_min(perRow, #entries - first + 1)
		local cellX = x + m_floor((gearWidth - count * (cellSize + cellGap) + cellGap) / 2)
		for index = first, first + count - 1 do
			self:DrawItemCell(cellX, y, cellSize, cellSize, entries[index].item, entries[index].slot)
			cellX = cellX + cellSize + cellGap
		end
		y = y + cellSize + cellGap
	end
	return y
end

function HomeTabClass:DrawGear(x, y)
	drawHeading(x, y, "Gear")
	local buttonX = x + gearWidth
	local shownSet = self:GetShownSet()
	for set = self.build.itemsTab:GetWeaponSetCount(), 1, -1 do
		buttonX = buttonX - 34
		self:DrawToggle(buttonX, y, 30, setNames[set], set == shownSet, function()
			self.shownSet = set
		end, "Show the weapons of set " .. setNames[set])
	end
	DrawString(buttonX - 8, y + 4, "RIGHT_X", 16, "VAR", Theme.mutedCode .. "Weapon set")
	y = y + 32
	for _, place in ipairs(gearLayout) do
		local item, slot = self:GetEquipped(place[1])
		if item or place[6] then
			self:DrawItemCell(x + place[2], y + place[3], place[4], place[5], item, slot, place[6])
		end
	end
	y = y + gearHeight + 12
	local extras = { }
	for _, slotName in ipairs(extraSlots) do
		local item, slot = self:GetEquipped(slotName)
		if item then
			t_insert(extras, { item = item, slot = slot })
		end
	end
	y = self:DrawItemRows(x, y, extras)
	local jewels = self:GetJewels()
	if jewels[1] then
		drawHeading(x, y + 8, "Jewels")
		y = self:DrawItemRows(x, y + 40, jewels)
	end
	return y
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

function HomeTabClass:DrawNotables(x, y, notables)
	drawHeading(x, y, "Notables", tostring(#notables))
	if not notables[1] then
		DrawString(x, y + 34, "LEFT", 16, "VAR", Theme.mutedCode .. "None allocated yet.")
		return y + 60
	end
	self:DrawToggle(x + gearWidth - 104, y, 100, self.showNames and "Hide names" or "Show names", false, function()
		self.showNames = not self.showNames
	end)
	y = y + 34
	if self.showNames then
		for _, node in ipairs(notables) do
			if self:AddCell(x, y, gearWidth, 30, passiveCell(self, node)) then
				Theme:Set("raised")
				DrawImage(nil, x, y, gearWidth, 30)
			end
			self:DrawPassiveIcon(node, x + 2, y + 1, 28)
			DrawString(x + 40, y + 7, "LEFT", 16, "VAR", (node.type == "Keystone" and Theme.giltCode or "^7") .. fit(node.dn, 16, "VAR", gearWidth - 48))
			y = y + 30
		end
		return y
	end
	local size, perRow = 40, 8
	local step = m_floor((gearWidth - size) / (perRow - 1))
	for index, node in ipairs(notables) do
		local iconX, iconY = x + (index - 1) % perRow * step, y + m_floor((index - 1) / perRow) * (size + 4)
		local hovered = self:AddCell(iconX, iconY, size, size, passiveCell(self, node))
		self:DrawPassiveIcon(node, iconX - (hovered and 2 or 0), iconY - (hovered and 2 or 0), size + (hovered and 4 or 0))
	end
	return y + m_floor((#notables + perRow - 1) / perRow) * (size + 4)
end

local function getCardHeight(card)
	if card.title then
		return 44
	end
	return 16 + (card.item and 34 or 0) + #card.skills * (skillSize + 4) + #card.supports * (supportSize + 2)
end

function HomeTabClass:DrawGemRow(card, gem, x, y, width, size, nameEnd)
	local color = card.isOff and "^x5C6875" or gem.color and gem.color ~= "^8" and gem.color or "^7"
	local hovered = self:AddCell(x - 6, y, width + 12, size + 2, {
		tooltipFunc = gem.gemData and function(tooltip)
			gemTooltip.AddGemTooltip(tooltip, self.build, gem)
		end or function(tooltip)
			self.build.skillsTab:AddSocketGroupTooltip(tooltip, card.group)
		end,
		onClick = function()
			self:OpenSkill(card.group)
		end,
	})
	if hovered then
		Theme:Set("raised")
		DrawImage(nil, x - 6, y, width + 12, size + 2)
	end
	local isSkill = size == skillSize
	local iconX = x + m_floor((skillSize - size) / 2)
	if not itemArt.DrawGem(gem, iconX, y + 1, size) then
		SetDrawColor(color)
		local center = m_floor(iconX + size / 2)
		DrawImageQuad(nil, center, y + size / 2 - 5, center + 6, y + size / 2 + 1, center, y + size / 2 + 7, center - 6, y + size / 2 + 1)
	end
	local textX, height = x + skillSize + 10, isSkill and 18 or 16
	local name = getGemName(gem)
	local level = isSkill and gem.level and gem.level > 1 and "Lv " .. gem.level
	local room = nameEnd - textX
	if level and not card.isOff then
		local levelWidth = DrawStringWidth(14, "VAR", level) + 8
		if DrawStringWidth(height, "VAR", name) <= room - levelWidth then
			DrawString(nameEnd, y + 9, "RIGHT_X", 14, "VAR", Theme.mutedCode .. level)
		end
	end
	DrawString(textX, y + m_floor((size + 2 - height) / 2), "LEFT", height, "VAR", color .. fit(name, height, "VAR", room))
end

function HomeTabClass:DrawSkillCard(card, x, y, width, height)
	local inCard = self.cursorX and self.cursorX >= x and self.cursorX < x + width and self.cursorY >= y and self.cursorY < y + height
	Theme:Box(x, y, width, height, "panel", card.isMain and "gilt" or "lineSoft")
	local innerX, rowY, right = x + 12, y + 8, x + width - 12
	local marksEnd, marksY = right, rowY
	-- The star marks the skill that the DPS is for
	if card.isMain or inCard and card.skills[1] and not card.isOff then
		local starX = right - 16
		local starHovered = self:AddCell(starX - 5, rowY + 2, 26, 26, {
			tooltipFunc = function(tooltip)
				tooltip:AddLine(16, card.isMain and "^7Your main skill. The DPS on the left is for this one." or "^7Make this your main skill")
			end,
			onClick = not card.isMain and function()
				self:SetMainSkill(card.index)
			end or nil,
		})
		Theme:Set(card.isMain and "gilt" or starHovered and "text" or "disabled")
		card.drawStar = function()
			drawStar(starX, marksY + 7, 16)
		end
		card.starCell, marksEnd = self.cells[#self.cells], starX - 8
	end
	if card.set then
		local setWidth = DrawStringWidth(14, "VAR", card.set) + 14
		marksEnd = marksEnd - setWidth
		card.drawSet = function()
			Theme:Box(marksEnd, marksY + 6, setWidth, 20, "raised", "line")
			DrawString(m_floor(marksEnd + setWidth / 2), marksY + 9, "CENTER_X", 14, "VAR", "^7" .. card.set)
		end
	end
	local firstEnd = marksEnd < right and marksEnd - 6 or right
	if card.title then
		DrawString(innerX, rowY + 6, "LEFT", 18, "VAR", "^7" .. fit(card.title, 18, "VAR", firstEnd - innerX))
	end
	if card.item then
		local slot = card.group.slot and self.build.itemsTab.slots[card.group.slot]
		self:AddCell(innerX - 6, rowY, firstEnd - innerX, 32, {
			tooltipFunc = function(tooltip)
				self.build.itemsTab:AddItemTooltip(tooltip, card.item, slot)
			end,
			onClick = function()
				self:OpenItems(slot)
			end,
		})
		itemArt.DrawItem(card.item, innerX, rowY, skillSize, skillSize)
		DrawString(innerX + skillSize + 10, rowY + 7, "LEFT", 16, "VAR", colorCodes[card.item.rarity] .. fit(card.item.title or card.item.name, 16, "VAR", firstEnd - innerX - skillSize - 10))
		rowY = rowY + 34
		firstEnd = right
	end
	-- A line that ties the supports to the skill
	if card.supports[1] and card.skills[1] then
		Theme:Set("line")
		local top = rowY + #card.skills * (skillSize + 4) - 4
		DrawImage(nil, innerX + skillSize / 2 - 1, top, 1, #card.supports * (supportSize + 2) - 8)
	end
	for _, gem in ipairs(card.skills) do
		self:DrawGemRow(card, gem, innerX, rowY, width - 24, skillSize, firstEnd)
		rowY = rowY + skillSize + 4
		firstEnd = right
	end
	for _, gem in ipairs(card.supports) do
		self:DrawGemRow(card, gem, innerX, rowY, width - 24, supportSize, firstEnd)
		rowY = rowY + supportSize + 2
		firstEnd = right
	end
	if card.drawSet then
		card.drawSet()
	end
	if card.drawStar then
		Theme:Set(card.isMain and "gilt" or "muted")
		card.drawStar()
		-- On top of the row it is in
		local cell = card.starCell
		if self.cursorX and self.cursorX >= cell.x and self.cursorX < cell.x + cell.width and self.cursorY >= cell.y and self.cursorY < cell.y + cell.height then
			self.hovered = cell
		end
	end
end

function HomeTabClass:DrawSkills(x, y, width)
	drawHeading(x, y, "Skills")
	local cards = self:GetSkillCards()
	if not cards[1] then
		DrawString(x, y + 34, "LEFT", 16, "VAR", Theme.mutedCode .. "No skill gems yet.")
		return y + 60
	end
	y = y + 32
	local columns = m_max(1, m_floor((width + cardGap) / (cardMinWidth + cardGap)))
	local cardWidth = m_floor((width - cardGap * (columns - 1)) / columns)
	local bottoms = { }
	for column = 1, columns do
		bottoms[column] = y
	end
	for _, card in ipairs(cards) do
		local best = 1
		for column = 2, columns do
			if bottoms[column] < bottoms[best] then
				best = column
			end
		end
		local height = getCardHeight(card)
		self:DrawSkillCard(card, x + (best - 1) * (cardWidth + cardGap), bottoms[best], cardWidth, height)
		bottoms[best] = bottoms[best] + height + cardGap
	end
	return m_max(unpack(bottoms))
end

function HomeTabClass:DrawHeader(ascendancy)
	local build, spec = self.build, self.build.spec
	local x, y = self.x + margin, self.y + 12
	local class = spec.tree.classes[spec.curClassId]
	local ascendClass = spec.curAscendClassId ~= 0 and class and class.classes[spec.curAscendClassId]
	local background = ascendClass and ascendClass.background or class and class.background
	itemArt.DrawTreeAsset(background and spec.tree:GetAssetByName(background.image), x, y, portraitSize)
	x = x + portraitSize + 16
	local nameEnd = self.isEmpty and self.x + self.width - margin or self.x + self.width - 230
	DrawString(x, y + 10, "LEFT", 28, "FONTIN SC", Theme.giltCode .. fit(build.buildName or "Unnamed build", 28, "FONTIN SC", nameEnd - x))
	local className = ascendClass and ascendClass.name or class and class.name or ""
	local text = "Level " .. (build.characterLevel or 1) .. " " .. className
	DrawString(x, y + 53, "LEFT", 18, "VAR", "^7" .. text)
	if self.notice then
		DrawString(x, y + 82, "LEFT", 14, "VAR", self.notice)
		if GetTime() > self.noticeEnd then
			self.notice = nil
		end
	end
	local iconX = x + DrawStringWidth(18, "VAR", text) + 14
	for _, node in ipairs(ascendancy) do
		if iconX + 40 > nameEnd then
			break
		end
		-- The mouse is measured from the scrolled area, which starts below
		self:AddCell(iconX - self.x, y + 40 - self.y - headerHeight, 40, 40, passiveCell(self, node))
		self:DrawPassiveIcon(node, iconX, y + 40, 40)
		iconX = iconX + 44
	end
end

function HomeTabClass:Draw(viewPort, inputEvents)
	self.x = viewPort.x
	self.y = viewPort.y
	self.width = viewPort.width
	self.height = viewPort.height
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

	main:DrawBackground(viewPort)
	wipeTable(self.cells)
	self.hovered = nil
	local areaHeight = self.height - headerHeight
	local cursorX, cursorY = GetCursorPos()
	cursorX, cursorY = cursorX - self.x, cursorY - self.y - headerHeight
	local inView = isMouseInRegion(viewPort) and cursorX < self.width - 18

	local notables, ascendancy = self:GetNotables()
	local cards = self.build.skillsTab.socketGroupList
	self.isEmpty = not notables[1] and not cards[1] and not next(self.build.itemsTab.items)
	-- Only the header is above the scrolled area
	self.cursorX, self.cursorY = inView and cursorX or nil, cursorY
	self:DrawHeader(ascendancy)

	if self.isEmpty then
		scrollBar:SetContentDimension(0, 1)
		DrawString(self.x + margin, self.y + headerHeight + 12, "LEFT", 18, "VAR", "^7Your gear, skills, jewels and notables show up here once you bring in a character.")
	else
		self.cursorX = inView and cursorY >= 0 and cursorX or nil
		SetViewport(self.x, self.y + headerHeight, self.width - 18, areaHeight)
		local top = 8 - scrollBar.offset
		local gearBottom = self:DrawGear(margin, top)
		gearBottom = self:DrawNotables(margin, gearBottom + 8, notables)
		local skillsX = margin + gearWidth + 28
		local skillsBottom = self:DrawSkills(skillsX, top, self.width - 18 - skillsX - margin + 8)
		SetViewport()
		self.contentHeight = m_max(gearBottom, skillsBottom) + scrollBar.offset + 12
		scrollBar:SetContentDimension(self.contentHeight, areaHeight)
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
		self.tooltip:Draw(self.x + hovered.x, self.y + headerHeight + hovered.y, hovered.width, hovered.height, viewPort)
		SetDrawLayer(nil, 0)
	end
end

return HomeTabClass
