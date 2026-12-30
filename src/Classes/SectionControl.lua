-- Path of Building
--
-- Class: Section Control
-- Section box with label
--

---@class SectionControl: Control
local SectionClass = newClass("SectionControl", "Control")

function SectionClass:SectionControl(anchor, rect, label)
	self:Control(anchor, rect)
	self.label = label
	return self
end

function SectionClass:Draw()
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	SetDrawLayer(nil, -10)
	Theme:Box(x, y - 12, width, height + 12, "panel")
	SetDrawLayer(nil, 0)
	local label = self:GetProperty("label")
	if not label or label == "" then
		return
	end
	Theme:Set("text")
	DrawString(x + 12, y - 8, "LEFT", 16, Theme.headingFont, label)
end