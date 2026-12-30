-- Path of Building
--
-- Class: Button Control
-- Basic button control.
--
local m_floor = math.floor

---@class ButtonControl: Control, TooltipHost
local ButtonClass = newClass("ButtonControl", "Control", "TooltipHost")

function ButtonClass:ButtonControl(anchor, rect, label, onClick, onHover, forceTooltip)
	self:Control(anchor, rect)
	self:TooltipHost()
	self.label = label
	self.onClick = onClick
	self.onHover = onHover
	self.forceTooltip = forceTooltip
	return self
end

function ButtonClass:Click()
	if self:IsShown() and self:IsEnabled() then
		self.onClick()
	end
end

function ButtonClass:SetImage(path)
	if path then
		self.image = NewImageHandle()
		self.image:Load(path)
	else
		self.image = nil
	end
end

function ButtonClass:IsMouseOver()
	if not self:IsShown() then
		return false
	end
	return self:IsMouseInBounds()
end

--- An entry of the menu on the left: a picture with its name beside it, or below it when the menu is narrow
function ButtonClass:DrawNav(x, y, width, height, locked, hovered)
	if locked or hovered then
		Theme:Set(locked and "raised" or "panel")
		Theme:Round(x, y, width, height, 10)
	end
	local label = self:GetProperty("label")
	Theme:Set(locked and "accent" or hovered and "text" or "muted")
	if width > 120 then
		Theme:NavIcon(self.navIcon, x + 12, y + m_floor((height - 20) / 2), 20)
		DrawString(x + 42, y + m_floor((height - 16) / 2), "LEFT", 16, locked and "VAR BOLD" or "VAR", (locked or hovered) and "^7" .. label or Theme.mutedCode .. label)
	else
		local top = y + m_floor((height - 34) / 2)
		Theme:NavIcon(self.navIcon, x + m_floor(width / 2) - 10, top, 20)
		DrawString(x + m_floor(width / 2), top + 22, "CENTER_X", 12, locked and "VAR BOLD" or "VAR", (locked or hovered) and "^7" .. label or Theme.mutedCode .. label)
	end
end

function ButtonClass:Draw(viewPort, noTooltip)
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local enabled = self:IsEnabled()
	local mOver = self:IsMouseOver()
	local locked = self:GetProperty("locked")
	local pressed = self.clicked and mOver
	local style = self:GetProperty("style")
	local primary = style == "PRIMARY" and enabled and not locked
	if style == "TAB" then
		-- Tabs are plain text; the selected one is underlined
		if locked then
			local textWidth = DrawStringWidth(self:GetProperty("textHeight") or 16, "VAR", self:GetProperty("label"))
			Theme:Set("accent")
			DrawImage(nil, m_floor(x + (width - textWidth) / 2), y + m_floor(height / 2) + 15, textWidth, 3)
		end
	elseif style == "NAV" then
		self:DrawNav(x, y, width, height, locked, mOver)
	elseif style == "LINK" or style == "QUIET" then
		-- Only text
	elseif primary then
		Theme:Box(x, y, width, height, mOver and "accentHover" or "accent")
	elseif locked then
		Theme:Box(x, y, width, height, "accentFill", "accent")
	else
		Theme:Box(x, y, width, height, not enabled and "panel" or pressed and "line" or mOver and "hover" or "raised", Theme:Outline(enabled, mOver))
	end
	if self.image then
		if enabled then
			SetDrawColor(1, 1, 1)
		else
			SetDrawColor(0.33, 0.33, 0.33)
		end
		DrawImage(self.image, x + 2, y + 2, width - 4, height - 4)
		if pressed then
			SetDrawColor(1, 1, 1, 0.5)
			DrawImage(nil, x + 1, y + 1, width - 2, height - 2)
		end
	end
	if not enabled then
		Theme:Set("disabled")
	elseif style == "LINK" then
		Theme:Set(mOver and "accentHover" or "accent")
	elseif (style == "TAB" or style == "QUIET") and not locked and not mOver then
		Theme:Set("muted")
	else
		Theme:Set(primary and "onAccent" or "text")
	end
	local label = self:GetProperty("label")
	if primary then
		label = StripEscapes(label)
	end
	if style == "NAV" then
		-- Drawn already
	elseif label == "+" then
		DrawImage(nil, x + width * 0.2, y + height * 0.45, width * 0.6, height * 0.1)
		DrawImage(nil, x + width * 0.45, y + height * 0.2, width * 0.1, height * 0.6)
	elseif label == "-" then
		DrawImage(nil, x + width * 0.2, y + height * 0.45, width * 0.6, height * 0.1)
	elseif label == "x" then
		DrawImageQuad(nil, x + width * 0.2, y + height * 0.3, x + width * 0.3, y + height * 0.2, x + width * 0.8, y + height * 0.7, x + width * 0.7, y + height * 0.8)
		DrawImageQuad(nil, x + width * 0.7, y + height * 0.2, x + width * 0.8, y + height * 0.3, x + width * 0.3, y + height * 0.8, x + width * 0.2, y + height * 0.7)
	else
		local overSize = self.overSizeText or 0
		-- Text height can be fixed so that taller buttons get padding rather than larger text
		local textHeight = self:GetProperty("textHeight") or height - 4 + overSize * 2
		DrawString(x + width / 2, y + m_floor((height - textHeight) / 2), "CENTER_X", textHeight, primary and "VAR BOLD" or "VAR", label)
	end
	if mOver then
		if not noTooltip or self.forceTooltip then
			SetDrawLayer(nil, 100)
			if self:GetProperty("style") == "TAB" then
				-- Below the tab, so that it doesn't cover the other tabs
				self:DrawTooltip(x - 5, y + height + 4, 0, height, viewPort)
			else
				self:DrawTooltip(x, y, width, height, viewPort)
			end
			SetDrawLayer(nil, 0)
		end
		if self.onHover ~= nil then
			return self.onHover()
		end
	end
end

function ButtonClass:OnKeyDown(key)
	if not self:IsShown() or not self:IsEnabled() then
		return
	end
	if key == "LEFTBUTTON" then
		self.clicked = true
	elseif self.enterFunc then
		self.enterFunc()
	end
	return self
end

function ButtonClass:OnKeyUp(key)
	if not self:IsShown() or not self:IsEnabled() then
		return
	end
	if key == "LEFTBUTTON" and self.clicked then
		self.clicked = false
		if self:IsMouseOver() then
			return self.onClick()
		end
	end
	self.clicked = false
end
