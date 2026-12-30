describe("Size of everything", function()
	it("grows with the window, but never below what the system uses", function()
		assert.are.equal(100, main:GetFittingScale(1280, 720, 100))
		assert.are.equal(100, main:GetFittingScale(1920, 1009, 100))
		assert.are.equal(125, main:GetFittingScale(2545, 1382, 100))
		assert.are.equal(200, main:GetFittingScale(3840, 2090, 150))
		assert.are.equal(125, main:GetFittingScale(1600, 900, 125))
		-- A narrow or very wide window goes by the side that is short of room
		assert.are.equal(100, main:GetFittingScale(1200, 2000, 100))
		assert.are.equal(125, main:GetFittingScale(5120, 1400, 100))
	end)

	it("only uses it when no size is picked", function()
		-- What the app itself sees, not this file's own copy
		local app, percent = getfenv(main.UpdateScale), 0
		local set, getSize, getScale = app.SetDPIScaleOverridePercent, app.GetScreenSize, app.GetScreenScale
		app.SetDPIScaleOverridePercent = function(value) percent = value end
		app.GetScreenSize = function() return 2545, 1382 end
		app.GetScreenScale = function() return percent == 0 and 1 or percent / 100 end
		local picked = main.dpiScaleOverridePercent
		local results = { }
		for _, choice in ipairs({ 0, 100, 0 }) do
			main.dpiScaleOverridePercent = choice
			main:UpdateScale()
			table.insert(results, percent)
		end
		main.dpiScaleOverridePercent, main.scaledWidth = picked, nil
		app.SetDPIScaleOverridePercent, app.GetScreenSize, app.GetScreenScale = set, getSize, getScale
		assert.are.same({ 125, 100, 125 }, results)
	end)
end)
