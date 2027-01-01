local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.TableGames)
local TableLayout = require(ReplicatedStorage.TableGames.TableLayout)
local TableSession = require(script.Parent.TableSession)

local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TG_Action")
local club = Workspace:WaitForChild("Club")
local clubSeats = club:WaitForChild("Seats")

local sessions = {}
local lastAction: { [Player]: number } = {}

local function seatNumber(seat: Seat): number
	return tonumber(string.match(seat.Name, "%d+$")) :: number
end

local function seatsOf(marker: BasePart): { Seat }
	local list = {}
	for _, seat in clubSeats:GetChildren() do
		if seat:IsA("Seat") and TableLayout.hasSeat(marker, seat) then
			table.insert(list, seat)
		end
	end
	table.sort(list, function(a, b)
		if seatNumber(a) == seatNumber(b) then
			return a.Name < b.Name
		end
		return seatNumber(a) < seatNumber(b)
	end)
	return list
end

for _, marker in TableLayout.tables() do
	table.insert(sessions, TableSession.new(marker, seatsOf(marker)))
end

local handlers = {
	Start = TableSession.start,
	Join = TableSession.join,
	Leave = TableSession.leave,
	Choose = TableSession.choose,
	Call = TableSession.call,
	Ask = TableSession.askTable,
	Spin = TableSession.spin,
	PutAway = TableSession.putAway,
}

actionRemote.OnServerEvent:Connect(function(player: Player, action: unknown, first: unknown, second: unknown)
	local now = os.clock()
	local handler = if type(action) == "string" then handlers[action] else nil
	if not handler or now - (lastAction[player] or 0) < Config.ActionGap then
		return
	end
	lastAction[player] = now
	for _, session in sessions do
		if table.find(session.seated, player) then
			handler(session, player, first, second)
			return
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	lastAction[player] = nil
end)
