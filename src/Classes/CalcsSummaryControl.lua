-- Path of Building
--
-- Class: Calcs Summary Control
-- The strip at the top of the Calcs tab: which skill is shown, and how its damage comes about.
-- Everything here is read from the calculation output; nothing is calculated.
--
local ipairs = ipairs
local m_abs = math.abs
local m_max = math.max
local s_format = string.format
local t_insert = table.insert

local PlainTerms = LoadModule("Modules/PlainTerms")

---@class CalcsSummaryControl: Control, ControlHost
local CalcsSummaryClass = newClass("CalcsSummaryControl", "Control", "ControlHost")

function CalcsSummaryClass:CalcsSummaryControl(calcsTab)
	self:Control(nil, { 0, 0, 0, 104 })
	self:ControlHost()
	self.calcsTab = calcsTab
	self.tooltip = new("Tooltip"):Tooltip()
	self.tooltip.maxWidth = 420
	self.controls.showMain = new("ButtonControl"):ButtonControl({ "TOPRIGHT", self, "TOPRIGHT" }, { -12, 10, 170, 24 }, "Show my main skill", function()
		calcsTab.pickedSkill = false
		calcsTab.followedRevision = nil
	end)
	self.controls.showMain.textHeight = 16
	self.controls.showMain.shown = function()
		return not calcsTab:IsShowingMainSkill()
	end
	return self
end

local function number(value, decimals)
	return formatNumSep(s_format("%."..(decimals or 0).."f", value))
end

