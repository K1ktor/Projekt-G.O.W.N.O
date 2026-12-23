-- OfferPromo: opens the Battle Pass window (UI/PassPromo) and, about every 10 minutes, one Robux offer.
-- What and when: Shared.Offers. This file has the window and the check for a calm moment: not over another window,
-- a crate scene, a run, a fight or a drive, not while carrying something, and not right after a theft or a
-- knock-out (GEMINI.md: no shop pop-ups at frustration moments).
-- ctx.ShowOffer(key?) opens an offer at once; without a key the next one on the list (dev console).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Offers = require(Shared:WaitForChild("Offers"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local CrateShop = require(script.Parent.CrateShop)
local PassPromo = require(script.Parent.PassPromo)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local OfferPromo = {}

local PEACE = 120 -- s without offers after a theft or a knock-out
local CALM_FOR = 10 -- s the moment has to stay calm before a window opens
local TAP_GUARD = 0.6 -- s in which a tap next to the window does not close it (the player was tapping the game)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 50)
-- player attributes that mean "in the middle of something"
local BUSY = { "InDomainClash", "InViralRun", "InCloudClimb", "OnFerry", "CarryingInfluencer", "CarryingSwellCrate", "CloudClimbStartAt" }

local ctx: any
local overlay: TextButton? = nil
local devIndex = 0

local function close()
	if overlay then
		overlay:Destroy()
		overlay = nil
	end
end

local function label(parent: Instance, props: { [string]: any }, outline: number): TextLabel
	props.TextStrokeTransparency = 1
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Parent = parent
	local lbl = Theme.Label(props)
	Theme.Outline(lbl, outline)
	return lbl
end

-- one line of text that shrinks when it is too long
local function fitLabel(parent: Instance, y: number, h: number, text: string, size: number, color: Color3)
	local lbl = label(parent, {
		Text = text,
		Font = Theme.FontTitle,
		TextScaled = true,
		TextColor3 = color,
		Position = UDim2.fromOffset(286, y),
		Size = UDim2.new(1, -330, 0, h),
	}, 3)
	Theme.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 14, Parent = lbl })
end

local function picture(card: Instance, offer: any, def: any, color: Color3)
	local tile = Theme.new("Frame", {
		Name = "Picture",
		Position = UDim2.fromOffset(20, 20),
		Size = UDim2.fromOffset(246, 390),
		Parent = card,
	})
	Theme.Corner(tile, 22)
	Theme.Stroke(tile, Theme.Ink, 3)
	Theme.Gradient(tile, Theme.Lighten(color, 0.45), Theme.Darken(color, 0.25), 90)
	local icon = Theme.Label({
		Text = offer.Icon,
		TextSize = 150,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		Parent = tile,
	})
	if def.Kind == "Crate" then
		icon.Visible = not pcall(function() -- the real crate, like in the crate shop
			local vp = Instance.new("ViewportFrame")
			vp.BackgroundTransparency = 1
			vp.Size = UDim2.fromScale(1, 1)
			vp.Ambient = Color3.fromRGB(170, 170, 180)
			vp.LightColor = WHITE
			vp.LightDirection = Vector3.new(-1, -1.5, -1)
			local model = require(Shared.CrateModels).Build(def.Crate, 4)
			model.Parent = vp
			local cf, ext = model:GetBoundingBox()
			local cam = Instance.new("Camera")
			cam.FieldOfView = 30
			cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(-0.55, 0.45, -1).Unit * math.max(ext.X, ext.Y, ext.Z) * 3.6, cf.Position)
			cam.Parent = vp
			vp.CurrentCamera = cam
			vp.Parent = tile
		end)
	end
end

