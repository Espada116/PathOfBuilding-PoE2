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

---@class BuildSummaryControl: Control
local BuildSummaryClass = newClass("BuildSummaryControl", "Control")

local pools = {
	{ stat = "Life", label = "Life", color = colorCodes.LIFE },
	{ stat = "EnergyShield", label = "Shield", name = "Energy Shield", color = colorCodes.ES },
	{ stat = "Mana", label = "Mana", color = colorCodes.MANA },
	{ stat = "Spirit", label = "Spirit", color = colorCodes.SPIRIT, unreserved = "SpiritUnreserved" },
}

local resists = {
	{ stat = "Fire", color = colorCodes.FIRE },
	{ stat = "Cold", color = colorCodes.COLD },
	{ stat = "Lightning", color = colorCodes.LIGHTNING },
	{ stat = "Chaos", color = colorCodes.CHAOS },
}

-- Damage outputs in the order they should be preferred as the headline
local damageStats = {
	{ stat = "FullDPS", label = "Full DPS" },
	{ stat = "CombinedDPS", label = "Skill DPS" },
	{ stat = "TotalDPS", label = "Hit DPS" },
	{ stat = "TotalDotDPS", label = "DoT DPS" },
	{ stat = "CombinedAvg", label = "Average damage" },
	{ stat = "AverageDamage", label = "Average damage" },
}

function BuildSummaryClass:BuildSummaryControl(anchor, rect, build)
	self:Control(anchor, rect)
	self.build = build
	self.tooltip = new("Tooltip"):Tooltip()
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
function BuildSummaryClass:GetDamage(output)
	-- The full DPS total only means something once skills have been added to it
	for _, entry in ipairs(damageStats) do
		local value = output[entry.stat]
		if type(value) == "number" and value > 0 then
			return entry.label, value
		end
	end
	local minion = output.Minion
	if minion then
		for _, entry in ipairs(damageStats) do
			local value = minion[entry.stat]
			if type(value) == "number" and value > 0 then
				return "Minion "..entry.label, value
			end
		end
	end
	return "DPS", 0
end

function BuildSummaryClass:DrawCellTooltip(x, y, width, height, viewPort, ...)
	local cursorX, cursorY = GetCursorPos()
	if cursorX < x or cursorX >= x + width or cursorY < y or cursorY >= y + height then
		return
	end
	self.tooltip:Clear()
	for _, line in ipairs({ ... }) do
		self.tooltip:AddLine(16, line)
	end
	SetDrawLayer(nil, 100)
	self.tooltip:Draw(x, y, width, height, viewPort)
	SetDrawLayer(nil, 0)
end

function BuildSummaryClass:Draw(viewPort)
	local output = self.build.calcsTab and self.build.calcsTab.mainOutput
	if not output then
		return
	end
	local x, y = self:GetPos()
	local width = self:GetSize()

	-- Damage and survivability
	local half = m_floor((width - 6) / 2)
	local damageLabel, damage = self:GetDamage(output)
	for i, cell in ipairs({ { damageLabel, damage }, { "Effective hit pool", output.TotalEHP or 0 } }) do
		local cellX = x + (i - 1) * (half + 6)
		Theme:Box(cellX, y, half, 54, "bar", "lineSoft")
		Theme:Set("muted")
		DrawString(cellX + 9, y + 6, "LEFT", 14, "VAR", cell[1])
		Theme:Set("text")
		DrawString(cellX + 9, y + 22, "LEFT", 26, "VAR BOLD", shorten(cell[2]))
	end

	-- Resource pools
	local cellWidth = m_floor(width / 4)
	for i, pool in ipairs(pools) do
		local cellX, cellY = x + (i - 1) * cellWidth, y + 62
		local value = output[pool.stat] or 0
		DrawString(cellX + 2, cellY, "LEFT", 14, "VAR", pool.color..pool.label)
		local unreserved = pool.unreserved and output[pool.unreserved]
		local over = unreserved and unreserved < 0
		Theme:Set(over and "bad" or value > 0 and "text" or "disabled")
		DrawString(cellX + 2, cellY + 14, "LEFT", 18, "VAR BOLD", shorten(value))
		if over then
			self:DrawCellTooltip(cellX, cellY, cellWidth, 34, viewPort, s_format("^7Your skills reserve %d more %s than you have", -unreserved, pool.label))
		elseif pool.unreserved and value > 0 then
			self:DrawCellTooltip(cellX, cellY, cellWidth, 34, viewPort, s_format("^7%d %s left to spend", unreserved or value, pool.label))
		end
	end

	-- Resistances, with a bar showing how close each one is to its maximum
	for i, resist in ipairs(resists) do
		local cellX, cellY = x + (i - 1) * cellWidth, y + 104
		local value = output[resist.stat.."Resist"] or 0
		local max = output[resist.stat.."ResistMax"] or 75
		local over = output[resist.stat.."ResistOverCap"] or 0
		local missing = max - value
		DrawString(cellX + 2, cellY, "LEFT", 14, "VAR", resist.color..resist.stat)
		Theme:Set(value < 0 and "bad" or "text")
		DrawString(cellX + 2, cellY + 14, "LEFT", 18, "VAR BOLD", s_format("%d%%", value))
		local barWidth = cellWidth - 8
		Theme:Set("raised")
		DrawImage(nil, cellX + 2, cellY + 35, barWidth, 3)
		SetDrawColor(resist.color)
		DrawImage(nil, cellX + 2, cellY + 35, barWidth * m_max(0, m_min(1, value / m_max(max, 1))), 3)
		self:DrawCellTooltip(cellX, cellY, cellWidth, 40, viewPort,
			s_format("%s%s resistance: ^7%d%% of %d%% maximum", resist.color, resist.stat, value, max),
			missing > 0 and s_format("^7%d%% below maximum", missing) or s_format("^7%d%% spare above maximum", over))
	end
	SetDrawColor(1, 1, 1)
end
