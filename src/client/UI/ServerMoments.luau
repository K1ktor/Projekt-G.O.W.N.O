-- ServerMoments: what the WHOLE server sees when crates do something big (server: CrateEventService).
--   * "Secret":   the sky goes black, the music cuts out and the winner's nick slams in across half the screen.
--   * "MegaLuck": the shared luck bar is full: green banner, with the buyer's nick when somebody paid for it.
--   * HUD bar in the StatusRow: progress of the shared bar, its countdown while MEGA LUCK runs, and the Robux
--     button that fills it.
-- Nothing here takes input or stops the player, so driving, fighting and running keep working underneath.
-- A player inside their own crate scene sees the moment after leaving it.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SceneLight = require(script.Parent.SceneLight)
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local ServerMoments = {}

local FONT = Enum.Font.LuckiestGuy
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local INK = Color3.fromRGB(18, 14, 34)
local SECRET = Color3.fromRGB(255, 0, 255) -- same magenta as the Secret reveal and banners
local LUCK = Color3.fromRGB(110, 255, 140)
local GOLD = Color3.fromRGB(255, 214, 60)

local LATE_LIMIT = 30 -- s; somebody else's moment older than this becomes a normal banner
local PRODUCT = "ServerBar"

local ctx: any
local gui: ScreenGui
local pending: { { Moment: any, At: number } } = {}
local running = false

local function inCrateScene(): boolean
	return ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true
end

----------------------------------------------------------------------
-- Black sky (client only, everything is put back afterwards)
----------------------------------------------------------------------
type Saved = { Inst: Instance, Props: { [string]: any } }
local darkSaved: { Saved }? = nil
local darkTemp: { Instance } = {}

local function darken(inst: Instance?, time: number, props: { [string]: any })
	if not inst then
		return
	end
	local old = {}
	for k in props do
		old[k] = (inst :: any)[k]
	end
	table.insert(darkSaved :: { Saved }, { Inst = inst, Props = old })
	TweenService:Create(inst, TweenInfo.new(time, Enum.EasingStyle.Quad), props):Play()
end

local function setDark(on: boolean, time: number)
	if on then
		if darkSaved then
			return
		end
		SceneLight.KeepWorld(math.huge)
		darkSaved = {}
		-- a Sky without stars, sun and moon: only the black haze is left
		if not Lighting:FindFirstChildOfClass("Sky") then
			local sky = Instance.new("Sky")
			sky.Name = "ServerMomentSky"
			sky.StarCount = 0
			sky.CelestialBodiesShown = false
			sky.Parent = Lighting
			table.insert(darkTemp, sky)
		end
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "ServerMomentCC"
		cc.Parent = Lighting
		table.insert(darkTemp, cc)
		TweenService:Create(cc, TweenInfo.new(time), { Saturation = -0.35, Brightness = -0.06, TintColor = Color3.fromRGB(205, 175, 255) }):Play()

		-- the ground stays dim but readable: people may be driving or running from something
		darken(Lighting, time, {
			ClockTime = 23.9,
			Brightness = 0,
			Ambient = Color3.fromRGB(62, 54, 82),
			OutdoorAmbient = Color3.fromRGB(62, 54, 82),
			ExposureCompensation = -0.15,
		})
		darken(Lighting:FindFirstChildOfClass("Atmosphere"), time, { Color = BLACK, Decay = BLACK, Haze = 10, Glare = 0, Density = 0.36 })
		darken(workspace.Terrain:FindFirstChildOfClass("Clouds"), time, { Color = BLACK })
	elseif darkSaved then
		SceneLight.KeepWorld(time + 0.1)
		for _, s in darkSaved do
			TweenService:Create(s.Inst, TweenInfo.new(time, Enum.EasingStyle.Quad), s.Props):Play()
		end
		darkSaved = nil
		for _, inst in darkTemp do
			inst:Destroy()
		end
		table.clear(darkTemp)
	end
end

-- Hard cut of the soundtrack. An equalizer on the Music group silences it without touching the volume,
-- mute or duck state that Music.client owns.
local cutEq: EqualizerSoundEffect? = nil
local function setMusicCut(on: boolean)
	if not cutEq then
		local group = SoundService:FindFirstChild("Music")
		if not group then
			return
		end
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "ServerMomentCut"
		eq.LowGain = -80
		eq.MidGain = -80
		eq.HighGain = -80
		eq.Enabled = false
		eq.Parent = group
		cutEq = eq
	end
	(cutEq :: EqualizerSoundEffect).Enabled = on