function OfferPromo.Show(offer: any)
	local def = Offers.Def(offer)
	local crate = def.Kind == "Crate" and Config.Crates[def.Crate] or nil
	local color = if crate then crate.Color elseif offer.Kind == "Pass" then Theme.Colors.Yellow else Theme.Colors.Cyan
	close()
	local openedAt = os.clock()
	local shade: TextButton = Theme.new("TextButton", {
		Name = "OfferPromo",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.fromRGB(12, 10, 40),
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 86,
		Parent = ctx.Gui,
	})
	overlay = shade
	shade.Activated:Connect(function()
		if os.clock() - openedAt > TAP_GUARD then
			close()
		end
	end)
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(740, 430),
		Parent = shade,
	})
	Theme.AutoScale(holder, 740, 440, if Theme.IsCompact() then 1.2 else 1.1)
	local card = Theme.new("TextButton", { -- a button, so taps on it do not close the window
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	Theme.Corner(card, 26)
	Theme.Stroke(card, GOLD, 5)
	Theme.Gradient(card, Color3.fromRGB(96, 70, 220), Color3.fromRGB(52, 26, 120), 90)
	local pop = Theme.new("UIScale", { Scale = 0.5, Parent = card })
	Theme.Tween(pop, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)

	picture(card, offer, def, color)
	fitLabel(card, 22, 30, offer.Head, 25, GOLD)
	fitLabel(card, 56, 54, string.upper((string.gsub(def.Name, "%s*%b()", ""))), 46, WHITE)
	local y = 122
	for _, text in Offers.Lines(offer, ctx.Snapshot) do
		label(card, { Text = "✅ " .. text, TextSize = 24, Position = UDim2.fromOffset(286, y), Size = UDim2.new(1, -304, 0, 32) }, 2)
		y += 38
	end
	if crate then -- the real odds before buying, with the player's luck
		local odds = Theme.new("Frame", {
			Name = "Odds",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(286, y + 6),
			Size = UDim2.fromOffset(300, 120),
			Parent = card,
		})
		Theme.List(odds, 3)
		CrateShop.FillOdds(odds, crate, tonumber(Players.LocalPlayer:GetAttribute("Luck")) or 1)
	end

	Theme.Button({
		Name = "Buy",
		Text = "GET IT  " .. Store.Price(offer.Kind, offer.Key, def),
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.fromOffset(250, 66),
		TextSize = 25,
		Parent = card,
		Callback = function()
			close()
			ctx.Fire("PromptPurchase", offer.Kind, offer.Key)
		end,
	})
	Theme.Button({
		Name = "NoThanks",
		Text = "NO THANKS",
		Color = Theme.Colors.Blue,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 286, 1, -20),
		Size = UDim2.fromOffset(170, 66),
		TextSize = 21,
		Parent = card,
		Callback = close,
	})
	Theme.Button({
		Name = "Close",
		Text = "X",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(56, 56),
		TextSize = 30,
		Radius = 16,
		ZIndex = 5,
		Parent = card,
		Callback = close,
	})
	Theme.PlaySound("Win", 0.4, 1.1)
end

local function calm(): boolean
	local player = Players.LocalPlayer
	for _, name in BUSY do
		if player:GetAttribute(name) then
			return false
		end
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("Ascending") or char:GetAttribute("Knocked") then
		return false
	end
	if UserInputService:GetFocusedTextBox() then -- writing in the chat
		return false
	end
	-- crate scenes, the Fame Tower and cutscenes hide the HUD
	local menu = ctx.Gui:FindFirstChild("Menu")
	if not ctx.Gui.Enabled or not menu or not menu.Visible or (ctx.IsOpeningCrate and ctx.IsOpeningCrate()) then
		return false
	end
	local confirm = ctx.Gui:FindFirstChild("ConfirmShade") -- always there, only shown when it asks something
	if ctx.Gui:FindFirstChild("WelcomeBack") or (confirm and confirm.Visible) then
		return false
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return false
		end
	end
	local runWindows = ctx.Gui.Parent and ctx.Gui.Parent:FindFirstChild("ViralRunWindows") -- gate, summary, its own offer
	if runWindows then
		for _, w in runWindows:GetChildren() do
			if w:IsA("GuiObject") and w.Visible then
				return false
			end
		end
	end
	return true
end

local function state(): any
	return {
		Snapshot = ctx.Snapshot,
		Now = Theme.Now(),
		Studio = RunService:IsStudio(),
		RandomOff = Players.LocalPlayer:GetAttribute("PaidRandomOff") == true,
		LuckEventUntil = Workspace:GetAttribute("LuckEventUntil"),
		MegaLuckUntil = Workspace:GetAttribute("MegaLuckUntil"),
		PassPromo = PassPromo.CanShow(),
	}
end

function OfferPromo.Init(c: any)
	ctx = c
	ctx.ShowOffer = function(key: string?)
		if key then
			for i, o in Offers.List do
				if o.Key == key then
					devIndex = i
				end
			end
		else
			devIndex = devIndex % #Offers.List + 1
		end
		OfferPromo.Show(Offers.List[devIndex])
	end

	local joined = os.clock()
	local troubleAt = -math.huge
	for _, name in { "StealAlert", "Knocked" } do
		Remotes.Event(name).OnClientEvent:Connect(function()
			troubleAt = os.clock()
		end)
	end
	task.spawn(function()
		local schedule = Offers.NewSchedule(Random.new())
		local calmSince: number? = nil
		local otherSeen: number? = nil
		while true do
			task.wait(2)
			local now = os.clock()
			local other = Players.LocalPlayer:GetAttribute("LastOfferAt")
			if other ~= otherSeen then
				otherSeen = other
				schedule.Shown(now - joined)
			end
			if overlay or PassPromo.IsOpen() then
				schedule.Shown(now - joined) -- the gap counts from closing the window
				calmSince = nil
			elseif now - joined < schedule.NextAt then
				calmSince = nil
			elseif now - troubleAt < PEACE or not calm() then
				calmSince = nil
			else
				calmSince = calmSince or now
				if now - (calmSince :: number) >= CALM_FOR then
					local what = schedule.Pick(now - joined, state())
					if what then
						schedule.Shown(now - joined, what)
						if what == "Pass" then
							PassPromo.Show()
						else
							OfferPromo.Show(what)
						end
					end
				end
			end
		end
	end)
end

return OfferPromo
