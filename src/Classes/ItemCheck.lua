-- Path of Building
--
-- Class: Item Check
-- Part of the Upgrades tab: what an item that was copied in the game would do for the character.
--
local ipairs = ipairs
local m_max = math.max
local s_format = string.format

local itemArt = LoadModule("Modules/ItemArt")

local padding = 12
local bodyTop = 100
local gainCode = "^x55B36A"

local comparedStats = {
	{ stat = "FullDPS", label = "Total DPS", main = true },
	{ stat = "TotalEHP", label = "Hit pool", main = true },
	{ stat = "Life", label = "Life" },
	{ stat = "Mana", label = "Mana" },
	{ stat = "EnergyShield", label = "Energy shield" },
	{ stat = "Armour", label = "Armour" },
	{ stat = "Evasion", label = "Evasion" },
	{ stat = "FireResist", label = "Fire resistance", percent = true },
	{ stat = "ColdResist", label = "Cold resistance", percent = true },
	{ stat = "LightningResist", label = "Lightning resistance", percent = true },
	{ stat = "ChaosResist", label = "Chaos resistance", percent = true },
	{ stat = "Spirit", label = "Spirit" },
	{ stat = "Str", label = "Strength" },
	{ stat = "Dex", label = "Dexterity" },
	{ stat = "Int", label = "Intelligence" },
}

---@class ItemCheck
local ItemCheckClass = newClass("ItemCheck")

function ItemCheckClass:ItemCheck(tab)
	self.tab = tab
	local controls, search = tab.controls, tab.search
	self.x, self.y = 0, 0
	local function place(control, x, y)
		control.x = function()
			return self.x - tab.x + x
		end
		control.y = function()
			return self.y - tab.y + y
		end
		control.shown = function()
			return self:IsShown()
		end
	end
	controls.checkPaste = new("ButtonControl"):ButtonControl({ "TOPLEFT", tab, "TOPLEFT" }, { 0, 0, 150, 26 }, function()
		return self.checked and "Paste another item" or "Paste item"
	end, function()
		self:Paste(Paste())
	end)
	controls.checkPaste.textHeight = 16
	controls.checkPaste.style = "PRIMARY"
	controls.checkPaste.tooltipText = "^7Or press Ctrl+V on this page"
	place(controls.checkPaste, padding, 58)
	local function isOn()
		return self.checked ~= nil and search:IsTriedOn(self.checked.row, self.checked)
	end
	controls.checkTry = new("ButtonControl"):ButtonControl({ "LEFT", controls.checkPaste, "RIGHT" }, { 8, 0, 130, 26 }, function()
		return isOn() and "Put my item back" or "Try it on"
	end, function()
		if isOn() then
			search:PutBack(self.checked.row)
		else
			search:TryOn(self.checked.row, self.checked)
		end
	end)
	controls.checkTry.textHeight = 16
	controls.checkTry.tooltipText = function()
		return not isOn() and "^7Puts it on your character here, so every page shows your numbers with it. You can put your own item back." or nil
	end
	controls.checkTry.shown = function()
		return self:IsShown() and self.checked ~= nil
	end
	return self
end

function ItemCheckClass:IsShown()
	return self.tab.view == "CHECK"
end

--- Reads an item and compares it
function ItemCheckClass:Paste(text)
	self.text = text
	local tab = self.tab
	self.checked, self.errMsg = tab.search:CheckItem(text, self.preferred)
	self.revision = tab.build.outputRevision
	tab.view = "CHECK"
end

-- Numbers to compare, those that change only
local function getChanges(checked)
	local list = { }
	for _, entry in ipairs(comparedStats) do
		local old = data.powerStatList.GetFromOutput(checked.base, { stat = entry.stat }, true)
		local new = data.powerStatList.GetFromOutput(checked.output, { stat = entry.stat }, true)
		if entry.main or math.abs(new - old) >= 0.5 then
			table.insert(list, { entry = entry, old = old, new = new })
		end
	end
	return list
end

