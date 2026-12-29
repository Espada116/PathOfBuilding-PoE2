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
	Theme:Box(x, y, width, height, "panel", "lineSoft")
	SetDrawLayer(nil, 0)
	local label = self:GetProperty("label")
	if not label or label == "" then
		return
	end
	local labelWidth = DrawStringWidth(16, "FONTIN SC", label)
	Theme:Set("panel")
	DrawImage(nil, x + 7, y - 9, labelWidth + 10, 18)
	Theme:Set("gilt")
	DrawString(x + 12, y - 8, "LEFT", 16, "FONTIN SC", label)
end