end

----------------------------------------------------------------------
-- Overlay
----------------------------------------------------------------------
local function bigText(parent: Instance, text: string, color: Color3, y: number, maxW: number, maxH: number): (TextLabel, UIScale, number)
	local lbl: TextLabel = Theme.new("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT,
		Text = text,
		TextSize = 100,
		TextColor3 = color,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, y),
		Size = UDim2.fromOffset(100, 100),
		Parent = parent,
	})
	Theme.new("UIStroke", { Color = INK, Thickness = 5, LineJoinMode = Enum.LineJoinMode.Round, Parent = lbl })
	-- TextSize stops at 100, so the size on screen comes from a UIScale fitted to the viewport
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local w = if lbl.TextBounds.X > 1 then lbl.TextBounds.X else 58 * math.max(1, #text)
	local fit = math.min(vp.X * maxW / w, vp.Y * maxH / 100)
	local scale: UIScale = Theme.new("UIScale", { Scale = fit, Parent = lbl })
	return lbl, scale, fit
end

local function slam(scale: UIScale, fit: number, from: number)
	scale.Scale = fit * from
	Theme.Tween(scale, 0.28, { Scale = fit }, Enum.EasingStyle.Back)
end

local function fadeOut(root: Frame, time: number)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") then
			Theme.Tween(d, time, { TextTransparency = 1 })
		elseif d:IsA("UIStroke") then
			Theme.Tween(d, time, { Transparency = 1 })
		elseif d:IsA("ImageLabel") then
			Theme.Tween(d, time, { ImageTransparency = 1, BackgroundTransparency = 1 })
		end
	end
end

local function avatar(root: Frame, userId: number, color: Color3)
	local cam = workspace.CurrentCamera
	local px = math.floor((if cam then cam.ViewportSize.Y else 720) * 0.17)
	local img = Theme.new("ImageLabel", {
		BackgroundColor3 = INK,
		Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", userId),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.2),
		Size = UDim2.fromOffset(px, px),
		Parent = root,
	})
	Theme.Corner(img, px)
	Theme.Stroke(img, color, 5)
end

-- waits until `at` seconds of the moment; false = the player went into a crate scene, stop right now
local function waitUntil(t0: number, at: number): boolean
	while os.clock() - t0 < at do
		if inCrateScene() then
			return false
		end
		RunService.Heartbeat:Wait()
	end
	return true
end

local function playSecret(m: any, root: Frame, t0: number)
	local inf = Config.Influencers[m.Id]
	local crate = Config.Crates[m.CrateId]
	local total = tonumber(m.Seconds) or 7

	setMusicCut(true)
	Theme.PlaySound("Boom", 0.9, 0.7)
	setDark(true, 0.5)
	-- silence before the name
	if not waitUntil(t0, 1.5) then
		return
	end

	avatar(root, tonumber(m.UserId) or 0, SECRET)
	local nick, nickScale, nickFit = bigText(root, tostring(m.Name), WHITE, 0.42, 0.72, 0.28)
	nick.ZIndex = 2
	slam(nickScale, nickFit, 2.6)
	Theme.PlaySound("Explosion", 0.8, 0.8)
	ctx.Effects.Shake(0.5, 5)
	ctx.Effects.Flash(SECRET, 0.35, 0.6)
	ctx.Effects.Confetti(60, { SECRET, WHITE, BLACK })
	if not waitUntil(t0, 2.3) then
		return
	end

	local _, s1, f1 = bigText(root, "PULLED A SECRET!", SECRET, 0.62, 0.5, 0.09)
	slam(s1, f1, 1.8)
	Theme.PlaySound("DropMythic", 0.7) -- same jingle as the drop itself
	if not waitUntil(t0, 3) then
		return
	end

	local mutation = if type(m.Mutation) == "string" and m.Mutation ~= "Normal" then m.Mutation .. " " else ""
	local what = mutation .. (if inf then inf.Name else "???")
	if crate then
		what ..= " from " .. crate.Name
	end
	local _, s2, f2 = bigText(root, what, WHITE, 0.72, 0.6, 0.055)
	slam(s2, f2, 1.5)
	if not waitUntil(t0, total - 0.8) then
		return
	end
	fadeOut(root, 0.6)
	setDark(false, 0.8)
	waitUntil(t0, total)
end

local function playMegaLuck(m: any, root: Frame, t0: number)
	local total = tonumber(m.Seconds) or 4.5
	local mult = tonumber(m.Mult) or 5
	local mins = math.max(1, math.floor((tonumber(m.LuckSeconds) or 300) / 60 + 0.5))
	local paid = type(m.Name) == "string"

	Theme.PlaySound("TitleUnlock", 0.9)
	ctx.Effects.Flash(LUCK, 0.3, 0.6)
	ctx.Effects.Confetti(60, { LUCK, GOLD, WHITE })
	if paid then
		avatar(root, tonumber(m.UserId) or 0, GOLD)
		local _, s, f = bigText(root, m.Name, GOLD, 0.38, 0.6, 0.2)
		slam(s, f, 2.2)
		if not waitUntil(t0, 0.6) then
			return
		end
		local _, s1, f1 = bigText(root, "FILLED THE LUCK BAR FOR EVERYONE!", WHITE, 0.52, 0.6, 0.06)
		slam(s1, f1, 1.6)
	else
		local _, s, f = bigText(root, "SERVER LUCK BAR FULL!", WHITE, 0.4, 0.6, 0.09)
		slam(s, f, 1.8)
	end
	if not waitUntil(t0, 1.2) then
		return
	end
	local _, s2, f2 = bigText(root, string.format("MEGA LUCK x%g FOR %d MIN", mult, mins), LUCK, 0.63, 0.7, 0.11)
	slam(s2, f2, 1.8)
	Theme.PlaySound("WinEpic", 0.7, 1.1)
	if waitUntil(t0, total - 0.5) then
		fadeOut(root, 0.5)
		waitUntil(t0, total)
	end
end

local function fallbackBanner(m: any)
	if m.Kind == "Secret" then
		local inf = Config.Influencers[m.Id]
		ctx.Announce(string.format("%s pulled SECRET %s!", tostring(m.Name), if inf then inf.Name else "???"), SECRET)
	else
		ctx.Announce(string.format("MEGA LUCK x%g for everyone!", tonumber(m.Mult) or 5), LUCK)
	end
end

local function drain()
	if running then
		return
	end
	running = true
	while #pending > 0 do
		while inCrateScene() do
			task.wait(0.2)
		end
		local item = table.remove(pending, 1) :: any
		local m = item.Moment
		if os.clock() - item.At > LATE_LIMIT and m.UserId ~= Players.LocalPlayer.UserId then
			fallbackBanner(m)
			continue
		end
		local root: Frame = Theme.new("Frame", {
			Name = "Moment",
			BackgroundTransparency = 1,
			Active = false,
			Size = UDim2.fromScale(1, 1),
			Parent = gui,
		})
		local ok, err = pcall(if m.Kind == "Secret" then playSecret else playMegaLuck, m, root, os.clock())
		if not ok then
			warn("[ServerMoments]", err)
		end
		-- always put the world back, also after an error or a jump into a crate scene
		setDark(false, 0.1)
		setMusicCut(false)
		root:Destroy()
		task.wait(0.3) -- let the sky tweens finish before the next moment saves the lighting again
	end
	running = false
end

----------------------------------------------------------------------
-- HUD bar
----------------------------------------------------------------------
local BAR_W, BAR_H, BTN_W = 172, 30, 62

local function barLabel(parent: Instance, name: string, size: number): TextLabel
	local lbl: TextLabel = Theme.new("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Font = FONT,
		Text = "",
		TextSize = size,
		TextScaled = true,
		TextColor3 = WHITE,
		ZIndex = 5,
		Parent = parent,
	})
	Theme.new("UIStroke", { Color = INK, Thickness = 1.8, Parent = lbl })
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = size, Parent = lbl })
	return lbl
