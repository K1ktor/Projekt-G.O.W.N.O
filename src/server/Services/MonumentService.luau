-- MonumentService: statue of the richest player on the Crate Market roof ("TOP INFLUENCER" + nick).
-- Richest = number 1 of the global "Earned" leaderboard (LeaderboardService: all money ever earned, saved
-- players and everyone online), so the statue always agrees with the TOP EARNERS board.
-- The statue is the player's own avatar, enlarged, with an idle animation and a wave now and then.
-- Pedestal: IslandDecor/TopMonument, built by MapService.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local MonumentService = {}

local BOARD = "Earned"
local POLL = 5
local RETRY = 60 -- s before trying again to load an avatar that failed
local STATUE_HEIGHT = 26
local GOLD = Color3.fromRGB(255, 200, 61)
local IDLE, WAVE = "rbxassetid://507766388", "rbxassetid://507770239" -- default Roblox R15 idle / wave

local pedestal: Model
local spot: BasePart
local title: BillboardGui
local statue: Model? = nil
local shownId = 0 -- whose avatar stands there (0 = the golden dummy)
local retryAt = 0

local function newPart(m: Model, size: Vector3, pos: Vector3): Part
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = spot.CFrame * CFrame.new(pos)
	p.Color = GOLD
	p.Material = Enum.Material.Metal
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = m
	return p
end

-- golden block figure: nobody ranked yet, or the avatar can't be loaded
local function buildDummy(): Model
	local m = Instance.new("Model")
	m.Name = "TopStatue"
	local k = STATUE_HEIGHT / 5
	for _, sx in { -1, 1 } do
		newPart(m, Vector3.new(0.95, 2, 1) * k, Vector3.new(sx * 0.5, 1, 0) * k)
		newPart(m, Vector3.new(0.95, 2, 1) * k, Vector3.new(sx * 1.5, 3, 0) * k)
	end
	newPart(m, Vector3.new(2, 2, 1) * k, Vector3.new(0, 3, 0) * k)
	newPart(m, Vector3.new(1.1, 1, 1.1) * k, Vector3.new(0, 4.5, 0) * k)
	return m
end

local function animate(m: Model, hum: Humanoid)
	if hum.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = hum
	local function load(id: string, looped: boolean, priority: Enum.AnimationPriority): AnimationTrack
		local a = Instance.new("Animation")
		a.AnimationId = id
		local t = (animator :: Animator):LoadAnimation(a)
		t.Looped = looped
		t.Priority = priority
		return t
	end
	load(IDLE, true, Enum.AnimationPriority.Idle):Play()
	local wave = load(WAVE, false, Enum.AnimationPriority.Action)
	task.spawn(function()
		while m.Parent do
			wave:Play(0.3)
			task.wait(12)
		end
	end)
end

-- yields (web calls); nil = failed
local function buildAvatar(userId: number): Model?
	local ok, m = pcall(function()
		return Players:CreateHumanoidModelFromUserId(userId)
	end)
	if not ok or typeof(m) ~= "Instance" then
		return nil
	end
	local model = m :: Model
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	model.Name = "TopStatue"
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.EvaluateStateMachine = false
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	root.Anchored = true
	-- measured on the body only: hats and wings must not shrink the statue or lift its feet
	local function put(up: number)
		model:PivotTo(spot.CFrame * CFrame.new(0, up, 0) * root.CFrame:ToObjectSpace(model:GetPivot()))
	end
	local function body(): (number, number)
		local lo, hi = math.huge, -math.huge
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") then
				lo = math.min(lo, p.Position.Y - p.Size.Y / 2)
				hi = math.max(hi, p.Position.Y + p.Size.Y / 2)
			end
		end
		return lo, hi
	end
	put(0)
	local lo, hi = body()
	model:ScaleTo(model:GetScale() * STATUE_HEIGHT / math.max(1, hi - lo))
	put(0)
	lo = body()
	put(spot.Position.Y - lo)
	return model
end

local function place(m: Model)
	if statue then
		statue:Destroy()
	end
	statue = m
	m.Parent = pedestal
	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum then
		local ok, err = pcall(animate, m, hum)
		if not ok then
			warn("[MonumentService] animation: " .. tostring(err))
		end
	end
end

local function setTexts(nick: string, value: string)
	for _, d in pedestal:GetChildren() do
		local sg = d.Name == "Plate" and d:FindFirstChildOfClass("SurfaceGui")
		if sg then
			(sg:FindFirstChild("Nick") :: TextLabel).Text = nick;
			(sg:FindFirstChild("Value") :: TextLabel).Text = value
		end
	end
	(title:FindFirstChild("Nick") :: TextLabel).Text = nick
end

local function buildTitle()
	title = Instance.new("BillboardGui")
	title.Name = "TopTitle"
	title.Size = UDim2.fromScale(44, 13)
	title.StudsOffsetWorldSpace = Vector3.new(0, STATUE_HEIGHT + 9, 0)
	title.LightInfluence = 0
	title.MaxDistance = 900
	local function line(name: string, text: string, color: Color3, y: number, h: number)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0, y)
		t.Size = UDim2.fromScale(1, h)
		t.Text = text
		t.TextScaled = true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = color
		t.Parent = title
		local st = Instance.new("UIStroke")
		st.Thickness = 3
		st.Color = Color3.fromRGB(60, 30, 0)
		st.Parent = t
	end
	line("Title", "👑 TOP INFLUENCER 👑", GOLD, 0, 0.52)
	line("Nick", "???", Color3.new(1, 1, 1), 0.52, 0.48)
	title.Adornee = spot
	title.Parent = spot
end

local function refresh()
	local lb = Registry.LeaderboardService
	local top = lb and lb.GetTop(BOARD)[1]
	if not top then
		return
	end
	setTexts(top.Name, "$" .. Config.FormatNumber(top.Value) .. " earned")
	if top.UserId == shownId or os.clock() < retryAt then
		return
	end
	local m = buildAvatar(top.UserId)
	if not m then
		retryAt = os.clock() + RETRY
		if shownId ~= 0 then -- never leave the previous leader under the new name
			shownId = 0
			place(buildDummy())
		end
		return
	end
	local dethroned = shownId ~= 0
	shownId = top.UserId
	place(m)
	if dethroned then
		Remotes.Event("Announce"):FireAllClients("👑 " .. top.Name .. " is the new TOP INFLUENCER!", GOLD)
	end
end

function MonumentService:Init() end

function MonumentService:Start()
	local map = Workspace:WaitForChild("Map", 30)
	local found = map and map:FindFirstChild("TopMonument", true)
	if not found then
		warn("[MonumentService] TopMonument missing on the map")
		return
	end
	pedestal = found :: Model
	spot = pedestal:FindFirstChild("StatueSpot") :: BasePart
	buildTitle()
	place(buildDummy())
	while true do
		local ok, err = pcall(refresh)
		if not ok then
			warn("[MonumentService] " .. tostring(err))
		end
		task.wait(POLL)
	end
end

return MonumentService
