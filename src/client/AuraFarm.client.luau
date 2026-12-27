-- AuraFarm.client: visuals for "aura farming" (AuraFarmService decides who is farming).
--   * Every player with attribute AuraFarming = true gets particles swirling around them:
--     orbiting sparkle comets + rising sparkles, coloured by their level title. Higher level =
--     more comets, wider orbit, denser sparkles. AuraFarmMult (ramps up while standing) speeds
--     the swirl and brightens it.
--   * Local player: "+N FAME" pops over the head on every payout (Remotes "AuraFarmTick")
--     and a small "AURA FARMING x1.6" pill at the bottom of the screen.
--   * Follows Settings "Effects" (local attribute FxQuality): Off = nothing for other players and
--     only the pill + pops for me, Low = fewer particles, others only within 80 studs.
-- Purely cosmetic: never fires anything to the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local localPlayer = Players.LocalPlayer

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FAME_COLOR = Color3.fromRGB(255, 210, 80)
local TIRED_COLOR = Color3.fromRGB(160, 160, 190)
local FULL_DIST, LOW_DIST = 160, 80
local TAU = math.pi * 2

type Swirl = {
	Player: Player,
	Root: BasePart,
	Orbits: { Attachment },
	Emitters: { ParticleEmitter },
	Radius: number,
	Phase: number,
}

local swirls: { [Player]: Swirl } = {}

local function quality(): number
	local q = localPlayer:GetAttribute("FxQuality")
	return if q == "Off" then 0 elseif q == "Low" then 1 else 2
end

local function levelOf(p: Player): number
	return tonumber(p:GetAttribute("Level")) or 1
end

local function destroySwirl(p: Player)
	local s = swirls[p]
	if not s then
		return
	end
	swirls[p] = nil
	for _, a in s.Orbits do
		a:Destroy()
	end
	for _, e in s.Emitters do
		if e.Parent and e.Parent:IsA("Attachment") and e.Parent.Name == "AuraFarmRise" then
			e.Parent:Destroy()
		end
	end
end

local function emitter(parent: Attachment, color: Color3, rate: number, props: { [string]: any }): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "AuraFarmFX"
	pe.Texture = SPARKLE
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Rate = rate
	for k, v in props do
		(pe :: any)[k] = v
	end
	pe.Parent = parent
	return pe
end

local function buildSwirl(p: Player): Swirl?
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local q = quality()
	local level = levelOf(p)
	local _, titleColor = Config.TitleFor(level)
	local t = math.clamp((level - 1) / math.max(1, Config.Levels.MaxLevel - 1), 0, 1)
	local count = math.clamp(2 + math.floor(level / 12), 2, 10)
	local density = 1
	if q == 1 then
		count = math.max(2, math.floor(count / 2))
		density = 0.4
	end
	local s: Swirl = {
		Player = p,
		Root = root,
		Orbits = {},
		Emitters = {},
		Radius = 2.4 + 2.6 * t,
		Phase = math.random() * TAU,
	}
	for i = 1, count do
		local a = Instance.new("Attachment")
		a.Name = "AuraFarmOrbit"
		a.Parent = root
		table.insert(s.Orbits, a)
		table.insert(
			s.Emitters,
			emitter(a, if i % 2 == 0 then titleColor else FAME_COLOR, (14 + 16 * t) * density, {
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45 + 0.35 * t), NumberSequenceKeypoint.new(1, 0) }),
				Transparency = NumberSequence.new(0.1, 1),
				Lifetime = NumberRange.new(0.4, 0.8),
				Speed = NumberRange.new(0, 0.5),
				Drag = 3,
			})
		)
	end
	local rise = Instance.new("Attachment")
	rise.Name = "AuraFarmRise"
	rise.Position = Vector3.new(0, -2.6, 0)
	rise.Parent = root
	table.insert(
		s.Emitters,
		emitter(rise, titleColor, (6 + 22 * t) * density, {
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.5 + 0.4 * t), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.2, 1),
			Lifetime = NumberRange.new(1, 1.8),
			Speed = NumberRange.new(3, 6 + 4 * t),
			SpreadAngle = Vector2.new(35, 35),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, 2, 0),
			Drag = 0.6,
			RotSpeed = NumberRange.new(-90, 90),
		})
	)
	swirls[p] = s
	return s
end

local function wanted(p: Player): boolean
	if p:GetAttribute("AuraFarming") ~= true or p:GetAttribute("InRocket") or (p.Character and p.Character:GetAttribute("Disguise")) then
		return false -- props don't sparkle
	end
	local q = quality()
	if p ~= localPlayer then
		if q == 0 then
			return false
		end
		local mine = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
		local theirs = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if not mine or not theirs or not mine:IsA("BasePart") or not theirs:IsA("BasePart") then
			return false
		end
		return (mine.Position - theirs.Position).Magnitude <= (if q == 1 then LOW_DIST else FULL_DIST)
	end
	return q > 0
end

local function refresh()
	for _, p in Players:GetPlayers() do
		local s = swirls[p]
		if wanted(p) then
			if not s or not s.Root.Parent then
				destroySwirl(p)
				buildSwirl(p)
			end
		elseif s then
			destroySwirl(p)
		end
	end
	for p in swirls do
		if p.Parent ~= Players then
			destroySwirl(p)
		end
	end
end

local function rebuild(p: Player)
	destroySwirl(p)
	refresh()
end

