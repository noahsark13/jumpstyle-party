local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.TableGames).Bottle

local random = Random.new()

local Bottle = {}

function Bottle.open(session)
	session.spinReadyAt = 0
	session.marker:SetAttribute("SpinId", 0)
end

function Bottle.spin(session, spinner: Player)
	local now = Workspace:GetServerTimeNow()
	if now < session.spinReadyAt then
		return
	end
	local picked = session.seated[random:NextInteger(1, #session.seated)]
	local seat = session:seatOf(picked)
	if not seat then
		return
	end
	session.spinReadyAt = now + Config.SpinSeconds + Config.RestSeconds
	local marker = session.marker
	local toSeat = seat.Position - marker.Position
	local miss = math.rad(random:NextNumber(-Config.MissDegrees, Config.MissDegrees))
	marker:SetAttribute("SpinAngle", math.atan2(-toSeat.X, -toSeat.Z) + miss)
	marker:SetAttribute("SpinTurns", random:NextInteger(Config.LeastTurns, Config.MostTurns))
	marker:SetAttribute("SpinBy", spinner.DisplayName)
	marker:SetAttribute("SpinPick", picked.DisplayName)
	marker:SetAttribute("SpinAt", now)
	marker:SetAttribute("SpinId", marker:GetAttribute("SpinId") + 1)
end

return Bottle
