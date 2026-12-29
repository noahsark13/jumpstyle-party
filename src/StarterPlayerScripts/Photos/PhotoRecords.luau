local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GAP_SECONDS = 0.12
local BUSY_SECONDS = 1

local request = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Request")

local PhotoRecords = {}

local records = {}
local asking: { [string]: boolean } = {}
local nextAt = 0

local function ask(id: string)
	while true do
		local now = os.clock()
		local at = math.max(now, nextAt)
		nextAt = at + GAP_SECONDS
		if at > now then
			task.wait(at - now)
		end
		local ok, answer = pcall(request.InvokeServer, request, "Get", id)
		if ok and not answer.busy then
			return answer.photo
		end
		task.wait(BUSY_SECONDS)
	end
end

function PhotoRecords.get(id: string)
	while asking[id] do
		task.wait()
	end
	if not records[id] then
		asking[id] = true
		records[id] = ask(id)
		asking[id] = nil
	end
	return records[id]
end

function PhotoRecords.setBack(id: string, back: { any }?)
	if records[id] then
		records[id].back = back
	end
end

return PhotoRecords
