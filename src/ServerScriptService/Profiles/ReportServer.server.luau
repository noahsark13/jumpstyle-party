local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local Albums = require(ServerScriptService.Photos.Albums)
local Config = require(ReplicatedStorage.Config.Reports)
local Profiles = require(script.Parent.Profiles)
local Reports = require(script.Parent.Reports)
local Wall = require(ServerScriptService.Photos.Wall)

local Text = Config.Text

local requestRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Report_Request") :: RemoteFunction
local busy: { [Player]: boolean } = {}

local function backText(back: { any }): string
	local lines = {}
	for _, box in back do
		if type(box) == "table" and type(box[1]) == "string" then
			table.insert(lines, box[1])
		end
	end
	return table.concat(lines, "\n")
end

local function commentPost(ownerId: any, commentId: any): Reports.Post?
	local owner = if type(ownerId) == "number" and ownerId == ownerId then Players:GetPlayerByUserId(ownerId) else nil
	local session = owner and Profiles.get(owner)
	if not session or type(commentId) ~= "number" then
		return nil
	end
	for _, comment in session.data.comments do
		if comment.id == commentId then
			return {
				key = Reports.commentKey(ownerId, commentId),
				kind = "Comment",
				id = tostring(commentId),
				by = comment.by,
				text = comment.text,
				at = os.time(),
				reporters = {},
			}
		end
	end
	return nil
end

local function photoPost(player: Player, id: any): Reports.Post?
	if type(id) ~= "string" then
		return nil
	end
	local entry = Wall.entry(id)
	local photo = if entry then entry.photo else Albums.get(player, id)
	if not photo then
		return nil
	end
	return {
		key = Reports.photoKey(photo.id),
		kind = "Photo",
		id = photo.id,
		by = if entry then entry.by else photo.by,
		text = if entry then backText(entry.back) else "",
		image = photo.image,
		at = os.time(),
		reporters = {},
	}
end

local function send(player: Player, post: Reports.Post?): { [string]: any }
	local problem = if not post then "gone" elseif post.by == player.UserId then "own" else Reports.add(player, post)
	return { ok = problem == nil, message = Text[problem or "sent"] }
end

local function namesOf(posts: { Reports.Post }): { [number]: string }
	local ids, names = {}, {}
	for _, post in posts do
		if not table.find(ids, post.by) then
			table.insert(ids, post.by)
		end
	end
	if #ids == 0 then
		return names
	end
	local ok, found = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(ids)
	end)
	if not ok then
		warn(`[Reports] Names failed: {found}`)
		return names
	end
	for _, info in found do
		names[info.Id] = `{info.DisplayName} (@{info.Username})`
	end
	return names
end

local actions = {}

function actions.Hidden(player: Player)
	return { ok = true, keys = Reports.hiddenBy(player) }
end

function actions.Comment(player: Player, ownerId: any, commentId: any)
	return send(player, commentPost(ownerId, commentId))
end

function actions.Photo(player: Player, id: any)
	return send(player, photoPost(player, id))
end

local reviewing = {}

function reviewing.Count()
	return { ok = true, count = #Reports.waiting() }
end

function reviewing.Queue()
	local waiting = Reports.waiting()
	local posts = table.move(waiting, 1, math.min(#waiting, Config.ShownAtOnce), 1, {})
	local names = namesOf(posts)
	local rows = {}
	for _, post in posts do
		table.insert(rows, {
			key = post.key,
			kind = post.kind,
			by = post.by,
			name = names[post.by],
			text = post.text,
			image = post.image,
			reports = #post.reporters,
		})
	end
	return { ok = true, count = #waiting, posts = rows }
end

local function decide(key: any, remove: boolean)
	local post = if type(key) == "string" then Reports.decide(key, remove) else nil
	if not post then
		return { ok = false, message = Text.gone }
	elseif remove and post.kind == "Photo" and Wall.entry(post.id) then
		Wall.unpin(post.id, post.by, true)
	end
	return { ok = true, message = if remove then Text.removed else Text.kept }
end

function reviewing.Remove(_player: Player, key: any)
	return decide(key, true)
end

function reviewing.Keep(_player: Player, key: any)
	return decide(key, false)
end

requestRemote.OnServerInvoke = function(player: Player, action: any, first: any, second: any)
	local handler = if type(action) ~= "string"
		then nil
		else actions[action] or (player:GetAttribute("PhotoModerator") == true and reviewing[action])
	if not handler then
		return { ok = false, message = Text.failed }
	elseif action == "Hidden" then
		return actions.Hidden(player)
	elseif busy[player] then
		return { ok = false, message = Text.slow }
	end
	busy[player] = true
	local ok, answer = pcall(handler, player, first, second)
	busy[player] = nil
	if not ok then
		warn(`[Reports] {action} failed: {answer}`)
		return { ok = false, message = Text.failed }
	end
	return answer
end

Players.PlayerRemoving:Connect(function(player)
	busy[player] = nil
end)

Reports.start()
