-- Crew panel: run one base together with friends (server: CoopService, Config.Coop).
-- snapshot.Crew = { HostId, HostName, HostOnline, ChipIn, Members = {{ UserId, Name, Paid, Online }}, Cut, HostBonus }
--  * no crew: pick a player and invite them to your base
--  * host: list of the crew (REMOVE) + free places to invite
--  * crew mate: what you get, GO THERE, chip-in switch, LEAVE
-- The incoming invite is a popup at the bottom, like a trade request.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local Coop = {}

local C = Config.Coop
local ACCENT = Color3.fromRGB(60, 220, 255)

local player = Players.LocalPlayer
local ctx: any
local panel: any
local list: ScrollingFrame
local popup: Frame
local popupLabel: TextLabel
local popupFrom: number? = nil
local popupToken = 0
local lastKey = ""

local function fire(action: string, a: any?, b: any?)
	ctx.Fire("CoopAction", action, a, b)
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------
local function text(order: number, value: string, size: number, color: Color3?, title: boolean?)
	Theme.Label({
		Text = value,
		TextSize = size,
		Font = if title then nil else Theme.FontBody,
		TextColor3 = color or Theme.Colors.White,
		TextStrokeTransparency = if title then 0 else 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = list,
	})
end

local function row(order: number, name: string, sub: string, subColor: Color3?, button: any?)
	local f = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 66),
		LayoutOrder = order,
		Parent = list,
	})
	Theme.Corner(f, 14)
	Theme.Stroke(f, Theme.Colors.Dark, 3)
	local w = if button then -190 else -32
	Theme.Label({
		Text = name,
		TextSize = 22,
		TextStrokeTransparency = 0,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, w, 0, 28),
		Parent = f,
	})
	Theme.Label({
		Text = sub,
		TextSize = 16,
		Font = Theme.FontBody,
		TextColor3 = subColor or Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(16, 36),
		Size = UDim2.new(1, w, 0, 22),
		Parent = f,
	})
	if button then
		Theme.Button({
			Text = button.Text,
			Color = button.Color,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(150, 46),
			TextSize = 20,
			Parent = f,
			Callback = button.Callback,
		})
	end
end

local function bigButton(order: number, label: string, color: Color3, cb: () -> ())
	Theme.Button({
		Text = label,
		Color = color,
		Size = UDim2.new(1, 0, 0, 52),
		TextSize = 22,
		LayoutOrder = order,
		Parent = list,
		Callback = cb,
	})
end

----------------------------------------------------------------------
-- Views
----------------------------------------------------------------------
local function percent(x: number): string
	return string.format("%d%%", math.floor(x * 100 + 0.5))
end

local function inviteRows(order: number, taken: { [number]: boolean })
	local found = false
	for _, p in Players:GetPlayers() do
		if p ~= player and not taken[p.UserId] then
			found = true
			order += 1
			local uid = p.UserId
			row(order, p.DisplayName, "@" .. p.Name, nil, {
				Text = "INVITE",
				Color = ACCENT,
				Callback = function()
					fire("Invite", uid)
				end,
			})
		end
	end
	if not found then
		text(order + 1, "Nobody else is on this server. Bring your friends!", 18, Theme.Colors.SubText)
		bigButton(order + 2, "INVITE FRIENDS", Theme.Colors.Green, function()
			ctx.OpenPanel("Invite")
		end)
	end
end

