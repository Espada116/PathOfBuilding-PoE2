-- Path of Building
--
-- Class: Build Advice Control
-- Lists what to improve in the build. Clicking a line opens the screen where it can be done.
--
local ipairs = ipairs
local s_format = string.format

---@class BuildAdviceControl: Control
local BuildAdviceClass = newClass("BuildAdviceControl", "Control")

local headerHeight = 24
local rowHeight = 20
local shortRows = 4

function BuildAdviceClass:BuildAdviceControl(anchor, rect, build)
	self:Control(anchor, rect)
	self.build = build
	-- Warnings from the calculations. They end up in the advice along with everything else.
	self.lines = { }
	self.advice = { }
	self.started = true
	self.collapsed = false
	self.showAll = false
	self.tooltip = new("Tooltip"):Tooltip()
	self.tooltip.maxWidth = 420
	self.height = function()
		if self.collapsed then
			return headerHeight + 2
		end
		return headerHeight + (self:GetRowCount() + (self:HasMoreRow() and 1 or 0)) * rowHeight + 6
	end
	return self
end

---@param advice BuildAdviceEntry[]
---@param started boolean
function BuildAdviceClass:SetAdvice(advice, started)
	self.advice = advice
	self.started = started
end

function BuildAdviceClass:HasMoreRow()
	return #self.advice > shortRows + 1
end

function BuildAdviceClass:GetRowCount()
	-- A single hidden line would take as much room as the line that offers to show it
	return (self.showAll or not self:HasMoreRow()) and #self.advice or shortRows
end

--- What the cursor is on
---@return "HEADER"|"MORE"|"ROW"|nil part
---@return number? index
function BuildAdviceClass:GetHoveredPart()
	if not self:IsShown() or not self:IsMouseInBounds() then
		return
	end
	local _, y = self:GetPos()
	local _, cursorY = GetCursorPos()
	if cursorY < y + headerHeight then
		return "HEADER"
	elseif self.collapsed then
		return
	end
	local row = math.floor((cursorY - y - headerHeight) / rowHeight) + 1
	if row <= self:GetRowCount() then
		return "ROW", row
	elseif self:HasMoreRow() and row == self:GetRowCount() + 1 then
		return "MORE"
	end
end

function BuildAdviceClass:IsMouseOver()
	return self:IsShown() and self:IsMouseInBounds()
end

function BuildAdviceClass:OnKeyDown(key)
	if key == "LEFTBUTTON" then
		self.pressedPart, self.pressedRow = self:GetHoveredPart()
		return self
	end
end

function BuildAdviceClass:OnKeyUp(key)
	if key ~= "LEFTBUTTON" then
		return
	end
	local part, row = self:GetHoveredPart()
	if part and part == self.pressedPart and row == self.pressedRow then
		if part == "HEADER" then
			self.collapsed = not self.collapsed
		elseif part == "MORE" then
			self.showAll = not self.showAll
		else
			self:Open(self.advice[row])
		end
	end
	self.pressedPart, self.pressedRow = nil, nil
end

---@param entry BuildAdviceEntry
function BuildAdviceClass:Open(entry)
	self.build.viewMode = entry.mode
	if entry.open then
		entry.open(self.build)
	end
end

local function fit(text, height, width)
	if DrawStringWidth(height, "VAR", text) <= width then
		return text
	end
	return text:sub(1, DrawStringCursorIndex(height, "VAR", text, width - 12, 0) - 1).."..."
end

function BuildAdviceClass:Draw(viewPort)
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local part, hoveredRow = self:GetHoveredPart()
	Theme:Box(x, y, width, height, "bar", "line")

	-- Heading
	local title = self.started and "What to improve" or "Next steps"
	DrawString(x + 10, y + 5, "LEFT", 16, Theme.headingFont, Theme.headingCode..title)
	DrawString(x + 18 + DrawStringWidth(16, Theme.headingFont, title), y + 6, "LEFT", 14, "VAR", Theme.mutedCode..#self.advice)
	DrawString(x + width - 10, y + 6, "RIGHT_X", 14, "VAR", (part == "HEADER" and "^7" or Theme.mutedCode)..(self.collapsed and "Show" or "Hide"))
	if self.collapsed then
		return
	end

	-- Lines, each with a mark in red for problems and in the accent colour for suggestions
	local rowY = y + headerHeight
	for row = 1, self:GetRowCount() do
		local entry = self.advice[row]
		local hovered = part == "ROW" and hoveredRow == row
		if hovered then
			Theme:Set("hover")
			DrawImage(nil, x + 1, rowY, width - 2, rowHeight)
		end
		Theme:Set(entry.problem and "bad" or "accent")
		DrawImage(nil, x + 10, rowY + 7, 6, 6)
		local modeWidth = DrawStringWidth(14, "VAR", entry.modeName)
		DrawString(x + 24, rowY + 3, "LEFT", 14, "VAR", "^7"..fit(entry.text, 14, width - 46 - modeWidth))
		DrawString(x + width - 10, rowY + 3, "RIGHT_X", 14, "VAR", (hovered and "^7" or Theme.mutedCode)..entry.modeName)
		rowY = rowY + rowHeight
	end
	if self:HasMoreRow() then
		DrawString(x + 24, rowY + 3, "LEFT", 14, "VAR", (part == "MORE" and "^7" or Theme.mutedCode)..(self.showAll and "Show fewer" or s_format("Show %d more", #self.advice - shortRows)))
	end

	if part == "ROW" then
		local entry = self.advice[hoveredRow]
		SetDrawLayer(nil, 10)
		self.tooltip:Clear()
		self.tooltip:AddLine(16, "^7"..entry.text)
		if entry.detail then
			self.tooltip:AddLine(14, "^7"..entry.detail)
		end
		self.tooltip:AddLine(14, Theme.mutedCode..s_format("Click to open %s", entry.modeName))
		self.tooltip:Draw(x, y + headerHeight + (hoveredRow - 1) * rowHeight, width, rowHeight, main.viewPort)
		SetDrawLayer(nil, 0)
	end
end
