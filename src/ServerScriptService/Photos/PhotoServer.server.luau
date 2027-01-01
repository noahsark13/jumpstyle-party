local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Albums = require(script.Parent.Albums)
local BackText = require(script.Parent.BackText)
local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.Photos)
local Grants = require(ServerScriptService.Shop.Grants)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local PhotoLooks = require(ReplicatedStorage.Config.PhotoLooks)
local PhotoPublisher = require(script.Parent.PhotoPublisher)
local PlayerText = require(ServerScriptService.Profiles.PlayerText)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)
local ReportConfig = require(ReplicatedStorage.Config.Reports)
local Reports = require(ServerScriptService.Profiles.Reports)
local Snapshot = require(script.Parent.Snapshot)
local Wall = require(script.Parent.Wall)

local Disposable = Config.Disposable
local Permanent = Config.Permanent

local CAMERA_PRODUCT = "Camera"
local LOAD_STEP = 0.5
local PERMANENT_KEY = "PermanentCamera"

type Camera = { kind: string, id: number, look: string?, shots: number?, away: boolean?, tool: Tool? }

type Bag = {
	cameras: { Camera },
	lastId: number,
	loaded: boolean,
	wantedLook: string?,
	gifted: boolean,
	listening: boolean,
	heldTool: Tool?,
	pinnedAt: number,
	shotAt: number,
	windowStart: number,
	requests: number,
	shared: { [number]: number },
	writing: boolean,
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("Photo_Action")
local eventRemote = remotes:WaitForChild("Photo_Event")

local requestRemote = remotes:WaitForChild("Photo_Request")
local board = Workspace:WaitForChild("Club"):WaitForChild("PhotoWall"):WaitForChild("Board")

local bags: { [Player]: Bag } = {}

local function notify(player: Player, key: string)
	eventRemote:FireClient(player, { kind = "Notice", key = key })
end

local function makeTool(player: Player, name: string, tip: string, item: string): Tool?
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.ToolTip = tip
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool:SetAttribute("PhotoItem", item)
	tool.Parent = backpack
	return tool
end

local function isCarried(player: Player, tool: Tool?): boolean
	if not tool then
		return false
	end
	local parent = tool.Parent
	return parent ~= nil and (parent == player.Character or parent == player:FindFirstChildOfClass("Backpack"))
end

local function publishCameras(player: Player, bag: Bag)
	local list = {}
	for _, camera in bag.cameras do
		table.insert(list, { id = camera.id, look = camera.look, shots = camera.shots, out = not camera.away })
	end
	player:SetAttribute("Cameras", HttpService:JSONEncode(list))
end

local function addCamera(bag: Bag, kind: string, look: string?, shots: number?, away: boolean?)
	bag.lastId += 1
	table.insert(bag.cameras, { kind = kind, id = bag.lastId, look = look, shots = shots, away = away })
end

local function pack(player: Player)
	local bag = bags[player]
	if not bag then
		return
	end
	for _, camera in bag.cameras do
		if not camera.away and not isCarried(player, camera.tool) then
			local kind = Config[camera.kind]
			local name = if camera.look then `{PhotoLooks.Looks[camera.look].Name} Camera` else kind.Name
			local tool = makeTool(player, name, kind.Tip, "Camera")
			camera.tool = tool
			if tool then
				tool:SetAttribute("Shots", camera.shots)
				tool:SetAttribute("Look", camera.look)
			end
		end
	end
	publishCameras(player, bag)
end

local function heldCamera(player: Player, bag: Bag): Camera?
	for _, camera in bag.cameras do
		if camera.tool and camera.tool.Parent == player.Character then
			return camera
		end
	end
	return nil
end

local function sendAlbum(player: Player)
	eventRemote:FireClient(player, { kind = "Album", ids = Albums.ids(player) })
end

local function stow(camera: Camera)
	camera.away = true
	if camera.tool then
		camera.tool:Destroy()
		camera.tool = nil
	end
end

local function hasPermanent(bag: Bag): boolean
	for _, camera in bag.cameras do
		if camera.kind == "Permanent" then
			return true
		end
	end
	return false
end

local function own(player: Player, isNew: boolean?)
	local bag = bags[player]
	if bag and not hasPermanent(bag) then
		local party = Profiles.partyOf(player)
		if isNew and party then
			party.away[PERMANENT_KEY] = true
		end
		addCamera(bag, "Permanent", nil, nil, party and party.away[PERMANENT_KEY])
		pack(player)
	end
end

local function whyNot(bag: Bag): string?
	return if hasPermanent(bag) then "hasFilm" else nil
end

local function saveCameras(player: Player, bag: Bag)
	if not bag.loaded then
		return
	end
	local saved = {}
	for _, camera in bag.cameras do
		if camera.look and camera.shots and camera.shots > 0 then
			table.insert(saved, { look = camera.look, shots = camera.shots, away = camera.away })
		end
	end
	Profiles.setCameras(player, saved)
end

local function handOver(player: Player, bag: Bag, look: string, away: boolean?)
	addCamera(bag, "Disposable", look, Disposable.Shots, away)
	pack(player)
	saveCameras(player, bag)
end

local function welcome(player: Player, bag: Bag)
	if bag.gifted and bag.listening then
		bag.gifted = false
		notify(player, "gift")
	end
end

local function isForSale(look: any): boolean
	return type(look) == "string" and table.find(PhotoLooks.Disposable, look) ~= nil
end

local function buyDisposable(player: Player, bag: Bag, look: any)
	if not isForSale(look) then
		return
	end
	local problem = whyNot(bag)
	if problem then
		notify(player, problem)
	elseif not Cash.canAfford(player, Disposable.Price) or not Cash.spend(player, Disposable.Price, CAMERA_PRODUCT) then
		notify(player, "cantAfford")
	else
		handOver(player, bag, look, true)
		notify(player, "took")
	end
end

local function askForDisposable(player: Player, bag: Bag, look: any)
	if not isForSale(look) or not bag.loaded then
		return
	end
	local problem = whyNot(bag)
	if problem then
		notify(player, problem)
	else
		bag.wantedLook = look
		Purchases.prompt(player, CAMERA_PRODUCT)
	end
end

local function deliverDisposable(player: Player): boolean
	local bag = bags[player]
	if not bag or not bag.loaded then
		return false
	end
	handOver(player, bag, bag.wantedLook or PhotoLooks.Starter, true)
	notify(player, "took")
	return true
end

local function loadCameras(player: Player, bag: Bag)
	while bags[player] == bag and not Profiles.isLoaded(player) do
		task.wait(LOAD_STEP)
	end
	local saved = Profiles.camerasOf(player)
	if bags[player] ~= bag or not saved then
		return
	end
	for _, camera in saved do
		if isForSale(camera.look) and type(camera.shots) == "number" then
			local shots = math.clamp(math.floor(camera.shots), 1, Disposable.Shots)
			addCamera(bag, "Disposable", camera.look, shots, camera.away == true or nil)
		end
	end
	bag.loaded = true
	local party = Profiles.partyOf(player)
	for _, camera in bag.cameras do
		if camera.kind == "Permanent" and party and party.away[PERMANENT_KEY] then
			stow(camera)
		end
	end
	pack(player)
	LoadGate.done(player, "Cameras")
	if Profiles.claimCameraGift(player) then
		handOver(player, bag, PhotoLooks.Starter)
		bag.gifted = true
		welcome(player, bag)
	end
end

local function carry(player: Player, bag: Bag, id: any)
	local party = Profiles.partyOf(player)
	local wanted: Camera? = nil
	for _, camera in bag.cameras do
		if camera.id == id then
			wanted = camera
		end
	end
	if not wanted or not party or not bag.loaded or wanted.shots == 0 then
		return
	elseif wanted.away then
		wanted.away = nil
	else
		stow(wanted)
	end
	if wanted.kind == "Permanent" then
		party.away[PERMANENT_KEY] = wanted.away
	end
	pack(player)
	saveCameras(player, bag)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and wanted.tool then
		humanoid:EquipTool(wanted.tool)
	end
end

local function buyPermanent(player: Player)
	local bag = bags[player]
	if not bag then
		return
	elseif hasPermanent(bag) then
		notify(player, "owned")
	elseif Permanent.PassId == 0 and RunService:IsStudio() then
		own(player, true)
	elseif Permanent.PassId == 0 then
		notify(player, "notOnSale")
	else
		MarketplaceService:PromptGamePassPurchase(player, Permanent.PassId)
	end
end

local function useShot(player: Player, bag: Bag, camera: Camera)
	if not camera.shots then
		return
	end
	camera.shots -= 1
	saveCameras(player, bag)
	if camera.tool then
		camera.tool:SetAttribute("Shots", camera.shots)
	end
	publishCameras(player, bag)
	if camera.shots > 0 then
		return
	end
	task.delay(Disposable.EmptySeconds, function()
		local index = table.find(bag.cameras, camera)
		if bags[player] ~= bag or not index then
			return
		end
		table.remove(bag.cameras, index)
		if camera.tool then
			camera.tool:Destroy()
		end
		publishCameras(player, bag)
		notify(player, "empty")
	end)
end

local function putAway(bag: Bag, id: string?): boolean
	local tool = bag.heldTool
	if not tool or (id and tool:GetAttribute("PhotoId") ~= id) then
		return false
	end
	bag.heldTool = nil
	tool:Destroy()
	return true
end

local function hold(player: Player, bag: Bag, id: any)
	if type(id) ~= "string" or putAway(bag, id) or not Albums.get(player, id) then
		return
	end
	putAway(bag)
	local tool = makeTool(player, Config.PhotoName, Config.PhotoTip, "Photo")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if tool then
		tool:SetAttribute("PhotoId", id)
		bag.heldTool = tool
		if humanoid then
			humanoid:EquipTool(tool)
		end
	end
end

local function shoot(player: Player, bag: Bag)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local camera = heldCamera(player, bag)
	if not head or not camera then
		return
	elseif camera.shots == 0 then
		return
	end
	local now = os.clock()
	if now - bag.shotAt < Config.ShotSeconds then
		return
	elseif Albums.isFull(player) then
		notify(player, "full")
		return
	end
	bag.shotAt = now
	local id = HttpService:GenerateGUID(false)
	Albums.add(player, Snapshot.take(id, player))
	useShot(player, bag, camera)
	Profiles.add(player, "PhotosTaken", 1)
	eventRemote:FireAllClients({ kind = "Shot", userId = player.UserId, id = id })
	sendAlbum(player)
end

local function share(player: Player, bag: Bag, id: any, userId: any): (boolean, string)
	local photo = if type(id) == "string" then Albums.get(player, id) else nil
	local target = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not photo then
		return false, Config.Text.shareFailed
	elseif not player:GetAttribute("PhotoSharing") then
		return false, Config.Text.noSaving
	elseif Reports.isRemoved(Reports.photoKey(photo.id)) then
		return false, ReportConfig.Text.cantPost
	elseif not target or not bags[target] then
		return false, Config.Text.shareGone
	elseif not photo.image then
		return false, Config.Text.notSaved
	elseif Albums.get(target, photo.id) then
		return false, Config.Text.shareHave
	elseif not target:GetAttribute("PhotoSharing") then
		return false, Config.Text.shareCant
	elseif Albums.isFull(target) then
		return false, Config.Text.theirsFull
	end
	local sent = bag.shared[target.UserId] or 0
	if sent >= Config.Share.MostPerPlayer then
		return false, Config.Text.shareMost
	end
	bag.shared[target.UserId] = sent + 1
	local copy = table.clone(photo)
	copy.back = nil
	Albums.add(target, copy)
	sendAlbum(target)
	eventRemote:FireClient(target, { kind = "Got", name = player.DisplayName })
	return true, `Sent to {target.DisplayName}`
end

local function bin(player: Player, bag: Bag, id: any)
	if type(id) == "string" and Albums.get(player, id) then
		putAway(bag, id)
		Albums.remove(player, id)
		sendAlbum(player)
	end
end

local function writeOn(player: Player, id: any, raw: any): (boolean, string, { any }?)
	local photo = if type(id) == "string" then Albums.get(player, id) else nil
	if not photo or type(raw) ~= "table" then
		return false, Config.Text.wallGone
	elseif not Snapshot.isKept(photo) then
		return false, Config.Text.notSaved
	elseif #raw > 0 and not (player:GetAttribute("PhotoSharing") and PlayerText.mayWrite(player)) then
		return false, Config.Text.noWriting
	end
	local boxes, problem = BackText.read(player, raw, nil, true)
	if not boxes then
		return false, problem or Config.Text.writeFailed
	elseif not Albums.get(player, id) then
		return false, Config.Text.wallGone
	end
	Albums.setBack(player, id, boxes)
	return true, Config.Text.written, boxes
end

local function write(player: Player, bag: Bag, id: any, raw: any): { [string]: any }
	while bag.writing do
		task.wait()
	end
	bag.writing = true
	local ran, ok, message, back = pcall(writeOn, player, id, raw)
	bag.writing = false
	if not ran then
		warn(`[Photos] Writing failed for {player.UserId}: {ok}`)
		return { ok = false, message = Config.Text.writeFailed }
	end
	return { ok = ok, message = message, back = back }
end

local function pin(player: Player, bag: Bag, id: any, raw: any): (boolean, string, { any }?)
	local photo = if type(id) == "string" then Albums.get(player, id) else nil
	local root = player.Character and player.Character.PrimaryPart
	if not photo then
		return false, Config.Text.wallGone
	elseif not player:GetAttribute("PhotoSharing") then
		return false, Config.Text.noSaving
	elseif Reports.isRemoved(Reports.photoKey(photo.id)) then
		return false, ReportConfig.Text.cantPost
	elseif not Snapshot.isKept(photo) then
		return false, Config.Text.notSaved
	elseif not root or (root.Position - board.Position).Magnitude > Config.Wall.ReachDistance then
		return false, Config.Text.wallFar
	elseif os.clock() - bag.pinnedAt < Config.Wall.GapSeconds then
		return false, Config.Text.slow
	end
	bag.pinnedAt = os.clock()
	local boxes, problem = {}, nil
	if type(raw) == "table" and #raw > 0 then
		if not player:GetAttribute("PhotoSharing") or not PlayerText.mayWrite(player) then
			return false, Config.Text.noWriting
		end
		boxes, problem = BackText.read(player, raw)
		if not boxes then
			bag.pinnedAt = -math.huge
			return false, problem or Config.Text.wallFailed
		end
	end
	local shown = table.clone(photo)
	shown.back = nil
	local refused, swapped = Wall.pin(player, shown, boxes)
	if not refused then
		Albums.setBack(player, photo.id, boxes)
	end
	return refused == nil, Config.Text[refused or if swapped then "swapped" else "pinned"], boxes
end

local function unpin(player: Player, id: any): (boolean, string)
	if type(id) ~= "string" then
		return false, Config.Text.wallGone
	end
	local refused = Wall.unpin(id, player.UserId, player:GetAttribute("PhotoModerator") == true)
	return refused == nil, Config.Text[refused or "unpinned"]
end

local function ownShot(player: Player, id: any): Snapshot.Record?
	local photo = if type(id) == "string" then Albums.find(id) else nil
	return if photo and photo.by == player.UserId and not photo.image then photo else nil
end

local function publish(player: Player, id: any, raw: any): string?
	if not ownShot(player, id) or type(raw) ~= "table" then
		return "uploadFailed"
	elseif not player:GetAttribute("PhotoSharing") then
		return "noSaving"
	end
	local assetId, problem = PhotoPublisher.publish(player, raw.pixels, raw.side)
	if not assetId then
		return problem
	end
	local photo = ownShot(player, id)
	if not photo then
		return "uploadFailed"
	end
	Albums.setImage(photo.id, assetId)
	eventRemote:FireAllClients({ kind = "Image", id = photo.id, image = assetId })
	return nil
end

local function recordFor(player: Player, id: any): { [string]: any }?
	local photo = if type(id) == "string" then Albums.find(id) or Wall.find(id) else nil
	if not photo then
		return nil
	end
	local kept = Albums.get(player, id)
	local record = table.clone(photo)
	record.back = kept and kept.back
	return record
end

local function maySharePhotos(player: Player): boolean
	local ok, policy = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	if not ok then
		warn(`[Photos] Policy check failed: {policy}`)
		return false
	end
	return policy.IsContentSharingAllowed == true
end

local function isModerator(player: Player): boolean
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroup(game.CreatorId)
	end)
	return ok and rank >= Config.Wall.ModeratorRank