--- The numbers to show, and the sign between each one and the next
---@return {label: string, value: string, help: string, sign: string?}[]
function CalcsSummaryClass:GetTiles(actor)
	local output, tiles = actor.output, { }
	local activeEffect = actor.mainSkill.activeEffect
	local skillFlags = (activeEffect.statSetCalcs or activeEffect.statSet).skillFlags or { }
	local stats = PlainTerms.stats
	local function add(label, value, help)
		local tile = { label = label, value = value, help = help }
		t_insert(tiles, tile)
		return tile
	end
	if skillFlags.disable then
		return tiles
	end
	local averageHit, averageDamage = output.AverageHit or 0, output.AverageDamage or 0
	local rate = output.HitSpeed or output.Speed or 0
	local dps = output.TotalDPS or 0
	if averageDamage > 0 then
		local hitTile
		-- Two weapons have their own average hit, so only the total of both is shown
		if averageHit > 0 then
			hitTile = add("Average hit", number(averageHit), stats.AverageHit)
			local chance = output.HitChance or 100
			hitTile.sign = m_abs(averageHit * chance / 100 - averageDamage) <= averageDamage * 0.005 and "x" or nil
			add("Chance to hit", number(chance).."%", stats.HitChance)
		else
			hitTile = add("Average damage", number(averageDamage), stats.AverageDamage)
		end
		if rate > 0 and dps > 0 then
			-- Only written as a sum when it adds up to the number at the end
			local extra = dps / (averageDamage * rate)
			local lastTile = tiles[#tiles]
			local adds = #tiles == 1 or hitTile.sign
			if m_abs(extra - 1) > 0.005 then
				lastTile.sign = adds and "x" or nil
				add(output.HitSpeed and "Hits per second" or skillFlags.attack and "Attacks per second" or "Uses per second", number(rate, 2), output.HitSpeed and stats.HitSpeed or stats.Speed).sign = adds and "x" or nil
				add("Other multipliers", number(extra, 2), "Effects that make the skill deal its damage more or less often, such as repeats or several copies of it.").sign = adds and "=" or nil
			else
				lastTile.sign = adds and "x" or nil
				add(output.HitSpeed and "Hits per second" or skillFlags.attack and "Attacks per second" or "Uses per second", number(rate, 2), output.HitSpeed and stats.HitSpeed or stats.Speed).sign = adds and "=" or nil
			end
			add("Hit DPS", number(dps), stats.TotalDPS).strong = true
		end
	end
	local combined = output.CombinedDPS or 0
	if combined > 0 and m_abs(combined - dps) > m_max(combined, dps) * 0.005 then
		add("With ailments and other effects", number(combined), stats.CombinedDPS).strong = true
	end
	if averageDamage > 0 and (output.CritChance or 0) > 0 then
		add("Critical hits", s_format("%s%% chance, %d%% damage", number(output.CritChance, 1), (output.CritMultiplier or 1) * 100), "How often you land a critical hit, and how much damage it deals compared to a normal hit. The average hit already counts this.").apart = true
	end
	return tiles
end

function CalcsSummaryClass:IsMouseOver()
	return self:IsShown() and (self:IsMouseInBounds() or self:GetMouseOverControl())
end

function CalcsSummaryClass:OnKeyDown(key, doubleClick)
	local control = self:GetMouseOverControl()
	if control and control.OnKeyDown then
		return control:OnKeyDown(key, doubleClick)
	end
end

function CalcsSummaryClass:Draw(viewPort)
	local calcsTab = self.calcsTab
	local build = calcsTab.build
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	local cursorX, cursorY = GetCursorPos()
	local actor = calcsTab.input.showMinion and calcsTab.calcsEnv.minion or calcsTab.calcsEnv.player
	Theme:Box(x, y, width, height, "panel", "line")

	-- Which skill this is
	local name = actor.mainSkill.activeEffect.grantedEffect.name
	DrawString(x + 14, y + 10, "LEFT", 22, Theme.headingFont, Theme.headingCode..name)
	local note
	if not calcsTab:IsShowingMainSkill() then
		note = "Not your main skill, so these numbers differ from the ones on the left."
	elseif calcsTab.input.misc_buffMode ~= "EFFECTIVE" then
		note = "Your main skill, without everything the numbers on the left count. Set Calculation Mode to Effective DPS to match them."
	elseif calcsTab.input.showMinion and calcsTab.calcsEnv.minion then
		note = "One minion of your main skill."
	else
		note = "Your main skill, the same as on the left."
	end
	DrawString(x + 24 + DrawStringWidth(22, Theme.headingFont, name), y + 15, "LEFT", 16, "VAR", Theme.mutedCode..note)

	-- How its damage comes about
	local tileX = x + 14
	local tiles = self:GetTiles(actor)
	if not tiles[1] then
		DrawString(tileX, y + 58, "LEFT", 16, "VAR", "^7"..(actor.mainSkill.disableReason and "This skill can't be used: "..actor.mainSkill.disableReason.."." or "This skill deals no damage itself. The sections below show what it does."))
	end
	local hoveredTile
	for _, tile in ipairs(tiles) do
		if tile.apart then
			Theme:Set("line")
			DrawImage(nil, tileX, y + 52, 1, 38)
			tileX = tileX + 18
		end
		local tileWidth = m_max(DrawStringWidth(14, "VAR", tile.label), DrawStringWidth(22, "VAR BOLD", tile.value))
		if tileX + tileWidth > x + width - 8 then
			break
		end
		if cursorX >= tileX - 6 and cursorX < tileX + tileWidth + 6 and cursorY >= y + 46 and cursorY < y + height - 6 then
			hoveredTile = { tile = tile, x = tileX, width = tileWidth }
		end
		DrawString(tileX, y + 48, "LEFT", 14, "VAR", Theme.mutedCode..tile.label)
		DrawString(tileX, y + 66, "LEFT", 22, "VAR BOLD", (tile.strong and Theme.accentCode or "^7")..tile.value)
		tileX = tileX + tileWidth + 18
		if tile.sign then
			DrawString(tileX, y + 66, "LEFT", 22, "VAR", Theme.mutedCode..tile.sign)
			tileX = tileX + DrawStringWidth(22, "VAR", tile.sign) + 18
		end
	end
	self:DrawControls(viewPort)
	if hoveredTile then
		SetDrawLayer(nil, 10)
		self.tooltip:Clear()
		self.tooltip:AddLine(16, "^7"..hoveredTile.tile.help)
		self.tooltip:Draw(hoveredTile.x, y + 46, hoveredTile.width, height - 52, viewPort)
		SetDrawLayer(nil, 0)
	end
end
