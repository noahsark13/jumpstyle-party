local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local Carry = require(ServerScriptService.Bar.Carry)
local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.PitGames)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("PG_State")
local playRemote = remotes:WaitForChild("PG_Play")

local Station = {}

Station.__index = Station

local function soloAllowed(): boolean
	return Config.SoloInStudio and RunService:IsStudio()
end

local function differentPlayers(players: { Player }): number
	local seen, count = {}, 0
	for _, player in players do
		if not seen[player] then
			seen[player] = true
			count += 1
		end
	end
	return count
end

function Station.new(anchor: BasePart, model: Model, key: string, rules)
	local prompt = anchor:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	local board = anchor:FindFirstChild("Board")
	local label = board and board:FindFirstChild("Text")
	if label then
		label.Text = Config.Games[key].Sign
	end
	local self = setmetatable({
		anchor = anchor,
		model = model,
		key = key,
		info = Config.Games[key],
		rules = rules,
		runner = rules.run,
		reset = rules.reset,
		mode = if rules.modes then rules.modes[1] else nil,
		prompt = prompt,
		players = {},
		state = "Idle",
		waitFor = nil,
		describe = nil,
		endsAt = nil,
		length = nil,
		nextPlay = 0,
		fell = nil,
	}, Station)
	prompt.MaxActivationDistance = Config.PromptDistance
	prompt.Triggered:Connect(function(player)
		self:join(player)
	end)
	rules.reset(self)
	self:refresh()
	return self
end

function Station:has(player: Player): boolean
	return table.find(self.players, player) ~= nil
end

function Station:lobbyView(player: Player)
	local short = #self.players < self:needed()
	local cards = {}
	for index, member in self.players do
		table.insert(cards, {
			ids = { member.UserId },
			name = member.DisplayName,
			sub = if index == 1 then "Host" else "Ready",
		})
	end
	return {
		game = self.key,
		model = self.model.Name,
		phase = "Lobby",
		title = self.info.Name,
		cards = cards,
		open = self.info.MaxPlayers - #self.players,
		count = `{#self.players}/{self.info.MaxPlayers}`,
		status = if short then "Waiting for another player" else "Starting soon",
		endsAt = if short then nil else self.endsAt,
		length = self.length,
		canStart = not short,
		modeText = if self.mode then `Mode: {self.rules.modeName(self.mode)}` else nil,
		canMode = self.mode ~= nil and self.players[1] == player,
	}
end

function Station:resultView(player: Player)
	local last = if self.describe then self.describe(player) else {}
	for _, card in last.cards or {} do
		card.active = false
	end
	return {
		game = self.key,
		model = self.model.Name,
		phase = "Result",
		title = last.title or self.info.Name,
		cards = last.cards,
		count = "Final",
		endsAt = self.endsAt,
		length = self.length,
	}
end

function Station:baseView(player: Player)
	if self.state == "Lobby" then
		return self:lobbyView(player)
	elseif self.state == "Result" then
		return self:resultView(player)
	end
	local view = if self.describe then self.describe(player) else {}
	view.game = self.key
	view.title = view.title or self.info.Name
	view.model = self.model.Name
	if view.endsAt == nil and self.waitFor then
		view.endsAt = self.waitFor.endsAt
		view.length = self.waitFor.length
	end
	return view
end

