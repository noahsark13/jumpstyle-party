local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Profiles")).Tips.Popup

local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"

local player = Players.LocalPlayer
local tippedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Profile_Tipped") :: RemoteEvent
local gui = player:WaitForChild("PlayerGui"):WaitForChild("TipPopup")
local card = gui:WaitForChild("Card")
local scale = card:WaitForChild("UIScale")
local pictures = card:WaitForChild("Pictures")
local fromPicture = pictures:WaitForChild("From")
local toPicture = pictures:WaitForChild("To")
local info = card:WaitForChild("Info")
local names = info:WaitForChild("Names")
local fromName = names:WaitForChild("From")
local toName = names:WaitForChild("To")
local captionLabel = info:WaitForChild("Caption")
local amountLabel = card:WaitForChild("Amount")
local currencyLabel = card:WaitForChild("Currency")
local bill = card:WaitForChild("Bill")

local waiting = {}
local running = false

local function nameOf(person): string
	return if person.userId == player.UserId then "You" else person.name
end

local function short(amount: number): string
	if amount < 1000 then
		return tostring(amount)
	end
	return `{math.floor(amount / 100) / 10}K`
end

local function captionFor(amount: number)
	for _, caption in Config.Captions do
		if amount >= caption.from then
			return caption
		end
	end
	return Config.Captions[#Config.Captions]
end

local function giftCaption(tip): string
	local isMine = tip.to.userId == player.UserId and tip.from.userId ~= player.UserId
	return string.format(if isMine then Config.GiftForYouText else Config.GiftSentText, tip.gift)
end

local function home(): UDim2
	scale.Scale = if GuiService.ViewportDisplaySize == Enum.DisplaySize.Small then Config.SmallScreenScale else 1
	local free = GuiService.TopbarInset
	local middle = Headset.room(gui).X / 2
	local half = card.AbsoluteSize.X / 2 + Config.Top
	local fits = middle - half >= free.Min.X and middle + half <= free.Max.X
	return UDim2.new(0.5, 0, 0, Config.Top + if fits then 0 else free.Max.Y)
end

local function slide(goal: UDim2, seconds: number, style: Enum.EasingStyle, direction: Enum.EasingDirection)
	local tween = TweenService:Create(card, TweenInfo.new(seconds, style, direction), { Position = goal })
	tween:Play()
	tween.Completed:Wait()
end

local function show(tip)
	fromPicture.Image = string.format(HEADSHOT, tip.from.userId)
	toPicture.Image = string.format(HEADSHOT, tip.to.userId)
	fromName.Text = nameOf(tip.from)
	toName.Text = nameOf(tip.to)
	local isGift = tip.gift ~= nil
	amountLabel.Visible = not isGift
	currencyLabel.Visible = not isGift and not tip.cash
	bill.Visible = tip.cash ~= nil
	if isGift then
		captionLabel.Text = giftCaption(tip)
		captionLabel.TextColor3 = Config.GiftColor
	elseif tip.cash then
		captionLabel.Text = Config.CashText
		captionLabel.TextColor3 = Config.CashColor
		amountLabel.Text = Money.plain(tip.cash)
	else
		local caption = captionFor(tip.amount)
		captionLabel.Text = caption.text
		captionLabel.TextColor3 = caption.color
		amountLabel.Text = short(tip.amount)
	end

	local hidden = UDim2.new(0.5, 0, 0, -Config.HideAbove)
	card.Position = hidden
	card.Visible = true
	task.wait()
	local shown = home()
	local still = GuiService.ReducedMotionEnabled
	if still then
		card.Position = shown
	else
		slide(shown, Config.InSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	local since = os.clock()
	while os.clock() - since < (if #waiting > 0 then Config.RushSeconds else Config.HoldSeconds) do
		task.wait(0.1)
	end
	if not still then
		slide(hidden, Config.OutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	card.Visible = false
end

local function makeRoom()
	for index, tip in waiting do
		if tip.cash then
			table.remove(waiting, index)
			return
		end
	end
	table.remove(waiting, 1)
end

tippedRemote.OnClientEvent:Connect(function(tip)
	if #waiting >= Config.MostWaiting then
		makeRoom()
	end
	table.insert(waiting, tip)
	if running then
		return
	end
	running = true
	while #waiting > 0 do
		show(table.remove(waiting, 1))
	end
	running = false
end)