end

local function aim(player: Player, bag: Bag, mode: any)
	local character = player.Character
	if not character then
		return
	end
	local ready = heldCamera(player, bag)
	character:SetAttribute("PhotoAim", if ready and (mode == "Eye" or mode == "Selfie") then mode else nil)
end

local function allowed(bag: Bag): boolean
	local now = os.clock()
	if now - bag.windowStart >= 1 then
		bag.windowStart = now
		bag.requests = 0
	end
	bag.requests += 1
	return bag.requests <= Config.MaxRequestsPerSecond
end

requestRemote.OnServerInvoke = function(player: Player, action: any, id: any, raw: any)
	local bag = bags[player]
	if not bag or not allowed(bag) then
		return { ok = false, message = Config.Text.slow, busy = true }
	elseif action == "Get" then
		return { ok = true, photo = recordFor(player, id) }
	elseif action == "Album" then
		bag.listening = true
		welcome(player, bag)
		return { ok = true, ids = Albums.ids(player) }
	elseif action == "Pin" then
		local ok, message, back = pin(player, bag, id, raw)
		return { ok = ok, message = message, back = back }
	elseif action == "Write" then
		return write(player, bag, id, raw)
	elseif action == "Share" then
		local ok, message = share(player, bag, id, raw)
		return { ok = ok, message = message }
	elseif action == "Publish" then
		local problem = publish(player, id, raw)
		return { ok = problem == nil, key = problem }
	elseif action == "Unpin" then
		local ok, message = unpin(player, id)
		return { ok = ok, message = message }
	end
	return { ok = false }
