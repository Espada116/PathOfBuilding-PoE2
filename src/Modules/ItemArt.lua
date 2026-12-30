-- Path of Building
--
-- Module: Item Art
-- Pictures of items, runes, gems and passives, for pages that show a whole character.
--
local m_floor = math.floor
local m_min = math.min

local files = LoadModule("Data/ItemArt")

-- Knows the icons of skills
local tooltip = new("Tooltip"):Tooltip()

local ItemArt = { }

local images = { }
local function getImage(name)
	if not images[name] then
		local image = { handle = NewImageHandle() }
		image.handle:Load("Assets/ItemArt/" .. name .. ".png", "CLAMP")
		images[name] = image
	end
	local image = images[name]
	if not image.width or image.width == 0 then
		image.width, image.height = image.handle:ImageSize()
	end
	return image
end

--- The picture file of an item, or nil if there is none
---@param item Item
---@return string?
function ItemArt.GetFile(item)
	local base = item.base
	return (item.rarity == "UNIQUE" or item.rarity == "RELIC") and item.title and files.uniques[item.title] or base and files.bases[base.id]
end

-- Draws an image as large as fits in the middle of a box
local function drawFitted(image, x, y, width, height)
	if image.width == 0 or image.height == 0 then
		return
	end
	local scale = m_min(width / image.width, height / image.height)
	local imageWidth, imageHeight = image.width * scale, image.height * scale
	DrawImage(image.handle, m_floor(x + (width - imageWidth) / 2), m_floor(y + (height - imageHeight) / 2), imageWidth, imageHeight)
end

---@return boolean @Whether there was a picture to draw
function ItemArt.DrawItem(item, x, y, width, height)
	local file = ItemArt.GetFile(item)
	if not file then
		return false
	end
	SetDrawColor(1, 1, 1)
	drawFitted(getImage(file), x, y, width, height)
	return true
end

local function drawSquare(file, sheet, index, x, y, size)
	if not index then
		return false
	end
	local column, row = index % sheet.columns, m_floor(index / sheet.columns)
	SetDrawColor(1, 1, 1)
	DrawImage(getImage(file).handle, x, y, size, size, column / sheet.columns, row / sheet.rows, (column + 1) / sheet.columns, (row + 1) / sheet.rows)
	return true
end

---@param name string @Name of a rune or soul core
function ItemArt.DrawRune(name, x, y, size)
	return drawSquare("runes", files.runes, files.runes[name], x, y, size)
end

--- Draws the icon of a skill, or the gem itself for supports
function ItemArt.DrawGem(gemInstance, x, y, size)
	local gemData = gemInstance.gemData
	if gemData and drawSquare("support_gems", files.supports, files.supports[gemData.gameId], x, y, size) then
		return true
	end
	local grantedEffect = gemInstance.grantedEffect or gemData and gemData.grantedEffect
	local icon = grantedEffect and grantedEffect.icon ~= "" and grantedEffect.icon and tooltip:GetSkillAsset(grantedEffect.icon)
	if not icon or not icon.found then
		return false
	end
	SetDrawColor(1, 1, 1)
	DrawImage(icon.handle, x, y, size, size, unpack(icon))
	return true
end

--- Draws one of the pictures of the passive tree
function ItemArt.DrawTreeAsset(asset, x, y, size)
	if not asset or not asset.found then
		return false
	end
	SetDrawColor(1, 1, 1)
	if asset[2] then
		DrawImage(asset.handle, x, y, size, size, asset[1], asset[2], asset[3], asset[4], asset[5] or 1)
	else
		DrawImage(asset.handle, x, y, size, size, asset[1])
	end
	return true
end

--- Draws the face from the art of a class
---@param face number[]? @Its middle, in 300ths of the art
function ItemArt.DrawPortrait(asset, face, x, y, size)
	if not asset or not asset.found or not face then
		return false
	end
	local left, top, right, bottom = (face[1] - 44) / 300, (face[2] - 24) / 300, (face[1] + 44) / 300, (face[2] + 64) / 300
	SetDrawColor(1, 1, 1)
	if asset[2] then
		local width, height = asset[3] - asset[1], asset[4] - asset[2]
		DrawImage(asset.handle, x, y, size, size, asset[1] + left * width, asset[2] + top * height, asset[1] + right * width, asset[2] + bottom * height, asset[5] or 1)
	else
		DrawImage(asset.handle, x, y, size, size, left, top, right, bottom, asset[1])
	end
	return true
end

--- Draws a passive the way the tree shows it, in its frame
function ItemArt.DrawPassive(tree, node, x, y, size)
	local inset = m_floor(size * 0.17)
	ItemArt.DrawTreeAsset(node.icon and tree:GetAssetByName(node.icon), x + inset, y + inset, size - inset * 2)
	ItemArt.DrawTreeAsset(node.overlay and node.overlay.alloc and tree:GetAssetByName(node.overlay.alloc), x, y, size)
end

return ItemArt
