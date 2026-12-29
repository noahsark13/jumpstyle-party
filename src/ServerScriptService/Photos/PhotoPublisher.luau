local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Photos).Upload

local BYTES_PER_PIXEL = 4
local Result = Enum.PromptCreatePlatformContentResult

local PhotoPublisher = {}

local busy: { [Player]: boolean } = {}

local function isPicture(pixels: any, side: any): boolean
	if type(side) ~= "number" or side % 1 ~= 0 or side < 1 or side > Config.Side then
		return false
	end
	return type(pixels) == "buffer" and buffer.len(pixels) == side * side * BYTES_PER_PIXEL
end

local function problemFor(result: any): string
	if result == Result.PermissionDenied or result == Result.NoUserInput then
		return "notSubmitted"
	elseif result == Result.ModeratedName then
		return "badName"
	end
	return "uploadFailed"
end

local function prompt(player: Player, pixels: buffer, side: number): (number?, string?)
	local size = Vector2.one * side
	local made, image = pcall(function()
		local new = AssetService:CreateEditableImage({ Size = size })
		new:WritePixelsBuffer(Vector2.zero, size, pixels)
		return new
	end)
	if not made then
		warn(`[Photos] Making the image failed: {image}`)
		return nil, "uploadFailed"
	end
	local ok, result, assetId = pcall(function()
		return AssetService:PromptCreatePlatformContentAsync(player, image, Enum.AssetType.Image)
	end)
	image:Destroy()
	if Config.Log then
		print(`[Photos] {player.UserId} published: {ok} {result} {assetId}`)
	end
	if ok and result == Result.Success and type(assetId) == "number" then
		return assetId, nil
	end
	return nil, if ok then problemFor(result) else "uploadFailed"
end

function PhotoPublisher.publish(player: Player, pixels: any, side: any): (number?, string?)
	if busy[player] then
		return nil, "slow"
	elseif not isPicture(pixels, side) then
		return nil, "uploadFailed"
	end
	busy[player] = true
	local assetId, problem = prompt(player, pixels, side)
	busy[player] = nil
	return assetId, problem
end

return PhotoPublisher
