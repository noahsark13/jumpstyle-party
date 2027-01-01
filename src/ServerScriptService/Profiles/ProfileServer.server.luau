local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local Cash = require(ServerScriptService.Cash.Cash)
local CashConfig = require(ReplicatedStorage.Config.Cash)
local Config = require(ReplicatedStorage.Config.Profiles)
local Dances = require(ReplicatedStorage.Config.Dances)
local PlayerText = require(script.Parent.PlayerText)
local Profiles = require(script.Parent.Profiles)
local Reports = require(script.Parent.Reports)
local TipNews = require(script.Parent.TipNews)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestRemote = remotes:WaitForChild("Profile_Request") :: RemoteFunction
local changedRemote = remotes:WaitForChild("Profile_Changed") :: RemoteEvent

local NOT_READY = "This profile isn't ready yet"
local LOAD_FAILED = "Profiles can't be loaded right now"

local tokens: { [Player]: { left: number, at: number } } = {}
local watching: { [Player]: Player } = {}
local commentedAt: { [Player]: number } = {}
local tipping: { [Player]: boolean } = {}
local names: { [number]: string } = {}

local function allowed(player: Player): boolean
	local rate = Config.Requests
	local now = os.clock()
	local bucket = tokens[player] or { left = rate.Burst, at = now }
	bucket.left = math.min(rate.Burst, bucket.left + (now - bucket.at) * rate.PerSecond)
	bucket.at = now
	tokens[player] = bucket
	if bucket.left < 1 then
		return false
	end
	bucket.left -= 1
	return true
end

local function learnNames(comments: { Profiles.Comment })
	local missing = {}
	for _, comment in comments do
		if not names[comment.by] and not table.find(missing, comment.by) then
			table.insert(missing, comment.by)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, found = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if not ok then
		warn(`[Profiles] Names failed: {found}`)
		return
	end
	for _, info in found do
		names[info.Id] = info.DisplayName
	end
end

local function favorite(drinks: { [string]: number }): string?
	local best, most = nil, 0
	for name, count in drinks do
		if count > most then
			best, most = name, count
		end
	end
	return best
end

local function viewFor(viewer: Player, owner: Player, data: Profiles.Data)
	local likes = 0
	for _, vote in data.votes do
		if vote > 0 then
			likes += 1
		end
	end
	local comments = {}
	for index = #data.comments, 1, -1 do
		local comment = data.comments[index]
		if Reports.hides(viewer, Reports.commentKey(owner.UserId, comment.id)) then
			continue
		end
		table.insert(comments, {
			id = comment.id,
			by = comment.by,
			name = names[comment.by],
			at = comment.at,
			text = comment.text,
			mine = viewer == owner or comment.by == viewer.UserId,
			wrote = comment.by == viewer.UserId,
		})
	end
	return {
		userId = owner.UserId,
		since = data.since,
		stats = data.stats,
		favorite = favorite(data.drinks),
		bio = data.bio,
		likes = likes,
		liked = data.votes[tostring(viewer.UserId)] == 1,
		comments = comments,
		now = os.time(),
	}
end

local function announce(owner: Player, except: Player?)
	local session = Profiles.get(owner)
	if not session then
		return
	end
	for viewer, target in watching do
		if target == owner and viewer ~= except then
			changedRemote:FireClient(viewer, viewFor(viewer, owner, session.data))
		end
	end
end

local function dropRemoved(owner: Player, data: Profiles.Data): boolean
	local dropped = false
	for index = #data.comments, 1, -1 do
		if Reports.isRemoved(Reports.commentKey(owner.UserId, data.comments[index].id)) then
			table.remove(data.comments, index)
			dropped = true
		end
	end
	return dropped
end

local actions = {}

function actions.View(player: Player, owner: Player, data: Profiles.Data): string?
	watching[player] = owner
	dropRemoved(owner, data)
	learnNames(data.comments)
	return nil
end

function actions.Like(player: Player, owner: Player, data: Profiles.Data): string?
	if owner == player then
		return "You can't do that"
	end
	local key = tostring(player.UserId)
	data.votes[key] = if data.votes[key] == 1 then nil else 1
	announce(owner, player)
	return nil
end

function actions.Bio(player: Player, owner: Player, data: Profiles.Data, value: unknown): string?
	if owner ~= player then
		return "You can't do that"
	elseif not PlayerText.mayWrite(player) then
		return "Your account can't write here"
	end
	local text, problem = PlayerText.clean(player, value, Config.Bio.MaxLength)
	if not text then
		return problem or "You can't use that text"
	end
	data.bio = text
	announce(owner, player)
	return nil
end

function actions.Comment(player: Player, owner: Player, data: Profiles.Data, value: unknown): string?
	local rules = Config.Comments
	if owner == player then
		return "You can't comment on your own profile"
	elseif os.clock() - (commentedAt[player] or -math.huge) < rules.GapSeconds then
		return "Wait a few seconds before commenting again"
	end
	local count = 0
	for _, comment in data.comments do
		if comment.by == player.UserId then
			count += 1
		end
	end
	if count >= rules.PerAuthor then
		return `You can leave {rules.PerAuthor} comments on a profile`
	end
	commentedAt[player] = os.clock()
	if not PlayerText.mayWrite(player) then
		return "Your account can't write here"
	end
	local text, problem = PlayerText.clean(player, value, rules.MaxLength)
	if not text or text == "" then
		commentedAt[player] = nil
		return problem or "Write something first"
	end
	data.lastComment += 1
	table.insert(data.comments, { id = data.lastComment, by = player.UserId, at = os.time(), text = text })
	while #data.comments > rules.Kept do
		table.remove(data.comments, 1)
	end
	names[player.UserId] = player.DisplayName
	announce(owner, player)
	return nil