function ItemCheckClass:Draw(x, y, width, height)
	self.x, self.y = x, y
	local tab, search = self.tab, self.tab.search
	-- The build changed in another way than by trying this item on
	if self.checked and self.revision ~= tab.build.outputRevision then
		self.revision = tab.build.outputRevision
		if not search:IsTriedOn(self.checked.row, self.checked) then
			local checked = search:CheckItem(self.text, self.checked.row)
			self.checked = checked or self.checked
		end
	end
	DrawString(x + padding, y + 10, "LEFT", 20, Theme.headingFont, Theme.headingCode .. "Check an item")
	DrawString(x + padding, y + 34, "LEFT", 16, "VAR", "^7In the game, hold the mouse over an item and press Ctrl+C. Then paste it here to see what it would do for you.")
	if self.errMsg then
		DrawString(x + padding, y + bodyTop, "LEFT", 16, "VAR", Theme.badCode .. self.errMsg)
	end
	local checked = self.checked
	if not checked then
		return
	end
	local leftWidth = math.floor(width * 0.5)
	SetViewport(x + 1, y + bodyTop, width - 2, height - bodyTop - 1)

	-- The item
	itemArt.DrawItem(checked.item, padding, 4, 64, 84)
	local textX, textWidth = padding + 78, leftWidth - padding - 78 - 16
	DrawString(textX, 4, "LEFT", 18, "VAR", colorCodes[checked.item.rarity] .. tab.CutText(checked.item.name, 18, textWidth))
	DrawString(textX, 28, "LEFT", 14, "VAR", Theme.mutedCode .. checked.row.label)
	DrawString(textX, 46, "LEFT", 14, "VAR", Theme.mutedCode .. (checked.worn and "Instead of " .. colorCodes[checked.worn.rarity] .. tab.CutText(checked.worn.name, 14, textWidth - 70) or "This slot is empty now"))
	local lineY = 72
	for _, list in ipairs({ checked.item.enchantModLines, checked.item.runeModLines, checked.item.implicitModLines, checked.item.explicitModLines }) do
		for _, modLine in ipairs(list) do
			local line = itemLib.formatModLine(modLine)
			if line then
				for _, part in ipairs(main:WrapString(StripEscapes(line):gsub("\n", " "), 16, textWidth - 50)) do
					DrawString(textX, lineY, "LEFT", 16, "VAR", colorCodes.MAGIC .. part)
					lineY = lineY + 19
				end
				lineY = lineY + 2
			end
		end
	end
	if checked.gain.short then
		DrawString(textX, lineY + 8, "LEFT", 16, "VAR", Theme.badCode .. "You can't wear it yet: it needs " .. table.concat(checked.gain.short, ", ") .. ".")
	end
	local level = checked.item.requirements and checked.item.requirements.level or 0
	if level > tab.build.characterLevel then
		DrawString(textX, lineY + 30, "LEFT", 16, "VAR", Theme.badCode .. s_format("It needs level %d. You are level %d.", level, tab.build.characterLevel))
	end

	-- What it does
	local gain = checked.gain
	local verdict
	if gain.score >= 0.1 then
		verdict = gainCode .. "Better than what you have"
	elseif gain.score <= -0.1 then
		verdict = Theme.badCode .. "Worse than what you have"
	else
		verdict = "^7About the same as what you have"
	end
	local columnX = leftWidth + 8
	DrawString(columnX, 4, "LEFT", 18, "VAR", verdict)
	DrawString(columnX, 28, "LEFT", 14, "VAR", Theme.mutedCode .. "Judged by " .. search:GetFocus().label:lower() .. ", as picked at the top")
	local right = width - padding - 4
	local newX, oldX = right - 96, right - 96 - m_max(90, math.min(120, width * 0.11))
	local rowY = 58
	DrawString(oldX, rowY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "Now")
	DrawString(newX, rowY, "RIGHT_X", 14, "VAR", Theme.mutedCode .. "With it")
	rowY = rowY + 20
	for _, change in ipairs(getChanges(checked)) do
		local unit = change.entry.percent and "%" or ""
		local diff = change.new - change.old
		local color = math.abs(diff) < 0.5 and Theme.mutedCode or diff > 0 and gainCode or Theme.badCode
		local text
		if math.abs(diff) < 0.5 then
			text = "same"
		elseif change.entry.percent or change.old <= 0 then
			text = s_format("%+.0f%s", diff, unit)
		else
			text = s_format("%+.1f%%", (change.new / change.old - 1) * 100)
		end
		Theme:Set("lineSoft")
		DrawImage(nil, columnX, rowY, right - columnX, 1)
		DrawString(columnX, rowY + 5, "LEFT", 16, "VAR", "^7" .. change.entry.label)
		DrawString(oldX, rowY + 5, "RIGHT_X", 16, "VAR", Theme.mutedCode .. formatNumSep(s_format("%.0f", change.old)) .. unit)
		DrawString(newX, rowY + 5, "RIGHT_X", 16, "VAR", "^7" .. formatNumSep(s_format("%.0f", change.new)) .. unit)
		DrawString(right, rowY + 5, "RIGHT_X", 16, "VAR", color .. text)
		rowY = rowY + 27
	end
	SetViewport()
end

return ItemCheckClass
