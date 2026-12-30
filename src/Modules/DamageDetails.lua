-- Path of Building
--
-- Module: Damage Details
-- Shows what the headline DPS takes for granted, such as charges that are ticked in Config, and what
-- is left of it without each one.
--
local ipairs = ipairs
local s_format = string.format
local t_insert = table.insert
local t_sort = table.sort

local varList = LoadModule("Modules/ConfigOptions")

local DamageDetails = { }

local width, rowHeight, rowTop, maxRows = 560, 26, 84, 14
-- How long to spend on trying things out each frame, in milliseconds
local tryTime = 25

-- Config asks questions. Here they're facts.
local statements = {
	{ "^Do you use (.+)$", "%1" },
	{ "^Do you have (.+)$", "%1" },
	{ "^Have you (.+)$", "You have %1" },
	{ "^Are you (.+)$", "You are %1" },
	{ "^Is the enemy (.+)$", "The enemy is %1" },
}
local function getStatement(label)
	label = StripEscapes(label):gsub("[:?]+$", "")
	for _, statement in ipairs(statements) do
		if label:match(statement[1]) then
			label = label:gsub(statement[1], statement[2])
			break
		end
	end
	return label
end

--- Things that the DPS counts and that can be left out
---@return table[] parts label, var, and the values of that option with and without it
function DamageDetails.GetParts(build)
	local configTab = build.configTab
	local input = configTab.configSets[configTab.activeConfigSetId].input
	local parts = { }
	for _, varData in ipairs(varList) do
		if varData.var == "leaveOutBarrage" then
			if configTab.isEligible[varData.var]() then
				t_insert(parts, { label = "Barrage on every attack", var = varData.var, without = true, with = false,
					note = "In the game, Barrage only boosts your next attack and then has a cooldown." })
			end
		elseif varData.type == "check" and input[varData.var] and configTab.isEligible[varData.var]() then
			t_insert(parts, { label = getStatement(varData.label), var = varData.var, with = true, without = false })
		end
	end
	return parts
end

--- Whether a part counts right now
function DamageDetails.IsCounted(build, part)
	local configTab = build.configTab
	return (configTab.configSets[configTab.activeConfigSetId].input[part.var] or false) == part.with
end

function DamageDetails.SetCounted(build, part, isCounted)
	local control = build.configTab.varControls[part.var]
	control.state = isCounted and part.with or not isCounted and part.without
	control.changeFunc(control.state)
end

--- The DPS if a part changed between counted and not counted
function DamageDetails.GetOther(build, part, calcFunc)
	local value = part.with
	if DamageDetails.IsCounted(build, part) then
		value = part.without
	end
	local _, dps = build.controls.summary:GetDamage(build.configTab:TryOption(part.var, value, calcFunc))
	return dps
end

local function formatDPS(value)
	return (formatNumSep(s_format("%.0f", value)))
end

function DamageDetails.Open(build)
	local state = { }
	local controls = { }

	-- Works out the numbers bit by bit, again after every change
	local function update()
		if build.buildFlag or not build.calcsTab.mainEnv then
			return
		end
		if state.revision ~= build.outputRevision then
			state.revision = build.outputRevision
			state.next = 1
			state.calcFunc = build.calcsTab:GetMiscCalculator()
			_, state.dps = build.controls.summary:GetDamage(build.calcsTab.mainOutput)
			state.parts = state.parts or DamageDetails.GetParts(build)
		end
		local start = GetTime()
		while state.parts[state.next] and GetTime() - start < tryTime do
			local part = state.parts[state.next]
			part.other = DamageDetails.GetOther(build, part, state.calcFunc)
			state.next = state.next + 1
		end
		if not state.rows and not state.parts[state.next] then
			-- From here on the list stays as it is, so that nothing moves under the mouse
			state.rows = { }
			for _, part in ipairs(state.parts) do
				part.effect = math.abs(part.other - state.dps)
				if part.effect > state.dps * 0.0005 then
					t_insert(state.rows, part)
				end
			end
			t_sort(state.rows, function(a, b)
				if a.effect ~= b.effect then
					return a.effect > b.effect
				end
				return a.label < b.label
			end)
			while state.rows[maxRows + 1] do
				table.remove(state.rows)
			end
			state.parts = state.rows
			state.next = #state.rows + 1
		end
	end
	local function getRow(index)
		return state.rows and state.rows[index]
	end

	controls.dps = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 16, 16, 0, 18 }, function()
		return "^7Your DPS now: " .. Theme.accentCode .. formatDPS(state.dps or 0)
	end)
	controls.intro = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 16, 42, 0, 14 }, function()
		if not state.rows then
			return Theme.mutedCode .. "Working out what it counts..."
		elseif not state.rows[1] then
			return "^7It counts nothing special: no charges, buffs or enemy conditions are ticked in Config."
		end
		return "^7It takes all of this as true the whole time. Untick what you can't keep up in a real fight."
	end)
	for index = 1, maxRows do
		local y = rowTop + (index - 1) * rowHeight
		local check = new("CheckBoxControl"):CheckBoxControl({ "TOPLEFT", nil, "TOPLEFT" }, { 16, y, 18 }, nil, function(isCounted)
			DamageDetails.SetCounted(build, getRow(index), isCounted)
		end)
		check.shown = function()
			local part = getRow(index)
			if part then
				check.state = DamageDetails.IsCounted(build, part)
			end
			return part ~= nil
		end
		check.tooltipText = function()
			local part = getRow(index)
			return part and part.note and "^7" .. part.note
		end
		controls["check" .. index] = check
		controls["label" .. index] = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 44, y + 1, 0, 16 }, function()
			local part = getRow(index)
			return part and "^7" .. part.label or ""
		end)
		controls["other" .. index] = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 370, y + 1, 0, 16 }, function()
			local part = getRow(index)
			if not part then
				return ""
			end
			return "^7" .. formatDPS(part.other) .. Theme.mutedCode .. (DamageDetails.IsCounted(build, part) and " without it" or " with it")
		end)
	end
	controls.note = new("LabelControl"):LabelControl({ "TOPLEFT", nil, "TOPLEFT" }, { 16, 0, 0, 14 }, function()
		for _, part in ipairs(state.rows or { }) do
			if part.note then
				return Theme.mutedCode .. part.note
			end
		end
		return ""
	end)
	local function getHeight()
		return rowTop + math.max(state.rows and #state.rows or 3, 1) * rowHeight + 66
	end
	controls.note.y = function()
		return getHeight() - 62
	end
	controls.config = new("ButtonControl"):ButtonControl({ "BOTTOMLEFT", nil, "BOTTOMLEFT" }, { 16, -12, 130, 22 }, "Open Config", function()
		main:ClosePopup()
		build.viewMode = "CONFIG"
	end)
	controls.close = new("ButtonControl"):ButtonControl({ "BOTTOMRIGHT", nil, "BOTTOMRIGHT" }, { -16, -12, 100, 22 }, "Close", function()
		main:ClosePopup()
	end)
	local popup = main:OpenPopup(width, 200, "What your DPS counts", controls, "close", nil, "close", nil, update)
	popup.height = getHeight
	popup.y = function()
		return math.floor((main.screenH - getHeight()) / 2)
	end
	return popup, state
end

return DamageDetails
