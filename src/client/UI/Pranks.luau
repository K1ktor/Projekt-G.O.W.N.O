-- Pranks: PRANK button (key J), the window with the five gadgets of Shared/Pranks, and everything a prank shows on
-- this client: words, the flying pie, cream on my screen, my own little hop. Rules and prices are checked by PrankService.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("Pranks"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local Feel = require(script.Parent.WeaponFeel)
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local Pranks = {}

local me = Players.LocalPlayer
local PINK = Color3.fromRGB(255, 90, 170)
local CREAM = Color3.fromRGB(255, 248, 232)
local ctx: any

local WORDS: { [string]: { any } } = {
	Fart = { "PFFFFT!", Color3.fromRGB(150, 230, 80), 2.6 },
	Kick = { "BOOT!", Color3.fromRGB(255, 190, 50), 2.2 },
	Pie = { "SPLAT!", CREAM, 2.6 },
	Pop = { "BOING!", Color3.fromRGB(255, 90, 200), 3 },
	Paper = { "WRAPPED!", Color3.new(1, 1, 1), 7 },
}

local function rootOf(p: Player?): BasePart?
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------
-- straight up and lower than a jump, so it can't push anybody off an island
local function hop(up: number)
	local root, char = rootOf(me), me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or root.Anchored or not hum or hum.Health <= 0 or hum.SeatPart or hum.PlatformStand or SpecialArea(char) then
		return
	end
	hum:ChangeState(Enum.HumanoidStateType.Jumping) -- this state writes its own velocity first
	task.wait()
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
end

-- cream around the edges, the middle stays clear
local function splat()
	if Keys.HudHidden() then
		return
	end
	local old = ctx.Gui:FindFirstChild("PieSplat")
	if old then
		old:Destroy()
	end
	local layer = Theme.new("Frame", { Name = "PieSplat", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 18, Parent = ctx.Gui })
	for _, b in { { 0.06, 0.12, 0.5 }, { 0.2, 0.0, 0.34 }, { 0.95, 0.2, 0.46 }, { 0.8, 0.02, 0.3 }, { 0.04, 0.9, 0.42 }, { 0.93, 0.95, 0.5 }, { 0.62, -0.02, 0.2 } } do
		local blob = Theme.new("Frame", {
			Name = "Blob",
			BackgroundColor3 = CREAM,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(b[1], b[2]),
			Size = UDim2.fromScale(b[3], b[3]),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			ZIndex = 18,
			Parent = layer,
		})
		Theme.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = blob })
		task.delay(1.2, function() -- slides down and fades
			Theme.Tween(blob, 1.3, { Position = UDim2.fromScale(b[1], b[2] + 0.18), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end)
	end
	Debris:AddItem(layer, 2.6)
end

local function flyingPie(from: Player?, victim: Player?)
	local a, b = rootOf(from), rootOf(victim)
	if not a or not b or Feel.Far(a.Position) then
		return
	end
	Feel.Play((from :: Player).Character, "Throw", 1.4)
	local pie = Instance.new("Part")
	pie.Name = "Pie"
	pie.Shape = Enum.PartType.Cylinder
	pie.Size = Vector3.new(0.5, 1.5, 1.5)
	pie.Color = CREAM
	pie.Material = Enum.Material.SmoothPlastic
	pie.Anchored, pie.CanCollide, pie.CanTouch, pie.CanQuery = true, false, false, false
	pie.CFrame = a.CFrame
	pie.Parent = workspace
	local start, t = a.Position + Vector3.new(0, 1.5, 0), 0
	while t < Plan.PieFlight and b.Parent do
		t += RunService.Heartbeat:Wait()
		local k = math.min(t / Plan.PieFlight, 1)
		local at = start:Lerp(b.Position + Vector3.new(0, 1.5, 0), k) + Vector3.new(0, math.sin(k * math.pi) * 1.5, 0)
		pie.CFrame = CFrame.new(at) * CFrame.Angles(k * 9, 0, math.pi / 2)
	end
	pie:Destroy()
end

local function onFx(kind: string, at: Vector3, victimId: number, fromId: number)
	local victim, from = Players:GetPlayerByUserId(victimId), Players:GetPlayerByUserId(fromId)
	if kind == "Throw" then
		flyingPie(from, victim)
		return
	end
	local word = WORDS[kind]
	if not word then
		return
	end
	local quiet = me:GetAttribute("FxQuality") == "Off" -- Settings -> Effects
	if victim == me then
		if Plan.Hop[kind] then
			task.spawn(hop, Plan.Hop[kind])
		elseif kind == "Pie" and not quiet then
			splat()
		end
	end
	if quiet then
		return
	end
	Feel.Word(at + Vector3.new(0, 3, 0), word[1], word[2], word[3])
	if kind ~= "Paper" then
		Feel.Impact(at, 0.35, word[2])
	end
	if kind == "Kick" and from and from.Character then
		Feel.Play(from.Character, "Recoil")
	end
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
-- the one the server would pick, for the line on the cards
local function nearest(): Player?
	local root = rootOf(me)
	local best, dist = nil :: Player?, Plan.Reach
	for _, p in if root then Players:GetPlayers() else {} do
		local hiding = p.Character and p.Character:GetAttribute("Disguise") -- a name on the card would give the plant away
		local other = if p ~= me and not hiding then rootOf(p) else nil
		if other and (other.Position - (root :: BasePart).Position).Magnitude <= dist then
			best, dist = p, (other.Position - (root :: BasePart).Position).Magnitude
		end
	end
	return best
end

local function noPranks(): boolean
	local s = ctx.Snapshot
	return s ~= nil and type(s.Settings) == "table" and s.Settings.NoPranks == true
end

local function build(): (any, () -> ())
	local panel = Theme.Panel(ctx.Gui, { Title = "🤡 PRANKS", Color = PINK, Width = 900, Height = 430, ShowCash = true })
	local content = panel.Content
	local row = Theme.new("Frame", { Name = "Gadgets", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -66), Parent = content })
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / #Plan.List, -10, 1, 0),
		CellPadding = UDim2.fromOffset(12, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	local cards = {}
	for i, def in Plan.List do
		local card = Theme.new("Frame", { Name = def.Id, BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = i, Parent = row })
		Theme.Corner(card, 18)
		Theme.Stroke(card, Theme.Colors.Dark, 3)
		Theme.Gradient(card, Theme.Lighten(def.Color, 0.1), Theme.Darken(def.Color, 0.45), 90)
		local function line(name: string, value: string, size: number, y: number, h: number, font: any?): TextLabel
			return Theme.Label({ Name = name, Text = value, TextSize = size, Font = font or Theme.FontTitle, Position = UDim2.new(0, 6, y, 0), Size = UDim2.new(1, -12, h, 0), Parent = card })
		end
		line("Emoji", def.Emoji, 52, 0.02, 0.25)
		Theme.Outline(line("Title", def.Name, 21, 0.27, 0.18), 2)
		line("Text", def.Text, 16, 0.45, 0.24, Theme.FontBody)
		local who = line("Who", "", 14, 0.69, 0.1, Theme.FontBody)
		who.TextColor3 = Color3.fromRGB(255, 215, 80)
		who.TextTruncate = Enum.TextTruncate.AtEnd
		who.TextWrapped = false
		local buy = Theme.Button({
			Name = "Use",
			Text = Theme.Money(def.Price),
			Color = Theme.Colors.Green,
			TextSize = 22,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -16, 0, 50),
			Parent = card,
			Callback = function()
				if noPranks() then
					ctx.Toast("🤡 Turn pranks on first!", Theme.Colors.Orange)
					return
				end
				panel:Close()
				ctx.Fire("PrankAction", "Use", def.Id)
			end,
		})
		cards[def.Id] = { Who = who, Buy = buy, Def = def }
	end

	Theme.Label({
		Name = "Note",
		Text = "Just for laughs: nobody loses cash, crates or influencers.",
		TextSize = 17,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, 0),
		Size = UDim2.new(1, -250, 0, 52),
		Parent = content,
	})
	local toggle: TextButton
	toggle = Theme.Button({
		Name = "Opt",
		Text = "",
		TextSize = 20,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(230, 52),
		Parent = content,
		Callback = function()
			ctx.Fire("PrankAction", "Opt", not noPranks())
		end,
	})

	local function refresh()
		local off = noPranks()
		local victim = nearest()
		local cash = ctx.Snapshot and tonumber(ctx.Snapshot.Cash) or 0
		toggle.Text = if off then "PRANKS: OFF" else "PRANKS: ON"
		Theme.SetButtonColor(toggle, if off then Theme.Colors.Grey else Theme.Colors.Green)
		for _, c in cards do
			local ok = not off and cash >= c.Def.Price
			if c.Def.Kind == "Player" then
				c.Who.Text = if victim then "on " .. victim.DisplayName else "nobody is close"
				ok = ok and victim ~= nil
			else
				c.Who.Text = if c.Def.Kind == "Ground" then "at your feet" else "stand at a base"
			end
			Theme.SetButtonColor(c.Buy, if ok then Theme.Colors.Green else Theme.Colors.Grey)
		end
	end
	return panel, refresh
