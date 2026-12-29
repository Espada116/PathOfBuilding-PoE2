describe("Calcs tab", function()
	before_each(function()
		newBuild()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1")
		build.skillsTab:PasteSocketGroup("Spark 20/0  1")
		build.mainSocketGroup = 2
		build.buildFlag = true
		runCallback("OnFrame")
	end)

	local function shownSkill()
		return build.calcsTab.calcsEnv.player.mainSkill.activeEffect.grantedEffect.name
	end

	it("opens on the main skill, with the numbers of the side bar", function()
		assert.are.equal("Fireball", shownSkill())
		build.viewMode = "CALCS"
		runCallback("OnFrame")
		assert.are.equal("Spark", shownSkill())
		assert.is_true(build.calcsTab.calcsOutput.TotalDPS > 0)
		assert.is_near(build.calcsTab.mainOutput.TotalDPS, build.calcsTab.calcsOutput.TotalDPS, 0.01)
		assert.is_true(build.calcsTab:IsShowingMainSkill())
	end)

	it("follows a change of the main skill", function()
		build.viewMode = "CALCS"
		runCallback("OnFrame")
		build.mainSocketGroup = 1
		build.buildFlag = true
		runCallback("OnFrame")
		assert.are.equal("Fireball", shownSkill())
	end)

	it("keeps another skill picked here until asked to go back", function()
		build.viewMode = "CALCS"
		runCallback("OnFrame")
		build.calcsTab.sectionList[1].controls.mainSocketGroup.selFunc(1)
		runCallback("OnFrame")
		runCallback("OnFrame")
		assert.are.equal("Fireball", shownSkill())
		assert.is_false(build.calcsTab:IsShowingMainSkill())
		build.calcsTab.controls.summary.controls.showMain.onClick()
		runCallback("OnFrame")
		assert.are.equal("Spark", shownSkill())
	end)

	it("doesn't change the build while the tab stays closed", function()
		build.viewMode = "TREE"
		build.calcsTab.input.skill_number = 1
		build.buildFlag = true
		runCallback("OnFrame")
		assert.are.equal(1, build.calcsTab.input.skill_number)
	end)

	it("starts on the minion when it deals the damage", function()
		build.skillsTab:PasteSocketGroup("Skeletal Arsonist 20/0  1")
		build.mainSocketGroup = 3
		build.buildFlag = true
		build.viewMode = "CALCS"
		runCallback("OnFrame")
		assert.is_true(build.calcsTab.input.showMinion)
		assert.is_not_nil(build.calcsTab.calcsEnv.minion)
	end)

	it("shows how the damage comes about only when it adds up", function()
		build.viewMode = "CALCS"
		runCallback("OnFrame")
		local actor = build.calcsTab.calcsEnv.player
		local tiles = build.calcsTab.controls.summary:GetTiles(actor)
		assert.are.equal("x", tiles[1].sign)
		local found
		for _, tile in ipairs(tiles) do
			found = found or tile.label == "Hit DPS"
		end
		assert.is_true(found)
		actor.output.HitChance = 50
		assert.is_nil(build.calcsTab.controls.summary:GetTiles(actor)[1].sign)
	end)

	it("spells out row labels, still finds the short ones, and keeps section ids", function()
		local rows = { }
		for _, section in ipairs(build.calcsTab.sectionList) do
			for _, subSection in ipairs(section.subSection) do
				assert.are.equal((subSection.label:gsub("%W", "")), subSection.id)
				for _, row in ipairs(subSection.data) do
					if row.label then
						rows[row.label] = row
						assert.is_nil((" "..row.label.." "):match(" [MO]H "), row.label)
						assert.is_nil(row.label:match("%a%. "), row.label)
					end
				end
			end
		end
		local row = rows["Main Hand DPS Multiplier"]
		assert.is_not_nil(row)
		assert.is_string(row.help)
		build.calcsTab.controls.search:SetText("mh eff")
		assert.is_true(build.calcsTab:SearchMatch(row.label, row.shortLabel))
		build.calcsTab.controls.search:SetText("main hand dps")
		assert.is_true(build.calcsTab:SearchMatch(row.label, row.shortLabel))
	end)
end)
