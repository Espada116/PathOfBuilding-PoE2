-- Path of Building
--
-- Class: Gear Overview
-- Part of the Upgrades tab: what each worn item gives the character, the ones that give least first.
--
local ipairs = ipairs
local m_abs = math.abs
local m_max = math.max
local m_min = math.min
local s_format = string.format

local itemArt = LoadModule("Modules/ItemArt")

local padding = 12
local headerHeight, rowHeight = 92, 50
local buttonWidth = 104
local maxRows = 40

---@class GearOverview
local GearOverviewClass = newClass("GearOverview")

function GearOverviewClass:GearOverview(tab)
	self.tab = tab
	self.rows = { }
	local controls, search = tab.controls, tab.search
	for index = 1, maxRows do
		local find = new("ButtonControl"):ButtonControl({ "TOPRIGHT", tab, "TOPRIGHT" }, { 0, 0, buttonWidth, 26 }, "Find better", function()
			tab:OpenRow(self.rows[index])
		end)
		find.textHeight = 14
		find.x = function()
			return -16 - padding - (controls.resultScroll:IsShown() and controls.resultScroll.enabled and 14 or 0)
		end
		find.y = function()
			return self:GetRowY(index) - tab.y + 12
		end
		find.shown = function()
			local y = self:GetRowY(index)
			return self:IsShown() and self.rows[index] ~= nil and y >= self.y + headerHeight - 12 and y + rowHeight - 12 <= self.y + self.height
		end
		controls["overview" .. index] = find
	end
	self.x, self.y, self.width, self.height = 0, 0, 0, 0
	self.search = search
	return self
end

function GearOverviewClass:IsShown()
	return self.tab.view == "OVERVIEW"
end

function GearOverviewClass:GetRowY(index)
	return self.y + headerHeight + (index - 1) * rowHeight - self.tab.controls.resultScroll.offset
end

local function describe(value)
	if value == nil then
		return ""
	elseif m_abs(value) < 0.05 then
		return Theme.mutedCode .. "0%"
	end
	return (value < 0 and Theme.badCode or "^7") .. s_format("%.1f%%", value)
end

function GearOverviewClass:Draw(rows, x, y, width, height)
	self.x, self.y, self.width, self.height = x, y, width, height
	local scroll = self.tab.controls.resultScroll
	DrawString(x + padding, y + 10, "LEFT", 20, Theme.headingFont, Theme.headingCode .. "What each item gives you")
	DrawString(x + padding, y + 36, "LEFT", 16, "VAR", width < 640 and "^7How much you would lose without it, weakest first." or "^7How much you would lose without it. The top ones give you the least, so start looking there.")
	if not self.search:UpdateWorth(rows, 20) then
		self.rows = { }
		scroll:SetContentDimension(0, 1)
		DrawString(x + padding, y + headerHeight + 8, "LEFT", 16, "VAR", "^7Taking off one item after the other...")
		return
	end
	rows = self.search:SortByWorth(rows)
	self.rows = rows
	scroll:SetContentDimension(#rows * rowHeight, scroll.height)
	local rightX = width - padding - (scroll:IsShown() and scroll.enabled and 14 or 0) - buttonWidth
	-- In a small window the names need the space more than the bars do
	local isNarrow = width < 640
	local poolX, columnWidth = rightX - (isNarrow and 16 or 28), isNarrow and 58 or 96
	local dpsX = poolX - columnWidth - (isNarrow and 12 or 20)
	DrawString(x + dpsX, y + 68, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "DPS")
	DrawString(x + poolX, y + 68, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Hit pool")

	local areaY, areaHeight = y + headerHeight, scroll.height
	local cursorX, cursorY = GetCursorPos()
	local inside = cursorX >= x and cursorX < x + rightX - 8 and cursorY >= areaY and cursorY < areaY + areaHeight
	SetViewport(x + 1, areaY, width - 2, areaHeight)
	local isFirst = true
	for index, row in ipairs(rows) do
		local top = (index - 1) * rowHeight - scroll.offset
		local hovered = inside and cursorY >= areaY + top and cursorY < areaY + top + rowHeight
		if hovered then
			if row.item then
				self.tab.hoveredItem = { item = row.item, slot = row.slot, x = x + padding, y = areaY + top, width = dpsX - columnWidth - padding, height = rowHeight }
			end
			Theme:Set("bar")
			DrawImage(nil, 0, top + 1, rightX - 8, rowHeight - 1)
		end
		Theme:Set("lineSoft")
		DrawImage(nil, padding, top, width - padding * 2, 1)
		local textX = padding + 52
		if row.item then
			itemArt.DrawItem(row.item, padding, top + 4, 42, rowHeight - 8)
		end
		local textWidth = dpsX - columnWidth - textX
		DrawString(textX, top + 7, "LEFT", 16, "VAR", row.item and colorCodes[row.item.rarity] .. self.tab.CutText(row.item.name, 16, textWidth) or Theme.badCode .. "Empty")
		DrawString(textX, top + 27, "LEFT", 14, "VAR", Theme.mutedCode .. row.label)
		if row.worth then
			if isFirst then
				isFirst = false
				local tagX = textX + DrawStringWidth(14, "VAR", row.label) + 12
				if tagX + DrawStringWidth(14, "VAR", "Gives least") <= textX + textWidth then
					DrawString(tagX, top + 27, "LEFT", 14, "VAR", Theme.accentCode .. "Gives least")
				end
			end
			for column, value in ipairs({ row.worth.dps, row.worth.pool }) do
				local columnX = column == 1 and dpsX or poolX
				DrawString(columnX, top + 11, "RIGHT_X", 16, "VAR", describe(value))
				Theme:Set("line")
				DrawImage(nil, columnX - columnWidth, top + 34, columnWidth, 3)
				Theme:Set(value < 0 and "bad" or "accent")
				DrawImage(nil, columnX - columnWidth, top + 34, m_min(m_max(m_abs(value), 0), 100) / 100 * columnWidth, 3)
			end
		end
	end
	SetViewport()
end

return GearOverviewClass
