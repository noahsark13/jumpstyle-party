local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Wear"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestRemote = remotes:WaitForChild("Wear_Request")
local changedRemote = remotes:WaitForChild("Wear_Changed")

local Closet = {}

local pieces: { any } = {}
local listeners: { (message: string?, newest: any?) -> () } = {}
local loaded = false
local sending = false

function Closet.pieces(): { any }
	return pieces
end

function Closet.isLoaded(): boolean
	return loaded
end

function Closet.isSending(): boolean
	return sending
end

function Closet.onChanged(listener: (message: string?, newest: any?) -> ())
	table.insert(listeners, listener)
end

function Closet.request(verb: string, subject: any, index: number?): (boolean, string?)
	if sending then
		return false, Config.Messages.Busy
	end
	sending = true
	local ok, done, message = pcall(function()
		return requestRemote:InvokeServer(verb, subject, index)
	end)
	sending = false
	if not ok then
		warn(`[Wear] {verb} failed: {done}`)
		return false, Config.Messages.Busy
	end
	return done, message
end

changedRemote.OnClientEvent:Connect(function(wear, message: string?)
	local grew = loaded and #wear.pieces > #pieces
	loaded = true
	pieces = wear.pieces
	local newest = if grew then pieces[#pieces] else nil
	for _, listener in listeners do
		listener(message, newest)
	end
end)

return Closet
