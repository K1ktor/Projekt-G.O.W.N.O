-- PassPromo: one window per visit that shows the Battle Pass and its limited influencer, 5 minutes after joining.
-- Never shown to: Premium owners, players who may not buy random items (PaidRandomOff), or when no season is running.
-- It waits for a calm moment: not over another window, a crate scene, a run, a fight or a drive, not while
-- carrying something, and not right after a theft (GEMINI.md: no shop pop-ups at frustration moments).
-- ctx.ShowPassPromo() opens it at once (dev console).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pass = require(Shared:WaitForChild("BattlePass"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local BattlePass = require(script.Parent.BattlePass)

local PassPromo = {}

local AFTER = 300 -- s after joining
local AFTER_THEFT = 120 -- s of peace after somebody stole from the player
local GOLD = Color3.fromRGB(255, 205, 50)
-- player attributes that mean "in the middle of something"
local BUSY = { "InDomainClash", "InViralRun", "InCloudClimb", "OnFerry", "CarryingInfluencer", "CarryingSwellCrate", "CloudClimbStartAt" }

local ctx: any
local overlay: TextButton? = nil

local function close()
	if overlay then
		overlay:Destroy()
		overlay = nil
	end
end

local function line(card: Instance, y: number, text: string)
	local lbl = Theme.Label({
		Text = text,
		TextSize = 25,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(286, y),
		Size = UDim2.new(1, -304, 0, 32),
		Parent = card,
	})
	Theme.Outline(lbl, 2)
end

local function big(card: Instance, y: number, h: number, text: string, size: number, color: Color3)
	local lbl = Theme.Label({
		Text = text,
		Font = Theme.FontTitle,
		TextSize = size,
		TextColor3 = color,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(286, y),
		Size = UDim2.new(1, -304, 0, h),
		Parent = card,
	})
	Theme.Outline(lbl, 3)
end

function PassPromo.Show()
	local season = Pass.Current(BattlePass.Now())
	if not season then
		return
	end
	close()
	local inf = Config.Influencers[season.Limited]
	local shade: TextButton = Theme.new("TextButton", {
		Name = "PassPromo",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.fromRGB(12, 10, 40),
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 86,
		Parent = ctx.Gui,
	})
	overlay = shade
	shade.Activated:Connect(close)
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
	Theme.Gradient(card, Theme.Lighten(season.Color, 0.1), Color3.fromRGB(92, 34, 150), 90)
	local pop = Theme.new("UIScale", { Scale = 0.5, Parent = card })
	Theme.Tween(pop, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)

	BattlePass.InfluencerView(card, inf, UDim2.fromOffset(14, 20), UDim2.fromOffset(262, 390), function()
		return true
	end)
	big(card, 20, 30, "👑 ONLY IN THE BATTLE PASS", 25, GOLD)
	big(card, 54, 56, string.upper(inf.Name), 50, Color3.new(1, 1, 1))
	big(card, 112, 42, "$" .. Config.FormatNumber(inf.Income) .. "/s", 38, Theme.Colors.Cash)
	line(card, 164, "✅ Yours FOREVER")
	line(card, 200, "✅ Stays with you after every REBIRTH")
	line(card, 236, "✅ Nobody can steal it")
	-- say plainly that it is a reward to play for, not something you get right after paying
	line(card, 280, string.format("Reach level %d with PREMIUM to unlock!", Pass.MaxLevel))

	Theme.Button({
		Name = "Buy",
		Text = "GET PREMIUM  " .. BattlePass.Price("BattlePass"),
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.fromOffset(268, 66),
		TextSize = 23,
		Parent = card,
		Callback = function()
			close()
			ctx.Fire("PromptPurchase", "Product", "BattlePass")
		end,
	})
	Theme.Button({
		Name = "Look",
		Text = "SEE REWARDS",
		Color = Theme.Colors.Blue,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 286, 1, -20),
		Size = UDim2.fromOffset(152, 66),
		TextSize = 20,
		Parent = card,
		Callback = function()
			close()
			ctx.OpenPanel("BattlePass")
		end,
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
	return true
end

function PassPromo.Init(c: any)
	ctx = c
	ctx.ShowPassPromo = PassPromo.Show
	local robbedAt = -math.huge
	Remotes.Event("StealAlert").OnClientEvent:Connect(function()
		robbedAt = os.clock()
	end)
	task.delay(AFTER, function()
		while true do
			local st = type(ctx.Snapshot) == "table" and ctx.Snapshot.BattlePass
			if type(st) == "table" then
				if st.Premium == true then
					return
				end
				local canBuy = Pass.Current(BattlePass.Now()) ~= nil and Players.LocalPlayer:GetAttribute("PaidRandomOff") ~= true
				if canBuy and os.clock() - robbedAt > AFTER_THEFT and calm() then
					PassPromo.Show()
					return
				end
			end
			task.wait(2)
		end
	end)
end

return PassPromo
