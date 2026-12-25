local ItemView = {}

local FOV = 20

export type Shot = { camera: Camera, focus: Vector3, from: Vector3, distance: number }

function ItemView.frame(view: ViewportFrame, tall: number, focus: Vector3, from: Vector3): Shot
	local camera = Instance.new("Camera")
	local distance = tall / 2 / math.tan(math.rad(FOV / 2))
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.lookAt(focus + from.Unit * distance, focus)
	camera.Parent = view
	view.CurrentCamera = camera
	return { camera = camera, focus = focus, from = from.Unit, distance = distance }
end

function ItemView.turn(shot: Shot, angle: number)
	local from = CFrame.Angles(0, angle, 0) * shot.from
	shot.camera.CFrame = CFrame.lookAt(shot.focus + from * shot.distance, shot.focus)
end

return ItemView
