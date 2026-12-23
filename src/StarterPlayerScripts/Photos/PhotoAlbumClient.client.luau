local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local PhotoAlbum = require(script.Parent.PhotoAlbum)
local PhotoNotice = require(script.Parent.PhotoNotice)
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoViewer = require(script.Parent.PhotoViewer)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local eventRemote = remotes:WaitForChild("Photo_Event")
local request = remotes:WaitForChild("Photo_Request")

local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("PhotoItem") ~= "Photo" then
		return
	end
	local activated = tool.Activated:Connect(function()
		if PhotoViewer.isOpen() then
			PhotoViewer.close()
		else
			PhotoViewer.open(tool:GetAttribute("PhotoId"), { kind = "Album" })
		end
	end)
	tool.AncestryChanged:Once(function()
		activated:Disconnect()
	end)
end

local function watch(character: Model)
	character.ChildAdded:Connect(watchTool)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
end

eventRemote.OnClientEvent:Connect(function(packet)
	if packet.kind == "Album" then
		PhotoAlbum.setIds(packet.ids)
	elseif packet.kind == "Image" then
		PhotoPaper.setImage(packet.id, packet.image, Config.Fetch.FirstDelay)
	elseif packet.kind == "Notice" then
		PhotoNotice.say(Config.Text[packet.key])
	elseif packet.kind == "Wait" then
		local minutes = math.ceil(packet.seconds / 60)
		PhotoNotice.say(`You can take another free camera in {minutes} {if minutes == 1 then "minute" else "minutes"}`)
	elseif packet.kind == "Shot" and packet.userId == player.UserId then
		PhotoNotice.say(Config.Text.shot)
	elseif packet.kind == "Got" then
		PhotoNotice.say(`{packet.name} shared a photo with you, it's in your album`)
	end
end)

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end

local answer = request:InvokeServer("Album")
if answer.ok then
	PhotoAlbum.setIds(answer.ids)
end
