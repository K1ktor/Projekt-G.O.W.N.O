-- Invite panel: invite friends -> OP Squad Crates (server: InviteService, Config.Invites).
-- snapshot.Invite = { Friends, Crates = {[crateId]=n}, Milestones = {["n"]=true}, FirstInviteDone, DailyLeft, Invited, RefSeconds }
-- INVITE button -> SocialService invite prompt (LaunchData "ref=<userId>" as a fallback to ReferredByPlayerId).
-- Rewards only for VERIFIED joins: a new player joins through the invite/link and plays Config.Invites.PlayMinutes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local CrateShop = require(script.Parent.CrateShop)

local Invite = {}

local ctx: any
local panel: any
local player = Players.LocalPlayer

local statsLabel: TextLabel
local invitedBanner: TextLabel
local claimSection: Frame
local claimGrid: Frame
local claimCards: { [string]: any } = {}
local milestoneCards: { any } = {}

local SQUAD_BLUE = Color3.fromRGB(60, 220, 255)

local function cfg(): any
	return Config.Invites or {}
end

local function rewardsText(rewards: any): string
	local parts = {}
	for _, r in rewards or {} do
		if r.Kind == "Crate" then
			local c = Config.Crates[r.CrateId]
			local n = tonumber(r.Count) or 1
			table.insert(parts, (if n > 1 then n .. "x " else "") .. (c and c.Name or "Crate"))
		elseif r.Kind == "Cash" then
			table.insert(parts, Theme.Money(r.Amount))
		end
	end
	return table.concat(parts, " + ")
end

----------------------------------------------------------------------
-- Invite prompt
----------------------------------------------------------------------
local function promptInvite()
	task.spawn(function()
		local okCan, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if not okCan or not can then
			ctx.Toast("Invites aren't available right now. Try again later!", Theme.Colors.Red)
			return
		end
		local ok = pcall(function()
			local opts = Instance.new("ExperienceInviteOptions")
			opts.PromptMessage = "Bring your squad! You BOTH get crates 🔥"
			opts.LaunchData = "ref=" .. tostring(player.UserId)
			SocialService:PromptGameInvite(player, opts)
		end)
		if not ok then
			pcall(function()
				SocialService:PromptGameInvite(player)
			end)
		end
	end)
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------
local function header(parent: Instance, text: string, order: number): TextLabel
	return Theme.Label({
		Text = text,
		TextSize = 26,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = order,
		Parent = parent,
	})
end

local function info(parent: Instance, text: string, order: number, color: Color3?): TextLabel
	local l = Theme.Label({
		Text = text,
		TextSize = 17,
		Font = Theme.FontBody,
		TextColor3 = color or Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	return l
end

local function grid(parent: Instance, cell: Vector2, order: number): Frame
	local g = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = g,
	})
	return g
end