end

actionRemote.OnServerEvent:Connect(function(player: Player, action: any, a: any)
	local bag = bags[player]
	if not bag then
		return
	end
	if not allowed(bag) then
		return
	end
	if action == "Shoot" then
		shoot(player, bag)
	elseif action == "Buy" then
		buyDisposable(player, bag, a)
	elseif action == "BuyRobux" then
		askForDisposable(player, bag, a)
	elseif action == "BuyPass" then
		buyPermanent(player)
	elseif action == "Bin" then
		bin(player, bag, a)
	elseif action == "Hold" then
		hold(player, bag, a)
	elseif action == "Carry" then
		carry(player, bag, a)
	elseif action == "Aim" then
		aim(player, bag, a)
	end
end)

local function ownsPass(player: Player): boolean
	if Permanent.PassId == 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, Permanent.PassId)
	end)
	if not ok then
		warn(`[Photos] Camera pass check failed: {result}`)
		return false
	end
	return result
end

local function join(player: Player)
	if bags[player] then
		return
	end
	bags[player] = {
		cameras = {},
		lastId = 0,
		loaded = false,
		wantedLook = nil,
		gifted = false,
		listening = false,
		heldTool = nil,
		pinnedAt = -math.huge,
		shotAt = -math.huge,
		windowStart = 0,
		requests = 0,
		shared = {},
		writing = false,
	}
	player.CharacterAdded:Connect(function()
		player:WaitForChild("Backpack")
		bags[player].heldTool = nil
		pack(player)
	end)
	task.spawn(loadCameras, player, bags[player])
	player:SetAttribute("PhotoModerator", isModerator(player))
	player:SetAttribute("PhotoSharing", maySharePhotos(player))
	local passChecked = LoadGate.hold(player)
	if ownsPass(player) then
		own(player)
	end
	passChecked()