end

local function price(): string
	local s = ctx.Snapshot
	local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Products) == "table" and s.LivePrices.Products[PRODUCT]
	local n = tonumber(live)
	return "R$ " .. tostring(if n and n > 0 then n else Config.Products[PRODUCT].Price)
end

local function buildBar()
	local statusRow = ctx.HudTop and ctx.HudTop:FindFirstChild("StatusRow")
	if not statusRow then
		return
	end
	local holder: Frame = Theme.new("Frame", {
		Name = "ServerBar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(BAR_W + 4 + BTN_W, BAR_H),
		LayoutOrder = -1,
		Parent = statusRow,
	})
	local track: Frame = Theme.new("Frame", {
		Name = "Track",
		BackgroundColor3 = Color3.fromRGB(14, 20, 52),
		ClipsDescendants = true,
		Size = UDim2.fromOffset(BAR_W, BAR_H),
		Parent = holder,
	})
	Theme.Corner(track, 15)
	Theme.Stroke(track, WHITE, 2.5, 0)
	local fill: Frame = Theme.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 2,
		Parent = track,
	})
	Theme.Corner(fill, 15)
	local grad = Theme.Gradient(fill, Color3.fromRGB(150, 255, 90), Color3.fromRGB(40, 190, 70), 90)
	local icon = Icons.Create(track, "Luck", 22)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 6, 0.5, 0)
	icon.ZIndex = 4
	local text = barLabel(track, "Label", 15)
	text.Position = UDim2.fromOffset(30, 3)
	text.Size = UDim2.new(1, -38, 1, -6)

	local btn: TextButton = Theme.new("TextButton", {
		Name = "Fill",
		AutoButtonColor = true,
		Text = "",
		BackgroundColor3 = WHITE,
		Position = UDim2.fromOffset(BAR_W + 4, 0),
		Size = UDim2.fromOffset(BTN_W, BAR_H),
		Parent = holder,
	})
	Theme.Corner(btn, 12)
	Theme.Stroke(btn, INK, 2, 0)
	Theme.Gradient(btn, Color3.fromRGB(255, 226, 90), Color3.fromRGB(240, 150, 20), 90)
	local btnText = barLabel(btn, "Label", 14)
	btnText.Position = UDim2.fromOffset(3, 3)
	btnText.Size = UDim2.new(1, -6, 1, -6)
	btn.Activated:Connect(function()
		Theme.PlaySound("Click", 0.5)
		ctx.Fire("PromptPurchase", "Product", PRODUCT) -- Roblox asks for the confirmation
	end)

	local shown = -1
	local goldFill = false
	local function refresh()
		local left = (tonumber(workspace:GetAttribute("MegaLuckUntil")) or 0) - Theme.Now()
		local mega = left > 0
		local value: number
		if mega then
			value = math.clamp(left / Config.ServerBar.Seconds, 0, 1)
			local by = workspace:GetAttribute("MegaLuckBy")
			local who = if type(by) == "string" and by ~= "" then " BY " .. by else ""
			text.Text = string.format("x%g LUCK %s%s", tonumber(workspace:GetAttribute("MegaLuckMult")) or 5, Theme.Time(left), who)
		else
			value = math.clamp(tonumber(workspace:GetAttribute("ServerBar")) or 0, 0, 1)
			text.Text = string.format("SERVER LUCK %d%%", math.floor(value * 100))
		end
		btnText.Text = price()
		-- Roblox rules: some players may not buy luck (PaidPolicyService), for them it is only a progress bar
		local canBuy = Players.LocalPlayer:GetAttribute("PaidRandomOff") ~= true
		btn.Visible = canBuy
		holder.Size = UDim2.fromOffset(if canBuy then BAR_W + 4 + BTN_W else BAR_W, BAR_H)
		-- nothing to explain or sell in the first minutes: the bar shows up when the tutorial is over
		local s = ctx.Snapshot
		holder.Visible = mega or not (s and type(s.Tutorial) == "table" and s.Tutorial.Id and s.ObjectiveHidden ~= true)
		if mega ~= goldFill then
			goldFill = mega
			grad.Color = if mega
				then ColorSequence.new(Color3.fromRGB(255, 236, 110), Color3.fromRGB(245, 160, 30))
				else ColorSequence.new(Color3.fromRGB(150, 255, 90), Color3.fromRGB(40, 190, 70))
		end
		if math.abs(value - shown) > 0.0005 then
			shown = value
			Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(value, 1) })
		end
	end
	workspace:GetAttributeChangedSignal("ServerBar"):Connect(refresh)
	task.spawn(function()
		while holder.Parent do
			refresh()
			task.wait(0.5)
		end
	end)
end

----------------------------------------------------------------------
function ServerMoments.Init(c: any)
	ctx = c
	gui = Theme.new("ScreenGui", {
		Name = "ServerMomentsUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 30,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	buildBar()
	task.spawn(function()
		Remotes.Event("ServerMoment").OnClientEvent:Connect(function(m: any)
			if type(m) ~= "table" or (m.Kind ~= "Secret" and m.Kind ~= "MegaLuck") then
				return
			end
			table.insert(pending, { Moment = m, At = os.clock() })
			drain()
		end)
	end)
end

return ServerMoments
