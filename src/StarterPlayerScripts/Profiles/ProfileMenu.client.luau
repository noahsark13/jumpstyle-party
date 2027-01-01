local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Profiles"))
local Give = require(ReplicatedStorage.Config:WaitForChild("Cash")).Give
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local BlockedUsers = require(script.Parent:WaitForChild("BlockedUsers"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local Reports = require(ReplicatedStorage.Config:WaitForChild("Reports"))

local SURE_TEXT = "Really?"
local IDLE = Color3.fromRGB(30, 30, 38)
local LIKED = Color3.fromRGB(178, 120, 30)
local FULL_SIZE = Vector2.new(884, 534)
local LARGEST = 1.25
local NOTICE_SECONDS = 4
local RETRY_SECONDS = 2
local THUMB = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local PHOTO = "rbxthumb://type=AvatarBust&id=%d&w=420&h=420"
local ROBUX = utf8.char(0xE002)
local AGES = { { 86400, "d" }, { 3600, "h" }, { 60, "m" } }

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("ProfileMenu") :: ScreenGui
local panel = gui:WaitForChild("Panel")
local scale = panel:WaitForChild("UIScale") :: UIScale
local notice = panel:WaitForChild("Notice")
local pass = panel:WaitForChild("Pass")
local receipt = panel:WaitForChild("Receipt"):WaitForChild("Lines")
local tipTotals = panel.Receipt:WaitForChild("Tips")
local tipButton = pass:WaitForChild("Tip")
local giveButton = pass:WaitForChild("Give")
local tipAmounts = pass:WaitForChild("Amounts")
local giveAmounts = pass:WaitForChild("GiveAmounts")
local barcode = pass:WaitForChild("Barcode")
local commentsCard = panel:WaitForChild("Comments")
local closeButton = commentsCard:WaitForChild("Close")
local bio = pass:WaitForChild("Bio"):WaitForChild("Text") :: TextBox
local likeButton = pass:WaitForChild("Like")
local editButton = pass:WaitForChild("Edit")
local commentBox = commentsCard:WaitForChild("Write"):WaitForChild("Box") :: TextBox
local postButton = commentsCard.Write:WaitForChild("Post")
local commentList = commentsCard:WaitForChild("List") :: ScrollingFrame
local emptyLabel = commentsCard:WaitForChild("Empty")
local templates = gui:WaitForChild("Templates")
local openButton = gui:WaitForChild("Open")
local toggle = gui:WaitForChild("ProfileControls"):WaitForChild("Toggle") :: InputAction
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local requestRemote = remotes:WaitForChild("Profile_Request") :: RemoteFunction
local reportRemote = remotes:WaitForChild("Report_Request") :: RemoteFunction
local changedRemote = remotes:WaitForChild("Profile_Changed") :: RemoteEvent

local shown = nil
local editing = false
local sending = false
local noticeId = 0
local choosing: string? = nil

local function viewing(): number?
	return gui:GetAttribute("Viewing") :: number?
end

local function say(text: string?)
	noticeId += 1
	local id = noticeId
	notice.Text = text or ""
	notice.Visible = text ~= nil
	if text then
		task.delay(NOTICE_SECONDS, function()
			if noticeId == id then
				notice.Visible = false
			end
		end)
	end
end

local function robux(amount: number): string
	local text = string.format("%d", amount)
	local grouped = string.gsub(string.reverse(text), "(%d%d%d)", "%1,")
	return ROBUX .. string.gsub(string.reverse(grouped), "^,", "")
end

local function duration(seconds: number): string
	local minutes = math.floor(seconds / 60)
	if minutes < 60 then
		return `{minutes}m`
	end
	return `{math.floor(minutes / 60)}h {minutes % 60}m`
end

local function age(seconds: number): string
	for _, unit in AGES do
		if seconds >= unit[1] then
			return `{math.floor(seconds / unit[1])}{unit[2]} ago`
		end
	end
	return "just now"
end

local function statText(row, profile): string
	if row.kind == "text" then
		return profile.favorite or "None yet"
	end
	local value = profile.stats[row.key] or 0
	return if row.kind == "time" then duration(value) else tostring(math.floor(value))
end

local function clear(list: Instance)
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local request

local function drawReceipt(profile)
	clear(receipt)
	local order = 0
	local function place(line: GuiObject)
		order += 1
		line.LayoutOrder = order
		line.Parent = receipt
	end
	for _, section in Config.Receipt do
		local heading = templates.Heading:Clone()
		heading.Text = section.name
		place(heading)
		for _, row in section.rows do
			local line = templates.Line:Clone()
			line.Title.Text = row.name
			line.Value.Text = if profile then statText(row, profile) else ""
			place(line)
		end
	end
end

local function report(ownerId: number, commentId: number)
	local ok, reply = pcall(function()
		return reportRemote:InvokeServer("Comment", ownerId, commentId)
	end)
	if viewing() ~= ownerId then
		return
	end
	if ok and reply.ok then
		request("View")
	end
	say(if ok and reply.message then reply.message else Reports.Text.failed)
end

local function drawComments(profile)
	clear(commentList)
	local count = 0
	for index, comment in profile.comments do
		if BlockedUsers.has(comment.by) then
			continue
		end
		count += 1
		local row = templates.Comment:Clone()
		row.LayoutOrder = index
		row.Face.Image = string.format(THUMB, comment.by)
		row.Author.Text = comment.name or "Unknown"
		row.Age.Text = age(profile.now - comment.at)
		row.Body.Text = comment.text
		row.TakeDown.Visible = comment.mine
		row.TakeDown.Activated:Connect(function()
			request("Remove", comment.id)
		end)
		local sureUntil = 0
		row.Report.Visible = not comment.wrote
		row.Report.Activated:Connect(function()
			if os.clock() < sureUntil then
				report(profile.userId, comment.id)
				return
			end
			sureUntil = os.clock() + Reports.SureSeconds
			row.Report.Text = SURE_TEXT
			task.delay(Reports.SureSeconds, function()
				if row.Parent then
					row.Report.Text = templates.Comment.Report.Text
				end
			end)
		end)
		row.Parent = commentList
	end
	emptyLabel.Visible = count == 0
	commentsCard.Count.Text = tostring(count)
end

local function drawPassFoot()
	local other = shown ~= nil and shown.userId ~= player.UserId
	local owner = if other then Players:GetPlayerByUserId(shown.userId) else nil
	local tipping = owner ~= nil and choosing == "Robux"
	local giving = owner ~= nil and choosing == "Cash"
	tipButton.Visible = owner ~= nil and not tipping and not giving
	tipAmounts.Visible = tipping
	giveButton.Visible = tipButton.Visible
	giveAmounts.Visible = giving
	barcode.Visible = owner == nil
	if shown then
		pass.Since.Text = `MEMBER SINCE {string.upper(os.date("%b %Y", shown.since) :: string)}`
	else
		pass.Since.Text = "MEMBER SINCE"
	end
end

local function draw(profile)
	shown = profile
	local own = profile.userId == player.UserId
	drawPassFoot()
	tipTotals.Tipped.Value.Text = robux(profile.stats.Tipped or 0)
	tipTotals.Received.Value.Text = robux(profile.stats.TipsReceived or 0)
	likeButton.Text = `Likes  {profile.likes}`
	likeButton.AutoButtonColor = not own
	likeButton.BackgroundColor3 = if profile.liked then LIKED else IDLE
	editButton.Visible = own
	if not editing then
		bio.Text = profile.bio
		bio.PlaceholderText = if own then "Say something about yourself" else "Keeps to themselves"
	end
	commentBox.TextEditable = not own
	commentBox.PlaceholderText = if own then "You can't comment on your own profile" else "Leave a comment"
	postButton.AutoButtonColor = not own
	postButton.BackgroundTransparency = if own then 0.6 else 0
	postButton.TextTransparency = if own then 0.4 else 0
	drawReceipt(profile)
	drawComments(profile)
end

local function setEditing(value: boolean)
	editing = value
	bio.TextEditable = value
	bio.Active = value
	bio.Selectable = value
	editButton.Text = if value then "Save" else "Edit"
end

request = function(action: string, value: any?): boolean
	local id = viewing()
	if not id or (sending and action ~= "View") then
		return false
	end
	sending = true
	local ok, reply = pcall(function()
		return requestRemote:InvokeServer(action, id, value)
	end)
	sending = false
	if viewing() ~= id then
		return false
	elseif not ok then
		say("Couldn't reach the server")
		return false
	end
	if reply.profile then
		draw(reply.profile)
	end
	if reply.message then
		say(reply.message)
	end
	if reply.waiting and action == "View" then
		task.delay(RETRY_SECONDS, function()
			if viewing() == id and not shown then
				request("View")
			end
		end)
	end
	return reply.ok
end

local function blank(id: number)
	local owner = Players:GetPlayerByUserId(id)
	shown = nil
	pass.Face.Image = string.format(PHOTO, id)
	pass.Title.Text = if owner then owner.DisplayName else ""
	pass.Handle.Text = if owner then `@{owner.Name}` else ""
	choosing = nil
	drawPassFoot()
	tipTotals.Tipped.Value.Text = ""
	tipTotals.Received.Value.Text = ""
	likeButton.Text = "Likes"
	likeButton.BackgroundColor3 = IDLE
	bio.Text = ""
	bio.PlaceholderText = ""
	editButton.Visible = false
	emptyLabel.Visible = false
	commentsCard.Count.Text = ""
	commentList.CanvasPosition = Vector2.zero
	clear(commentList)
	drawReceipt(nil)
end

local function close()
	gui:SetAttribute("Viewing", nil)
end

gui:GetAttributeChangedSignal("Viewing"):Connect(function()
	local id = viewing()
	setEditing(false)
	commentBox.Text = ""
	say(nil)
	gui:SetAttribute("Open", id ~= nil)
	panel.Visible = id ~= nil
	local selected = GuiService.SelectedObject
	if id then
		blank(id)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = closeButton
		end
		request("View")
	else
		if selected and selected:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
		requestRemote:InvokeServer("Close")
	end
end)

changedRemote.OnClientEvent:Connect(function(profile)
	if viewing() == profile.userId then
		draw(profile)
	end
end)

local function choose(kind: string?)
	choosing = kind
	drawPassFoot()
end

local function addBack(list: Frame, order: number)
	local back = templates:WaitForChild("Back"):Clone()
	back.LayoutOrder = order
	back.Activated:Connect(function()
		choose(nil)
	end)
	back.Parent = list
end

tipButton.Activated:Connect(function()
	choose("Robux")
end)
giveButton.Activated:Connect(function()
	choose("Cash")
end)
for index, amount in Give.Amounts do
	local button = templates:WaitForChild("GiveAmount"):Clone()
	button.LayoutOrder = index
	button.Text = Money.plain(amount)
	button.Activated:Connect(function()
		choose(nil)
		request("Give", amount)
	end)
	button.Parent = giveAmounts
end
addBack(giveAmounts, #Give.Amounts + 1)
for index, amount in Config.Tips.Amounts do
	local button = templates:WaitForChild("Amount"):Clone()
	button.LayoutOrder = index
	button.Text = robux(amount)
	button.Activated:Connect(function()
		local id = viewing()
		choose(nil)
		local ok, reply = pcall(function()
			return requestRemote:InvokeServer("Tip", id, amount)
		end)
		if viewing() == id and not (ok and reply.ok) then
			say(if ok and reply.message then reply.message else "Couldn't reach the server")
		end
	end)
	button.Parent = tipAmounts
end
addBack(tipAmounts, #Config.Tips.Amounts + 1)
likeButton.Activated:Connect(function()
	if shown and shown.userId ~= player.UserId then
		request("Like")
	end
end)
editButton.Activated:Connect(function()
	if not editing then
		setEditing(true)
		bio:CaptureFocus()
	elseif request("Bio", bio.Text) then
		setEditing(false)
		bio.Text = shown.bio
	end
end)

local function limit(box: TextBox, most: number)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local length = utf8.len(box.Text)
		if length and length > most then
			box.Text = string.sub(box.Text, 1, utf8.offset(box.Text, most + 1) - 1)
		end
	end)
end
limit(bio, Config.Bio.MaxLength)
limit(commentBox, Config.Comments.MaxLength)

local function post()
	if shown and shown.userId ~= player.UserId and commentBox.Text ~= "" and request("Comment", commentBox.Text) then
		commentBox.Text = ""
	end
end
postButton.Activated:Connect(post)
commentBox.FocusLost:Connect(function(entered)
	if entered then
		post()
	end
end)

closeButton.Activated:Connect(close)
MenuKit.closeForOthers(gui, close)
toggle.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() or player:GetAttribute("CameraUp") then
		return
	elseif viewing() then
		if not GuiService.SelectedObject then
			close()
		end
	elseif not player:GetAttribute("GameView") then
		gui:SetAttribute("Viewing", player.UserId)
	end
end)
player:GetAttributeChangedSignal("GameView"):Connect(function()
	if player:GetAttribute("GameView") then
		close()
	end
end)
Players.PlayerRemoving:Connect(function(left)
	if left.UserId == viewing() then
		close()
	end
end)

local function fitScreen()
	local fit = Headset.room(gui) / FULL_SIZE
	scale.Scale = math.min(LARGEST, fit.X, fit.Y)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

openButton.Face.Image = string.format(THUMB, player.UserId)
panel.Visible = false