local function card(parent: Instance, order: number, color: Color3): (Frame, UIStroke)
	local f = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(f, 16)
	local st = Theme.Stroke(f, color, 4)
	Theme.Gradient(f, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	return f, st
end

-- showcase card of an invite-only crate with its odds
local function showcase(parent: Instance, crate: any, order: number, howText: string)
	local f = card(parent, order, Theme.Lighten(crate.Color, 0.2))
	local box = Theme.new("Frame", {
		BackgroundColor3 = crate.Color,
		Position = UDim2.fromOffset(14, 14),
		Size = UDim2.fromOffset(64, 64),
		Parent = f,
	})
	Theme.Corner(box, 12)
	Theme.Stroke(box, Theme.Colors.White, 3)
	Theme.Label({ Text = if crate.Id == "ultra_squad" then "👑" else "👥", TextSize = 34, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = box })
	Theme.Label({
		Text = string.upper(crate.Name),
		TextSize = 20,
		TextStrokeTransparency = 0,
		TextColor3 = Theme.Lighten(crate.Color, 0.35),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(88, 12),
		Size = UDim2.new(1, -96, 0, 26),
		Parent = f,
	})
	Theme.Label({
		Text = howText,
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Position = UDim2.fromOffset(88, 38),
		Size = UDim2.new(1, -96, 0, 40),
		Parent = f,
	})
	local odds = {}
	for _, e in CrateShop.ComputeOdds(crate, false) do
		table.insert(odds, string.format('<font color="#%s">%s %d%%</font>', Theme.RarityColor(e.rarity):ToHex(), e.rarity, math.floor(e.percent + 0.5)))
	end
	Theme.Label({
		Text = table.concat(odds, "  ") .. "\nALWAYS MUTATED ✨",
		RichText = true,
		TextSize = 16,
		TextStrokeTransparency = 0.3,
		TextWrapped = true,
		Position = UDim2.fromOffset(10, 86),
		Size = UDim2.new(1, -20, 1, -94),
		Parent = f,
	})
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
local function claimCount(s: any): number
	local n = 0
	local iv = s and s.Invite
	if type(iv) == "table" and type(iv.Crates) == "table" then
		for _, c in iv.Crates do
			n += tonumber(c) or 0
		end
	end
	return n
end

local function refreshClaims(iv: any)
	local crates = if type(iv.Crates) == "table" then iv.Crates else {}
	local any = false
	for _, entry in claimCards do
		entry.frame.Visible = false
	end
	for id, n in crates do
		local crate = Config.Crates[id]
		if crate and (tonumber(n) or 0) > 0 then
			any = true
			local entry = claimCards[id]
			if not entry then
				local f = card(claimGrid, crate.Order or 0, Theme.Lighten(crate.Color, 0.2))
				local lbl = Theme.Label({ Text = "", TextSize = 18, TextStrokeTransparency = 0, TextWrapped = true, Position = UDim2.fromOffset(6, 8), Size = UDim2.new(1, -12, 0, 50), Parent = f })
				local crateId = id
				Theme.Button({
					Text = "OPEN!",
					Color = Theme.Colors.Green,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -8),
					Size = UDim2.new(1, -16, 0, 38),
					TextSize = 20,
					Radius = 10,
					Parent = f,
					Callback = function()
						ctx.Fire("InviteAction", "Claim", crateId)
						panel:Close()
					end,
				})
				entry = { frame = f, label = lbl }
				claimCards[id] = entry
			end
			entry.frame.Visible = true
			entry.label.Text = string.format("%s\nx%d", crate.Name, n)
		end
	end
	claimSection.Visible = any
	claimGrid.Visible = any
end

local function refresh()
	local s = ctx.Snapshot
	local iv = s and s.Invite
	if type(iv) ~= "table" then
		return
	end
	local friends = tonumber(iv.Friends) or 0
	statsLabel.Text = string.format("👥 Friends brought: %d   •   Can still count today: %d", friends, tonumber(iv.DailyLeft) or 0)
	if iv.Invited then
		local left = math.max(0, (cfg().PlayMinutes or 10) * 60 - (tonumber(iv.RefSeconds) or 0))
		invitedBanner.Text = string.format("🎁 A friend invited you! Play %s more and they get a SQUAD CRATE. Then invite YOUR friends!", Theme.Time(left))
		invitedBanner.Visible = true
	else
		invitedBanner.Visible = false
	end
	refreshClaims(iv)
	for _, m in milestoneCards do
		local done = type(iv.Milestones) == "table" and iv.Milestones[tostring(m.friends)] == true
		m.status.Text = if done then "✅ CLAIMED" else string.format("%d / %d", math.min(friends, m.friends), m.friends)
		m.status.TextColor3 = if done then Theme.Colors.Green else Theme.Colors.White
		m.stroke.Color = if done then Theme.Colors.Green elseif friends >= m.friends then Theme.Colors.Yellow else Theme.Colors.Dark
		m.frame.BackgroundTransparency = if done then 0.45 else 0
	end
end

