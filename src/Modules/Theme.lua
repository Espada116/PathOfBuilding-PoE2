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
	-- Total width of the side bar with the numbers, including its border
	sideBarWidth = 280,
	-- The font of headings and large numbers (Figtree)
	headingFont = "FONTIN SC ITALIC",
	colors = {
		-- Surfaces, from furthest back to closest
		rail = hex("141517"),
		canvas = hex("1C1D20"),
		field = hex("17181B"),
		panel = hex("25272B"),
		bar = hex("1F2124"),
		raised = hex("32353A"),
		hover = hex("3E4248"),
		-- Outlines
		lineSoft = hex("2C2F33"),
		line = hex("43474E"),
		lineHover = hex("7D838C"),
		-- Text and symbols
		text = hex("EEEFF1"),
		muted = hex("A4A8AF"),
		disabled = hex("6B7078"),
		-- The accent marks what is selected and the main button, and nothing else
		accent = hex("A5CBE8"),
		accentHover = hex("C4DEF2"),
		accentFill = hex("2C3F4E"),
		onAccent = hex("10202C"),
		-- States
		bad = hex("F28B6E"),
		badFill = hex("402621"),
		drop = hex("55B36A"),
		dropFill = hex("1A3322"),
	},
	-- Escape codes for use inside strings
	headingCode = "^xEEEFF1",
	mutedCode = "^xA4A8AF",
	disabledCode = "^x6B7078",
	accentCode = "^xA5CBE8",
	badCode = "^xF28B6E",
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
---@param radius number? @3, 4, 6, 8, 10, 12 or 16. Picked by height when left out
function Theme:Round(x, y, width, height, radius)
	radius = radius or height > 60 and 12 or height > 32 and 10 or height > 24 and 8 or height > 16 and 6 or 4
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
	radius = radius or height > 60 and 12 or height > 32 and 10 or height > 24 and 8 or height > 16 and 6 or 4
	self:Round(x, y, width, height, radius)
	self:Set(fill)
	self:Round(x + 1, y + 1, width - 2, height - 2, radius)
end

local cutCorners
--- Rounds the corners of something already drawn, by covering them with a theme colour
---@param radius number? @12 when left out
function Theme:CutCorners(x, y, width, height, name, radius)
	radius = radius or 12
	if not cutCorners then
		cutCorners = NewImageHandle()
		cutCorners:Load("Assets/ui/corners.png", "CLAMP")
	end
	self:Set(name)
	local right, bottom = x + width - radius, y + height - radius
	DrawImage(cutCorners, x, y, radius, radius, 0, 0, 0.5, 0.5)
	DrawImage(cutCorners, right, y, radius, radius, 0.5, 0, 1, 0.5)
	DrawImage(cutCorners, x, bottom, radius, radius, 0, 0.5, 0.5, 1)
	DrawImage(cutCorners, right, bottom, radius, radius, 0.5, 0.5, 1, 1)
end

local navIcons
--- Draws a picture of the menu in the current colour
---@param index number @From 0: the pages in the order of the menu, then the arrow back
function Theme:NavIcon(index, x, y, size)
	if not navIcons then
		navIcons = NewImageHandle()
		navIcons:Load("Assets/ui/nav.png", "CLAMP")
	end
	DrawImage(navIcons, x, y, size, size, index / 16, 0, (index + 1) / 16, 1)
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