RunService.RenderStepped:Connect(function()
	local clock = os.clock()
	for _, s in swirls do
		local mult = tonumber(s.Player:GetAttribute("AuraFarmMult")) or 1
		local speed = 1.6 + 1.2 * mult
		local n = #s.Orbits
		for i, a in s.Orbits do
			local ang = s.Phase + clock * speed + (i - 1) / n * TAU
			local h = math.sin(clock * 1.7 + i * 1.3) * 1.4 + (if i % 2 == 0 then 0.6 else -0.6)
			local r = s.Radius * (0.85 + 0.15 * math.sin(clock * 2.3 + i))
			a.Position = Vector3.new(math.cos(ang) * r, h, math.sin(ang) * r)
		end
	end
end)

----------------------------------------------------------------------
-- Local player: pill + "+N FAME" pops
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "AuraFarm"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Parent = localPlayer:WaitForChild("PlayerGui")

local pill = Instance.new("TextLabel")
pill.Name = "Pill"
pill.AnchorPoint = Vector2.new(0.5, 1)
pill.Position = UDim2.new(0.5, 0, 1, -150)
pill.AutomaticSize = Enum.AutomaticSize.X
pill.Size = UDim2.fromOffset(0, 24)
pill.BackgroundColor3 = Color3.fromRGB(40, 20, 70)
pill.BackgroundTransparency = 0.25
pill.Font = Enum.Font.FredokaOne
pill.TextSize = 14
pill.TextColor3 = FAME_COLOR
pill.Text = ""
pill.Visible = false
pill.Parent = gui
local padding = Instance.new("UIPadding")
padding.PaddingLeft = UDim.new(0, 12)
padding.PaddingRight = UDim.new(0, 12)
padding.Parent = pill
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = pill
local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.5
stroke.Color = FAME_COLOR
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = pill

local tired = false
local function updatePill()
	local on = localPlayer:GetAttribute("AuraFarming") == true
	pill.Visible = on and not localPlayer:GetAttribute("DisguiseHud") and not localPlayer:GetAttribute("HudHidden") and not localPlayer:GetAttribute("WindowOpen") -- UI/Disguise stands there / a scene / a panel
	if on then
		pill.Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 6))
		local mult = tonumber(localPlayer:GetAttribute("AuraFarmMult")) or 1
		if tired then
			pill.Text = "😴 AURA TIRED · move to recharge"
			pill.TextColor3 = TIRED_COLOR
			stroke.Color = TIRED_COLOR
		else
			pill.Text = string.format("✨ AURA FARMING x%.1f", mult)
			pill.TextColor3 = FAME_COLOR
			stroke.Color = FAME_COLOR
		end
	else
		tired = false
	end
end

local function pop(fame: number, isTired: boolean)
	local char = localPlayer.Character
	local head = char and char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "AuraFarmPop"
	bb.Size = UDim2.fromOffset(200, 40)
	bb.StudsOffset = Vector3.new((math.random() - 0.5) * 2, 2.5, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Adornee = head
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = "+" .. fame .. " FAME"
	l.TextColor3 = if isTired then TIRED_COLOR else FAME_COLOR
	l.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = Color3.fromRGB(40, 15, 60)
	st.Parent = l
	local sc = Instance.new("UIScale")
	sc.Scale = 0.3
	sc.Parent = l
	bb.Parent = gui
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(bb, TweenInfo.new(1.3, Enum.EasingStyle.Quart), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.8), { TextTransparency = 1 }):Play()
	TweenService:Create(st, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.8), { Transparency = 1 }):Play()
	task.delay(1.4, function()
		bb:Destroy()
	end)
end

task.spawn(function()
	Remotes.Event("AuraFarmTick").OnClientEvent:Connect(function(fame: any, _mult: any, isTired: any)
		local f = tonumber(fame)
		if not f then
			return
		end
		tired = isTired == true
		updatePill()
		pop(math.floor(f), tired) -- my own pops show even with Effects Off (it's the reward feedback)
		-- little punch on the pill
		local sc = pill:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		sc.Parent = pill
		sc.Scale = 1.15
		TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
end)

----------------------------------------------------------------------
-- Watchers
----------------------------------------------------------------------
local function hook(p: Player)
	p:GetAttributeChangedSignal("AuraFarming"):Connect(function()
		if p == localPlayer then
			updatePill()
		end
		refresh()
	end)
	p:GetAttributeChangedSignal("Level"):Connect(function()
		if swirls[p] then
			rebuild(p)
		end
	end)
	if p == localPlayer then
		p:GetAttributeChangedSignal("AuraFarmMult"):Connect(updatePill)
		p:GetAttributeChangedSignal("DisguiseHud"):Connect(updatePill)
		p:GetAttributeChangedSignal("HudHidden"):Connect(updatePill) -- UI/Notifications
		p:GetAttributeChangedSignal("WindowOpen"):Connect(updatePill) -- UI/Theme
	end
	p.CharacterAdded:Connect(function()
		destroySwirl(p)
	end)
end
for _, p in Players:GetPlayers() do
	hook(p)
end
Players.PlayerAdded:Connect(hook)
Players.PlayerRemoving:Connect(destroySwirl)
localPlayer:GetAttributeChangedSignal("FxQuality"):Connect(function()
	for p in swirls do
		destroySwirl(p)
	end
	refresh()
end)

-- distance / respawn housekeeping
task.spawn(function()
	while true do
		task.wait(0.5)
		pcall(refresh)
	end
end)
updatePill()