local function refreshBadge()
	local btn = ctx.MenuButtons and ctx.MenuButtons.Invite
	if not btn then
		return
	end
	local n = claimCount(ctx.Snapshot)
	local badge = btn:FindFirstChild("Badge") :: Frame?
	if badge then
		badge.Visible = n > 0
		local t = badge:FindFirstChild("Text") :: TextLabel?
		if t then
			t.Text = tostring(n)
		end
	end
	local cap = btn:FindFirstChild("Caption") :: TextLabel?
	if cap then
		cap.Text = if n > 0 then "OPEN!" else "Invite"
		cap.TextColor3 = if n > 0 then Theme.Colors.Yellow else Theme.Colors.White
	end
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function Invite.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "👥 INVITE FRIENDS", Color = SQUAD_BLUE, Width = 920, Height = 620 })
	ctx.RegisterPanel("Invite", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)

	header(scroller, "🔥 BRING YOUR SQUAD = TURBO OP CRATES", 1)
	info(
		scroller,
		string.format(
			"Every friend who joins through your invite and plays %d min gives you a SQUAD CRATE (Mythic+ only, always mutated). Hit milestones for ULTRA Squad Crates (60%% SECRET)!",
			cfg().PlayMinutes or 10
		),
		2,
		Theme.Colors.White
	)

	local btnRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 3, Parent = scroller })
	Theme.Button({
		Text = "📨 INVITE FRIENDS",
		Color = SQUAD_BLUE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 58),
		TextSize = 26,
		Radius = 14,
		Parent = btnRow,
		Callback = promptInvite,
	})

	statsLabel = info(scroller, "", 4, Theme.Colors.Yellow)
	invitedBanner = info(scroller, "", 5, Theme.Colors.Green)
	invitedBanner.Visible = false

	claimSection = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 6, Visible = false, Parent = scroller })
	header(claimSection, "🎁 YOUR CRATES - OPEN THEM!", 1)
	claimGrid = grid(scroller, Vector2.new(170, 130), 7)
	claimGrid.Visible = false

	header(scroller, "📦 INVITE-ONLY CRATES", 8)
	local showGrid = grid(scroller, Vector2.new(420, 170), 9)
	local squad = Config.Crates.squad
	local ultra = Config.Crates.ultra_squad
	if squad then
		showcase(showGrid, squad, 1, string.format("+1 for every friend who joins and plays %d min.", cfg().PlayMinutes or 10))
	end
	if ultra then
		showcase(showGrid, ultra, 2, "Milestone rewards for bringing 3, 5, 10, 25 friends.")
	end

	header(scroller, "🏆 MILESTONES", 10)
	local msGrid = grid(scroller, Vector2.new(160, 150), 11)
	for i, m in cfg().Milestones or {} do
		local f, st = card(msGrid, i, Theme.Colors.Dark)
		Theme.Label({ Text = string.format("%d FRIEND%s", m.Friends, if m.Friends == 1 then "" else "S"), TextSize = 18, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24), Parent = f })
		Theme.Label({ Text = rewardsText(m.Rewards), TextSize = 15, Font = Theme.FontBody, TextWrapped = true, TextStrokeTransparency = 0.3, Position = UDim2.fromOffset(6, 36), Size = UDim2.new(1, -12, 0, 60), Parent = f })
		local status = Theme.Label({ Text = "", TextSize = 18, TextStrokeTransparency = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -12, 0, 30), Parent = f })
		table.insert(milestoneCards, { friends = m.Friends, status = status, stroke = st, frame = f })
	end

	header(scroller, "ℹ️ HOW IT WORKS", 12)
	info(
		scroller,
		string.format(
			"• Invite friends with the button, or send your invite link anywhere: Instagram, TikTok, X, Facebook, Discord.\n"
				.. "• It counts when a NEW player joins through your invite/link and plays %d minutes. Sharing alone doesn't give rewards.\n"
				.. "• Alt accounts younger than %d days don't count. Up to %d friends per day.\n"
				.. "• Your friend gets a free %s too!\n"
				.. "• First invite you send: free %s.",
			cfg().PlayMinutes or 10,
			cfg().MinAccountAgeDays or 3,
			cfg().DailyCap or 5,
			rewardsText(cfg().Welcome),
			rewardsText(cfg().FirstInvite)
		),
		13
	)

	-- first sent invite -> one-time small reward (server checks it's only once)
	pcall(function()
		SocialService.GameInvitePromptClosed:Connect(function(who: Player, recipientIds: { number })
			if who == player and type(recipientIds) == "table" and #recipientIds > 0 then
				local iv = ctx.Snapshot and ctx.Snapshot.Invite
				if not (type(iv) == "table" and iv.FirstInviteDone) then
					ctx.Fire("InviteAction", "PromptSent", #recipientIds)
				end
			end
		end)
	end)

	ctx.OpenInvite = function()
		ctx.OpenPanel("Invite")
	end
	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function()
		pcall(refreshBadge)
		if panel.IsOpen then
			pcall(refresh)
		end
	end)
	pcall(refreshBadge)
end

return Invite