function Station:refresh()
	local info = self.info
	local open = self.state == "Idle" or (self.state == "Lobby" and #self.players < info.MaxPlayers)
	self.prompt.Enabled = open
	self.prompt.ActionText = if self.state == "Idle" then info.Prompt else "Join"
	self.prompt.ObjectText = info.Name
end

function Station:push()
	for _, player in self.players do
		stateRemote:FireClient(player, self:baseView(player))
	end
	self:refresh()
end

function Station:play(payload)
	payload.model = self.model.Name
	payload.game = self.key
	local origin = self.anchor.Position
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if self:has(player) or (root and (root.Position - origin).Magnitude <= Config.PlayRadius) then
			playRemote:FireClient(player, payload)
		end
	end
end

function Station:join(player: Player)
	if self:has(player) or player:GetAttribute("Down") then
		return
	end
	Carry.drop(player)
	if self.state == "Idle" then
		self.state = "Lobby"
		self.players = { player }
		Analytics.begin(player, "Games", self.key)
		self:push()
		self.thread = task.spawn(self.lobby, self)
	elseif self.state == "Lobby" and #self.players < self.info.MaxPlayers then
		table.insert(self.players, player)
		Analytics.begin(player, "Games", self.key)
		self:push()
	end
end

function Station:lobby()
	local info = self.info
	while self.state == "Lobby" do
		if #self.players == 0 then
			self:finish(nil)
			return
		end
		local now = Workspace:GetServerTimeNow()
		if #self.players >= self:needed() then
			if not self.endsAt then
				self.endsAt = now + Config.LobbySeconds
				self.length = Config.LobbySeconds
				self:push()
			end
			if #self.players >= info.MaxPlayers or self.go or now >= self.endsAt then
				break
			end
		elseif self.endsAt then
			self.endsAt = nil
			self:push()
		end
		task.wait(0.1)
	end
	self.endsAt = nil
	self.go = nil
	while #self.players < info.MinPlayers do
		table.insert(self.players, self.players[1])
	end
	self.state = "Play"
	for _, player in self.players do
		Analytics.step(player, "Games", "Game Started")
	end
	self.fell = nil
	self:push()
	local contested = differentPlayers(self.players) > 1
	local ok, result, winners = pcall(self.runner, self)
	if not ok then
		warn(`[PitGames] {self.key} stopped: {result}`)
	else
		for _, player in self.players do
			Analytics.step(player, "Games", "Game Finished")
		end
	end
	if ok and contested then
		local counted = {}
		for _, player in self.players do
			if not counted[player] then
				counted[player] = true
				Profiles.add(player, "GamesPlayed", 1)
			end
		end
		for _, winner in winners or {} do
			Profiles.add(winner, `{self.key}Wins`, 1)
			Cash.wonGame(winner)
		end
	end
	self:finish(if ok then result else "Something went wrong", winners)
end

function Station:finish(reason: string?, winners: { Player }?)
	self.waitFor = nil
	if reason and #self.players > 0 then
		self.state = "Result"
		self.endsAt = Workspace:GetServerTimeNow() + Config.ResultSeconds
		self.length = Config.ResultSeconds
		self:push()
		self:crown(reason, winners or {})
		task.wait(Config.ResultSeconds)
	end
	local left = self.players
	self.players = {}
	self.state = "Idle"
	self.describe = nil
	self.endsAt = nil
	for _, player in left do
		if player.Parent then
			stateRemote:FireClient(player, nil)
		end
	end
	self.reset(self)
	self:refresh()
end

function Station:leave(player: Player)
	if not table.find(self.players, player) then
		return
	end
	for index = #self.players, 1, -1 do
		if self.players[index] == player then
			table.remove(self.players, index)
		end
	end
	self.fell = nil
	if self.model:GetAttribute("Thrower") == player.UserId then
		self:arm(nil, false)
	end
	if player.Parent then
		stateRemote:FireClient(player, nil)
	end
	if self.state == "Lobby" or self.state == "Play" then
		self:push()
	end
end

function Station:passOut(player: Player)
	local losing = self.state == "Play" and self:has(player)
	self:leave(player)
	if not losing then
		return
	end
	self.fell = player.DisplayName
	self:call(function()
		return { title = `{player.DisplayName} passed out!`, tone = "Bad" }
	end)
	local call = { title = "You passed out!", sub = "You lose", tone = "Bad" }
	playRemote:FireClient(player, { kind = "Call", game = self.key, model = self.model.Name, call = call, out = true })
end

function Station:goneReason(left: string): string
	return if self.fell then `{self.fell} passed out` else left
end

function Station:needed(): number
	return if soloAllowed() then 1 else self.info.MinPlayers
end

function Station:short(): boolean
	return #self.players < self.info.MinPlayers
end

function Station:await(player: Player, kinds: { string }, seconds: number, check)
	local now = Workspace:GetServerTimeNow()
	local waiting = { player = player, kinds = kinds, check = check, endsAt = now + seconds, length = seconds }
	self.waitFor = waiting
	self:push()
	while self.waitFor == waiting do
		if waiting.got then
			self.waitFor = nil
			return waiting.got.kind, waiting.got.data
		end
		if not self:has(player) or Workspace:GetServerTimeNow() >= waiting.endsAt then
			self.waitFor = nil
			return nil, nil
		end
		task.wait()
	end
	return nil, nil
end

function Station:act(player: Player, kind: string, data: unknown)
	if kind == "Leave" then
		self:leave(player)
		return
	elseif kind == "Mode" then
		local modes = self.rules.modes
		if self.state == "Lobby" and modes and self.players[1] == player then
			local index = table.find(modes, self.mode) or 0
			self.mode = modes[index % #modes + 1]
			self:push()
		end
		return
	elseif kind == "Start" then
		if self.state == "Lobby" and #self.players >= self:needed() then
			self.go = true
		end
		return
	end
	local waiting = self.waitFor
	if not waiting or waiting.got or waiting.player ~= player or not table.find(waiting.kinds, kind) then
		return
	end
	local clean = if waiting.check then waiting.check(kind, data) else data
	if clean ~= nil then
		waiting.got = { kind = kind, data = clean }
	end
end

function Station:arm(player: Player?, loaded: boolean)
	self.model:SetAttribute("ThrowGame", self.key)
	self.model:SetAttribute("Loaded", loaded)
	self.model:SetAttribute("Thrower", if player then player.UserId else nil)
end

function Station:call(build: (Player) -> any)
	local told = {}
	for _, player in self.players do
		if not told[player] then
			told[player] = true
			local call = build(player)
			if call then
				playRemote:FireClient(player, { kind = "Call", game = self.key, model = self.model.Name, call = call })
			end
		end
	end
end

function Station:callTurn(player: Player, mine: string?, theirs: string?)
	self:call(function(viewer)
		if viewer == player then
			return { title = "Your turn!", sub = mine, tone = "Turn" }
		end
		return { title = `{player.DisplayName}'s turn`, sub = theirs, tone = "Plain" }
	end)
end

function Station:crown(reason: string, winners: { Player })
	local names, seen = {}, {}
	for _, winner in winners do
		if not seen[winner] then
			seen[winner] = true
			table.insert(names, winner.DisplayName)
		end
	end
	self:call(function(viewer)
		if #names == 0 then
			return { title = "Game over", sub = reason, tone = "Plain", hold = Config.ResultSeconds }
		elseif seen[viewer] then
			return { title = "You win!", sub = reason, tone = "Win", hold = Config.ResultSeconds }
		end
		local verb = if #names > 1 then "win" else "wins"
		local title = `{table.concat(names, " & ")} {verb}!`
		return { title = title, sub = reason, tone = "Plain", hold = Config.ResultSeconds }
	end)
end

return Station
