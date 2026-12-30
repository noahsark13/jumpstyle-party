local Players = game:GetService("Players")

local UNSEAT_SECONDS = 1
local SETTLE_SECONDS = 0.1

local Stand = {}

local latest = nil
local startedAt = -math.huge
local blocked: Humanoid? = nil
local guard: RBXScriptConnection? = nil

function Stand.go(humanoid: Humanoid, spot: Vector3, place: boolean)
	local token = {}
	latest = token
	startedAt = os.clock()
	humanoid:UnequipTools()
	task.spawn(function()
		if humanoid.SeatPart then
			place = true
			humanoid.Sit = false
			local began = os.clock()
			while humanoid.SeatPart and os.clock() - began < UNSEAT_SECONDS do
				task.wait()
			end
			task.wait(SETTLE_SECONDS)
		end
		local root = humanoid.RootPart
		local character = humanoid.Parent
		if latest ~= token or not root or humanoid.SeatPart or not character then
			return
		end
		Stand.keep(humanoid)
		if place then
			local height = humanoid.HipHeight + root.Size.Y / 2
			character:PivotTo(root.CFrame.Rotation + spot + Vector3.yAxis * height)
		else
			humanoid:MoveTo(spot)
		end
	end)
end

function Stand.finish(humanoid: Humanoid, spot: Vector3, seconds: number)
	local root = humanoid.RootPart
	local character = humanoid.Parent
	if not root or not character or humanoid.SeatPart or os.clock() - startedAt < seconds then
		return
	end
	character:PivotTo(root.CFrame.Rotation + spot)
	humanoid:MoveTo(spot)
end

function Stand.keep(humanoid: Humanoid?)
	if humanoid == blocked then
		return
	end
	if blocked then
		blocked:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
	end
	if guard then
		guard:Disconnect()
		guard = nil
	end
	blocked = humanoid
	Players.LocalPlayer:SetAttribute("GameView", if humanoid then true else nil)
	if humanoid then
		humanoid:UnequipTools()
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
		local character = humanoid.Parent :: Model
		guard = character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				task.defer(humanoid.UnequipTools, humanoid)
			end
		end)
	end
end

return Stand
