local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BackText = require(ServerScriptService.Photos.BackText)
local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.Party)
local Grants = require(ServerScriptService.Shop.Grants)
local HandDrinks = require(ServerScriptService.Party.HandDrinks)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local PlayerText = require(ServerScriptService.Profiles.PlayerText)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)

local LOAD_STEP = 0.5
local Text = Config.Sign.Text

type Item = { id: string, tool: Tool?, words: string?, board: number? }
type Bag = {
	items: { [string]: Item },
	order: { string },
	loaded: boolean,
	actedAt: number,
	wroteAt: number,
}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("Party_Action")
local writeRemote = remotes:WaitForChild("Party_Write")
local noticeRemote = remotes:WaitForChild("Bar_Notice")

local bags: { [Player]: Bag } = {}

local function makeOf(id: string)
	return Config.Makes[Config.Items[id].Make]
end

local function productOf(id: string): string
	return Config.Items[id].Product or id
end

local function isCarried(player: Player, tool: Tool?): boolean
	local parent = tool and tool.Parent
	return parent ~= nil and (parent == player.Character or parent == player:FindFirstChildOfClass("Backpack"))
end

local function owns(player: Player, id: string): boolean
	local owned = Profiles.partyItemsOf(player)
	return owned ~= nil and (owned[id] or 0) > 0
end

local function publish(player: Player, bag: Bag)
	local owned = {}
	for _, id in Config.Order do
		if owns(player, id) then
			owned[id] = table.find(bag.order, id) ~= nil
		end
	end
	player:SetAttribute("PartyOwned", HttpService:JSONEncode(owned))
end

local function holdUp(player: Player, bag: Bag, item: Item)
	local tool = item.tool
	local now = os.clock()
	if not tool or tool.Parent ~= player.Character or now - bag.actedAt < Config.ActionGap then
		return
	elseif not makeOf(item.id).raises or not item.words then
		return
	end
	bag.actedAt = now
	tool:SetAttribute("Raised", not tool:GetAttribute("Raised"))
end

local function tipOf(item: Item): string
	local make = makeOf(item.id)
	return if make.blankTip and not item.words then make.blankTip else make.tip
end

local function makeTool(player: Player, bag: Bag, item: Item): Tool
	local tool = Instance.new("Tool")
	tool.Name = Config.Items[item.id].Name
	tool.ToolTip = tipOf(item)
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool:SetAttribute("PartyItem", item.id)
	tool:SetAttribute("Words", item.words)
	tool:SetAttribute("Board", item.board or 1)
	local ingredient = Config.Items[item.id].Ingredient
	if ingredient then
		HandDrinks.attach(player, tool, ingredient)
	else
		tool.Activated:Connect(function()
			holdUp(player, bag, item)
		end)
	end
	return tool
end

local function pack(player: Player)
	local bag = bags[player]
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not bag or not backpack then
		return
	end
	for _, id in bag.order do
		local item = bag.items[id]
		if not isCarried(player, item.tool) then
			local tool = makeTool(player, bag, item)
			tool.Parent = backpack
			item.tool = tool
		end
	end
end

local function isFull(bag: Bag): boolean
	return #bag.order >= Config.MostPacked
end

local function itemOf(bag: Bag, id: string): Item
	local item: Item = bag.items[id] or { id = id }
	bag.items[id] = item
	return item
end

local function putAway(player: Player, bag: Bag, id: string)
	local index = table.find(bag.order, id)
	local party = Profiles.partyOf(player)
	if not index or not party then
		return
	end
	table.remove(bag.order, index)
	party.away[id] = true
	local item = bag.items[id]
	if item.tool then
		item.tool:Destroy()
		item.tool = nil
	end
end

