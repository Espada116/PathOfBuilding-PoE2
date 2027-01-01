-- Path of Building
--
-- Class: First Steps Control
-- Shown over the tree of an empty build, with the ways to get started.
--
local ipairs = ipairs
local m_ceil = math.ceil
local m_floor = math.floor
local t_insert = table.insert

---@class FirstStepsControl: Control
local FirstStepsClass = newClass("FirstStepsControl", "Control")

local width = 560
local padding = 20
local optionHeight = 62
local classColumns = 3
local classHeight = 38

function FirstStepsClass:FirstStepsControl(build)
	self:Control(nil, { 0, 0, width, 0 })
	self.build = build
	self.step = "START"
	self.dismissed = false
	self.startOptions = {
		{ label = "Import your character", desc = "Bring in the gear, skills and passives of a character you play.", onClick = function()
			build:OpenImportTab()
		end },
		{ label = "Open a shared build", desc = "Paste a build link or code from someone else.", onClick = function()
			build:OpenImportTab()
			build.importTab:SelectControl(build.importTab.controls.importCodeIn)
		end },
		{ label = "Start from scratch", desc = "Pick a class, then choose your main skill.", onClick = function()
			self.step = "CLASS"
		end },
	}
	self.shown = function()
		return build.viewMode == "TREE" and not self.dismissed and build.isEmpty
	end
	-- Centred over the tree
	self.x = function()
		return m_floor(Theme.sideBarWidth + (main.screenW - Theme.sideBarWidth - width) / 2)
	end
	self.y = function()
		local top = Theme.headerHeight + Theme.tabBarHeight
		local _, height = self:GetSize()
		return m_floor(top + (main.screenH - top - height) / 2)
	end
	self.height = function()
		if self.step == "CLASS" then
			return 78 + m_ceil(#build.controls.classDrop.list / classColumns) * (classHeight + 8) + 40
		end
		return 78 + #self.startOptions * (optionHeight + 8) + 40
	end
	return self
end

--- Everything that can be clicked, with its place inside the panel
function FirstStepsClass:GetButtons()
	local buttons = { }
	local _, height = self:GetSize()
	if self.step == "CLASS" then
		local cellWidth = m_floor((width - padding * 2 - 8 * (classColumns - 1)) / classColumns)
		for index, class in ipairs(self.build.controls.classDrop.list) do
			t_insert(buttons, {
				x = padding + (index - 1) % classColumns * (cellWidth + 8),
				y = 78 + m_floor((index - 1) / classColumns) * (classHeight + 8),
				width = cellWidth, height = classHeight, label = class.label,
				onClick = function()
					self:PickClass(class)
				end,
			})
		end
		t_insert(buttons, { x = padding, y = height - 36, width = 60, height = 22, label = "Back", quiet = true, onClick = function()
			self.step = "START"
		end })
	else
		for index, option in ipairs(self.startOptions) do
			t_insert(buttons, {
				x = padding, y = 78 + (index - 1) * (optionHeight + 8), width = width - padding * 2, height = optionHeight,
				label = option.label, desc = option.desc, onClick = option.onClick,
			})
		end
	end
	t_insert(buttons, { x = width - padding - 130, y = height - 36, width = 130, height = 22, label = "Go to the empty tree", quiet = true, alignRight = true, onClick = function()
		self.dismissed = true
	end })
	return buttons
end

--- Sets the class, then moves on to choosing the main skill
function FirstStepsClass:PickClass(class)
	local spec = self.build.spec
	if class.classId ~= spec.curClassId then
		spec:SelectClass(class.classId)
		spec:AddUndoState()
		spec:SetWindowTitleWithBuildClass()
		self.build.buildFlag = true
		self.build.treeTab.viewer.searchStrCached = ""
	end
	self.dismissed = true
	self.build.viewMode = "SKILLS"
end

function FirstStepsClass:GetHoveredButton()
	local x, y = self:GetPos()
	local cursorX, cursorY = GetCursorPos()
	for index, button in ipairs(self:GetButtons()) do
		if cursorX >= x + button.x and cursorX < x + button.x + button.width and cursorY >= y + button.y and cursorY < y + button.y + button.height then
			return button, index
		end
	end
end

function FirstStepsClass:IsMouseOver()
	return self:IsShown() and self:IsMouseInBounds()
end

function FirstStepsClass:OnKeyDown(key)
	if key == "LEFTBUTTON" then
		local _, index = self:GetHoveredButton()
		self.pressed = index
	end
	-- Clicks on the panel shouldn't reach the tree behind it
	return self
end

function FirstStepsClass:OnKeyUp(key)
	if key == "LEFTBUTTON" and self.pressed then
		local button, index = self:GetHoveredButton()
		if index == self.pressed then
			button.onClick()
		end
		self.pressed = nil
	end
end

function FirstStepsClass:Draw()
	local x, y = self:GetPos()
	local _, height = self:GetSize()
	Theme:Box(x, y, width, height, "panel", "line")
	DrawString(x + padding, y + 18, "LEFT", 24, "FONTIN SC", Theme.giltCode..(self.step == "CLASS" and "Pick your class" or "Start your build"))
	DrawString(x + padding, y + 47, "LEFT", 16, "VAR", self.step == "CLASS" and "^7Next you choose your main skill. You can change both later." or "^7How do you want to begin?")
	local hovered = self:IsMouseOver() and select(2, self:GetHoveredButton())
	for index, button in ipairs(self:GetButtons()) do
		local isHovered = index == hovered
		local buttonX, buttonY = x + button.x, y + button.y
		if button.quiet then
			DrawString(button.alignRight and buttonX + button.width or buttonX, buttonY + 4, button.alignRight and "RIGHT_X" or "LEFT", 14, "VAR", (isHovered and "^7" or Theme.mutedCode)..button.label)
		else
			Theme:Box(buttonX, buttonY, button.width, button.height, isHovered and "hover" or "raised", isHovered and "lineHover" or "line")
			if button.desc then
				DrawString(buttonX + 16, buttonY + 11, "LEFT", 18, "VAR BOLD", "^7"..button.label)
				DrawString(buttonX + 16, buttonY + 34, "LEFT", 16, "VAR", (isHovered and "^7" or Theme.mutedCode)..button.desc)
			else
				DrawString(buttonX + button.width / 2, buttonY + 10, "CENTER_X", 18, "VAR", "^7"..button.label)
			end
		end
	end
end
