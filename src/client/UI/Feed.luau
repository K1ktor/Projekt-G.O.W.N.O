-- Feed: the player's phone with HONKLE, a parody social app (server: FeedService, texts: server/FeedLines).
-- * Opened only by the player (Menu -> Phone, key in UI/Keys). It never opens, rings or pops up by itself; news that
--   was not seen yet is a small still dot on the Phone tile, not the red badge that makes the menu wobble.
-- * Posts arrive only while the phone is open. New ones wait behind a "NEW POSTS" pill so the text under the
--   finger never jumps.
-- * Like = the heart or two quick taps on the post. Comment = one ready-made line per post, picked by the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local Feed = {}

local MINT = Color3.fromRGB(24, 170, 140)
local HEART = Color3.fromRGB(255, 70, 100)
local INK = Color3.fromRGB(34, 32, 58)
local GREY = Color3.fromRGB(112, 110, 144)
local PAPER = Color3.fromRGB(236, 238, 250)
local WHITE = Color3.new(1, 1, 1)
local BATCH = 8 -- cards built at once; more when the player scrolls near the end
local DOUBLE_TAP = 0.35
local GROW = 240 -- s: how fast the made-up likes arrive

local me = Players.LocalPlayer
local ctx: any
local panel: any
local scroller: ScrollingFrame
local pill: TextButton
local empty: TextLabel
local tabs: { [string]: TextButton } = {}
local tab = "All"
local posts: { any } = {} -- newest first, what the list shows
local fresh: { any } = {} -- arrived while reading, newest first
local liked: { [number]: boolean } = {}
local said: { [number]: boolean } = {}
local cards: { [number]: any } = {}
local built = 0 -- how many of the filtered posts have a card
local lastAction = 0

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------
local function ago(at: number): string
	local s = math.max(0, Theme.Now() - at)
	if s < 20 then
		return "now"
	elseif s < 60 then
		return math.floor(s) .. "s"
	elseif s < 3600 then
		return math.floor(s / 60) .. "m"
	end
	return math.floor(s / 3600) .. "h"
end

local function likesOf(post: any): number
	local age = math.max(0, Theme.Now() - post.At)
	return math.floor(post.Crowd * (1 - math.exp(-age / GROW))) + post.Likes
end

local function shown(post: any): boolean
	return tab == "All" or post.Owner == me.UserId
end

local function filtered(): { any }
	local out = {}
	for _, p in posts do
		if shown(p) then
			table.insert(out, p)
		end
	end
	return out
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local base = {
		Font = Theme.FontBody,
		TextSize = 19,
		TextColor3 = INK,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	}
	for k, v in props do
		base[k] = v
	end
	return Theme.Label(base)
end

----------------------------------------------------------------------
-- One post
----------------------------------------------------------------------
local function refresh(card: any)
	local post = card.Post
	local mine = liked[post.Id] == true
	card.Time.Text = "@" .. post.Handle .. "  ·  " .. ago(post.At)
	card.LikeButton.BackgroundColor3 = if mine then HEART else PAPER
	card.Heart.TextColor3 = if mine then WHITE else HEART
	card.Likes.Text = Config.FormatNumber(likesOf(post)) .. (if likesOf(post) == 1 then " like" else " likes")
	card.Likes.TextColor3 = if mine then WHITE else GREY
	local by = post.LikedBy
	card.LikedBy.Visible = by ~= nil
	if by then
		local who = if mine then "you" else by
		card.LikedBy.Text = "Liked by " .. who .. (if post.Likes > 1 then " and " .. (post.Likes - 1) .. " more here" else "")
	end
	local done = said[post.Id] == true
	card.Say.Text = if done then "COMMENTED" else "COMMENT"
	Theme.SetButtonEnabled(card.Say, not done)
end

local function addComment(card: any, comment: any)
	card.Count += 1
	local real = comment.Real == true
	local label = text(card.Comments, {
		Text = comment.By .. ":  " .. comment.Text,
		TextSize = 17,
		TextColor3 = if real then MINT else GREY,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = card.Count,
	})
	label.Name = "Comment"
end

local function pop(card: any)
	local scale = card.Heart:FindFirstChild("Pop") :: UIScale
	scale.Scale = 1.7
	Theme.Tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.PlaySound("Select", 0.4, 1.35)