local function takeOut(player: Player, bag: Bag, id: string)
	local party = Profiles.partyOf(player)
	if table.find(bag.order, id) or not party then
		return
	end
	local item = itemOf(bag, id)
	party.away[id] = nil
	table.insert(bag.order, id)
	pack(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and item.tool then
		humanoid:EquipTool(item.tool)
	end
end

local function handOver(player: Player, bag: Bag, id: string)
	local owned = Profiles.partyItemsOf(player)
	if not owned then
		return
	end
	owned[id] = 1
	if isFull(bag) then
		putAway(player, bag, bag.order[1])
	end
	takeOut(player, bag, id)
	publish(player, bag)
	noticeRemote:FireClient(player, makeOf(id).boughtNotice)
end

local Actions = {}

function Actions.Buy(player: Player, bag: Bag, id: string)
	local price = Config.Items[id].Price
	if owns(player, id) then
		noticeRemote:FireClient(player, "PartyOwned")
	elseif not Cash.canAfford(player, price) or not Cash.spend(player, price) then
		noticeRemote:FireClient(player, "CantAfford")
	else
		handOver(player, bag, id)
	end
end

function Actions.BuyRobux(player: Player, _: Bag, id: string)
	local party = Profiles.partyOf(player)
	if owns(player, id) then
		noticeRemote:FireClient(player, "PartyOwned")
	elseif party then
		party.wanted[productOf(id)] = id
		Purchases.prompt(player, productOf(id))
	end
end

function Actions.Pack(player: Player, bag: Bag, id: string)
	if not owns(player, id) then
		return
	elseif table.find(bag.order, id) then
		putAway(player, bag, id)
	elseif isFull(bag) then
		noticeRemote:FireClient(player, "PartyFull")
		return
	else
		takeOut(player, bag, id)
	end
	publish(player, bag)
end

local function readSign(player: Player, bag: Bag, id: string, saved: any)
	if type(saved) ~= "table" or type(saved.boxes) ~= "table" or not PlayerText.mayWrite(player) then
		return
	end
	local boxes = BackText.read(player, saved.boxes, Config.Sign.Limits, true)
	local item = bag.items[id]
	if boxes and #boxes > 0 and not item.words and bags[player] == bag then
		item.words = HttpService:JSONEncode(boxes)
		item.board = if Config.Items[id].Boards[saved.board] then saved.board else 1
		if item.tool then
			item.tool:SetAttribute("Words", item.words)
			item.tool:SetAttribute("Board", item.board)
			item.tool.ToolTip = tipOf(item)
		end
	end
end

local function load(player: Player, bag: Bag)
	while bags[player] == bag and not Profiles.isLoaded(player) do
		task.wait(LOAD_STEP)
	end
	local party = Profiles.partyOf(player)
	if bags[player] ~= bag or not party then
		return
	end
	for _, id in Config.Order do
		if owns(player, id) then
			itemOf(bag, id)
			if not party.away[id] and not isFull(bag) then
				table.insert(bag.order, id)
			end
		end
	end
	for id in bag.items do
		if party.signs[id] then
			readSign(player, bag, id, party.signs[id])
		end
	end
	if bags[player] == bag then
		bag.loaded = true
		pack(player)
		publish(player, bag)
		LoadGate.done(player, "Party")
	end
end

local function welcome(player: Player)
	local bag: Bag = { items = {}, order = {}, loaded = false, actedAt = -math.huge, wroteAt = -math.huge }
	bags[player] = bag
	player.CharacterAdded:Connect(function()
		pack(player)
	end)
	load(player, bag)
end

local sharing: { [string]: { string } } = {}
for _, id in Config.Order do
	local product = productOf(id)
	sharing[product] = sharing[product] or {}
	table.insert(sharing[product], id)
end

local function stillMissing(player: Player, product: string, wanted: string?): string?
	if wanted and table.find(sharing[product], wanted) and not owns(player, wanted) then
		return wanted
	end
	for _, id in sharing[product] do
		if not owns(player, id) then
			return id
		end
	end
	return nil
end

for product, ids in sharing do
	Purchases.onBought(product, function(player: Player): boolean
		local bag = bags[player]
		local party = Profiles.partyOf(player)
		if not bag or not bag.loaded or not party then
			return false
		end
		local id = stillMissing(player, product, party.wanted[product])
		party.wanted[product] = nil
		if id then
			handOver(player, bag, id)
			return true
		end
		return Cash.bought(player, Config.Items[ids[1]].Price)
	end)
end

for _, item in Config.Order do
	Grants.add(item, Config.Items[item].Name, function(player: Player, id: string): (boolean, string?)
		local bag = bags[player]
		if not bag or not bag.loaded then
			return false, `{player.DisplayName}'s save hasn't loaded`
		elseif owns(player, id) then
			return false, `{player.DisplayName} already has that`
		end
		handOver(player, bag, id)
		return true, nil
	end)
end

actionRemote.OnServerEvent:Connect(function(player: Player, action: any, id: any)
	local bag = bags[player]
	local act = type(action) == "string" and Actions[action]
	if bag and bag.loaded and act and type(id) == "string" and Config.Items[id] then
		act(player, bag, id)
	end
end)

local function signOf(bag: Bag, tool: any): Item?
	for _, item in bag.items do
		if item.tool == tool and Config.Items[item.id].Make == "Sign" then
			return item
		end
	end
	return nil
end

local function write(player: Player, tool: any, raw: any, board: any): (boolean, string?)
	local bag = bags[player]
	local item = if bag and typeof(tool) == "Instance" then signOf(bag, tool) else nil
	if not bag or not item then
		return false, Text.gone
	elseif type(board) ~= "number" or not Config.Items[item.id].Boards[board] then
		return false, Text.failed
	elseif os.clock() - bag.wroteAt < Config.Sign.WriteGap then
		return false, Text.slow
	end
	bag.wroteAt = os.clock()
	if not PlayerText.mayWrite(player) then
		return false, Text.noWriting
	end
	local boxes, problem = BackText.read(player, raw, Config.Sign.Limits, true)
	if not boxes then
		return false, problem or Text.failed
	elseif #boxes == 0 then
		return false, Text.empty
	elseif bags[player] ~= bag or not table.find(bag.order, item.id) then
		return false, Text.gone
	end
	local first = item.words == nil
	item.words = HttpService:JSONEncode(boxes)
	item.board = board
	local party = Profiles.partyOf(player)
	if party then
		party.signs[item.id] = { boxes = boxes, board = board }
	end
	local held = item.tool
	if held then
		held:SetAttribute("Words", item.words)
		held:SetAttribute("Board", board)
		held.ToolTip = tipOf(item)
	end
	if first then
		noticeRemote:FireClient(player, "SignWritten")
	end
	return true, nil
end

writeRemote.OnServerInvoke = write

Players.PlayerAdded:Connect(welcome)
Players.PlayerRemoving:Connect(function(player: Player)
	bags[player] = nil
end)
for _, player in Players:GetPlayers() do
	task.spawn(welcome, player)
end
