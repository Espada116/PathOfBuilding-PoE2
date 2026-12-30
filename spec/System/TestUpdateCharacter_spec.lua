describe("Updating a character", function()
	local dkjson = require("dkjson")
	local oldApi

	before_each(function()
		newBuild()
		runCallback("OnFrame")
		oldApi = main.api
		main.toastMessages = { }
	end)

	after_each(function()
		main.api = oldApi
		main.toastMessages = { }
	end)

	local function skill(name, level, supports)
		local entry = { support = false, typeLine = name, frameType = 4, properties = { { name = "Level", values = { { tostring(level), 0 } } } }, socketedItems = { } }
		for _, support in ipairs(supports or { }) do
			table.insert(entry.socketedItems, { support = true, typeLine = support, frameType = 4, properties = { } })
		end
		return entry
	end

	local function setApi(characters, character, errMsg)
		main.api = {
			ERROR_NO_AUTH = "No auth token",
			DownloadCharacterList = function(_, _, callback)
				callback(dkjson.encode({ characters = characters }), errMsg)
			end,
			DownloadCharacter = function(_, _, name, callback)
				main.api.asked = name
				callback(dkjson.encode({ character = character }))
			end,
		}
	end

	local function makeCharacter(level)
		return {
			name = "Tester", league = "Standard", class = "Ranger", level = level, jewels = { },
			equipment = { { inventoryId = "Weapon", frameType = 0, typeLine = "Crude Bow", baseType = "Crude Bow", name = "", ilvl = 1, id = "x", identified = true, properties = { } } },
			skills = { skill("Ice Shot", 10), skill("Lightning Arrow", 1, { "Fork" }) },
			passives = { hashes = { }, specialisations = { }, skill_overrides = { }, quest_stats = { }, jewel_data = { } },
		}
	end

	it("finds the same character again, and says what changed", function()
		local importTab = build.importTab
		assert.is_false(build.controls.updateCharacter:IsShown())
		importTab.lastCharacterHash = common.sha1("Tester")
		assert.is_true(build.controls.updateCharacter:IsShown())
		setApi({ { name = "Another", league = "Standard", class = "Witch", level = 3 }, { name = "Tester", league = "Hardcore", class = "Ranger", level = 40 } }, makeCharacter(40))
		importTab:UpdateCharacter()
		runCallback("OnFrame")
		assert.are.equal("Tester", main.api.asked)
		assert.are.equal(40, build.characterLevel)
		assert.are.equal("Hardcore", importTab.lastLeague)
		assert.is_false(importTab.updating)
		assert.is_truthy(main.toastMessages[1]:match("Level 40"))
	end)

	it("opens the import page when it can't", function()
		local importTab = build.importTab
		importTab.lastCharacterHash = common.sha1("Gone")
		setApi({ { name = "Tester", league = "Standard", class = "Ranger", level = 40 } }, makeCharacter(40))
		importTab:UpdateCharacter()
		assert.are.equal("IMPORT", build.viewMode)
		assert.is_truthy(importTab.charImportStatus:match("isn't on your account"))
		assert.is_false(importTab.updating)

		setApi({ }, nil, "No auth token")
		importTab:UpdateCharacter()
		assert.is_false(importTab.updating)
		assert.is_true(importTab.updateAfterSignIn)
	end)

	it("makes the skill with the most damage the main one, until another is picked", function()
		local importTab = build.importTab
		importTab.lastCharacterHash = common.sha1("Tester")
		setApi({ { name = "Tester", league = "Standard", class = "Ranger", level = 40 } }, makeCharacter(40))
		importTab:UpdateCharacter()
		runCallback("OnFrame")
		local groups = build.skillsTab.socketGroupList
		assert.are.equal("Ice Shot", groups[build.mainSocketGroup].gemList[1].nameSpec)
		for index, group in ipairs(groups) do
			if group.gemList[1].nameSpec == "Lightning Arrow" then
				build.mainSocketGroup = index
			end
		end
		importTab:UpdateCharacter()
		runCallback("OnFrame")
		assert.are.equal("Lightning Arrow", build.skillsTab.socketGroupList[build.mainSocketGroup].gemList[1].nameSpec)
		assert.is_truthy(build:SaveDB("code"):match('mainSkillPicked="true"'))
	end)
end)