local function hostView(crew: any)
	local members = crew.Members
	if #members == 0 then
		text(1, "BUILD ONE BASE WITH YOUR FRIENDS", 26, nil, true)
		text(2, string.format(
			"Invite up to %d players to your base. They build it with you, defend it and show off their influencers there.\nYou earn +%s for every friend in your crew. They get a bonus of up to %s of your base's income, and you lose nothing!",
			C.MaxPartners, percent(C.HostBonus), percent(C.PartnerCut)
		), 17, Theme.Colors.SubText)
	else
		text(1, string.format("YOUR CREW  %d/%d", #members, C.MaxPartners), 26, nil, true)
		text(2, string.format("Crew bonus right now: +%s income", percent(crew.HostBonus or 0)), 18, Theme.Colors.Green)
	end
	local order, taken = 10, {}
	for _, m in members do
		order += 1
		taken[m.UserId] = true
		local state = if m.Online then "HERE" else "Offline"
		row(order, m.Name, string.format("%s  •  Paid %s for your base", state, Theme.Money(m.Paid)), if m.Online then Theme.Colors.Green else nil, {
			Text = "REMOVE",
			Color = Theme.Colors.Red,
			Callback = function()
				ctx.Confirm("REMOVE FROM CREW?", m.Name .. " goes back to their own base with their influencers.\nEverything built here stays yours.", "REMOVE", nil, function()
					fire("Kick", m.UserId)
				end)
			end,
		})
	end
	if #members < C.MaxPartners then
		text(50, "INVITE A PLAYER", 22, nil, true)
		inviteRows(50, taken)
	end
end

local function partnerView(crew: any)
	text(1, "CREW OF " .. string.upper(crew.HostName), 26, nil, true)
	if not crew.HostOnline then
		text(2, crew.HostName .. " isn't here right now. The crew starts by itself when you meet on a server.", 18, Theme.Colors.SubText)
	else
		text(2, string.format("Your bonus from this base: +%s/s", Theme.Money(crew.Cut)), 20, Theme.Colors.Green)
		text(3, string.format(
			"• Your %d best influencers stand on the Crew Stage here and still earn for you, so you have %d extra slots at home.\n• Stand in a glowing circle to build with your own cash. The building belongs to this base.\n• Lock the base with the LOCK button when you are inside.\n• Crates and stolen influencers you bring here go to your own base.",
			C.GuestSlots, C.GuestSlots
		), 16, Theme.Colors.SubText)
		bigButton(4, "GO TO THE CREW BASE", ACCENT, function()
			panel:Close()
			ctx.Fire("GoHome", "Crew")
		end)
		bigButton(5, if crew.ChipIn then "BUILD WITH MY CASH: ON" else "BUILD WITH MY CASH: OFF", if crew.ChipIn then Theme.Colors.Green else Theme.Colors.Grey, function()
			fire("ChipIn", not crew.ChipIn)
		end)
	end
	bigButton(6, "LEAVE CREW", Theme.Colors.Red, function()
		ctx.Confirm("LEAVE THE CREW?", "You keep all your influencers and cash.\nWhat you built in " .. crew.HostName .. "'s base stays there.", "LEAVE", nil, function()
			fire("Leave")
		end)
	end)
end

-- rebuilt only when something visible changed (snapshots come every second)
local function refresh(force: boolean?)
	local crew = ctx.Snapshot and ctx.Snapshot.Crew
	if type(crew) ~= "table" then
		return
	end
	local parts = { crew.HostId, crew.HostName, tostring(crew.HostOnline), tostring(crew.ChipIn), Theme.Money(crew.Cut), crew.HostBonus }
	for _, m in crew.Members do
		table.insert(parts, m.UserId .. tostring(m.Online) .. Theme.Money(m.Paid))
	end
	for _, p in Players:GetPlayers() do
		table.insert(parts, p.UserId)
	end
	local key = table.concat(parts, "|")
	if key == lastKey and not force then
		return
	end
	lastKey = key
	for _, ch in list:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	if crew.HostId ~= 0 then
		partnerView(crew)
	else
		hostView(crew)
	end
end

----------------------------------------------------------------------
-- Invite popup
----------------------------------------------------------------------
local function hidePopup()
	popupToken += 1
	popupFrom = nil
	popup.Visible = false
end

local function answer(accept: boolean)
	if popupFrom then
		fire("Respond", popupFrom, accept)
	end
	hidePopup()
end

local function buildPopup()
	popup = Theme.new("Frame", {
		Name = "CrewInvite",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 10)),
		Size = UDim2.fromOffset(460, 150),
		Visible = false,
		ZIndex = 20,
		Parent = ctx.Gui,
	})
	Theme.Corner(popup, 16)
	Theme.Stroke(popup, ACCENT, 3)
	Theme.HudScale(popup, nil, 170)
	Theme.Label({
		Text = "👥 CREW INVITE",
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 34),
		ZIndex = 21,
		Parent = popup,
	})
	popupLabel = Theme.Label({
		Text = "",
		TextSize = 16,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = true,
		Position = UDim2.fromOffset(16, 42),
		Size = UDim2.new(1, -32, 0, 40),
		ZIndex = 21,
		Parent = popup,
	})
	for i, b in { { "JOIN", Theme.Colors.Green, true }, { "NO THANKS", Theme.Colors.Red, false } } do
		Theme.Button({
			Text = b[1],
			Color = b[2],
			AnchorPoint = Vector2.new(i - 1, 0),
			Position = UDim2.new(i - 1, if i == 1 then 20 else -20, 0, 90),
			Size = UDim2.fromOffset(200, 46),
			TextSize = 20,
			ZIndex = 21,
			Parent = popup,
			Callback = function()
				answer(b[3])
			end,
		})
	end
end

local function onInvite(hostId: any, hostName: any, expiresIn: any)
	if type(hostId) ~= "number" then
		return
	end
	popupToken += 1
	local token = popupToken
	popupFrom = hostId
	popupLabel.Text = tostring(hostName) .. " wants to build one base with you! You keep your own base, cash and influencers."
	popup.Visible = true
	Theme.PlaySound("Notify")
	task.delay(math.max(1, tonumber(expiresIn) or 30), function()
		if popupToken == token then
			hidePopup()
		end
	end)
end

function Coop.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "👥 CREW", Color = ACCENT, Width = 760, Height = 620 })
	ctx.RegisterPanel("Crew", panel)
	list = Theme.Scroller(panel.Content)
	Theme.List(list, 10)
	buildPopup()

	table.insert(panel.OnOpen, function()
		refresh(true)
	end)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	task.spawn(function()
		Remotes.Event("CoopInvite").OnClientEvent:Connect(onInvite)
	end)
end

return Coop
