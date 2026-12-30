describe("Upgrades tab", function()
	local dkjson = require "dkjson"
	local search, requests, originalToken, originalOpenURL, originalValidate, opened, sent

	local offers = {
		{ item_string = "Rarity: RARE\nBetter Bow\nCrude Bow\nImplicits: 0\nAdds 40 to 80 Physical Damage", amount = 10, currency = "divine", priceType = "~b/o", trader = "one", weight = "100", id = "a" },
		{ item_string = "Rarity: RARE\nGood Bow\nCrude Bow\nImplicits: 0\nAdds 38 to 78 Physical Damage", amount = 1, currency = "exalted", priceType = "~price", whisper = "@seller hi", trader = "two", weight = "90", id = "b" },
		{ item_string = "Rarity: RARE\nWorse Bow\nCrude Bow\nImplicits: 0\nAdds 1 to 2 Physical Damage", amount = 1, currency = "exalted", priceType = "~b/o", trader = "three", weight = "1", id = "c" },
		{ item_string = "Rarity: RARE\nWrong Slot\nGold Ring\nImplicits: 0\n+50 to maximum Life", amount = 1, currency = "exalted", priceType = "~b/o", trader = "four", weight = "1", id = "d" },
	}

	local function equip(raw, slotName)
		local item = new("Item"):Item(raw)
		build.itemsTab:AddItem(item, true)
		build.itemsTab:PopulateSlots()
		build.itemsTab.slots[slotName]:SetSelItemId(item.id)
		build.buildFlag = true
		runCallback("OnFrame")
		return item
	end
	local function getRow(slotName)
		for _, row in ipairs(search:GetRows()) do
			if row.slotName == slotName then
				return row
			end
		end
	end
	local function run()
		for _ = 1, 3000 do
			if not search.current and not search.queue[1] then
				return
			end
			search:OnFrame()
		end
		error("the search didn't finish")
	end

	before_each(function()
		newBuild()
		opened, sent = { }, { }
		originalToken, originalOpenURL = main.api and main.api.authToken, _G.OpenURL
		_G.OpenURL = function(url)
			table.insert(opened, url)
		end
		main.api.authToken = "token"
		originalValidate = main.api.ValidateAuth
		main.api.ValidateAuth = function(_, callback)
			callback(true, false)
		end
		search = build.upgradesTab.search
		requests = build.itemsTab.tradeQuery.tradeQueryRequests
		requests.FetchLeagues = function(_, _, callback)
			callback({ "Test League", "Standard" })
		end
		requests.PerformSearch = function(_, realm, league, query, callback)
			table.insert(sent, { realm = realm, league = league, query = dkjson.decode(query).query })
			callback({ id = "query", total = 25, result = { "a", "b", "c", "d" } })
		end
		requests.FetchResults = function(_, _, _, callback)
			callback(copyTable(offers))
		end
		search.FetchRates = function() end
		equip("Rarity: RARE\nTest Bow\nCrude Bow\nImplicits: 0\nAdds 5 to 10 Physical Damage", "Weapon 1")
		build.viewMode = "UPGRADES"
		runCallback("OnFrame")
	end)

	after_each(function()
		_G.OpenURL, main.api.authToken, main.api.ValidateAuth = originalOpenURL, originalToken, originalValidate
		main.onFrameFuncs["UpgradeSearch"] = nil
	end)

	it("lists the slots that can be searched", function()
		assert.is_truthy(getRow("Weapon 1").item)
		assert.is_truthy(getRow("Helmet"))
		assert.is_nil(getRow("Flask 1"))
		assert.is_nil(getRow("Charm 1"))
		assert.are.equal("Test League", search.league)
	end)

	it("finds what is better, says how much, and sorts by gain, value or price", function()
		build.upgradesTab.controls.budget:SetText("20", true)
		search.currency = "divine"
		local row = getRow("Weapon 1")
		local before = build:SaveDB("code")
		search:Search({ row })
		run()
		assert.are.equal("DONE", row.state)
		assert.are.equal(before, build:SaveDB("code"))
		assert.are.equal("poe2", sent[1].realm)
		assert.are.equal("Test League", sent[1].league)
		assert.are.equal("weapon.bow", sent[1].query.filters.type_filters.filters.category.option)
		assert.same({ option = "divine", max = 20 }, sent[1].query.filters.trade_filters.filters.price)
		assert.are.equal(build.characterLevel, sent[1].query.filters.req_filters.filters.lvl.max)
		assert.is_true(#sent[1].query.stats[1].filters > 0)

		local better = search:GetBetter(row, "GAIN")
		assert.are.equal(2, #better)
		assert.are.equal("a", better[1].id)
		assert.are.equal(better[1], row.best)
		assert.is_true(better[1].gain.dps > 100)
		assert.are.equal("a", search:GetBetter(row, "PRICE")[1].id)
		build.itemsTab.tradeQuery.pbCurrencyConversion.poe2 = { ["Test League"] = { divine = 1, exalted = 0.01 } }
		assert.are.equal("b", search:GetBetter(row, "PRICE")[1].id)
		assert.are.equal("b", search:GetBetter(row, "VALUE")[1].id)
		runCallback("OnFrame")
	end)

	it("tries an item on, with the gain it promised, and puts the old one back", function()
		local row = getRow("Weapon 1")
		search:Search({ row })
		run()
		local ownItem, ownCount = row.slot.selItemId, #build.itemsTab.itemOrderList
		local ownDPS = build.calcsTab.mainOutput.CombinedDPS
		local better = search:GetBetter(row, "GAIN")
		local first, second, promised = better[1], better[2], better[1].gain.dps
		search:TryOn(row, second)
		runCallback("OnFrame")
		search:TryOn(row, first)
		runCallback("OnFrame")
		assert.is_true(search:IsTriedOn(row, first))
		assert.is_false(search:IsTriedOn(row, second))
		assert.is_true(math.abs((build.calcsTab.mainOutput.CombinedDPS / ownDPS - 1) * 100 - promised) < 0.01)
		assert.are.equal(ownCount + 1, #build.itemsTab.itemOrderList)
		-- The results still say what they gain over the item the character really has
		local stillBetter = search:GetBetter(row, "GAIN")
		assert.are.equal(first, stillBetter[1])
		assert.are.equal(second, stillBetter[2])
		assert.is_true(math.abs(first.gain.dps - promised) < 0.01)
		search:PutBack(row)
		runCallback("OnFrame")
		assert.are.equal(ownItem, row.slot.selItemId)
		assert.are.equal(ownDPS, build.calcsTab.mainOutput.CombinedDPS)
		assert.are.equal(ownCount, #build.itemsTab.itemOrderList)
	end)

	it("tells what each item gives, with empty slots and the weakest first", function()
		equip("Rarity: RARE\nTest Ring\nGold Ring\nImplicits: 0\n+50 to maximum Life", "Ring 1")
		local rows = search:GetRows()
		assert.is_true(search:UpdateWorth(rows))
		local bow, ring = getRow("Weapon 1"), getRow("Ring 1")
		assert.is_true(bow.worth.dps > 50)
		assert.are.equal(0, ring.worth.dps)
		assert.is_true(ring.worth.pool > 1)
		assert.is_nil(getRow("Helmet").worth)
		local sorted = search:SortByWorth(rows)
		assert.is_nil(sorted[1].worth)
		assert.are.equal(bow, sorted[#sorted])
		assert.are.equal(ring, sorted[#sorted - 1])
		runCallback("OnFrame")
		assert.are.equal("OVERVIEW", build.upgradesTab.view)
		assert.are.equal(bow, build.upgradesTab.overview.rows[#sorted])
	end)

	describe("with stats that the user picks", function()
		local upgradeStats = LoadModule("Modules/UpgradeStats")
		local row
		local function get(text)
			for _, stat in ipairs(row.stats) do
				if stat.text == text then
					return stat
				end
			end
		end
		local function getFilter(group, id)
			for _, filter in ipairs(group.filters) do
				if filter.id == id then
					return filter
				end
			end
		end

		before_each(function()
			row = getRow("Weapon 1")
			assert.is_true(upgradeStats.Update(search, row))
		end)

		it("lists every stat once with its gain, and ticks the best ones", function()
			local damage, life = get("Adds # to # Physical Damage"), get("Gain # Life per enemy killed")
			assert.is_true(damage.gain.dps > 10)
			assert.is_true(upgradeStats.IsTicked(row, damage))
			assert.are.equal(7.5, damage.worn)
			assert.is_false(upgradeStats.IsTicked(row, life))
			assert.is_true(upgradeStats.CountTicked(row) <= upgradeStats.maxTicked)
			local speed = get("#% increased Attack Speed")
			assert.is_true(#speed.ids >= 2)
			assert.are.equal("(5-19)% increased Attack Speed", upgradeStats.GetText(speed))
			assert.are.equal("Adds (2.5-52.5) Physical Damage on average", upgradeStats.GetText(damage))
		end)

		it("only searches for the ticked ones, and asks for what an item must have", function()
			for _, stat in ipairs(row.stats) do
				upgradeStats.SetTicked(row, stat, false)
			end
			local damage, life = get("Adds # to # Physical Damage"), get("Gain # Life per enemy killed")
			upgradeStats.SetTicked(row, damage, true)
			assert.is_true(upgradeStats.AddMust(row, life, 20))
			assert.is_false(upgradeStats.AddMust(row, life, 30))
			assert.are.equal("Total DPS", upgradeStats.GetProperties(row)[1].label)
			upgradeStats.AddMust(row, upgradeStats.GetProperties(row)[1])
			search:Search({ row })
			run()
			assert.are.equal("DONE", row.state)
			local query = sent[1].query
			assert.are.equal(1, #query.stats[1].filters)
			assert.are.equal(damage.ids[1], query.stats[1].filters[1].id)
			assert.is_true(query.stats[1].value.min > 0)
			assert.same({ min = 20 }, getFilter(query.stats[2], life.ids[1]).value)
			assert.are.equal(math.ceil(row.item.weaponData[1].TotalDPS), query.filters.equipment_filters.filters.dps.min)
			-- The choice outlives a change of the build
			equip("Rarity: RARE\nTest Ring\nGold Ring\nImplicits: 0\n+50 to maximum Life", "Ring 1")
			assert.is_true(upgradeStats.Update(search, row))
			assert.are.equal(1, upgradeStats.CountTicked(row))
			assert.are.equal(2, #row.musts)
		end)

		it("sorts by price when only must-haves are left, and says when nothing is", function()
			for _, stat in ipairs(row.stats) do
				upgradeStats.SetTicked(row, stat, false)
			end
			search:Search({ row })
			run()
			assert.are.equal("FAILED", row.state)
			assert.are.equal(0, #sent)
			requests.SearchWithQuery = function(_, _, _, query, callback)
				table.insert(sent, { query = dkjson.decode(query).query, sort = dkjson.decode(query).sort })
				callback(copyTable(offers))
			end
			upgradeStats.MatchWorn(row)
			assert.are.equal(7.5, row.musts[1].min)
			search:Search({ row })
			run()
			requests.SearchWithQuery = nil
			assert.are.equal("DONE", row.state)
			assert.same({ price = "asc" }, sent[1].sort)
			assert.are.equal("and", sent[1].query.stats[1].type)
			assert.are.equal(1, #sent[1].query.stats[1].filters)
		end)

		it("shows and changes them on the page", function()
			local tab = build.upgradesTab
			tab:OpenRow(row)
			assert.are.equal("STATS", tab.view)
			runCallback("OnFrame")
			assert.is_true(tab.controls.statFilter:IsShown())
			local damage = get("Adds # to # Physical Damage")
			tab.picker.hovered = { stat = damage }
			tab.picker:Click()
			assert.is_false(upgradeStats.IsTicked(row, damage))
			tab.picker.hovered = { stat = damage, isMust = true }
			tab.picker:Click()
			assert.are.equal(1, #row.musts)
			runCallback("OnFrame")
			assert.are.equal("7.5", tab.controls.mustMin1.buf)
			tab.controls.mustMin1:SetText("12", true)
			assert.are.equal(12, row.musts[1].min)
			tab.controls.mustRemove1.onClick()
			assert.are.equal(0, #row.musts)
			assert.are.equal(#row.stats, #tab.picker:GetList())
			tab.controls.statView2.onClick()
			assert.are.equal(upgradeStats.CountTicked(row), #tab.picker:GetList())
			tab.controls.statView1.onClick()
			tab.controls.statFilter:SetText("attack speed")
			assert.is_true(#tab.picker:GetList() < 5)
			tab.controls.statBest.onClick()
			assert.is_true(upgradeStats.IsTicked(row, damage))
			tab.controls.find.onClick()
			assert.are.equal("SLOT", tab.view)
			run()
			runCallback("OnFrame")
			assert.are.equal("a", row.better[1].id)
			tab.controls.stats.onClick()
			assert.are.equal("STATS", tab.view)
			-- A change at the top clears the results, so the stats are back
			tab.controls.stats.onClick()
			assert.are.equal("SLOT", tab.view)
			tab.controls.focusSURVIVAL.onClick()
			runCallback("OnFrame")
			assert.are.equal("STATS", tab.view)
		end)
	end)

	it("checks a pasted item in the slot where it does most", function()
		local tab = build.upgradesTab
		equip("Rarity: RARE\nTest Ring\nGold Ring\nImplicits: 0\n+50 to maximum Life", "Ring 1")
		tab.check:Paste("Item Class: Rings\r\nRarity: Rare\r\nBetter Ring\r\nGold Ring\r\n--------\r\nItem Level: 80\r\n--------\r\n+90 to maximum Life\r\n")
		runCallback("OnFrame")
		assert.are.equal("CHECK", tab.view)
		local checked = tab.check.checked
		-- The other ring slot is empty
		assert.are.equal("Ring 2", checked.row.slotName)
		assert.is_true(checked.gain.pool > 0)
		tab.controls.checkTry.onClick()
		runCallback("OnFrame")
		assert.is_true(search:IsTriedOn(checked.row, checked))
		assert.is_true(math.abs(build.calcsTab.mainOutput.TotalEHP / checked.base.TotalEHP - checked.output.TotalEHP / checked.base.TotalEHP) < 0.0001)
		tab.controls.checkTry.onClick()
		runCallback("OnFrame")
		assert.are.equal(0, checked.row.slot.selItemId)
		-- In the slot that was open
		tab.check.preferred = getRow("Ring 1")
		tab.check:Paste(checked.item_string)
		assert.are.equal("Ring 1", tab.check.checked.row.slotName)
		tab.check:Paste("hello")
		assert.is_nil(tab.check.checked)
		assert.is_truthy(tab.check.errMsg)
		tab.check:Paste("Rarity: RARE\nSome Thing\nNo Such Base")
		assert.is_truthy(tab.check.errMsg)
		runCallback("OnFrame")
	end)

	it("opens one item on the trade site, or copies the message to its seller", function()
		local row = getRow("Weapon 1")
		search:Search({ row })
		run()
		local better = search:GetBetter(row, "GAIN")
		assert.are.equal("SITE", search:Buy(row, better[1]))
		assert.is_truthy(opened[1]:match("^https://www%.pathofexile%.com/trade2/search/poe2/Test"))
		assert.are.equal("WHISPER", search:Buy(row, better[2]))
	end)

	it("checks every slot, goes on after a slot without results, and can be stopped", function()
		requests.PerformSearch = function(_, _, _, query, callback)
			callback({ total = 0 }, "No Matching Results Found")
		end
		search:Search({ getRow("Weapon 1"), getRow("Helmet") })
		run()
		assert.are.equal("DONE", getRow("Weapon 1").state)
		assert.is_truthy(getRow("Helmet").state)
		search:Search(search:GetRows())
		search:OnFrame()
		runCallback("OnFrame")
		search:Stop()
		assert.is_nil(search.current)
		assert.are.equal(0, #search.queue)
	end)

	describe("for unique jewels", function()
		local uniqueJewels = LoadModule("Modules/UniqueJewels")
		local row, socket

		local function copy(name, lines, id, amount)
			return { item_string = "Rarity: UNIQUE\n" .. name .. "\nDiamond\nLimited to: 1\n" .. (name == "From Nothing" and "Radius: Small\n" or "") .. "Implicits: 0\n" .. lines .. "\nCorrupted", amount = amount, currency = "exalted", priceType = "~b/o", trader = id, weight = "10", id = id }
		end

		before_each(function()
			-- A socket on the tree, taken without the path to it
			for nodeId, slot in pairsSortByKey(build.itemsTab.sockets) do
				if not socket and build.spec.nodes[nodeId] and not build.spec.nodes[nodeId].expansionJewel then
					socket = slot
				end
			end
			socket = build.itemsTab.sockets[socket.nodeId]
			build.spec.allocNodes[socket.nodeId] = build.spec.nodes[socket.nodeId]
			build.spec.nodes[socket.nodeId].alloc = true
			row = getRow(socket.slotName)
		end)

		it("knows the stats of each one", function()
			for _, jewel in ipairs(uniqueJewels.list) do
				local mods = uniqueJewels.GetModData(jewel.name)
				if jewel.options then
					assert.is_true(#uniqueJewels.GetOptions(jewel.name) >= 3)
					for _, option in ipairs(uniqueJewels.GetOptions(jewel.name)) do
						assert.is_truthy(option.entry)
						assert.is_truthy(new("Item"):Item(option.raw).base)
					end
				else
					assert.are.equal(jewel.own, mods == nil and true or nil)
					assert.is_true(jewel.own or #mods >= 2)
				end
			end
			local found = { }
			for _, mod in ipairs(uniqueJewels.GetModData("Flesh Crucible")) do
				found[mod.tradeMod.text] = mod
			end
			assert.are.equal("explicit.stat_3831171903|10", found["Mind Over Matter"].tradeMod.id)
			assert.are.equal(20, found["#% less Damage"].AnyJewel.max)
		end)

		it("searches for every one of them by name", function()
			assert.are.equal("BASE", row.kind)
			for _, jewel in ipairs(uniqueJewels.list) do
				row.kind, row.option, row.options = jewel.name, nil, nil
				search:Search({ row })
				run()
				if jewel.options then
					-- Without notables around the socket, a timeless jewel's number does nothing
					assert.is_true(#row.options >= 3 or jewel.options == "number" and #row.options == 0)
					search:PickOption(row, row.options[1] or { isAny = true })
					run()
				end
				local query = sent[#sent].query
				assert.are.equal(jewel.name, query.name)
				assert.are.equal(jewel.base, query.type)
				assert.is_nil(query.filters and query.filters.type_filters)
				assert.are.equal("DONE", row.state)
			end
		end)

		it("finds the best copy, counts the downsides, and shows the worse ones too", function()
			requests.FetchResults = function(_, _, _, callback)
				callback({
					copy("Flesh Crucible", "Zealot's Oath\n20% less Damage", "bad", 1),
					copy("Flesh Crucible", "Zealot's Oath\n10% less Damage", "less bad", 2),
				})
			end
			row.kind = "Flesh Crucible"
			search:Search({ row })
			run()
			local weights = { }
			for _, filter in ipairs(sent[1].query.stats[1].filters) do
				weights[filter.id] = filter.value.weight
			end
			assert.is_true(weights["explicit.stat_1274947822"] < 0)
			assert.is_nil(sent[1].query.stats[1].value)
			local better = search:GetBetter(row, "GAIN")
			assert.are.equal(2, #better)
			assert.are.equal("less bad", better[1].id)
			assert.is_true(better[1].gain.dps < 0)
			assert.is_nil(row.best)
			build.upgradesTab:OpenRow(row)
			runCallback("OnFrame")
			assert.are.equal("Zealot's Oath", StripEscapes(better[1].lines[1]))
		end)

		it("tries the other stat of notables for Megalomaniac, then the cheapest", function()
			requests.PerformSearch = function(_, _, _, query, callback)
				table.insert(sent, (dkjson.decode(query)))
				callback({ total = 0 }, "No Matching Results Found")
			end
			row.kind = "Megalomaniac"
			search:Search({ row })
			run()
			assert.are.equal(3, #sent)
			assert.is_truthy(sent[1].query.stats[1].filters[1].id:match("^enchant"))
			assert.is_truthy(sent[2].query.stats[1].filters[1].id:match("^explicit"))
			assert.are.equal("asc", sent[3].sort.price)
			assert.is_true(row.byPrice)
			assert.are.equal(0, #row.results)
			runCallback("OnFrame")
		end)

		it("ranks the versions of a jewel by the passives they open up, then finds copies of one", function()
			local count = #sent
			main.api.authToken = nil
			search.league = nil
			row.kind = "From Nothing"
			search:Search({ row })
			run()
			-- That much works without the trade site
			assert.are.equal(count, #sent)
			local options = row.options
			assert.is_true(#options > 30)
			for index = 2, #options do
				assert.is_true(options[index - 1].order >= options[index].order)
			end
			local best, passives = options[1], 0
			assert.is_true(best.gain.score > 0)
			local calcFunc, base = build.calcsTab:GetMiscCalculator()
			local inRadius = build.spec.tree.keystoneMap[best.key].nodesInRadius[1]
			for node in pairs(best.nodes) do
				passives = passives + 1
				assert.is_truthy(inRadius[node.id])
				assert.is_nil(build.spec.allocNodes[node.id])
			end
			assert.is_true(passives >= 1 and passives <= 5)
			assert.are.equal(best.gain.score, search:Measure(base, calcFunc({ repSlotName = row.slotName, repItem = best.item, addNodes = best.nodes })).score)
			build.upgradesTab:OpenRow(row)
			runCallback("OnFrame")

			main.api.authToken, search.league = "token", "Test League"
			requests.FetchResults = function(_, _, _, callback)
				callback({ copy("From Nothing", "Passives in radius of " .. best.key .. " can be Allocated without being connected to your tree", "x", 1) })
			end
			search.budget = 5
			search:PickOption(row, best)
			run()
			local query = sent[#sent].query
			assert.are.equal(best.entry.id, query.stats[1].filters[1].id)
			assert.are.equal(5, query.filters.trade_filters.filters.price.max)
			local found = search:GetBetter(row, "PRICE")
			assert.are.equal(1, #found)
			assert.is_true(math.abs(found[1].gain.score - best.gain.score) < 0.01)
			search:PickOption(row, nil)
			assert.are.equal(options, row.options)
			assert.is_nil(row.results)

			-- With a copy on, versions are still compared to what the character really has
			search:PickOption(row, best)
			run()
			search:TryOn(row, row.results[1])
			build.spec.allocNodes[socket.nodeId] = build.spec.nodes[socket.nodeId]
			build.calcsTab:BuildOutput()
			search:PickOption(row, nil)
			search:Search({ row })
			run()
			assert.is_true(math.abs(row.options[1].gain.score - best.gain.score) < 0.01)
		end)

		describe("that are timeless", function()
			local timelessSocket, notables

			local function timeless(name, seed, conqueror, extra)
				local line = name == "Heroic Tragedy" and "Remembrancing %d songworthy deeds by the line of %s\nPassives in radius are Conquered by the Kalguur" or "Glorifying the defilement of %d souls in tribute to %s\nPassives in radius are Conquered by the Abyssals"
				return { item_string = "Rarity: UNIQUE\n" .. name .. "\nTimeless Jewel\nLimited to: 1 Historic\nRadius: Very Large\nImplicits: 0\n" .. line:format(seed, conqueror) .. "\nHistoric" .. (extra or ""), amount = 1, currency = "exalted", priceType = "~b/o", trader = "x", weight = "1", id = tostring(seed) }
			end

			local function rank(name)
				row.kind, row.option, row.options = name, nil, nil
				search:Search({ row })
				run()
				return row.options
			end

			before_each(function()
				-- With real paths, so that they stay when the tree is rebuilt
				timelessSocket = build.itemsTab.sockets[60735]
				build.spec:AllocNode(build.spec.nodes[60735])
				notables = { }
				for _, node in pairsSortByKey(build.spec.nodes[60735].nodesInRadius[4]) do
					if #notables < 4 and node.type == "Notable" and not node.ascendancyName then
						build.spec:AllocNode(build.spec.nodes[node.id])
						table.insert(notables, node.id)
					end
				end
				build.spec:BuildAllDependsAndPaths()
				-- The first time the level follows the passives, the second time the default attack follows the level
				for _ = 1, 2 do
					build.buildFlag = true
					runCallback("OnFrame")
				end
				row = getRow(timelessSocket.slotName)
				assert.is_truthy(row)
			end)

			it("ranks the numbers by what they turn the character's notables into", function()
				main.api.authToken = nil
				local options = rank("Heroic Tragedy")
				assert.is_true(options[1].isAny)
				assert.is_true(#options > 20)
				assert.is_true(#row.optionsInfo.notables >= 4)
				for index = 3, #options do
					assert.is_true(options[index - 1].gain.score >= options[index].gain.score)
				end
				assert.is_true(options[2].gain.score > 0)
				-- All numbers of a line do the same
				for _, seed in ipairs(options[2].seeds) do
					local item = new("Item"):Item(timeless("Heroic Tragedy", seed, "Olroth").item_string)
					local calcFunc, base = search:GetCalculator(row)
					assert.is_true(math.abs(search:GetGain(row, item, calcFunc, base).score - options[2].gain.score) < 0.01)
				end
				build.upgradesTab:OpenRow(row)
				runCallback("OnFrame")
				build.upgradesTab:AddOptionTooltip(options[2])
			end)

			it("counts the same as when the jewel is really in the socket, and when it's taken out", function()
				for _, offer in ipairs({ timeless("Heroic Tragedy", 5998, "Medved"), timeless("Undying Hate", 15340, "Amanamu", "\nOne Conquered Notable Passive Skill becomes Twisted Steel") }) do
					local calcFunc, base = search:GetCalculator(row)
					local before = search:GetGain(row, new("Item"):Item(offer.item_string), calcFunc, base)
					search:TryOn(row, offer)
					runCallback("OnFrame")
					local _, output = build.calcsTab:GetMiscCalculator()
					assert.is_true(math.abs(before.newDPS - data.powerStatList.GetFromOutput(output, { stat = "FullDPS" }, true)) < 0.01)
					-- The comparison is still with the empty socket
					local _, worn = search:GetCalculator(row)
					assert.are.equal(base.TotalEHP, worn.TotalEHP)
					assert.are.equal(base.CombinedDPS, worn.CombinedDPS)
					assert.are.equal(base.Life, worn.Life)
					assert.are.equal(base.Mana, worn.Mana)
					local after = search:Measure(worn, output)
					assert.is_true(math.abs(after.pool - before.pool) < 0.01)
					search:PutBack(row)
					runCallback("OnFrame")
				end
			end)

			it("looks for the picked number and the next best ones, of any name", function()
				local options = rank("Undying Hate")
				requests.FetchResults = function(_, _, _, callback)
					callback({ timeless("Undying Hate", options[2].seeds[1], "Kurgal"), timeless("Undying Hate", options[#options].seeds[1], "Ulaman") })
				end
				search:PickOption(row, options[2])
				run()
				local group = sent[#sent].query.stats[1]
				assert.are.equal("count", group.type)
				assert.are.equal(1, group.value.min)
				assert.is_true(#group.filters <= 24 and #group.filters >= 20)
				local ids = { }
				for index = 1, 5 do
					ids[group.filters[index].id] = true
					assert.are.same({ min = options[2].seeds[1], max = options[2].seeds[1] }, group.filters[index].value)
				end
				for index = 24, 28 do
					assert.is_true(ids["explicit.stat_3418580811|" .. index])
				end
				local found = search:GetBetter(row, "GAIN")
				assert.are.equal(2, #found)
				if not row.optionsInfo.leader then
					assert.is_true(math.abs(found[1].gain.score - options[2].gain.score) < 0.01)
				end
				search:PickOption(row, options[1])
				run()
				assert.are.equal(0, #sent[#sent].query.stats[1].filters)
			end)

			it("counts passives that can still be taken when asked to", function()
				local plain = rank("Heroic Tragedy")[2].gain.score
				row.takeMore = true
				local options = rank("Heroic Tragedy")
				local best = options[2]
				assert.is_true(best.gain.score >= plain)
				assert.is_truthy(best.text:find("Take ", 1, true))
				local take, points = row.optionsInfo.getTake(best.seeds[1]), 0
				for node in pairs(take) do
					points = points + 1
					assert.is_nil(build.spec.allocNodes[node.id])
				end
				assert.is_true(points > 0 and points <= 5)
				build.upgradesTab:OpenRow(row)
				runCallback("OnFrame")
				build.upgradesTab:AddOptionTooltip(best)
				-- Really taking them and wearing it gives the same
				local calcFunc, base = search:GetCalculator(row)
				row.option = best
				local expected = search:GetGain(row, best.item, calcFunc, base)
				assert.is_true(math.abs(expected.score - best.gain.score) < 0.01)
				for node in pairs(take) do
					build.spec:AllocNode(node)
				end
				search:TryOn(row, { item_string = best.item.raw })
				-- Keeps the level, which the default attack depends on
				build.characterLevelAutoMode = false
				runCallback("OnFrame")
				local _, output = build.calcsTab:GetMiscCalculator()
				assert.is_true(math.abs(search:Measure(base, output).newDPS - expected.newDPS) < 0.01)
			end)

			it("only lists numbers that give what was asked for", function()
				rank("Heroic Tragedy")
				local name = row.optionsInfo.pool[1].name
				row.wanted = { [name] = 2 }
				local options = rank("Heroic Tragedy")
				assert.is_true(#options > 1)
				assert.is_true(row.optionsInfo.total > 0 and row.optionsInfo.total < 7901)
				for index = 2, #options do
					local count = 0
					for _, notable in ipairs(options[index].notables) do
						count = count + (notable.to.dn == name and 1 or 0)
					end
					assert.is_true(count >= 2)
				end
				row.wanted = { [name] = 20 }
				assert.are.equal(0, #rank("Heroic Tragedy"))
				row.wanted = nil
			end)

			it("uses the name that was picked", function()
				rank("Heroic Tragedy")
				for _, name in ipairs(row.optionsInfo.names) do
					row.leaderKey = name.key
					local options = rank("Heroic Tragedy")
					assert.are.equal(name.key, options[2].leaderKey)
					assert.is_truthy(options[2].item.raw:find(name.key, 1, true))
					assert.are.equal(1, #options[2].entries)
					assert.is_truthy(name.keystone.dn)
				end
				row.leaderKey = nil
			end)

			it("shows the numbers as a chart, a list and stats, and looks for several at once", function()
				local tab = build.upgradesTab
				tab:OpenRow(row)
				build.viewMode = "UPGRADES"
				rank("Heroic Tragedy")
				local view = tab.timeless
				for _, mode in ipairs({ "LIST", "STATS", "CHART" }) do
					tab.controls["timeless" .. mode].onClick()
					runCallback("OnFrame")
					assert.is_true(view:IsShown())
				end
				local options = view:GetOptions()
				assert.are.equal(#options, #view.dots)
				assert.are.same({ options[1] }, view:GetPicked())
				view:Pick(options[3], true)
				assert.are.same({ options[1], options[3] }, view:GetPicked())
				runCallback("OnFrame")
				tab.controls.timelessPrices.onClick()
				run()
				local wanted = { }
				for _, filter in ipairs(sent[#sent].query.stats[1].filters) do
					wanted[filter.value.min] = true
				end
				assert.is_true(wanted[options[1].seeds[1]])
				assert.is_true(wanted[options[3].seeds[1]])
				assert.is_nil(wanted[options[2].seeds[1]])
				search:PickOption(row, nil)
				runCallback("OnFrame")
				-- A box around everything
				view:PickBox(-10000, -10000, 10000, 10000)
				assert.are.equal(#options, #view:GetPicked())
				view:Pick(options[2])
				assert.are.same({ options[2] }, view:GetPicked())
				-- Trying one on keeps the list
				tab.controls.timelessTry.onClick()
				runCallback("OnFrame")
				runCallback("OnFrame")
				assert.is_true(view:IsWorn(options[2]))
				assert.are.equal(build.outputRevision, row.optionsRevision)
				search:PutBack(row)
				view:Want(row.optionsInfo.pool[1].name, 1)
				run()
				assert.are.equal(1, row.wanted[row.optionsInfo.pool[1].name])
				view:Want(row.optionsInfo.pool[1].name, -1)
				run()
				assert.is_nil(row.wanted)
			end)

			it("opens from the button on the tree", function()
				build.viewMode = "TREE"
				build.treeTab.controls.findTimelessJewel.onClick()
				assert.are.equal("UPGRADES", build.viewMode)
				assert.are.equal("Heroic Tragedy", build.upgradesTab.row.kind)
				runCallback("OnFrame")
				build.upgradesTab.controls.advanced.onClick()
				assert.is_truthy(main.popups[1].controls.searchButton)
				main:ClosePopup()
			end)

			it("doesn't offer a second one for another socket", function()
				search:TryOn(row, timeless("Heroic Tragedy", 5998, "Medved"))
				build.spec.allocNodes[socket.nodeId] = build.spec.nodes[socket.nodeId]
				local other = getRow(socket.slotName)
				if other ~= row then
					other.kind = "Undying Hate"
					assert.are.equal(row, search:GetOtherSocket(other))
				end
			end)
		end)

		it("only counts passives that connect to the other class for Split Personality", function()
			row.kind = "Split Personality"
			search:Search({ row })
			run()
			local own = 0
			for _, option in ipairs(row.options) do
				if option.nodes then
					local start = build.spec.nodes[build.spec.tree.classStartNodeNameMap[option.key]]
					local reached, count = { [start.id] = true }, 0
					for _ = 1, 10 do
						for node in pairs(option.nodes) do
							for _, other in ipairs(node.linked) do
								reached[node.id] = reached[node.id] or reached[other.id]
							end
						end
					end
					for node in pairs(option.nodes) do
						count = count + 1
						assert.is_true(reached[node.id])
					end
					assert.is_true(count <= 10)
				else
					own = own + 1
				end
			end
			assert.is_true(own <= 1)
		end)

		it("knows that The Adorned helps corrupted magic jewels", function()
			local other
			for nodeId, slot in pairsSortByKey(build.itemsTab.sockets) do
				if slot ~= socket and not other and build.spec.nodes[nodeId] then
					other = slot
				end
			end
			build.spec.allocNodes[other.nodeId] = build.spec.nodes[other.nodeId]
			local item = new("Item"):Item("Rarity: MAGIC\nBig Diamond\nDiamond\nImplicits: 0\n100% increased Attack Damage\nCorrupted")
			build.itemsTab:AddItem(item, true)
			build.itemsTab:PopulateSlots()
			other:SetSelItemId(item.id)
			-- Equipping rebuilds the tree, which drops sockets without a path to them
			build.spec.allocNodes[socket.nodeId] = build.spec.nodes[socket.nodeId]
			build.spec.allocNodes[other.nodeId] = build.spec.nodes[other.nodeId]
			build.calcsTab:BuildOutput()
			row.kind = "The Adorned"
			search:Search({ row })
			run()
			assert.are.equal("explicit.stat_461663422", sent[1].query.stats[1].filters[1].id)
			assert.is_true(sent[1].query.stats[1].filters[1].value.weight > 0)
		end)

		it("looks for a better copy of the one that's worn, and never for a second one", function()
			local other
			for nodeId, slot in pairsSortByKey(build.itemsTab.sockets) do
				if slot ~= socket and not other and build.spec.nodes[nodeId] then
					other = slot
				end
			end
			build.spec.allocNodes[other.nodeId] = build.spec.nodes[other.nodeId]
			local item = new("Item"):Item(copy("Flesh Crucible", "Zealot's Oath\n20% less Damage", "x", 1).item_string)
			build.itemsTab:AddItem(item, true)
			other.selItemId = item.id
			assert.are.equal("Flesh Crucible", getRow(other.slotName).kind)
			assert.is_nil(search:GetOtherSocket(getRow(other.slotName)))
			row.kind = "Flesh Crucible"
			assert.are.equal(getRow(other.slotName), search:GetOtherSocket(row))
			search:Search({ row })
			run()
			assert.are.equal("FAILED", row.state)
			assert.are.equal(0, #sent)
		end)
	end)

	it("asks to sign in again when the trade site refuses", function()
		requests.PerformSearch = function(_, _, _, _, callback)
			callback(nil, "Response code: 403")
		end
		local row = getRow("Weapon 1")
		search:Search({ row, getRow("Helmet") })
		run()
		assert.are.equal("FAILED", row.state)
		assert.is_truthy(row.errMsg:match("sign in"))
		assert.is_false(search:IsSignedIn())
		assert.are.equal(0, #opened)
		runCallback("OnFrame")
	end)

	it("opens the search in the browser without a sign-in", function()
		main.api.authToken = nil
		local row = getRow("Weapon 1")
		search:Search({ row })
		run()
		assert.are.equal("OPENED", row.state)
		assert.are.equal(0, #sent)
		assert.is_truthy(opened[1]:match("/trade2/search/poe2/Test"))
		runCallback("OnFrame")
	end)

	it("ranks by DPS unless asked otherwise, and tells the totals", function()
		local function measure(dps, pool)
			return search:Measure({ FullDPS = 1000, TotalEHP = 1000 }, { FullDPS = dps, TotalEHP = pool })
		end
		assert.are.equal("DAMAGE", search.focus)
		assert.are.equal(1000, measure(1100, 1000).oldDPS)
		assert.are.equal(1100, measure(1100, 1000).newDPS)
		assert.is_true(measure(1100, 900).score > measure(1050, 1300).score)
		assert.is_true(measure(1000, 1100).score > 0)
		-- However much hit pool it gives
		assert.is_true(measure(990, 3000).score < 0)
		search.focus = "BOTH"
		assert.is_true(measure(990, 3000).score > 0)
	end)

	it("tries results on over several frames, and not again when one is put on", function()
		equip("Rarity: RARE\nMy Bow\nCrude Bow\nImplicits: 0\nAdds 10 to 20 Physical Damage", "Weapon 1")
		local row = getRow("Weapon 1")
		search:Search({ row })
		run()
		local expected = #search:GetBetter(row, "GAIN")
		assert.is_true(expected >= 1)
		row.key, row.better = nil, nil
		local tried, original = 0, search.GetGain
		search.GetGain = function(...)
			tried = tried + 1
			return original(...)
		end
		assert.are.equal(0, #search:GetBetter(row, "GAIN", 0))
		assert.are.equal(1, tried)
		for _ = 1, #row.results do
			search:GetBetter(row, "GAIN", 0)
		end
		assert.are.equal(expected, #search:GetBetter(row, "GAIN", 0))
		assert.are.equal(#row.results, tried)

		search:TryOn(row, row.better[1])
		runCallback("OnFrame")
		assert.are.equal(expected, #search:GetBetter(row, "GAIN", 0))
		assert.are.equal(#row.results, tried)
		-- Any other change to the build does count
		build.buildFlag = true
		runCallback("OnFrame")
		search:GetBetter(row, "GAIN", 0)
		assert.is_true(tried > #row.results)
	end)

	it("remembers the focus and budget with the build", function()
		assert.is_nil(build:SaveDB("code"):match("<Upgrades"))
		search.focus = "BOTH"
		build.upgradesTab.controls.budget:SetText("15", true)
		local xml = build:SaveDB("code")
		loadBuildFromXML(xml, "Upgrades test")
		assert.are.equal("BOTH", build.upgradesTab.search.focus)
		assert.are.equal(15, build.upgradesTab.search.budget)
	end)
end)
