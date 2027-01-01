describe("Home tab", function()
	local home

	before_each(function()
		newBuild()
		home = build.homeTab
		build.viewMode = "HOME"
		runCallback("OnFrame")
	end)

	local function equip(raw, slotName)
		local item = new("Item"):Item(raw)
		build.itemsTab:AddItem(item, true)
		build.itemsTab.slots[slotName]:SetSelItemId(item.id)
		build.itemsTab:PopulateSlots()
		build.buildFlag = true
		runCallback("OnFrame")
		return item
	end

	it("sends new players to the import page", function()
		assert.is_true(home.isEmpty)
		assert.is_true(home.controls.import:IsShown())
		home.controls.import.onClick()
		assert.are.equal("IMPORT", build.viewMode)
	end)

	it("shows the weapons of either set", function()
		local bow = equip("Rarity: NORMAL\nCrude Bow", "Weapon 1")
		local wand = equip("Rarity: NORMAL\nWithered Wand", "Weapon 1 Swap")
		assert.is_false(home.isEmpty)
		assert.are.equal(bow, (home:GetEquipped("Weapon 1")))
		home.shownSet = 2
		runCallback("OnFrame")
		assert.are.equal(wand, (home:GetEquipped("Weapon 1")))
		-- Looking at it doesn't change the build
		assert.are.equal(1, build.itemsTab.activeItemSet.weaponSet)
	end)

	it("lists skills with their supports, the main one first", function()
		build.skillsTab:PasteSocketGroup("Fireball 20/0  1\nMagnified Area I 1/0  1")
		runCallback("OnFrame")
		build.skillsTab:PasteSocketGroup("Spark 20/0  1")
		runCallback("OnFrame")
		home:SetMainSkill(2)
		runCallback("OnFrame")
		local cards = home:GetSkillCards()
		assert.are.equal(2, #cards)
		assert.is_true(cards[1].isMain)
		assert.are.equal("Spark", cards[1].skills[1].nameSpec)
		assert.are.equal(1, #cards[2].skills)
		assert.are.equal(1, #cards[2].supports)
		home:OpenSkill(cards[2].group)
		assert.are.equal("SKILLS", build.viewMode)
		assert.are.equal(cards[2].group, build.skillsTab.displayGroup)
	end)

	it("lists notables and opens them on the tree", function()
		local target
		for _, node in pairsSortByKey(build.spec.nodes) do
			if node.type == "Notable" and not node.ascendancyName and node.path and (not target or #node.path < #target.path) then
				target = node
			end
		end
		build.spec:AllocNode(target)
		build.buildFlag = true
		runCallback("OnFrame")
		local notables = home:GetNotables()
		assert.are.equal(1, #notables)
		assert.are.equal(target.dn, notables[1].dn)
		-- What it does shows with the mouse over it, without having opened the tree
		local tooltip = new("Tooltip"):Tooltip()
		build.treeTab.viewer:AddNodeTooltip(tooltip, notables[1], build)
		assert.is_true(#tooltip.lines > 1)
		home.showNames = true
		runCallback("OnFrame")
		home:OpenPassive(notables[1])
		assert.are.equal("TREE", build.viewMode)
	end)

	it("has a picture for nearly every item, support and rune", function()
		local files = LoadModule("Data/ItemArt")
		local itemArt = LoadModule("Modules/ItemArt")
		local missing, count = 0, 0
		for _, base in pairs(data.itemBases) do
			if not base.hidden then
				count = count + 1
				missing = missing + (files.bases[base.id] and 0 or 1)
			end
		end
		assert.is_true(missing < count * 0.05)
		for name, file in pairs(files.uniques) do
			local handle = io.open("Assets/ItemArt/" .. file .. ".png", "rb")
			assert.is_truthy(handle, name)
			handle:close()
		end
		assert.are.equal(files.uniques["Heart of the Well"], itemArt.GetFile({ rarity = "UNIQUE", title = "Heart of the Well" }))
	end)
end)
