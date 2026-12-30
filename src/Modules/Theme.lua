-- Path of Building
--
-- Module: Theme
-- Interface colours and the few drawing helpers shared by all controls.
-- Change the look of the program here rather than in the individual controls.
--

local m_floor = math.floor

local function hex(str)
	return {
		tonumber(str:sub(1, 2), 16) / 255,
		tonumber(str:sub(3, 4), 16) / 255,
		tonumber(str:sub(5, 6), 16) / 255,
	}
end

---@class Theme
Theme = {
	-- Height of the bar at the top of the build screen
	headerHeight = 52,
	-- Total width of the side bar, including its border
	sideBarWidth = 312,
	-- The font of headings and large numbers (Barlow Semi Condensed)
	headingFont = "FONTIN SC ITALIC",
	colors = {
		-- Surfaces, from furthest back to closest
		canvas = hex("070B14"),
		field = hex("0A111E"),
		panel = hex("111A2A"),
		bar = hex("0C1422"),
		raised = hex("1E2B42"),
		hover = hex("2B3C59"),
		-- Outlines
		lineSoft = hex("1B2740"),
		line = hex("30415F"),
		lineHover = hex("7F95B3"),
		-- Text and symbols
		text = hex("F1F5FA"),
		muted = hex("A9B7C9"),
		disabled = hex("61718A"),
		-- The accent marks what is selected and the main button, and nothing else
		accent = hex("9FD3DE"),
		accentHover = hex("C3E6ED"),
		accentFill = hex("1D3D4A"),
		onAccent = hex("08222A"),
		-- States
		bad = hex("FF8A6B"),
		badFill = hex("3A1F1E"),
		drop = hex("55B36A"),
		dropFill = hex("1A3322"),
	},
	-- Escape codes for use inside strings
	headingCode = "^xF1F5FA",
	mutedCode = "^xA9B7C9",
	disabledCode = "^x61718A",
	accentCode = "^x9FD3DE",
	badCode = "^xFF8A6B",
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

local corners = { }
local fade

--- Draws a box with rounded corners in the current colour
---@param radius number? @3, 4, 6 or 8. Picked by height when left out
function Theme:Round(x, y, width, height, radius)
	radius = radius or height > 60 and 8 or height > 28 and 6 or height > 16 and 4 or 3
	if width < radius * 2 or height < radius * 2 then
		DrawImage(nil, x, y, width, height)
		return
	end
	local image = corners[radius]
	if not image then
		image = NewImageHandle()
		image:Load("Assets/ui/round" .. radius .. ".png", "CLAMP")
		corners[radius] = image
	end
	local right, bottom = x + width - radius, y + height - radius
	DrawImage(image, x, y, radius, radius, 0, 0, 0.5, 0.5)
	DrawImage(image, right, y, radius, radius, 0.5, 0, 1, 0.5)
	DrawImage(image, x, bottom, radius, radius, 0, 0.5, 0.5, 1)
	DrawImage(image, right, bottom, radius, radius, 0.5, 0.5, 1, 1)
	DrawImage(nil, x + radius, y, width - radius * 2, height)
	DrawImage(nil, x, y + radius, radius, height - radius * 2)
	DrawImage(nil, right, y + radius, radius, height - radius * 2)
end

--- Draws a filled box with rounded corners. Surfaces that stand out by their colour get no outline.
---@param fill string
---@param line string?
function Theme:Box(x, y, width, height, fill, line, radius)
	x, y = m_floor(x), m_floor(y)
	if not radius and (line == "line" or line == "lineSoft") and (fill == "raised" or fill == "hover" or (fill == "panel" or fill == "bar") and height > 40) then
		line = nil
	end
	if line then
		self:Set(line)
		self:Outlined(x, y, width, height, fill, radius)
	else
		self:Set(fill)
		self:Round(x, y, width, height, radius)
	end
end

--- Draws a rounded box with an outline in the current colour
function Theme:Outlined(x, y, width, height, fill, radius)
	radius = radius or height > 60 and 8 or height > 28 and 6 or height > 16 and 4 or 3
	self:Round(x, y, width, height, radius)
	self:Set(fill)
	self:Round(x + 1, y + 1, width - 2, height - 2, radius)
end

--- Fades from the current colour to nothing
---@param side "LEFT"|"RIGHT"|"TOP"|"BOTTOM" @The solid side
function Theme:Fade(x, y, width, height, side)
	if not fade then
		fade = NewImageHandle()
		fade:Load("Assets/ui/fade.png", "CLAMP")
	end
	if side == "LEFT" then
		DrawImage(fade, x, y, width, height, 0, 0, 1, 1)
	elseif side == "RIGHT" then
		DrawImage(fade, x, y, width, height, 1, 0, 0, 1)
	elseif side == "TOP" then
		DrawImageQuad(fade, x, y, x + width, y, x + width, y + height, x, y + height, 0, 0, 0, 1, 1, 1, 1, 0)
	else
		DrawImageQuad(fade, x, y, x + width, y, x + width, y + height, x, y + height, 1, 0, 1, 1, 0, 1, 0, 0)
	end
end

--- Picks the outline colour of an interactive control
function Theme:Outline(enabled, active)
	return not enabled and "lineSoft" or active and "lineHover" or "line"
end
