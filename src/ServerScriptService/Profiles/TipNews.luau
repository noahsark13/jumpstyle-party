local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Profiles).Tips

local tippedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Profile_Tipped") :: RemoteEvent

type Person = { userId: number, name: string }
type Request = { from: Person, to: Person }

local tipped = Instance.new("BindableEvent")

local TipNews = { Tipped = tipped.Event }

local requests: { [string]: Request } = {}
local settled: { [string]: number } = {}
local cashAt: { [Player]: number } = {}

local function person(player: Player): Person
	return { userId = player.UserId, name = player.DisplayName }
end

local function announce(id: string)
	local request, amount = requests[id], settled[id]
	if not request or not amount then
		return
	end
	requests[id] = nil
	settled[id] = nil
	tippedRemote:FireAllClients({ from = request.from, to = request.to, amount = amount })
	tipped:Fire(request.to.userId, amount)
end

function TipNews.requested(id: string, from: Player, to: Player)
	requests[id] = { from = person(from), to = person(to) }
	announce(id)
end

function TipNews.settled(id: string, amount: number)
	settled[id] = amount
	announce(id)
	task.delay(Config.MatchSeconds, function()
		settled[id] = nil
	end)
end

function TipNews.gifted(from: Player, to: Player, gift: string)
	tippedRemote:FireAllClients({ from = person(from), to = person(to), gift = gift })
end

function TipNews.gaveCash(from: Player, to: Player, amount: number)
	local now = os.clock()
	local isLarge = amount >= Config.Popup.CashFrom
	if isLarge and now - (cashAt[from] or -math.huge) >= Config.Popup.CashGapSeconds then
		cashAt[from] = now
		tippedRemote:FireAllClients({ from = person(from), to = person(to), cash = amount })
	end
end

function TipNews.forget(player: Player)
	cashAt[player] = nil
	for id, request in requests do
		if request.from.userId == player.UserId then
			requests[id] = nil
		end
	end
end

return TipNews
