--!strict
export type Give = (Player, string) -> (boolean, string?)
export type Entry = { id: string, name: string, give: Give }

local Grants = {}

local entries: { Entry } = {}

function Grants.add(id: string, name: string, give: Give)
	table.insert(entries, { id = id, name = name, give = give })
end

function Grants.all(): { Entry }
	return entries
end

return Grants