end

-- the server skips actions that come faster than this
local function tooFast(): boolean
	local now = os.clock()
	if now - lastAction < 0.25 then
		return true
	end
	lastAction = now
	return false
end

-- shown at once, the server's number comes a moment later
local function like(card: any, onlyOn: boolean?)
	local post = card.Post
	local on = not liked[post.Id]
	if on or not onlyOn then
		if tooFast() then
			return
		end
		liked[post.Id] = on or nil
		post.Likes = math.max(0, post.Likes + (if on then 1 else -1))
		if on then
			post.LikedBy = me.DisplayName
		elseif post.Likes == 0 then
			post.LikedBy = nil
		end
		ctx.Fire("FeedAction", "Like", post.Id)
		refresh(card)
	end
	if on or onlyOn then
		pop(card)
	end
end

local function picture(parent: Instance, post: any)
	local pic = post.Pic
	local frame = Theme.new("Frame", {
		Name = "Picture",
		Size = UDim2.new(1, 0, 0, 150),
		ClipsDescendants = true,
		LayoutOrder = 3,
		Parent = parent,
	})
	Theme.Corner(frame, 14)
	Theme.Gradient(frame, pic.Colors[1], pic.Colors[2], 35)
	for i, p in { { 0.1, 0.25, -14 }, { 0.9, 0.3, 12 }, { 0.16, 0.8, 10 }, { 0.86, 0.82, -10 } } do
		if pic.Star or i <= 2 then
			Theme.Label({
				Text = pic.Emoji,
				TextSize = 40,
				TextTransparency = 0.25,
				TextStrokeTransparency = 1,
				Rotation = p[3],
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(p[1], p[2]),
				Size = UDim2.fromOffset(56, 56),
				Parent = frame,
			})
		end
	end
	if pic.Star then
		local av = Theme.Avatar(frame, pic.Star, UDim2.fromOffset(114, 133))
		av.AnchorPoint = Vector2.new(0.5, 0.5)
		av.Position = UDim2.fromScale(0.5, 0.5)
	else
		Theme.Label({
			Text = pic.Emoji,
			TextSize = 92,
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(130, 130),
			Parent = frame,
		})
	end
end

