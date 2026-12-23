local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Pointer = {}

local cursorHidden = false

function Pointer.hideCursor(hidden: boolean)
	if hidden ~= cursorHidden then
		cursorHidden = hidden
		UserInputService.MouseIconEnabled = not hidden
	end
end

function Pointer.isBelow(position: Vector2?, bottom: number): boolean
	return position ~= nil and position.Y > bottom - GuiService:GetGuiInset().Y
end

function Pointer.drift(clock: number, seconds: number, seed: number): number
	return math.clamp(math.noise(clock / seconds, seed) * 2, -1, 1)
end

function Pointer.ray(position: Vector2): Ray
	return Workspace.CurrentCamera:ScreenPointToRay(position.X, position.Y)
end

function Pointer.onPlane(position: Vector2, point: Vector3, normal: Vector3): Vector3?
	local ray = Pointer.ray(position)
	local facing = ray.Direction:Dot(normal)
	if math.abs(facing) < 1e-6 then
		return nil
	end
	local t = (point - ray.Origin):Dot(normal) / facing
	if t < 0 then
		return nil
	end
	return ray.Origin + ray.Direction * t
end

function Pointer.swing(held: number, period: number): number
	return (1 - math.cos(held / period * math.pi * 2)) / 2
end

function Pointer.sweep(held: number, period: number): number
	return 1 - math.abs((held / period) % 1 * 2 - 1)
end

function Pointer.pieces(): Folder?
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	return assets and assets:FindFirstChild("PitGames") :: Folder?
end

return Pointer
