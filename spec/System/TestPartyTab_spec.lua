describe("PartyTab", function()
	before_each(function()
		newBuild()
	end)

	it("parses decimal tagged party member stats without treating the value as a nested key", function()
		local partyTab = build.partyTab

		local ok, err = pcall(function()
			partyTab:ParseBuffs(
				partyTab.actor["modDB"],
				"MovementSpeedMod|percent|max=129.6",
				"PartyMemberStats",
				partyTab.actor["output"]
			)
		end)

		assert.True(ok, err)
		assert.True(math.abs(1.296 - partyTab.actor["output"].MovementSpeedMod) < 0.000001)
	end)

	it("preserves existing nested party member stats when parsing another stat for the same output table", function()
		local partyTab = build.partyTab

		partyTab:ParseBuffs(
			partyTab.actor["modDB"],
			"MainHand.CritChance=4.5\nMainHand.Speed=1.2",
			"PartyMemberStats",
			partyTab.actor["output"]
		)

		assert.are.equals(4.5, partyTab.actor["output"].MainHand.CritChance)
		assert.are.equals(1.2, partyTab.actor["output"].MainHand.Speed)
	end)

	it("shows what an imported party member gives, and can turn it off and on", function()
		local partyTab = build.partyTab
		build.viewMode = "PARTY"
		runCallback("OnFrame")
		assert.is_false(partyTab:HasEffects())
		local alone = build.calcsTab.mainOutput.Life
		partyTab.importCodeValid = true
		partyTab.importCodeXML = [[<PathOfBuilding2><Party>
			<ExportedBuffs name="Aura">Test Aura
50
100|Skill:Test|Life|BASE|-|-|type=GlobalEffect/effectType=Aura/effectName=Test Aura
---</ExportedBuffs>
			<ExportedBuffs name="EnemyConditions">Condition:Shocked
Condition:OnConsecratedGround</ExportedBuffs>
		</Party></PathOfBuilding2>]]
		partyTab.controls.importCodeGo.onClick()
		runCallback("OnFrame")
		assert.is_true(partyTab:HasEffects())
		local groups = { }
		for _, group in ipairs(partyTab:GetEffectGroups()) do
			groups[group.title] = table.concat(group.lines, ", ")
		end
		assert.are.equal("Test Aura: 50%", groups["Auras and buffs"])
		assert.are.equal("Shocked, On Consecrated Ground", groups["The enemy is"])
		local together = build.calcsTab.mainOutput.Life
		assert.is_true(together > alone)

		partyTab.controls.removeEffects.onClick()
		runCallback("OnFrame")
		assert.are.equal(alone, build.calcsTab.mainOutput.Life)
		partyTab.controls.removeEffects.onClick()
		runCallback("OnFrame")
		assert.are.equal(together, build.calcsTab.mainOutput.Life)
		partyTab.controls.ShowAdvanceTools.state = true
		runCallback("OnFrame")
		partyTab.controls.clear.onClick()
		runCallback("OnFrame")
		assert.is_false(partyTab:HasEffects())
		assert.are.equal(alone, build.calcsTab.mainOutput.Life)
	end)
end)
