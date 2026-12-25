-- DummyService: "hater" punching bags standing on the islands, targets for every weapon (CombatService kit).
-- Public API (dot or colon):
--   Near(position, radius) -> { Dummy }      standing dummies inside the sphere
--   FromPart(part) -> Dummy?                 the standing dummy a raycast hit belongs to
--   AddGiant(dummy) / ClearGiants()          targets of the server boss (BossService): { Model, Root, Down, OnHit(attacker, damage) -> boolean };
--                                            they stay where they are: dummy.Giant = true, so weapons don't drag, swap or trap them
--   Hit(dummy, attacker?, damage, velocity?, power) -> boolean   hard hits (Config.Dummies.LaunchSpeed) launch it at once
-- Dummy = { Model, Root, Health, Down, Home: CFrame }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local DummyService = {}
local C = Config.Dummies

local LINES = { "MID.", "RATIO", "L + BOZO", "FELL OFF", "0 VIEWS", "CRINGE" }
local SHIRTS = { Color3.fromRGB(230, 70, 80), Color3.fromRGB(80, 110, 230), Color3.fromRGB(150, 80, 200), Color3.fromRGB(50, 160, 110) }

local folder: Folder
local dummies: { any } = {}
local giants: { any } = {}
local byModel: { [Instance]: any } = {}
local lastReward: { [Player]: number } = {}

local function strip(a: any, ...: any): ...any
	if a == DummyService then
		return ...
	end
	return a, ...
end

