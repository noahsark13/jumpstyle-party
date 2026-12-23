local AssetService = game:GetService("AssetService")
local CaptureService = game:GetService("CaptureService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local PhotoNotice = require(script.Parent.PhotoNotice)
local PhotoPaper = require(script.Parent.PhotoPaper)

local Upload = Config.Upload

local player = Players.LocalPlayer
local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Request")

local PhotoUploader = {}

local allowed = false
local busy = false
local savedContent: string? = nil

local function log(text: string)
	if Upload.Log then
		print(`[Photos] {text}`)
	end
end

local function waitUntil(isDone: () -> boolean, seconds: number)
	local giveUpAt = os.clock() + seconds
	while not isDone() and os.clock() < giveUpAt do
		task.wait()
	end
end

local function isAllowed(): boolean
	if not allowed then
		local ok, answer = pcall(function()
			return CaptureService:PromptCaptureGalleryPermissionAsync(Enum.CaptureGalleryPermission.ReadAndUpload)
		end)
		log(`permission: {ok} {answer}`)
		allowed = ok and answer == true
	end
	return allowed
end

local function keep(capture: ScreenshotCapture): (string?, string?)
	local kept: boolean? = nil
	savedContent = nil
	local ok, problem = pcall(function()
		CaptureService:PromptSaveCapturesToGallery({ capture }, function(results)
			kept = results[capture] == true
		end)
	end)
	if not ok then
		log(`save prompt failed: {problem}`)
		return nil, "uploadFailed"
	end
	waitUntil(function()
		return kept ~= nil
	end, Upload.AnswerSeconds)
	if not kept then
		return nil, "notKept"
	end
	waitUntil(function()
		return savedContent ~= nil
	end, Upload.CaptureSeconds)
	return savedContent, if savedContent then nil else "uploadFailed"
end

local function readSquare(content: string): (buffer?, number)
	local ok, pixels, side = pcall(function()
		local full = AssetService:CreateEditableImageAsync(Content.fromUri(content))
		local shortest = math.min(full.Size.X, full.Size.Y)
		local wanted = math.min(Upload.Side, shortest)
		local size = Vector2.one * wanted
		local square = AssetService:CreateEditableImage({ Size = size })
		square:DrawImageTransformed(size / 2, Vector2.one * (wanted / shortest), 0, full, {
			CombineType = Enum.ImageCombineType.Overwrite,
		})
		local read = square:ReadPixelsBuffer(Vector2.zero, size)
		full:Destroy()
		square:Destroy()
		return read, wanted
	end)
	if not ok then
		log(`reading the screenshot failed: {pixels}`)
		return nil, 0
	end
	return pixels, side
end

local function publish(id: string): string?
	waitUntil(function()
		return PhotoPaper.captureOf(id) ~= nil
	end, Upload.CaptureSeconds)
	local capture = PhotoPaper.captureOf(id)
	if not capture then
		return "uploadFailed"
	end
	local content, problem = keep(capture)
	if not content then
		return problem
	end
	local pixels, side = readSquare(content)
	if not pixels then
		return "uploadFailed"
	end
	PhotoNotice.say(Config.Text.naming)
	local ok, answer = pcall(request.InvokeServer, request, "Publish", id, { pixels = pixels, side = side })
	if not ok then
		log(`publish failed: {answer}`)
		return "uploadFailed"
	end
	return if answer.ok then nil else answer.key or "slow"
end

local function publishAll(ids: { string }): string
	if not isAllowed() then
		return "uploadDeclined"
	end
	for _, id in ids do
		if PhotoPaper.isUnsaved(id) then
			local problem = publish(id)
			if problem then
				return problem
			end
		end
	end
	return "saved"
end

function PhotoUploader.save(ids: { string })
	if busy or #ids == 0 then
		return
	elseif not player:GetAttribute("PhotoSharing") then
		PhotoNotice.say(Config.Text.noSaving)
		return
	end
	busy = true
	local ok, key = pcall(publishAll, ids)
	busy = false
	if not ok then
		warn(`[Photos] Saving failed: {key}`)
		key = "uploadFailed"
	end
	PhotoNotice.say(Config.Text[key])
end

CaptureService.UserCaptureSaved:Connect(function(content)
	savedContent = tostring(content)
end)

return PhotoUploader
