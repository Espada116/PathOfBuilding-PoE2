describe("Config from build", function()
	local configFromBuild = require("Modules.ConfigFromBuild")

	before_each(function()
		newBuild()
		runCallback("OnFrame")
	end)

	local function getSet()
		return build.configTab.configSets[build.configTab.activeConfigSetId]
	end

	local function addSkill(text)
		build.skillsTab:PasteSocketGroup(text)
		runCallback("OnFrame")
	end

	local function equip(lines)
		build.itemsTab:CreateDisplayItemFromRaw("Rarity: RARE\nTest Ring\nIron Ring\nImplicits: 0\n" .. lines, true)
		build.itemsTab:AddDisplayItem()
		build.buildFlag = true
		runCallback("OnFrame")
	end

	-- The checkbox as if clicked
	local function click(var, state)
		local control = build.configTab.varControls[var]
		control.state = state
		control.changeFunc(state)
		runCallback("OnFrame")
	end

	it("tells gaining a charge from other lines about charges", function()
		for text, charge in pairs({
			["gain a power charge when you consume an elemental infusion"] = "power",
			["while active, grants you a frenzy charge when you freeze, electrocute or pin an enemy"] = "frenzy",
			["supported skills grant at least one endurance charge when hitting a target with perfect timing"] = "endurance",
			["10% chance to gain a power charge on critical hit"] = "power",
			["when supported skills dismember a target, you gain a frenzy charge"] = "frenzy",
		}) do
			assert.is_true(configFromBuild.GivesCharge(text, charge), text)
		end
		for text, charge in pairs({
			["10% chance to gain a power charge on kill"] = "power",
			["50% chance when you gain a frenzy charge to gain an additional frenzy charge"] = "frenzy",
			["gain 15% of damage as extra fire damage if you've consumed an endurance charge in the past 8 seconds"] = "endurance",
			["40% increased critical damage bonus if you've gained a power charge recently"] = "power",
			["gain power charges instead of frenzy charges"] = "power",
			["20% chance to gain an endurance charge when you block"] = "endurance",
			["gain a power charge when you consume an elemental infusion"] = "frenzy",
		}) do
			assert.is_false(configFromBuild.GivesCharge(text, charge), text)
		end
	end)

	it("ticks charges the build gains, and says where they come from", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		build.configTab:TickFromBuild()
		assert.is_true(getSet().input.usePowerCharges)
		assert.is_nil(getSet().input.useFrenzyCharges)
		assert.is_true(build.configTab.varControls.usePowerCharges.state)
		runCallback("OnFrame")
		assert.is_true(build.calcsTab.mainOutput.PowerCharges > 0)
		assert.is_truthy(build.configTab.varControls.usePowerCharges.tooltipText():match("Test Ring gives you Power Charges"))
	end)

	it("leaves out what depends on kills or rarely happens", function()
		addSkill("Fireball 20/0  1")
		equip("10% chance to gain a Frenzy Charge on kill\nYou gain Onslaught for 4 seconds on Kill\n1% chance to Blind Enemies on Hit")
		build.configTab:TickFromBuild()
		assert.is_nil(getSet().input.useFrenzyCharges)
		assert.is_nil(getSet().input.buffOnslaught)
		assert.is_nil(getSet().input.conditionEnemyBlinded)
	end)

	it("ticks an ailment only when the main skill keeps it up", function()
		addSkill("Spark 1/0  1")
		assert.is_nil(configFromBuild.GetOptions(build).conditionEnemyShocked)
		equip("1000% increased chance to Shock\n+100% chance to Shock\nAdds 1 to 500 Lightning Damage to Spells")
		build.configTab.input.customMods = nil
		getSet().customModsList[1].text = "Always Shock"
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
		assert.is_truthy(configFromBuild.GetOptions(build).conditionEnemyShocked)
		build.configTab:TickFromBuild()
		assert.is_true(getSet().input.conditionEnemyShocked)
	end)

	it("only names options that exist", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion\nGain an Endurance Charge when you consume an Elemental Infusion\nGain a Frenzy Charge when you consume an Elemental Infusion")
		for var in pairs(configFromBuild.GetOptions(build)) do
			assert.is_truthy(build.configTab.isRelevant[var], var)
		end
		local source = io.open("Modules/ConfigFromBuild.lua"):read("*a")
		for var in source:gmatch('"(condition[%u]%a+)"') do
			if var ~= "conditionEnemy" and var ~= "conditionUsed" then
				assert.is_truthy(build.configTab.isRelevant[var], var)
			end
		end
	end)

	it("keeps the player's own choices on the next import", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		click("buffOnslaught", true)
		build.configTab:TickFromBuild()
		click("usePowerCharges", false)
		build.configTab:TickFromBuild()
		assert.is_falsy(getSet().input.usePowerCharges)
		assert.is_true(getSet().input.buffOnslaught)
		-- Asking for it ticks it again
		build.configTab:TickFromBuild(true)
		assert.is_true(getSet().input.usePowerCharges)
	end)

	it("unticks an option once the build no longer backs it up", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		build.configTab:TickFromBuild()
		for _, slot in pairs(build.itemsTab.slots) do
			if slot.selItemId ~= 0 then
				slot:SetSelItemId(0)
			end
		end
		build.configTab:TickFromBuild()
		assert.is_nil(getSet().input.usePowerCharges)
	end)

	it("unticks only its own options, and doesn't tick them again", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		click("buffOnslaught", true)
		assert.is_true(build.configTab:TickFromBuild() > 0)
		build.configTab:UntickFromBuild()
		assert.are.equal(0, build.configTab:GetTickedFromBuildCount())
		assert.is_nil(getSet().input.usePowerCharges)
		assert.is_true(getSet().input.buffOnslaught)
		assert.are.equal(0, build.configTab:TickFromBuild())
	end)

	it("treats Ctrl+Z as a choice", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		build.configTab:ResetUndo()
		build.configTab:TickFromBuild()
		build.configTab:Undo()
		assert.are.equal(0, build.configTab:GetTickedFromBuildCount())
		build.configTab:TickFromBuild()
		assert.is_falsy(getSet().input.usePowerCharges)
	end)

	it("remembers after saving which options came from the build", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion\nGain a Frenzy Charge when you consume an Elemental Infusion")
		build.configTab:TickFromBuild()
		click("useFrenzyCharges", false)
		loadBuildFromXML(build:SaveDB("code"))
		runCallback("OnFrame")
		assert.is_true(getSet().input.usePowerCharges)
		assert.is_truthy(getSet().tickedFromBuild.usePowerCharges)
		assert.is_true(getSet().keepUnticked.useFrenzyCharges)
	end)

	it("fills in a shared build only if its author ticked nothing", function()
		addSkill("Fireball 20/0  1")
		equip("Gain a Power Charge when you consume an Elemental Infusion")
		local plain = build:SaveDB("code")
		click("buffOnslaught", true)
		local ticked = build:SaveDB("code")
		build:Shutdown()
		build:Init(false, "Shared", ticked, false, "https://example.com/a")
		assert.is_nil(getSet().input.usePowerCharges)
		build:Shutdown()
		build:Init(false, "Shared", plain, false, "https://example.com/a")
		assert.is_true(getSet().input.usePowerCharges)
	end)

	it("ticks options when a character is imported, and says so", function()
		local importTab = build.importTab
		importTab.DownloadCharacter = function(_, callback)
			callback({ })
		end
		importTab.ImportPassiveTreeAndJewels = function() end
		importTab.ImportItemsAndSkills = function()
			addSkill("Fireball 20/0  1")
			equip("Gain a Power Charge when you consume an Elemental Infusion")
			importTab.charImportStatus = colorCodes.POSITIVE .. "Items and skills successfully imported."
		end
		importTab:DownloadEverything()
		assert.is_true(getSet().input.usePowerCharges)
		assert.is_truthy(StripEscapes(importTab.charImportStatus):match("Character imported%..* %d+ Config options? ticked to match%."))
	end)
end)
