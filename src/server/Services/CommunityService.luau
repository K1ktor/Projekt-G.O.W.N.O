--!nonstrict
-- CommunityService: a chest next to the spawn with a small one-time reward for members of the Roblox community.
-- Setup: Config.Community. GroupId = 0 -> no chest in the real game (Studio shows it, so the spot can be checked).
--
-- Opening the chest: a member gets the reward, anybody else gets Roblox's own join window (remote CommunityPrompt ->
-- UI/Community). When it closes the client sends CommunityClaim and the server asks Roblox about the membership;
-- the client's word is never enough. Once per account: data.CommunityClaimed (os.time).
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CommunityService = {}

local C = Config.Community
local GOLD = Color3.fromRGB(255, 214, 60)
local RED = Color3.fromRGB(255, 90, 90)
local ASIDE = Vector3.new(17, 0, 4) -- from the spawn: left of a player who looks at the Crate Market
local RETRIES = { 0, 2, 4 } -- s; right after joining Roblox may still answer "not a member"

local busy: { [Player]: boolean } = {}

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if type(svc) ~= "table" or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[CommunityService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or GOLD, 5)
end

local function rewardText(): string
	local parts = {}
	for _, r in C.Rewards do
		table.insert(parts, if r.Kind == "Crate" then Config.Crates[r.CrateId].Name else "$" .. Config.FormatNumber(r.Amount))
	end
	return table.concat(parts, " + ")
end

-- GetGroupsAsync, because IsInGroup remembers the first answer for the whole visit
local function isMember(player: Player): boolean
	local ok, groups = pcall(function()
		return GroupService:GetGroupsAsync(player.UserId)
	end)
	if not ok then
		warn("[CommunityService] membership check failed: " .. tostring(groups))
		return false
	end
	for _, g in groups do
		if g.Id == C.GroupId then
			return true
		end
	end
	return false
end

-- true = finished with this player (paid now or before), false = not a member
local function claim(player: Player, tries: { number }): boolean
	local data = call("DataService", "Get", player)
	if not data then
		notify(player, "Your data is still loading, try again.", RED)
		return true
	end
	if data.CommunityClaimed then
		notify(player, "You already opened this chest. Thanks for being with us!")
		return true
	end
	for _, delay in tries do
		if delay > 0 then
			task.wait(delay)
		end
		if isMember(player) then
			if player.Parent ~= Players or data.CommunityClaimed then
				return true
			end
			data.CommunityClaimed = os.time()
			for _, r in C.Rewards do
				if r.Kind == "Crate" then
					call("CrateService", "OpenCrate", player, r.CrateId, true)
				else
					call("DataService", "AddCash", player, r.Amount)
				end
			end
			call("DataService", "QueuePush", player)
			notify(player, "🎁 Welcome to the community! +" .. rewardText())
			return true
		end
	end
	return false
end

local function guarded(player: Player, fn: () -> ())
	if busy[player] then
		return
	end
	busy[player] = true
	local ok, err = pcall(fn)
	busy[player] = nil
	if not ok then
		warn("[CommunityService] " .. tostring(err))
	end
end

local function onOpen(player: Player)
	if C.GroupId == 0 then
		notify(player, "Set Config.Community.GroupId first (Studio only message)", RED)
		return
	end
	guarded(player, function()
		if not claim(player, { 0 }) then
			Remotes.Event("CommunityPrompt"):FireClient(player, C.GroupId)
		end
	end)
end

local function onClaim(player: Player)
	if C.GroupId == 0 then
		return
	end
	guarded(player, function()
		if not claim(player, RETRIES) then
			notify(player, "Join the community to open this chest!", RED)
		end
	end)
end

local function build()
	local plaza = call("MapService", "GetPlazaCFrame")
	if typeof(plaza) ~= "CFrame" then
		return
	end
	local from = plaza.Position + ASIDE + Vector3.new(0, 10, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace:WaitForChild("Map", 30) }
	local hit = Workspace:Raycast(from, Vector3.new(0, -40, 0), params)
	local ground = if hit then hit.Position else plaza.Position + ASIDE - Vector3.new(0, 4.5, 0)

	local model = Instance.new("Model")
	model.Name = "CommunityChest"
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Shape = Enum.PartType.Cylinder
	base.Anchored = true
	base.Material = Enum.Material.SmoothPlastic
	base.Color = Color3.fromRGB(60, 40, 110)
	base.Size = Vector3.new(1, 9, 9)
	base.CFrame = CFrame.new(ground + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	base.Parent = model
	local rim = base:Clone()
	rim.Name = "Rim"
	rim.Material = Enum.Material.Neon
	rim.Color = GOLD
	rim.Size = Vector3.new(0.4, 9.6, 9.6)
	rim.CFrame = CFrame.new(ground + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	rim.CanCollide = false
	rim.Parent = model
	local chest = CrateModels.Build("gold", 5)
	local box, size = chest:GetBoundingBox()
	-- the front of a crate is -Z, towards the spawn
	local top = ground + Vector3.new(0, 1 + size.Y / 2, 0)
	local pose = CFrame.lookAt(top, Vector3.new(plaza.Position.X, top.Y, plaza.Position.Z))
	chest:PivotTo(pose * box:ToObjectSpace(chest:GetPivot()))
	chest.Parent = model

	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Size = UDim2.fromScale(11, 3.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7.5, 0)
	gui.MaxDistance = 70
	WorldText.Label(gui, WorldText.Priority.Place)
	gui.LightInfluence = 0
	gui.Adornee = base
	gui.Parent = base
	for i, line in { { "JOIN OUR COMMUNITY", GOLD }, { "FREE " .. string.upper(rewardText()), Color3.new(1, 1, 1) } } do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0, if i == 1 then 0 else 0.55)
		label.Size = UDim2.fromScale(1, if i == 1 then 0.55 else 0.4)
		label.Font = Enum.Font.LuckiestGuy
		label.Text = line[1]
		label.TextColor3 = line[2]
		label.TextScaled = true
		label.TextStrokeTransparency = 0
		label.Parent = gui
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = ""
	prompt.ActionText = "Open"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(onOpen)
	model.Parent = Workspace
end

function CommunityService:Init()
	Remotes.Event("CommunityClaim").OnServerEvent:Connect(onClaim)
	Players.PlayerRemoving:Connect(function(player: Player)
		busy[player] = nil
	end)
end

function CommunityService:Start()
	if C.GroupId ~= 0 or RunService:IsStudio() then
		build()
	end
end

return CommunityService
