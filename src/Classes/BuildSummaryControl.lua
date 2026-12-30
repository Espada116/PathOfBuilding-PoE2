-- Path of Building
--
-- Class: Build Summary Control
-- Headline numbers for the current build: damage, survivability, resource pools and resistances.
-- Everything here is read from the calculation output; nothing is calculated.
--
local ipairs = ipairs
local m_floor = math.floor
local m_max = math.max
local m_min = math.min
local s_format = string.format
local t_insert = table.insert

local PlainTerms = LoadModule("Modules/PlainTerms")

---@class BuildSummaryControl: Control
local BuildSummaryClass = newClass("BuildSummaryControl", "Control")

local pools = {
	{ stat = "Life", label = "Life" },
	{ stat = "EnergyShield", label = "Shield", name = "Energy Shield" },
	{ stat = "Mana", label = "Mana" },
	{ stat = "Spirit", label = "Spirit" },
}

local resists = {
	{ stat = "Fire", color = "^xE08A52" },
	{ stat = "Cold", color = "^x6FA8DC" },
	{ stat = "Lightning", color = "^xD9BE55" },
	{ stat = "Chaos", color = "^xD07FBC" },
}

-- Damage outputs in the order they should be preferred as the headline
local damageStats = {
	{ stat = "FullDPS", label = "Full DPS" },
	{ stat = "CombinedDPS", label = "Skill DPS" },
	{ stat = "TotalDPS", label = "Hit DPS" },
	{ stat = "TotalDotDPS", label = "Damage over time DPS" },
	{ stat = "CombinedAvg", label = "Average damage" },
	{ stat = "AverageDamage", label = "Average damage" },
}

function BuildSummaryClass:BuildSummaryControl(anchor, rect, build)
	self:Control(anchor, rect)
	self.build = build
	return self
end

local function shorten(value)
	value = value or 0
	if value >= 1e9 then
		return s_format("%.2fB", value / 1e9)
	elseif value >= 1e7 then
		return s_format("%.1fM", value / 1e6)
	elseif value >= 1e6 then
		return s_format("%.2fM", value / 1e6)
	end
	return formatNumSep(s_format("%d", round(value)))
end

---@return string label
---@return number value
---@return "player"|"minion" actor
---@return string help
function BuildSummaryClass:GetDamage(output)
	-- The full DPS total only means something once skills have been added to it
	for _, entry in ipairs(damageStats) do
		local value = output[entry.stat]
		if type(value) == "number" and value > 0 then
			return entry.label, value, "player", PlainTerms.stats[entry.stat]
		end
	end
	local minion = output.Minion
	if minion then
		for _, entry in ipairs(damageStats) do
			local value = minion[entry.stat]
			if type(value) == "number" and value > 0 then
				return "Minion "..entry.label, value, "minion", "From one minion. "..PlainTerms.stats[entry.stat]
			end
		end
	end
	return "DPS", 0, "player", "Damage per second. Choose a main skill that deals damage to see it."
end

--- Adds the explanation and breakdown shown while pointing at part of the summary
---@param stat string @key in the build's summary lines
---@param help string[] @paragraphs
function BuildSummaryClass:AddCell(x, y, width, height, stat, help)
	local cursorX, cursorY = GetCursorPos()
	if cursorX < x or cursorX >= x + width or cursorY < y or cursorY >= y + height then
		return
	end
	local line = copyTable(self.build.summaryLines[stat] or { actorName = "player" }, true)
	line.help = help
	if line.breakdown then
		t_insert(help, Theme.mutedCode.."Click to keep this open")
	end
	local left = self:GetPos()
	self.hoveredLine = { line = line, x = left, y = y, width = self:GetSize() }
	return true
end

function BuildSummaryClass:IsMouseOver()
	return self:IsShown() and self:IsMouseInBounds()
end

function BuildSummaryClass:OnKeyDown(key)
	if key == "LEFTBUTTON" and self.hoveredLine and self.onClick then
		self.onClick(self.hoveredLine)
	end
end

---@return string[] help
local function getPoolHelp(output, pool)
	local value = output[pool.stat] or 0
	local unreserved = output[pool.stat.."Unreserved"]
	local help = { "^7"..PlainTerms.stats[pool.stat] }
	if unreserved and unreserved < 0 then
		t_insert(help, Theme.badCode..s_format("Your skills set aside %d more %s than you have.", -unreserved, pool.name or pool.label))
	elseif unreserved and unreserved < value then
		t_insert(help, s_format("^7%s of %s is free. Your skills set the rest aside.", formatNumSep(s_format("%d", unreserved)), formatNumSep(s_format("%d", value))))
	end
	return help
