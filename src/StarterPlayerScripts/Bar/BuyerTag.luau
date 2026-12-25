--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService")).BuyerTag
local template =
	ReplicatedStorage:WaitForChild("Barware"):WaitForChild("Parts"):WaitForChild("BoughtBy") :: BillboardGui

local SWEEP_FROM = Vector2.new(-1, 0)
local SWEEP_TO = Vector2.new(1, 0)
local GLINT_TAG = "BuyerGlint"

local BuyerTag = {}

function BuyerTag.make(adornee: BasePart, offset: Vector3, buyer: string): BillboardGui
	local tag = template:Clone()
	local name = tag:WaitForChild("Buyer") :: Frame
	local glints = name:WaitForChild("Glints") :: Frame
	local gold = name:WaitForChild("Gold") :: TextLabel
	local shine = name:WaitForChild("Shine") :: TextLabel
	local function fitGlints()
		glints.Size = UDim2.new(0, gold.TextBounds.X, 1, 0)
	end
	gold:GetPropertyChangedSignal("TextBounds"):Connect(fitGlints)
	gold.Text = buyer
	shine.Text = buyer
	tag.Adornee = adornee
	tag.StudsOffsetWorldSpace = offset

	local tweens: { Tween } = {}
	local function loop(target: Instance, info: TweenInfo, goal: { [string]: any })
		local tween = TweenService:Create(target, info, goal)
		table.insert(tweens, tween)
		tween:Play()
	end

	loop(
		name,
		TweenInfo.new(Config.bobSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = name.Position + UDim2.fromOffset(0, Config.bobPixels) }
	)
	local sweep = shine:WaitForChild("UIGradient") :: UIGradient
	sweep.Offset = SWEEP_FROM
	loop(
		sweep,
		TweenInfo.new(
			Config.sweepSeconds,
			Enum.EasingStyle.Sine,
			Enum.EasingDirection.InOut,
			-1,
			false,
			Config.sweepGap
		),
		{ Offset = SWEEP_TO }
	)
	for _, glint in glints:GetChildren() do
		if glint:HasTag(GLINT_TAG) then
			local seconds = Config.glintSeconds * Random.new():NextNumber(0.8, 1.3)
			loop(
				glint:WaitForChild("UIScale"),
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, seconds),
				{ Scale = 1 }
			)
			loop(
				glint,
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, seconds),
				{ Rotation = Config.glintTurn }
			)
		end
	end
	tag.Destroying:Once(function()
		for _, tween in tweens do
			tween:Cancel()
		end
	end)
	return tag
end

return BuyerTag
