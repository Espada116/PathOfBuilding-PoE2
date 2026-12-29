describe("Build advice", function()
	before_each(function()
		newBuild()
		runCallback("OnFrame")
	end)

	local function getAdvice(pattern)
		for _, entry in ipairs(build.controls.warnings.advice) do
			if entry.text:match(pattern) then
				return entry
			end
		end
	end

	local function equip(raw, slotName)
		build.itemsTab:CreateDisplayItemFromRaw(raw, true)
		local item = build.itemsTab.displayItem
		build.itemsTab:AddDisplayItem()
		if slotName then
			build.itemsTab.slots[slotName]:SetSelItemId(item.id)
			build.buildFlag = true
		end
	end

	local function allocateFirstPassive()
		for _, node in ipairs(build.spec.nodes[build.spec.curClass.startNodeId].linked) do
			if not node.alloc and node.path and #node.path == 1 and not node.ascendancyName then
				build.spec:AllocNode(node)
				build.buildFlag = true
				return
			end
		end
	end

	-- A build with a skill, a passive and a piece of gear
	local function startBuild(ring)
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		allocateFirstPassive()
		equip(ring or "Rarity: RARE\nTest Ring\nIron Ring\nImplicits: 0\n+300% to Fire Resistance\n+300% to Lightning Resistance\n+300% to Cold Resistance")
		runCallback("OnFrame")
		runCallback("OnFrame")
	end

	it("lists the first steps of an empty build", function()
		assert.is_true(build.isEmpty)
		assert.is_false(build.controls.warnings.started)
		assert.are.equal("SKILLS", getAdvice("Choose your main skill").mode)
		assert.are.equal("TREE", getAdvice("first passive").mode)
		assert.are.equal("ITEMS", getAdvice("Add your equipment").mode)
	end)

	it("drops each first step once it is done", function()
		startBuild()
		assert.is_false(build.isEmpty)
		assert.is_true(build.controls.warnings.started)
		assert.is_nil(getAdvice("Choose your main skill"))
		assert.is_nil(getAdvice("first passive"))
		assert.is_nil(getAdvice("Add your equipment"))
	end)

	it("points out a resistance below its maximum and opens Items", function()
		startBuild("Rarity: RARE\nTest Ring\nIron Ring\nImplicits: 0\n+300% to Fire Resistance\n+300% to Lightning Resistance\n+132% to Cold Resistance")
		assert.are.equal(72, build.calcsTab.mainOutput.ColdResist)
		local entry = getAdvice("Cold resistance is 3%% short")
		assert.is_not_nil(entry)
		assert.is_false(entry.problem)
		build.controls.warnings:Open(entry)
		assert.are.equal("ITEMS", build.viewMode)
	end)

	it("says nothing about resistances at their maximum", function()
		startBuild()
		assert.is_nil(getAdvice("esistance"))
	end)

	it("opens the main skill to add supports", function()
		startBuild()
		build.skillsTab:SetDisplayGroup()
		local entry = getAdvice("Main skill has 0 of 5 supports")
		build.controls.warnings:Open(entry)
		assert.are.equal("SKILLS", build.viewMode)
		assert.are.equal(build.skillsTab.socketGroupList[build.mainSocketGroup], build.skillsTab.displayGroup)
	end)

	it("counts unspent passive points once the level is set by hand", function()
		startBuild()
		assert.is_nil(getAdvice("left to spend"))
		build.characterLevelAutoMode = false
		build.characterLevel = 11
		build.buildFlag = true
		runCallback("OnFrame")
		assert.is_not_nil(getAdvice("^9 passive points left to spend"))
	end)

	it("keeps the warnings of the calculations, first and as problems", function()
		startBuild()
		local lines, advice = build.controls.warnings.lines, build.controls.warnings.advice
		assert.is_true(#lines > 0)
		for index in ipairs(lines) do
			assert.is_true(advice[index].problem)
		end
		assert.matches("Too little Intelligence", getAdvice("Intelligence").text)
	end)

	it("sends each kind of warning to the screen where it can be solved", function()
		local BuildAdvice = LoadModule("Modules/BuildAdvice")
		assert.are.equal("TREE", BuildAdvice.GetWarningMode("You have too many passive points allocated"))
		assert.are.equal("SKILLS", BuildAdvice.GetWarningMode("Your unreserved Spirit is negative"))
		assert.are.equal("SKILLS", BuildAdvice.GetWarningMode("You do not have enough Mana to use: Fireball"))
		assert.are.equal("ITEMS", BuildAdvice.GetWarningMode("You are exceeding jewel limit with the jewel Ruby"))
	end)

	describe("first steps panel", function()
		local panel
		before_each(function()
			panel = build.controls.firstSteps
		end)

		local function press(label)
			for _, button in ipairs(panel:GetButtons()) do
				if button.label == label then
					return button.onClick()
				end
			end
			error("no button "..label)
		end

		it("shows only over the tree of an empty build", function()
			build.viewMode = "TREE"
			assert.is_true(panel:IsShown())
			build.viewMode = "ITEMS"
			assert.is_false(panel:IsShown())
			build.viewMode = "TREE"
			startBuild()
			assert.is_false(panel:IsShown())
		end)

		it("opens Import / Export", function()
			press("Import your character")
			assert.are.equal("IMPORT", build.viewMode)
			build.viewMode = "TREE"
			press("Open a shared build")
			assert.are.equal("IMPORT", build.viewMode)
			assert.are.equal(build.importTab.controls.importCodeIn, build.importTab.selControl)
		end)

		it("sets the class and goes on to the main skill", function()
			build.viewMode = "TREE"
			press("Start from scratch")
			press("Witch")
			runCallback("OnFrame")
			assert.are.equal("Witch", build.spec.curClassName)
			assert.are.equal("SKILLS", build.viewMode)
			build.viewMode = "TREE"
			assert.is_false(panel:IsShown())
		end)
	end)
end)