local function call(name: string, fn: string, ...: any): any
	local s = Registry[name]
	if not s or type(s[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(s[fn], ...)
	return if ok then res else nil
end

local function build(home: CFrame, index: number): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "HaterDummy"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2, 4, 1.6)
	root.CFrame = home
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.Parent = model
	model.PrimaryPart = root
	local function part(size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		if shape then
			p.Shape = shape
		end
		p.CanCollide = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = home * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		p.Parent = model
		return p
	end
	local shirt = SHIRTS[(index - 1) % #SHIRTS + 1]
	local skin = Color3.fromRGB(255, 205, 80)
	part(Vector3.new(2, 2, 1.1), CFrame.new(0, 0.1, 0), shirt)
	part(Vector3.new(0.85, 1.9, 0.95), CFrame.new(-0.5, -1.85, 0), Color3.fromRGB(40, 42, 55))
	part(Vector3.new(0.85, 1.9, 0.95), CFrame.new(0.5, -1.85, 0), Color3.fromRGB(40, 42, 55))
	part(Vector3.new(0.75, 1.9, 0.8), CFrame.new(-1.45, 0.35, -0.3) * CFrame.Angles(math.rad(50), 0, 0), skin)
	part(Vector3.new(0.75, 1.9, 0.8), CFrame.new(1.45, 0.1, 0), skin)
	part(Vector3.new(0.5, 0.95, 0.12), CFrame.new(-1.45, 0.95, -1.25), Color3.fromRGB(20, 20, 28)) -- phone, filming you
	local head = part(Vector3.new(1.35, 1.3, 1.3), CFrame.new(0, 1.8, 0), skin)
	part(Vector3.new(1.45, 0.35, 1.4), CFrame.new(0, 2.5, 0), shirt)
	part(Vector3.new(1.2, 0.14, 0.7), CFrame.new(0, 2.38, -0.95), shirt)
	for _, side in { -1, 1 } do
		part(Vector3.new(0.45, 0.13, 0.08), CFrame.new(side * 0.32, 2.05, -0.68) * CFrame.Angles(0, 0, math.rad(side * 22)), Color3.fromRGB(30, 25, 25))
		part(Vector3.new(0.2, 0.26, 0.08), CFrame.new(side * 0.32, 1.8, -0.67), Color3.fromRGB(30, 25, 25))
	end
	part(Vector3.new(0.55, 0.12, 0.08), CFrame.new(0, 1.4, -0.67), Color3.fromRGB(30, 25, 25))
	local bb = Instance.new("BillboardGui")
	bb.Name = "Line"
	bb.Size = UDim2.fromScale(5, 1.2)
	bb.StudsOffset = Vector3.new(0, 2, 0)
	bb.MaxDistance = 70
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = LINES[(index - 1) % #LINES + 1]
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 110, 110)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	bb.Parent = head
	return model, root
end

local function spawnDummy(d: any)
	local model, root = build(d.Home, d.Index)
	d.Model, d.Root, d.Health, d.Down = model, root, C.Health, false
	byModel[model] = d
	model.Parent = folder
end

function DummyService.Near(...: any): { any }
	local position, radius = strip(...)
	local out = {}
	for _, list in { dummies, giants } do
		for _, d in list do
			if not d.Down and (d.Root.Position - position).Magnitude <= radius then
				table.insert(out, d)
			end
		end
	end
	return out
end

function DummyService.AddGiant(...: any)
	local d = strip(...)
	d.Giant = true
	d.Health = 1 -- never "killed" by a hit
	d.Home = d.Root.CFrame
	d.Model.Name = "HaterDummy" -- weapons find their targets by this name
	d.Model:SetAttribute("Giant", true)
	byModel[d.Model] = d
	table.insert(giants, d)
	d.Model.Parent = folder
end

function DummyService.ClearGiants(...: any)
	for _, d in giants do
		d.Down = true
		byModel[d.Model] = nil
		d.Model:Destroy()
	end
	table.clear(giants)
end

function DummyService.FromPart(...: any): any?
	local part = strip(...)
	local model = part and part:FindFirstAncestor("HaterDummy")
	local d = model and byModel[model]
	return if d and not d.Down then d else nil
end

local function reward(player: Player)
	local now = os.clock()
	if now - (lastReward[player] or -math.huge) < C.RewardCooldown then
		return
	end
	lastReward[player] = now
	local income = tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.floor(math.max(C.RewardMin, income * C.RewardSeconds))
	call("DataService", "AddCash", player, cash)
	call("DataService", "QueuePush", player)
	Remotes.Event("Notify"):FireClient(player, "💥 Hater down! +$" .. Config.FormatNumber(cash), Color3.fromRGB(90, 220, 90), 2)
end

function DummyService.Hit(...: any): boolean
	local d, attacker, damage, velocity, _power = strip(...)
	if type(d) ~= "table" or d.Down or not d.Model.Parent then
		return false
	end
	if d.Giant then
		return attacker ~= nil and d.OnHit(attacker, damage) == true
	end
	d.Health -= damage
	local hard = velocity ~= nil and velocity.Magnitude >= C.LaunchSpeed
	if d.Health > 0 and not hard then
		return true
	end
	d.Health = 0
	d.Down = true
	local model, root = d.Model, d.Root
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
		end
	end
	root.CanCollide = true
	root.Anchored = false
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	root.AssemblyLinearVelocity = velocity or Vector3.new(0, 30, 0)
	root.AssemblyAngularVelocity = Vector3.new(math.random(-9, 9), math.random(-6, 6), math.random(-9, 9))
	pcall(Sounds.PlayAt, "Oof", root.Position)
	if attacker and attacker.Parent == Players then
		reward(attacker)
	end
	task.delay(3, function()
		byModel[model] = nil
		model:Destroy()
	end)
	task.delay(C.RespawnSeconds, spawnDummy, d)
	return true
end

-- ground next to a crate spawn point: those are always reachable and clear of buildings
local function findHomes(): { CFrame }
	local points = call("MapService", "GetCrateSpawnPoints") or {}
	local rng = Random.new()
	rng:Shuffle(points)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	local left: { [string]: number } = {}
	local homes: { CFrame } = {}
	for _, p in points do
		local zone = call("MapService", "GetZoneAt", p)
		if zone and zone.Id ~= "vip" and zone.Id ~= "viral" then
			local n = left[zone.Id] or C.PerZone[zone.Id] or C.Default
			if n > 0 then
				local a = rng:NextNumber(0, 2 * math.pi)
				local at = p + Vector3.new(math.cos(a) * 9, 12, math.sin(a) * 9)
				local hit = workspace:Raycast(at, Vector3.new(0, -24, 0), params)
				local there = hit and call("MapService", "GetZoneAt", hit.Position)
				local near = false
				for _, h in homes do
					near = near or (h.Position - at).Magnitude < 60
				end
				if hit and not near and hit.Instance.Anchored and hit.Normal.Y > 0.95 and math.abs(hit.Position.Y - p.Y) < 5 and there and there.Id == zone.Id then
					left[zone.Id] = n - 1
					table.insert(homes, CFrame.new(hit.Position + Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0))
				end
			end
		end
	end
	return homes
end

function DummyService:Init()
	folder = Instance.new("Folder")
	folder.Name = "HaterDummies"
	folder.Parent = workspace
	Players.PlayerRemoving:Connect(function(p)
		lastReward[p] = nil
	end)
end

-- one more dummy at an exact spot (tests, dev console)
function DummyService.SpawnAt(...: any): any
	local position = strip(...)
	local d = { Home = CFrame.new(position), Index = #dummies + 1 }
	table.insert(dummies, d)
	spawnDummy(d)
	return d
end

function DummyService:Start()
	task.wait(3) -- the map is built in MapService:Start
	for i, home in findHomes() do
		local d = { Home = home, Index = i }
		table.insert(dummies, d)
		spawnDummy(d)
	end
end

return DummyService
