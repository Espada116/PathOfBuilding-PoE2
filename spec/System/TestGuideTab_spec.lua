describe("Guide tab", function()
	local dkjson = require("dkjson")
	local mobalytics = LoadModule("Modules/Mobalytics")
	local guideCompare = LoadModule("Modules/GuideCompare")

	before_each(function()
		newBuild()
		runCallback("OnFrame")
	end)

	local function item(name, stats, unique)
		local lines = { }
		for _, line in ipairs(stats or { }) do
			table.insert(lines, { description = line })
		end
		return { commonItem = { name = name, isUnique = unique or false, explicitDescriptions = lines } }
	end

	local function answer(document, field)
		return dkjson.encode({ data = { poe2 = { documents = { [field or "userGeneratedDocumentBySlug"] = { data = document } } } } })
	end

	local function document()
		return {
			id = "doc",
			tags = { data = { { groupSlug = "class", name = "Ranger" }, { groupSlug = "ascendancy", name = "Deadeye" } } },
			content = { { }, { data = { childrenVariants = { { id = "b", title = "Level 1-20 {1}" }, { id = "a", title = "Endgame ^1" } } } } },
			data = {
				name = "Test guide",
				buildVariants = { values = {
					{
						id = "a",
						passiveTree = { mainTree = { selectedSlugs = { "node-1", "bogus" } }, set1Tree = { selectedSlugs = { "node-2" } } },
						skillGems = { gems = { { activeSkill = { name = "Ice Shot", gemSlug = "ice-shot", level = 19 }, subSkills = { { gemSlug = "rapid-attacks-ii" } } }, { activeSkill = dkjson.null } } },
						equipment = { mainHand = { set1 = item("Artillery Bow", { "+40 to Dexterity" }) }, body = item("Tabula Rasa (body armour)", nil, true), boots = dkjson.null },
					},
					{ id = "b", passiveTree = { mainTree = { selectedSlugs = { "node-1" } } } },
					{ id = "a" },
				} },
			},
		}
	end

	local function equip(raw)
		build.itemsTab:CreateDisplayItemFromRaw(raw, true)
		build.itemsTab:AddDisplayItem()
		build.buildFlag = true
		runCallback("OnFrame")
	end

	it("reads links to guides", function()
		assert.are.equal("ice-shot", mobalytics.ParseLink(" https://mobalytics.gg/poe-2/builds/ice-shot?ws=1#top ").slug)
		assert.are.equal("https://mobalytics.gg/poe-2/builds/ice-shot", mobalytics.ParseLink("https://www.mobalytics.gg/de/poe-2/builds/ice-shot/").url)
		local link = mobalytics.ParseLink("mobalytics.gg/poe-2/profile/some%20one/builds/my-build")
		assert.are.equal("some%20one", link.author)
		assert.are.equal("my-build", link.slug)
		assert.are.equal("0a1b2c3d-0000-4000-8000-0123456789ab", mobalytics.ParseLink("mobalytics.gg/poe-2/profile/x/builds/0a1b2c3d-0000-4000-8000-0123456789ab").id)
		assert.is_nil(mobalytics.ParseLink("https://mobalytics.gg/poe/builds/x"))
		assert.is_nil(mobalytics.ParseLink("https://mobalytics.gg/poe-2/builds"))
		assert.is_nil(mobalytics.ParseLink("https://example.com/mobalytics.gg/poe-2/builds/x"))
	end)

	it("asks for the right guide", function()
		local body = dkjson.decode((mobalytics.GetRequest(mobalytics.ParseLink("mobalytics.gg/poe-2/profile/some%20one/builds/my-build"))))
		assert.are.equal("some one", body.variables.input.authorProfileName)
		assert.are.equal("my-build", body.variables.input.slugifiedName)
		local _, opened = body.query:gsub("{", "")
		local _, closed = body.query:gsub("}", "")
		assert.are.equal(opened, closed)
	end)

	it("reads levels from titles", function()
		for title, expected in pairs({
			["Level 15-28 (Act 2)"] = { 15, 28 },
			["Do 15 ao 23"] = { 15, 23 },
			["60 +"] = { 60, 100 },
			["Leaguestart (lvl 70 ish)"] = { 70 },
			["Act 1 {1}"] = { },
			["[ ~500-600 Div ish ]"] = { },
			["Medium Budget"] = { },
		}) do
			assert.are.same(expected, { mobalytics.GetLevels(title, false) }, title)
		end
		assert.are.same({ 1, 14 }, { mobalytics.GetLevels("Until level 14", true) })
	end)

	it("reads the stages in the order of the guide", function()
		local guide = mobalytics.ReadGuide(answer(document()))
		assert.are.equal("Ranger", guide.class)
		assert.are.equal(2, #guide.stages)
		assert.are.equal("Level 1-20", guide.stages[1].title)
		assert.are.equal("Endgame 1", guide.stages[2].title)
		local stage = guide.stages[2]
		assert.are.same({ [1] = 0, [2] = 1 }, stage.passives)
		assert.are.equal("Weapon 1", stage.items[1].slot)
		assert.are.equal("Tabula Rasa", stage.items[2].name)
		assert.is_true(stage.items[2].unique)
		assert.are.equal(1, #stage.skills)
		assert.are.equal(19, stage.skills[1].level)
	end)

	it("explains answers without a guide", function()
		for _, body in ipairs({ "<html>", "[]", '{"errors":[{"message":"nope"}]}', '{"data":{"poe2":{"documents":{"x":{"data":null,"errorMessage":"NOT_FOUND"}}}}}', answer({ id = "doc" }) }) do
			local guide, errMsg = mobalytics.ReadGuide(body)
			assert.is_nil(guide)
			assert.is_string(errMsg)
		end
	end)

	it("picks the stage for the level, and the closest one without levels", function()
		local guide = { stages = { { minLevel = 1, maxLevel = 14 }, { minLevel = 15, maxLevel = 40 }, { share = 0.5 }, { share = 0.7 }, { share = 0.6 } } }
		local function pick(level)
			return (guideCompare.PickStage(guide, level, function(stage)
				return stage.share or 0.1
			end))
		end
		assert.are.equal(1, pick(14))
		assert.are.equal(2, pick(15))
		assert.are.equal(4, pick(60))
		guide.stages[1].minLevel = 5
		assert.are.equal(1, pick(2))
	end)

	it("counts combined stats, and defences whatever the base", function()
		equip("Rarity: RARE\nTest Boots\nRough Greaves\nImplicits: 0\n20% increased Armour\n+10% to all Elemental Resistances\n+15% to Cold Resistance\nAdds 1 to 9 Lightning damage to Attacks")
		local rows = guideCompare.Items({ items = { { slot = "Boots", name = "Rough Greaves", stats = {
			"20% increased Evasion and Energy Shield", "+25% to Cold Resistance", "+20% to Fire Resistance", "Adds 1 to 40 Lightning damage to Attacks",
		} } } }, function(slotName)
			return build.itemsTab.items[build.itemsTab.activeItemSet[slotName].selItemId]
		end, 1)
		local stats = rows[1].stats
		assert.are.same({ "done", "done", "improve", "improve" }, { stats[1].state, stats[2].state, stats[3].state, stats[4].state })
		assert.are.same({ low = 1, high = 9 }, stats[4].own)
	end)

	it("finds what is missing in items, with rings in either order", function()
		equip("Rarity: RARE\nTest Ring\nIron Ring\nImplicits: 0\n+30 to maximum Life\n+20% to Fire Resistance")
		local rows = guideCompare.Items({ items = {
			{ slot = "Ring 1", name = "Gold Ring", stats = { "+50 to maximum Mana" } },
			{ slot = "Ring 2", name = "Iron Ring", stats = { "+60 to maximum Life", "+20% to Fire Resistance", "10% increased Cast Speed" } },
		} }, function(slotName)
			return build.itemsTab.items[build.itemsTab.activeItemSet[slotName].selItemId]
		end, 1)
		assert.are.equal("Ring 1", rows[1].slot)
		assert.are.equal("missing", rows[1].state)
		assert.are.equal("Ring 1", rows[2].ownSlot)
		assert.are.equal("change", rows[2].state)
		assert.are.equal(2, rows[2].have)
		assert.are.same({ "improve", "done", "missing" }, { rows[2].stats[1].state, rows[2].stats[2].state, rows[2].stats[3].state })
	end)

	it("finds missing, weaker and matching supports", function()
		build.skillsTab:PasteSocketGroup("Ice Shot 10/0  1\nRapid Attacks I 1/0  1\n")
		build.skillsTab:PasteSocketGroup("Barrage 10/0  1\n")
		runCallback("OnFrame")
		local rows = guideCompare.Skills({ skills = {
			{ slug = "ice-shot", name = "Ice Shot", level = 19, supports = { "rapid-attacks-ii", "scattershot" } },
			{ slug = "herald-of-ice", name = "Herald of Ice", supports = { } },
		} }, build.skillsTab.socketGroupList, 90)
		assert.are.equal("Herald of Ice", rows[2].name)
		assert.are.equal("missing", rows[2].state)
		assert.are.equal("Ice Shot", rows[1].name)
		assert.are.equal(19, rows[1].wantedLevel)
		assert.are.equal("improve", rows[1].supports[1].state)
		assert.are.equal("Rapid Attacks I", rows[1].supports[1].own)
		assert.are.equal("missing", rows[1].supports[2].state)
		assert.are.same({ "Barrage" }, rows.extra)
	end)

	it("knows which gems, items and levels a guide means", function()
		assert.are.equal("Rapid Attacks II", guideCompare.FindGem("rapid-attacks-ii").name)
		assert.are.equal("Mark for Death I", guideCompare.FindGem("mark-for-death").name)
		assert.are.equal("Pure Brutality", guideCompare.FindGem("brutality-iii").name)
		assert.is_nil(guideCompare.FindGem("no-such-gem-ii"))
		local rows = guideCompare.Items({ items = { { slot = "Helmet", name = "Ancestral Tiara", stats = { } }, { slot = "Belt", name = "Headhunter", unique = true, stats = { } } } }, function() end, 3)
		assert.is_true(rows[1].needLevel > 3)
		assert.are.equal(50, rows[2].needLevel)
	end)

	it("offers an upgrade when the best tier has another name", function()
		build.skillsTab:PasteSocketGroup("Ice Shot 10/0  1\nBrutality II 1/0  1\n")
		runCallback("OnFrame")
		local rows = guideCompare.Skills({ skills = { { slug = "ice-shot", name = "Ice Shot", supports = { "brutality-iii" } } } }, build.skillsTab.socketGroupList, 90)
		assert.are.equal("improve", rows[1].supports[1].state)
		assert.are.equal("Pure Brutality", rows[1].supports[1].name)
	end)

	it("counts a skill used by another skill as part of it", function()
		build.skillsTab:PasteSocketGroup("Projected Mirage 10/0  1\nIce Shot 10/0  1\n")
		build.skillsTab:PasteSocketGroup("Ice Shot 10/0  1\nFork 1/0  1\n")
		runCallback("OnFrame")
		local rows = guideCompare.Skills({ skills = {
			{ slug = "ice-shot", name = "Ice Shot", supports = { "fork" } },
			{ slug = "mirage-archer", name = "Mirage Archer", supports = { "ice-shot" } },
		} }, build.skillsTab.socketGroupList, 90)
		assert.are.equal(2, rows.done)
		assert.are.equal("Mirage Archer", rows[2].guideName)
		assert.are.same({ }, rows.extra)
	end)

	it("only keeps the link and stage in the build", function()
		assert.is_nil(build:SaveDB("code"):match("<Guide"))
		local link = mobalytics.ParseLink("mobalytics.gg/poe-2/builds/test-guide")
		build.guideTab:SetGuide(mobalytics.ReadGuide(answer(document())), link)
		build.guideTab.stageId = "b"
		local xml = build:SaveDB("code")
		assert.is_truthy(xml:match("<Guide[^>]*mobalytics%.gg/poe%-2/builds/test%-guide"))
		loadBuildFromXML(xml, "Guide test")
		assert.are.equal(link.url, build.guideTab.link.url)
		assert.are.equal("b", build.guideTab.stageId)
		assert.is_nil(build.guideTab.guide)
	end)

	it("works out what a change does without changing the build", function()
		local guideGains = LoadModule("Modules/GuideGains")
		local function equipBow(stats)
			equip("Rarity: RARE\nTest Bow\nCrude Bow\nImplicits: 0\n" .. stats)
			local ids = build.itemsTab.itemOrderList
			build.itemsTab.slots["Weapon 1"]:SetSelItemId(ids[#ids])
			build.buildFlag = true
			runCallback("OnFrame")
		end
		local function useSkill(text)
			build.skillsTab:PasteSocketGroup(text)
			build.mainSocketGroup = #build.skillsTab.socketGroupList
			build.buildFlag = true
			runCallback("OnFrame")
			return build.skillsTab.socketGroupList[build.mainSocketGroup]
		end
		equipBow("Adds 5 to 10 Physical Damage")
		local group = useSkill("Ice Shot 10/0  1\nBrutality I 1/0  1\n")
		local stage = { passives = { }, skills = { { slug = "ice-shot", name = "Ice Shot", supports = { "elemental-armament-ii" } } }, items = {
			{ slot = "Weapon 1", name = "Crude Bow", stats = { "Adds 10 to 20 Physical Damage", "20% increased Attack Speed" } },
		} }
		local before = build:SaveDB("code")
		local compared = guideCompare.Compare({ }, stage, build)
		local tasks = guideGains.GetTasks(compared, stage, build)
		assert.are.equal(3, #tasks)
		local calcFunc, base = build.calcsTab:GetMiscCalculator()
		while not guideGains.Run(tasks, calcFunc, base, 1000) do end
		assert.are.equal(before, build:SaveDB("code"))

		-- The same as doing it for real
		local ownDPS = build.calcsTab.mainOutput.CombinedDPS
		local function assertGain(expected)
			assert.is_true(math.abs(expected) > 1)
			assert.is_true(math.abs((build.calcsTab.mainOutput.CombinedDPS / ownDPS - 1) * 100 - expected) < 0.01)
		end
		equipBow("Adds 10 to 20 Physical Damage")
		assertGain(compared.items[1].stats[1].gain.dps)
		equipBow("Adds 5 to 10 Physical Damage\n20% increased Attack Speed")
		assertGain(compared.items[1].stats[2].gain.dps)
		equipBow("Adds 5 to 10 Physical Damage")
		assert.are.equal(ownDPS, build.calcsTab.mainOutput.CombinedDPS)
		group.enabled = false
		useSkill("Ice Shot 10/0  1\nElemental Armament II 1/0  1\n")
		assertGain(compared.skills[1].gain.dps)
		local best = guideGains.GetBest(tasks, 2)
		assert.is_true(best[1].gain.score >= best[2].gain.score)
	end)

	it("draws the page and shows the guide on the tree", function()
		build.guideTab:SetGuide(mobalytics.ReadGuide(answer(document())), mobalytics.ParseLink("mobalytics.gg/poe-2/builds/test-guide"))
		build.viewMode = "GUIDE"
		runCallback("OnFrame")
		assert.are.equal("Level 1-20", build.guideTab.compared.stage.title)
		local stageSelect = build.guideTab.controls.stage
		stageSelect:SetFocus(true)
		stageSelect:OnKeyDown("LEFTBUTTON")
		stageSelect:OnKeyUp("LEFTBUTTON")
		stageSelect.selFunc(2)
		runCallback("OnFrame")
		assert.are.equal("Endgame 1", build.guideTab.compared.stage.title)
		build.guideTab:ShowOnTree()
		runCallback("OnFrame")
		assert.are.equal(build.treeTab.guideSpec, build.treeTab.viewer.compareSpec)
		build.treeTab.controls.viewHideGuide.onClick()
		runCallback("OnFrame")
		assert.is_nil(build.treeTab.viewer.compareSpec)
	end)
end)