end

Albums.Loaded:Connect(sendAlbum)
Albums.start()
Wall.start()
Purchases.onBought(CAMERA_PRODUCT, deliverDisposable)
for _, choice in PhotoLooks.Disposable do
	Grants.add(
		choice,
		`{PhotoLooks.Looks[choice].Name} Camera`,
		function(player: Player, look: string): (boolean, string?)
			local bag = bags[player]
			if not bag or not bag.loaded then
				return false, `{player.DisplayName}'s save hasn't loaded`
			elseif whyNot(bag) then
				return false, `{player.DisplayName} already has that film`
			end
			handOver(player, bag, look, true)
			return true, nil
		end
	)
end
Grants.add("Permanent", Permanent.Name, function(player: Player): (boolean, string?)
	local bag = bags[player]
	if not bag or hasPermanent(bag) then
		return false, `{player.DisplayName} already has that`
	end
	own(player, true)
	return true, nil
end)
Players.PlayerAdded:Connect(join)
for _, player in Players:GetPlayers() do
	task.spawn(join, player)
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	if purchased and passId == Permanent.PassId then
		own(player, true)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	bags[player] = nil
end)

local function addPickup(pickup: Instance, kind, onTriggered: (Player) -> ())
	local part = if pickup:IsA("Model") then pickup.PrimaryPart else pickup
	if not part then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = kind.PickupText
	prompt.ObjectText = kind.Name
	prompt.MaxActivationDistance = Config.PickupDistance
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(onTriggered)
	prompt.Parent = part
end

local function watchPickups(kind, onTriggered: (Player) -> ())
	CollectionService:GetInstanceAddedSignal(kind.PickupTag):Connect(function(pickup)
		addPickup(pickup, kind, onTriggered)
	end)
	for _, pickup in CollectionService:GetTagged(kind.PickupTag) do
		addPickup(pickup, kind, onTriggered)
	end
end

watchPickups(Permanent, buyPermanent)
