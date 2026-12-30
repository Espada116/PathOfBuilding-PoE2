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

	it("remembers the focus and budget with the build", function()
		assert.is_nil(build:SaveDB("code"):match("<Upgrades"))
		search.focus = "DAMAGE"
		build.upgradesTab.controls.budget:SetText("15", true)
		local xml = build:SaveDB("code")
		loadBuildFromXML(xml, "Upgrades test")
		assert.are.equal("DAMAGE", build.upgradesTab.search.focus)
		assert.are.equal(15, build.upgradesTab.search.budget)
	end)
end)
