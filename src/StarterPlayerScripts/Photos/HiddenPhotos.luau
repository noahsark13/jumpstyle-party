local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockedUsers = require(script.Parent.Parent:WaitForChild("Profiles"):WaitForChild("BlockedUsers"))

local PREFIX = "P_"

local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Report_Request")
local HiddenPhotos = {}

local hidden: { [string]: boolean } = {}

function HiddenPhotos.has(id: string, by: number?): boolean
	return hidden[PREFIX .. id] == true or BlockedUsers.has(by)
end

function HiddenPhotos.report(id: string): (boolean, string?)
	local ok, answer = pcall(request.InvokeServer, request, "Photo", id)
	if not ok then
		return false, nil
	elseif answer.ok then
		hidden[PREFIX .. id] = true
	end
	return answer.ok, answer.message
end

task.spawn(function()
	local ok, answer = pcall(request.InvokeServer, request, "Hidden")
	if ok and answer.ok then
		for _, key in answer.keys do
			hidden[key] = true
		end
	end
end)

return HiddenPhotos
