export type Record = {
	id: string,
	by: number,
	name: string,
	t: number,
	image: number?,
	back: { any }?,
}

local Snapshot = {}

function Snapshot.take(id: string, photographer: Player): Record
	return {
		id = id,
		by = photographer.UserId,
		name = photographer.DisplayName,
		t = os.time(),
		image = nil,
	}
end

function Snapshot.isKept(photo: Record): boolean
	return photo.image ~= nil
end

return Snapshot