end

---@return string[] help
---@return boolean? immune
local function getResistHelp(output, resist)
	local value = output[resist.stat.."Resist"] or 0
	local over = output[resist.stat.."ResistOverCap"] or 0
	local missing = output["Missing"..resist.stat.."Resist"] or 0
	local immune = resist.stat == "Chaos" and output.ChaosInoculation
	local help = { s_format("^7You take %d%% less %s damage from hits.", value, resist.stat) }
	if value < 0 then
		help[1] = s_format("^7You take %d%% more %s damage from hits.", -value, resist.stat)
	end
	if immune then
		help[1] = "^7You are immune to Chaos damage."
	elseif missing > 0 then
		t_insert(help, Theme.accentCode..s_format("%d%% more would bring it to its maximum of %d%%.", missing, value + missing))
	else
		t_insert(help, s_format("^7This is the maximum.%s", over > 0 and s_format(" You have %d%% to spare, which helps against enemies that lower it.", over) or ""))
	end
	return help, immune
end

--- The same numbers in one row across the home page
function BuildSummaryClass:DrawStrip(output)
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local gap = width < 1200 and 24 or 36
	local cellX = x + (width < 1200 and 20 or 26)
	local middle = y + m_floor(height / 2)
	local function drawNumber(size, number, color, caption, stat, help)
		local top = middle - m_floor((size + 20) / 2)
		local cellWidth = m_max(DrawStringWidth(size, Theme.headingFont, number), DrawStringWidth(14, "VAR", caption))
		local hovered = self:AddCell(cellX, top, cellWidth, size + 20, stat, help)
		DrawString(cellX, top, "LEFT", 14, "VAR", (hovered and "^7" or Theme.mutedCode)..caption)
		DrawString(cellX, top + 20, "LEFT", size, Theme.headingFont, color..number)
		return cellWidth, DrawStringWidth(14, "VAR", caption)
	end
	local damageLabel, damage, actor, damageHelp = self:GetDamage(output)
	-- Names the skill where that's known and short
	local mainSkill = self.build.calcsTab.mainEnv and self.build.calcsTab.mainEnv.player.mainSkill
	local skillName = mainSkill and mainSkill.activeEffect and mainSkill.activeEffect.grantedEffect.name
	if damageLabel == "Skill DPS" and actor == "player" and skillName and #skillName <= 18 then
		damageLabel = skillName.." DPS"
	end
	local cellWidth, captionWidth = drawNumber(40, shorten(damage), Theme.headingCode, damageLabel, "damage", { "^7"..damageHelp })
	-- The button that explains the damage goes after its name
	self.detailsX = cellX - x + captionWidth + 6
	cellX = cellX + m_max(cellWidth, captionWidth + 24) + gap
	cellX = cellX + drawNumber(40, shorten(output.TotalEHP or 0), Theme.headingCode, "Effective hit pool", "TotalEHP", { "^7"..PlainTerms.stats.TotalEHP }) + gap + (width < 1200 and 0 or 12)
	for _, pool in ipairs(pools) do
		local value, unreserved = output[pool.stat] or 0, output[pool.stat.."Unreserved"]
		cellX = cellX + drawNumber(22, shorten(value), unreserved and unreserved < 0 and Theme.badCode or value > 0 and Theme.headingCode or Theme.disabledCode, pool.label, pool.stat, getPoolHelp(output, pool)) + gap
	end

	-- Resistances at the other end, with a bar showing how close each one is to its maximum
	local resistGap = width < 1200 and 14 or 22
	local resistWidth = m_max(70, m_min(112, m_floor((x + width - 26 - cellX + resistGap) / 4) - resistGap))
	cellX = x + width - 26 - resistWidth * 4 - resistGap * 3
	for _, resist in ipairs(resists) do
		local value = output[resist.stat.."Resist"] or 0
		local missing = output["Missing"..resist.stat.."Resist"] or 0
		local help, immune = getResistHelp(output, resist)
		local hovered = self:AddCell(cellX, middle - 20, resistWidth, 40, resist.stat.."Resist", help)
		local text = immune and "Immune" or s_format("%d%%", value)
		local label = resist.stat
		if DrawStringWidth(14, "VAR", label) + DrawStringWidth(18, "VAR BOLD", text) + 6 > resistWidth then
			label = label:sub(1, 5)
		end
		DrawString(cellX, middle - 14, "LEFT", 14, "VAR", (hovered and "^7" or Theme.mutedCode)..label)
		DrawString(cellX + resistWidth, middle - 17, "RIGHT_X", 18, "VAR BOLD", (value < 0 and not immune and Theme.badCode or "^7")..text)
		Theme:Set("hover")
		Theme:Round(cellX, middle + 9, resistWidth, 6, 3)
		local barWidth = m_floor(resistWidth * (immune and 1 or m_max(0, m_min(1, value / m_max(value + missing, 1)))))
		if barWidth >= 6 then
			SetDrawColor(resist.color)
			Theme:Round(cellX, middle + 9, barWidth, 6, 3)
		end
		cellX = cellX + resistWidth + resistGap
	end
	SetDrawColor(1, 1, 1)
