-- Path of Building
--
-- Module: Theme
-- Interface colours and the few drawing helpers shared by all controls.
-- Change the look of the program here rather than in the individual controls.
--

local function hex(str)
	return {
		tonumber(str:sub(1, 2), 16) / 255,
		tonumber(str:sub(3, 4), 16) / 255,
		tonumber(str:sub(5, 6), 16) / 255,
	}
end

---@class Theme
Theme = {
	-- Heights of the bars at the top of the build screen
	headerHeight = 40,
	tabBarHeight = 34,
	-- Total width of the side bar, including its border
	sideBarWidth = 312,
	colors = {
		-- Surfaces, from furthest back to closest
		canvas = hex("0E1319"),
		field = hex("0B0F14"),
		panel = hex("171E27"),
		bar = hex("1B232D"),
		raised = hex("27313D"),
		hover = hex("344150"),
		-- Outlines
		lineSoft = hex("28323D"),
		line = hex("3C4957"),
		lineHover = hex("8494A5"),
		-- Text and symbols
		text = hex("FFFFFF"),
		muted = hex("9AA7B4"),
		disabled = hex("5C6875"),
		-- Gilt marks headings and what is selected, and nothing else
		gilt = hex("DDB56B"),
		giltFill = hex("453A24"),
		-- States
		bad = hex("E8604C"),
		badFill = hex("3A1F1E"),
		drop = hex("55B36A"),
		dropFill = hex("1A3322"),
	},
	-- Escape codes for use inside strings
	mutedCode = "^x9AA7B4",
	giltCode = "^xDDB56B",
	badCode = "^xE8604C",
}

--- Sets the draw colour to one of the theme colours
---@param name string
---@param alpha number?
function Theme:Set(name, alpha)
	local c = self.colors[name]
	SetDrawColor(c[1], c[2], c[3], alpha or 1)
end

--- Sets the draw colour to an escape code if there is one, or to a theme colour
---@param escapeCode string?
---@param name string
function Theme:SetOr(escapeCode, name)
	if escapeCode and escapeCode ~= "^0" then
		SetDrawColor(escapeCode)
	else
		self:Set(name)
	end
end

--- Draws a filled, outlined box with softened corners
---@param fill string
---@param line string?
function Theme:Box(x, y, width, height, fill, line)
	self:Set(line or fill)
	DrawImage(nil, x + 1, y, width - 2, height)
	DrawImage(nil, x, y + 1, width, height - 2)
	if line then
		self:Set(fill)
		DrawImage(nil, x + 1, y + 1, width - 2, height - 2)
	end
end

--- Picks the outline colour of an interactive control
function Theme:Outline(enabled, active)
	return not enabled and "lineSoft" or active and "lineHover" or "line"
end
