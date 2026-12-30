-- Path of Building
--
-- Module: Notes Tab
-- Notes tab for the current build.
--
local t_insert = table.insert

---@class NotesTab: ControlHost, Control
local NotesTabClass = newClass("NotesTab", "ControlHost", "Control")

function NotesTabClass:NotesTab(build)
	self:ControlHost()
	self:Control()

	self.build = build

	self.lastContent = ""
	self.showColorCodes = false

	-- A row of colors, then the text
	local function buttonWidth()
		return self.width and self.width < 920 and 56 or 64
	end
	self.controls.colorLabel = new("LabelControl"):LabelControl({ "TOPLEFT", self, "TOPLEFT" }, { 16, 14, 0, 14 }, Theme.mutedCode .. "Color")
	local lastControl = self.controls.colorLabel
	for _, color in ipairs({
		{ "default", "Default", "^7" },
		{ "normal", "Normal", colorCodes.NORMAL }, { "magic", "Magic", colorCodes.MAGIC }, { "rare", "Rare", colorCodes.RARE }, { "unique", "Unique", colorCodes.UNIQUE },
		{ "fire", "Fire", colorCodes.FIRE }, { "cold", "Cold", colorCodes.COLD }, { "lightning", "Lightning", colorCodes.LIGHTNING }, { "chaos", "Chaos", colorCodes.CHAOS },
		{ "strength", "Str", colorCodes.STRENGTH }, { "dexterity", "Dex", colorCodes.DEXTERITY }, { "intelligence", "Int", colorCodes.INTELLIGENCE },
	}) do
		local name, label, code = unpack(color)
		local button = new("ButtonControl"):ButtonControl({ "LEFT", lastControl, "RIGHT" }, { lastControl == self.controls.colorLabel and 8 or 2, 0, buttonWidth, 22 }, code .. label, function()
			self:SetColor(code)
			self:SelectControl(self.controls.edit)
		end)
		button.textHeight = 14
		button.tooltipText = "^7Colors the text you've selected, or what you type next.\nFor any other color, type a ^ and its code, such as xFF8800, yourself."
		self.controls[name] = button
		lastControl = button
	end
	self.controls.toggleColorCodes = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -16, 10, 90, 22 }, "Show codes", function()
		self.showColorCodes = not self.showColorCodes
		self:SetShowColorCodes(self.showColorCodes)
	end)
	self.controls.toggleColorCodes.textHeight = 14
	self.controls.toggleColorCodes.tooltipText = "^7Shows the color codes in the text, so you can edit or remove them"

	self.controls.edit = new("EditControl"):EditControl({ "TOPLEFT", self, "TOPLEFT" }, { 16, 42, 0, 0 }, "", nil, "^%C\t\n", nil, nil, 16, true)
	self.controls.edit.disableRightClickPaste = true
	self.controls.edit.width = function()
		return self.width - 32
	end
	self.controls.edit.height = function()
		return self.height - 74
	end
	self.controls.zoomHint = new("LabelControl"):LabelControl({ "TOPLEFT", self.controls.edit, "BOTTOMLEFT" }, { 0, 8, 0, 14 }, Theme.mutedCode .. "Ctrl + scroll makes the text bigger or smaller, and Ctrl + 0 puts it back. Notes are saved with the build.")
	self:SelectControl(self.controls.edit)
	return self
end

function NotesTabClass:SetShowColorCodes(setting)
	self.showColorCodes = setting
	if setting then
		self.controls.toggleColorCodes.label = "Hide codes"
		self.controls.edit.buf = self.controls.edit.buf:gsub("%^x(%x%x%x%x%x%x)","^_x%1"):gsub("%^(%d)","^_%1")
	else
		self.controls.toggleColorCodes.label = "Show codes"
		self.controls.edit.buf = self.controls.edit.buf:gsub("%^_x(%x%x%x%x%x%x)","^x%1"):gsub("%^_(%d)","^%1")
	end
end

function NotesTabClass:SetColor(color)
	local text = color
	if self.showColorCodes then text = color:gsub("%^x(%x%x%x%x%x%x)","^_x%1"):gsub("%^(%d)","^_%1") end
	if self.controls.edit.sel == nil or self.controls.edit.sel == self.controls.edit.caret then
		self.controls.edit:Insert(text)
	else
		local lastColor = self.controls.edit:GetSelText():match(self.showColorCodes and "^.*(%^_x%x%x%x%x%x%x)" or "^.*(%^x%x%x%x%x%x%x)") or "^7"
		self.controls.edit:ReplaceSel(text..self.controls.edit:GetSelText():gsub(self.showColorCodes and "%^_x%x%x%x%x%x%x" or "%^x%x%x%x%x%x%x", "")..lastColor)
	end
end

function NotesTabClass:Load(xml, fileName)
	for _, node in ipairs(xml) do
		if type(node) == "string" then
			self.controls.edit:SetText(node)
		end
	end
	self.lastContent = self.controls.edit.buf
end

function NotesTabClass:Save(xml)
	self:SetShowColorCodes(false)
	t_insert(xml, self.controls.edit.buf)
end

function NotesTabClass:ResetModFlags()
	self.lastContent = self.controls.edit.buf
	self.modFlag = false
end

function NotesTabClass:Draw(viewPort, inputEvents)
	self.x = viewPort.x
	self.y = viewPort.y
	self.width = viewPort.width
	self.height = viewPort.height

	for id, event in ipairs(inputEvents) do
		if event.type == "KeyDown" then
			if event.key == "z" and IsKeyDown("CTRL") then
				self.controls.edit:Undo()
			elseif event.key == "y" and IsKeyDown("CTRL") then
				self.controls.edit:Redo()
			end
		end
	end
	self:ProcessControlsInput(inputEvents, viewPort)

	main:DrawBackground(viewPort)

	self:DrawControls(viewPort)
	if self.controls.edit.buf == "" then
		local x, y = self.controls.edit:GetPos()
		DrawString(x + 10, y + 22, "LEFT", 16, "VAR", Theme.mutedCode .. "Write down anything you want to remember about this build: what to buy next, what to farm, which guide you follow.")
	end

	self.modFlag = (self.lastContent ~= self.controls.edit.buf)
end