end

function BuildSummaryClass:Draw(viewPort)
	self.hoveredLine = nil
	local output = self.build.calcsTab and self.build.calcsTab.mainOutput
	if not output then
		return
	end
	if self.build.viewMode == "HOME" then
		return self:DrawStrip(output)
	end
	local x, y = self:GetPos()
	local width = self:GetSize()

	-- Damage and survivability
	local half = m_floor((width - 6) / 2)
	local damageLabel, damage, _, damageHelp = self:GetDamage(output)
	for i, cell in ipairs({
		{ label = damageLabel, value = damage, stat = "damage", help = damageHelp },
		{ label = "Effective hit pool", value = output.TotalEHP or 0, stat = "TotalEHP", help = PlainTerms.stats.TotalEHP },
	}) do
		local cellX = x + (i - 1) * (half + 6)
		local hovered = self:AddCell(cellX, y, half, 54, cell.stat, { "^7"..cell.help })
		if hovered then
			Theme:Set("hover")
			Theme:Round(cellX - 4, y, half, 54, 6)
		end
		Theme:Set("muted")
		DrawString(cellX + 2, y + 4, "LEFT", 14, "VAR", cell.label)
		Theme:Set("text")
		DrawString(cellX + 2, y + 19, "LEFT", 32, Theme.headingFont, shorten(cell.value))
	end

	-- Resource pools
	local cellWidth = m_floor(width / 4)
	for i, pool in ipairs(pools) do
		local cellX, cellY = x + (i - 1) * cellWidth, y + 88
		local value = output[pool.stat] or 0
		local unreserved = output[pool.stat.."Unreserved"]
		local over = unreserved and unreserved < 0
		local help = getPoolHelp(output, pool)
		if self:AddCell(cellX, cellY - 2, cellWidth, 36, pool.stat, help) then
			Theme:Set("hover")
			DrawImage(nil, cellX, cellY - 2, cellWidth - 4, 36)
		end
		DrawString(cellX + 2, cellY, "LEFT", 14, "VAR", Theme.mutedCode..pool.label)
		Theme:Set(over and "bad" or value > 0 and "text" or "disabled")
		DrawString(cellX + 2, cellY + 14, "LEFT", 20, Theme.headingFont, shorten(value))
	end

	-- Resistances, with a bar showing how close each one is to its maximum
	for i, resist in ipairs(resists) do
		local cellX, cellY = x + (i - 1) * cellWidth, y + 130
		local value = output[resist.stat.."Resist"] or 0
		local missing = output["Missing"..resist.stat.."Resist"] or 0
		local max = value + missing
		local help, immune = getResistHelp(output, resist)
		if self:AddCell(cellX, cellY - 2, cellWidth, 42, resist.stat.."Resist", help) then
			Theme:Set("hover")
			DrawImage(nil, cellX, cellY - 2, cellWidth - 4, 42)
		end
		DrawString(cellX + 2, cellY, "LEFT", 14, "VAR", resist.color..resist.stat)
		-- An elemental resistance below its maximum stands out
		Theme:Set(immune and "text" or value < 0 and "bad" or missing > 0 and resist.stat ~= "Chaos" and "accent" or "text")
		DrawString(cellX + 2, cellY + 14, "LEFT", 20, Theme.headingFont, immune and "Immune" or s_format("%d%%", value))
		local barWidth = cellWidth - 8
		Theme:Set("raised")
		DrawImage(nil, cellX + 2, cellY + 35, barWidth, 3)
		SetDrawColor(resist.color)
		DrawImage(nil, cellX + 2, cellY + 35, barWidth * m_max(0, m_min(1, value / m_max(max, 1))), 3)
	end
	SetDrawColor(1, 1, 1)
end