end

function actions.Remove(player: Player, owner: Player, data: Profiles.Data, value: unknown): string?
	for index, comment in data.comments do
		if comment.id == value and (owner == player or comment.by == player.UserId) then
			table.remove(data.comments, index)
			announce(owner, player)
			return nil
		end
	end
	return "That comment is gone"
end

function actions.Give(player: Player, owner: Player, _data: Profiles.Data, value: unknown): string?
	if owner == player or type(value) ~= "number" or not table.find(CashConfig.Give.Amounts, value) then
		return "You can't do that"
	end
	local problem = Cash.give(player, owner, value)
	if not problem then
		TipNews.gaveCash(player, owner, value)
	end
	return problem
end

function actions.Tip(player: Player, owner: Player, _data: Profiles.Data, value: unknown): string?
	if owner == player or type(value) ~= "number" or not table.find(Config.Tips.Amounts, value) then
		return "You can't do that"
	elseif tipping[player] then
		return "You already have a tip open"
	end
	tipping[player] = true
	local ok, result = pcall(function()
		return MarketplaceService:PromptRobuxTransferAsync(player, owner.UserId, value)
	end)
	tipping[player] = nil
	if not ok then
		warn(`[Profiles] Tip prompt failed: {result}`)
		return "Couldn't open the tip window"
	end
	TipNews.requested(result, player, owner)
	return nil
end

local function countTips(receiptType: Enum.ReceiptType, stat: string)
	MarketplaceService:BindReceiptHandler(receiptType, function(receipt)
		if receiptType == Enum.ReceiptType.RobuxTransferSender then
			TipNews.settled(receipt.TransferRequestId, receipt.CurrencySpent)
		end
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local deadline = os.clock() + Config.Tips.LoadWaitSeconds
		while player and player.Parent and os.clock() < deadline do
			local session = Profiles.get(player)
			if session and (session.loaded or session.failed) then
				break
			end
			task.wait(0.5)
		end
		if not player or not Profiles.addReceipt(player, stat, receipt.CurrencySpent, receipt.PurchaseId) then
			return Enum.ReceiptDecision.NotProcessedYet
		end
		task.spawn(announce, player)
		return Enum.ReceiptDecision.Processed
	end)
end

requestRemote.OnServerInvoke = function(player: Player, action: unknown, userId: unknown, value: unknown)
	if not allowed(player) then
		return { ok = false, message = "Slow down a little" }
	elseif action == "Close" then
		watching[player] = nil
		return { ok = true }
	end
	local handler = if type(action) == "string" then actions[action] else nil
	local owner = if type(userId) == "number" and userId == userId then Players:GetPlayerByUserId(userId) else nil
	local session = owner and Profiles.get(owner)
	if not handler or not owner or not session then
		return { ok = false, message = NOT_READY }
	elseif not session.loaded then
		return { ok = false, message = if session.failed then LOAD_FAILED else NOT_READY, waiting = not session.failed }
	end
	local message = handler(player, owner, session.data, value)
	return { ok = message == nil, message = message, profile = viewFor(player, owner, session.data) }
end

local danceIds: { [string]: boolean } = {}
for _, slot in Dances.Slots do
	danceIds[tostring(slot.Id)] = true
end

local function hasDance(character: Model): boolean
	local animator = character:FindFirstChildWhichIsA("Animator", true)
	for _, track in if animator then animator:GetPlayingAnimationTracks() else {} do
		local id = track.Animation and string.match(track.Animation.AnimationId, "%d+")
		if id and danceIds[id] then
			return true
		end
	end
	return false
end

local function onDanceFloor(position: Vector3): boolean
	for _, floor in Config.DanceFloors do
		local offset = position - floor.Center
		local half = floor.Size / 2
		if math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z then
			return true
		end
	end
	return false
end

Players.PlayerRemoving:Connect(function(player)
	tokens[player] = nil
	commentedAt[player] = nil
	tipping[player] = nil
	watching[player] = nil
	TipNews.forget(player)
	for viewer, owner in watching do
		if owner == player then
			watching[viewer] = nil
		end
	end
end)

Reports.Removed:Connect(function()
	for _, owner in Players:GetPlayers() do
		local session = Profiles.get(owner)
		if session and session.loaded and dropRemoved(owner, session.data) then
			announce(owner)
		end
	end
end)

Profiles.start()
countTips(Enum.ReceiptType.RobuxTransferSender, "Tipped")
countTips(Enum.ReceiptType.RobuxTransferReceiver, "TipsReceived")

while true do
	local elapsed = task.wait(Config.ClockSeconds)
	for _, player in Players:GetPlayers() do
		Profiles.add(player, "Seconds", elapsed)
		local character = player.Character
		if character and character.PrimaryPart and onDanceFloor(character.PrimaryPart.Position) then
			Profiles.add(player, "DanceSeconds", elapsed)
			if hasDance(character) then
				Cash.work(player, "Dance", elapsed)
			end
		end
	end
end