local function build(post: any, order: number)
	local frame = Theme.new("TextButton", { -- a button only for the double tap
		Name = "Post",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = WHITE,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = order,
		Parent = scroller,
	})
	Theme.Corner(frame, 18)
	Theme.Padding(frame, 12)
	Theme.List(frame, 8)

	local head = Theme.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 1, Parent = frame })
	if post.Star then
		Theme.Avatar(head, post.Star, UDim2.fromOffset(48, 56), post.Mutation)
	else
		local circle = Theme.new("Frame", { BackgroundColor3 = post.Color, Position = UDim2.fromOffset(0, 3), Size = UDim2.fromOffset(50, 50), Parent = head })
		Theme.Corner(circle, 25)
		Theme.Label({ Text = post.Emoji, TextSize = 30, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = circle })
	end
	local own = post.Owner == me.UserId
	text(head, {
		Text = post.Name,
		Font = Theme.Font,
		TextSize = 22,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(60, 4),
		Size = UDim2.new(1, if own then -164 else -60, 0, 26),
	})
	if own then
		local tag = Theme.new("Frame", { Name = "Mine", BackgroundColor3 = MINT, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 5), Size = UDim2.fromOffset(96, 24), Parent = head })
		Theme.Corner(tag, 12)
		text(tag, { Text = "YOUR STAR", TextSize = 14, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
	end
	local time = text(head, { Text = "", TextSize = 16, TextColor3 = GREY, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(60, 30), Size = UDim2.new(1, -60, 0, 20) })

	text(frame, { Name = "Text", Text = post.Text, TextSize = 20, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 2 })
	if post.Pic then
		picture(frame, post)
	end

	local bar = Theme.new("Frame", { Name = "Bar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4, Parent = frame })
	local heartButton = Theme.new("TextButton", { Name = "Like", AutoButtonColor = false, Text = "", BackgroundColor3 = PAPER, Size = UDim2.fromOffset(168, 44), Parent = bar })
	Theme.Corner(heartButton, 22)
	local heart = Theme.Label({ Name = "Heart", Text = "♥", Font = Theme.FontBody, TextSize = 30, TextStrokeTransparency = 1, Position = UDim2.fromOffset(8, 2), Size = UDim2.fromOffset(38, 40), Parent = heartButton })
	Theme.new("UIScale", { Name = "Pop", Parent = heart })
	local likes = text(heartButton, { Name = "Count", Text = "", TextSize = 17, TextWrapped = false, Position = UDim2.fromOffset(50, 0), Size = UDim2.new(1, -56, 1, 0) })

	local card: any = { Post = post, Frame = frame, Time = time, LikeButton = heartButton, Heart = heart, Likes = likes, Count = 0 }
	card.Say = Theme.Button({
		Name = "Say",
		Text = "COMMENT",
		Color = MINT,
		TextSize = 19,
		Radius = 20,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -2, 0, 2),
		Size = UDim2.fromOffset(148, 40),
		Parent = bar,
		Callback = function()
			if not said[post.Id] and not tooFast() then
				said[post.Id] = true
				ctx.Fire("FeedAction", "Comment", post.Id)
				refresh(card)
			end
		end,
	})
	card.LikedBy = text(frame, { Name = "LikedBy", Text = "", TextSize = 16, TextColor3 = HEART, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 5 })
	card.Comments = Theme.new("Frame", { Name = "Comments", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 6, Parent = frame })
	Theme.List(card.Comments, 4)
	for _, c in post.Comments do
		addComment(card, c)
	end

	heartButton.Activated:Connect(function()
		like(card)
	end)
	local tapped = -math.huge
	frame.Activated:Connect(function()
		local now = os.clock()
		if now - tapped < DOUBLE_TAP then
			tapped = -math.huge
			like(card, true)
		else
			tapped = now
		end
	end)
	cards[post.Id] = card
	refresh(card)
end

----------------------------------------------------------------------
-- The list
----------------------------------------------------------------------
local function clear()
	for _, card in cards do
		card.Frame:Destroy()
	end
	cards = {}
	built = 0
end

local function more()
	local list = filtered()
	for i = built + 1, math.min(built + BATCH, #list) do
		build(list[i], i)
		built = i
	end
end

local function refreshPill()
	local n = 0
	for _, p in fresh do
		n += if shown(p) then 1 else 0
	end
	pill.Visible = n > 0
	pill.Text = if n == 1 then "1 NEW POST" else n .. " NEW POSTS"
end

local function redraw()
	clear()
	scroller.CanvasPosition = Vector2.zero
	more()
	empty.Visible = built == 0
	empty.Text = if tab == "All" then "Loading honks..." else "Your influencers are still shy.\nPut one in your base and look here again!"
	refreshPill()
end

local function showFresh()
	for i = #fresh, 1, -1 do
		table.insert(posts, 1, fresh[i])
	end
	fresh = {}
	redraw()
end

local function setTab(name: string)
	tab = name
	for id, button in tabs do
		Theme.SetButtonColor(button, if id == name then MINT else Theme.Colors.Grey)
	end
	showFresh()
end

----------------------------------------------------------------------
-- The dot on the Phone tile
----------------------------------------------------------------------
local seen = 0

local function newest(): number
	local id = Workspace:GetAttribute("FeedSeq")
	return if type(id) == "number" then id else 0
end

local function refreshDot()
	local tile = ctx.MenuButtons and ctx.MenuButtons.Feed
	if not tile then
		return
	end
	if panel.IsOpen then
		seen = newest()
	end
	local dot = tile:FindFirstChild("NewDot")
	if not dot then
		dot = Theme.new("Frame", { Name = "NewDot", BackgroundColor3 = Theme.Colors.Cyan, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(16, 16), ZIndex = 6, Parent = tile })
		Theme.Corner(dot, 8)
		Theme.Stroke(dot, Theme.Ink, 2.5)
	end
	dot.Visible = newest() > seen
end

----------------------------------------------------------------------
-- Server
----------------------------------------------------------------------
local function setOf(ids: any): { [number]: boolean }
	local out = {}
	for _, id in if type(ids) == "table" then ids else {} do
		out[id] = true
	end
	return out
end

local function onState(state: any)
	if type(state) ~= "table" then
		return
	end
	if state.Kind == "All" then
		posts, fresh = state.Posts, {}
		liked, said = setOf(state.Liked), setOf(state.Said)
		if panel.IsOpen then
			redraw()
		end
	elseif state.Kind == "Post" then
		table.insert(fresh, 1, state.Post)
		refreshPill()
	elseif state.Kind == "Update" then
		for _, list in { posts, fresh } do
			for _, post in list do
				if post.Id == state.Id then
					post.Likes, post.LikedBy = state.Likes, state.LikedBy
					local card = cards[post.Id]
					if state.Comment then
						table.insert(post.Comments, state.Comment)
						if card then
							addComment(card, state.Comment)
						end
					end
					if card then
						refresh(card)
					end
				end
			end
		end
	end
end

function Feed.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🦆 HONKLE", Color = MINT, Width = 470, Height = 720 })
	ctx.RegisterPanel("Feed", panel)

	-- the window becomes a phone: thick dark case, side buttons, home bar
	local window = panel.Frame
	local case = window:FindFirstChildOfClass("UIStroke")
	if case then
		case.Color, case.Thickness = Color3.fromRGB(24, 22, 40), 11
	end
	for _, y in { 130, 200 } do
		Theme.Corner(Theme.new("Frame", { Name = "SideButton", BackgroundColor3 = Color3.fromRGB(60, 56, 92), Position = UDim2.new(1, 9, 0, y), Size = UDim2.fromOffset(7, 52), ZIndex = 0, Parent = window }), 3)
	end
	Theme.Corner(Theme.new("Frame", { Name = "HomeBar", BackgroundColor3 = WHITE, BackgroundTransparency = 0.35, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(150, 6), ZIndex = 5, Parent = window }), 3)

	local content = panel.Content
	content.Position, content.Size = UDim2.fromOffset(12, 72), UDim2.new(1, -24, 1, -92)
	for i, t in { { "All", "FOR YOU" }, { "Mine", "MY STARS" } } do
		tabs[t[1]] = Theme.Button({
			Name = "Tab" .. t[1],
			Text = t[2],
			Color = if t[1] == tab then MINT else Theme.Colors.Grey,
			TextSize = 21,
			Position = UDim2.new((i - 1) / 2, if i == 1 then 2 else 5, 0, 2),
			Size = UDim2.new(0.5, -7, 0, 42),
			Parent = content,
			Callback = function()
				setTab(t[1])
			end,
		})
	end

	scroller = Theme.Scroller(content, { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52), ScrollBarThickness = 8 })
	local pad = scroller:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 2), UDim.new(0, 12)
	Theme.List(scroller, 12)
	empty = Theme.Label({ Name = "Empty", Text = "", TextSize = 22, Font = Theme.FontBody, TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(20, 140), Size = UDim2.new(1, -40, 0, 120), Parent = content })
	pill = Theme.Button({
		Name = "NewPosts",
		Text = "",
		Color = Theme.Colors.Blue,
		TextSize = 19,
		Radius = 20,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(200, 40),
		ZIndex = 5,
		Parent = content,
		Callback = showFresh,
	})
	pill.Visible = false

	scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if panel.IsOpen and built > 0 and scroller.CanvasPosition.Y + scroller.AbsoluteSize.Y * 2 > scroller.AbsoluteCanvasSize.Y then
			more()
		end
	end)

	Remotes.Event("FeedState").OnClientEvent:Connect(onState)
	table.insert(panel.OnOpen, function()
		showFresh() -- what we had last time, until the server answers
		refreshDot()
		ctx.Fire("FeedAction", "Open")
		local token = panel.Session + 1
		panel.Session = token
		while panel.IsOpen and panel.Session == token do -- times and likes move on
			task.wait(5)
			for _, card in cards do
				refresh(card)
			end
		end
	end)
	panel.Session = 0
	local close = panel.Close
	function panel.Close(self: any)
		if not self.IsOpen then
			return
		end
		close(self)
		ctx.Fire("FeedAction", "Close")
		task.delay(0.3, function()
			if not panel.IsOpen then
				clear() -- pictures of influencers cost memory
			end
		end)
	end
	Workspace:GetAttributeChangedSignal("FeedSeq"):Connect(refreshDot)
	seen = 0
	refreshDot()
end

return Feed