end

function Pranks.Init(c: any)
	ctx = c
	local panel, refresh = build()
	ctx.RegisterPanel("Pranks", panel)
	table.insert(panel.OnOpen, function()
		while panel.IsOpen do
			refresh()
			task.wait(0.25)
		end
	end)

	-- left of DANCE; hidden in scenes and on seats together with it
	local slot = ctx.Gui:WaitForChild("SideActions"):WaitForChild("Inner")
	local open = Theme.new("TextButton", {
		Name = "PrankButton",
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -80, 0, 36),
		Size = UDim2.fromOffset(68, 68),
		ZIndex = 3,
		Parent = slot,
	})
	Theme.Corner(open, 68)
	Theme.Stroke(open, Color3.new(1, 1, 1), 3, 0)
	Theme.Gradient(open, Theme.Lighten(PINK, 0.2), Theme.Darken(PINK, 0.25), 90)
	local function caption(value: string, size: number, y: number, h: number)
		local l = Theme.Label({ Text = value, Font = Theme.FontTitle, TextSize = size, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.96, h), ZIndex = 4, Parent = open })
		Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = size, Parent = l })
		Theme.Outline(l, 2)
	end
	caption("🤡", 30, 0.38, 0.5)
	caption(if Theme.IsTouch() then "PRANK" else "PRANK [" .. Keys.Label("Pranks") .. "]", 13, 0.8, 0.26)
	local function toggle()
		ctx.TogglePanel("Pranks")
	end
	open.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		toggle()
	end)
	Keys.OnPress("Pranks", toggle)

	Remotes.Event("PrankFx").OnClientEvent:Connect(onFx)

	-- the sign on my own back can't be kicked by me; for others it has a key that no other prompt uses
	local function onSign(prompt: Instance)
		if prompt:IsA("ProximityPrompt") then
			(prompt :: any).KeyboardKeyCode = Keys.Get("Kick").Key
			prompt.Enabled = not (me.Character and prompt:IsDescendantOf(me.Character))
		end
	end
	CollectionService:GetInstanceAddedSignal(Plan.KickTag):Connect(onSign)
	for _, p in CollectionService:GetTagged(Plan.KickTag) do
		onSign(p)
	end
	-- somebody who is looking for their very first crate should not find a clown's one
	local function onCrate(model: Instance)
		task.spawn(function()
			while not ctx.Snapshot do -- just joined
				task.wait(0.5)
			end
			if ctx.IsNewcomer() then
				model:Destroy()
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(Plan.CrateTag):Connect(onCrate)
	for _, m in CollectionService:GetTagged(Plan.CrateTag) do
		onCrate(m)
	end

	-- scenes, photo mode and the first steps exist only here, the server has to be told
	task.spawn(function()
		local told = false
		while true do
			local char = me.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local scene = Keys.HudHidden() and not (hum and hum.SeatPart)
			local busy = scene or ctx.IsNewcomer() or (ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true)
			if busy ~= told then
				told = busy
				ctx.Fire("PrankAction", "Busy", busy)
			end
			task.wait(0.4)
		end
	end)
end

return Pranks
