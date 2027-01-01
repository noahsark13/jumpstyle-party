local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AssetRetry"))

local tries: { [string]: number } = {}
local dueAt: { [string]: number } = {}
local running = false

local function retryDue()
	while next(dueAt) do
		task.wait(Config.StepSeconds)
		local now = os.clock()
		local batch = {}
		for id, due in dueAt do
			if due <= now and #batch < Config.AtOnce then
				table.insert(batch, id)
			end
		end
		for _, id in batch do
			dueAt[id] = nil
		end
		if #batch > 0 then
			ContentProvider:PreloadAsync(batch)
		end
	end
	running = false
end

ContentProvider.AssetFetchFailed:Connect(function(assetId)
	local id = tostring(assetId)
	if dueAt[id] then
		return
	end
	local try = (tries[id] or 0) + 1
	local wait = Config.WaitSeconds[try]
	if not wait then
		return
	end
	tries[id] = try
	dueAt[id] = os.clock() + wait
	if not running then
		running = true
		task.spawn(retryDue)
	end
end)
