describe("Damage details", function()
	local damageDetails = LoadModule("Modules/DamageDetails")

	local function setInput(var, value)
		build.configTab.configSets[build.configTab.activeConfigSetId].input[var] = value
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
	end
	local function getDPS()
		return build.calcsTab.mainOutput.CombinedDPS
	end
	local function isNear(a, b)
		assert.is_true(math.abs(a - b) <= math.abs(b) * 0.0001, a .. " is not " .. b)
	end
	local function open()
		local popup, state = damageDetails.Open(build)
		for _ = 1, 50 do
			popup.resizeFunc()
			if state.rows and not state.parts[state.next] then
				break
			end
		end
		return popup, state
	end
	local function getRow(state, var)
		for index, part in ipairs(state.rows) do
			if part.var == var then
				return part, index
			end
		end
	end

	before_each(function()
		newBuild()
		local bow = new("Item"):Item("Rarity: RARE\nMy Bow\nCrude Bow\nImplicits: 0\nAdds 10 to 20 Physical Damage")
		build.itemsTab:AddItem(bow, true)
		build.itemsTab:PopulateSlots()
		build.itemsTab.slots["Weapon 1"]:SetSelItemId(bow.id)
		build.skillsTab:PasteSocketGroup("Ice Shot 20/0  1")
		runCallback("OnFrame")
	end)
	after_each(function()
		while main.popups[1] do
			main:ClosePopup()
		end
	end)

	it("leaves Barrage out only when asked to", function()
		local plain = getDPS()
		assert.is_true(plain > 0)
		build.skillsTab:PasteSocketGroup("Barrage 20/0  1")
		build.mainSocketGroup = 1
		build.buildFlag = true
		runCallback("OnFrame")
		local withBarrage = getDPS()
		assert.is_true(withBarrage > plain * 1.5)

		local popup, state = open()
		local part, index = getRow(state, "leaveOutBarrage")
		isNear(part.other, plain)
		-- Looking changes nothing
		assert.is_nil(build.configTab.input.leaveOutBarrage)
		assert.are.equal(withBarrage, getDPS())
		assert.is_true(damageDetails.IsCounted(build, part))

		popup.controls["check" .. index].changeFunc(false)
		runCallback("OnFrame")
		isNear(getDPS(), plain)
		assert.is_false(damageDetails.IsCounted(build, part))
		for _ = 1, 50 do
			popup.resizeFunc()
		end
		isNear(part.other, withBarrage)

		popup.controls["check" .. index].changeFunc(true)
		runCallback("OnFrame")
		isNear(getDPS(), withBarrage)
	end)

	it("lists what's ticked in Config and raises the DPS, and nothing else", function()
		local _, empty = open()
		assert.are.equal(0, #empty.rows)
		main:ClosePopup()

		local plain = getDPS()
		setInput("buffOnslaught", true)
		setInput("conditionLowLife", true)
		local _, state = open()
		assert.are.equal(1, #state.rows)
		assert.are.equal("buffOnslaught", state.rows[1].var)
		isNear(state.rows[1].other, plain)
	end)
end)
