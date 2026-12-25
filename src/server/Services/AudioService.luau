-- AudioService (owner: Bindziarz / sound thread): world sound effects everyone hears.
-- Hooks the game from the outside (workspace, prompts, remotes) so other services need no changes.
-- Library + API: ReplicatedStorage.Shared.Sounds. Client-only sounds: src/client/Sounds.client.luau.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Horns = require(ReplicatedStorage.Shared.Horns)

local AudioService = {}

local HORN_COOLDOWN = 1.6 -- longer than most horns, so one car never plays two at once
local hornAt: { [Player]: number } = {}

local function svc(name: string, fn: string, ...: any): (boolean, any)
	local s = Registry[name]
	if not s or type(s[fn]) ~= "function" then
		return false, nil
	end
	return pcall(s[fn], ...)
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function promptWorldPos(prompt: ProximityPrompt): Vector3?
	local p = prompt.Parent
	if p and p:IsA("Attachment") then
		return p.WorldPosition
	elseif p and p:IsA("BasePart") then
		return p.Position
	end
	return nil
end

-- Public: other services may call these instead of building Sounds themselves.
function AudioService.PlayAt(...: any)
	local a, b, c, d = ...
	if a == AudioService then
		return Sounds.PlayAt(b, c, d)
	end
	return Sounds.PlayAt(a, b, c)
end

----------------------------------------------------------------------
-- Horn (client sends "Horn" while driving; key H / touch button)
----------------------------------------------------------------------
local function onHorn(player: Player)
	local now = os.clock()
	if (hornAt[player] or 0) > now then
		return
	end
	local ok, model = svc("VehicleService", "GetVehicle", player)
	if not ok or typeof(model) ~= "Instance" or not model.Parent then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not seat or not seat:IsDescendantOf(model) then
		return
	end
	hornAt[player] = now + HORN_COOLDOWN
	local big = (tonumber(model:GetAttribute("CargoCapacity")) or 0) >= 4
	local _, data = svc("DataService", "Get", player)
	local horn = Horns.Get(type(data) == "table" and data.Horn)
	Sounds.PlayAt(big and horn.BigSound or horn.Sound, (model :: Model).PrimaryPart or seat)
	svc("HiddenTrophyService", "Note", player, "Horn")
	svc("PoliceService", "Note", player, "Horn")
end

-- Garage: pick a horn (free, Shared/Horns)
local function onSetHorn(player: Player, hornId: any)
	if not Horns.Has(hornId) then
		return
	end
	local _, data = svc("DataService", "Get", player)
	if type(data) == "table" and data.Horn ~= hornId then
		data.Horn = hornId
		svc("DataService", "QueuePush", player)
	end
end

----------------------------------------------------------------------
-- Stealing: hold = sweep, successful grab = poof + siren on the thief
----------------------------------------------------------------------
local function onHoldBegan(prompt: ProximityPrompt, _player: Player)
	if prompt.Name ~= "StealPrompt" then
		return
	end
	local parent = prompt.Parent
	if parent and (parent:IsA("BasePart") or parent:IsA("Attachment")) then
		Sounds.PlayAt("StealHold", parent)
	end
end

local function onTriggered(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= "StealPrompt" then
		return
	end
	local pos = promptWorldPos(prompt)
	task.delay(0.15, function()
		local ok, carrying = svc("StealService", "IsCarrying", player)
		if ok and carrying == true then
			local root = rootOf(player)
			Sounds.PlayAt("StealGrab", pos or (root and root.Position))
			if root then
				Sounds.PlayAt("Alarm", root)
			end
		else
			if pos then
				Sounds.PlayAt("Denied", pos)
			end
		end
	end)
end

----------------------------------------------------------------------
-- Workspace watchers
----------------------------------------------------------------------
local LOOT_NAMES = { DroppedInfluencer = true, LootDrop = true, DroppedLoot = true, Loot = true }

local function onMapCrate(model: Model)
	task.defer(function()
		local root = model:FindFirstChild("Root") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local event = model:GetAttribute("IsEvent") == true
		local hum = Sounds.Attach(if event then "SupplyHum" else "CrateHum", root)
		if hum then
			hum:Play()
		end
	end)
end

local function onDescendant(d: Instance)
	if d:IsA("Explosion") then
		local pos = d.Position
		task.defer(function()
			Sounds.PlayAt("Boom", pos)
		end)
	elseif d:IsA("BasePart") then
		if d.Name == "TurretLaser" then
			task.defer(function()
				Sounds.PlayAt("Zap", d.Position)
			end)
		end
	elseif d:IsA("Model") then
		local name = d.Name
		if name:sub(1, 9) == "MapCrate_" then
			onMapCrate(d)
		elseif d:GetAttribute("VehicleId") ~= nil and d:GetAttribute("OwnerUserId") ~= nil then
			task.defer(function()
				local pp = d.PrimaryPart or d:FindFirstChild("Chassis")
				if pp and pp:IsA("BasePart") then
					Sounds.PlayAt("CarSpawn", pp.Position)
				end
			end)
		elseif LOOT_NAMES[name] or d:GetAttribute("LootUid") ~= nil then
			task.defer(function()
				local pp = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart")
				if pp then
					Sounds.PlayAt("LootDrop", pp.Position)
					d.Destroying:Connect(function()
						if pp.Parent then
							Sounds.PlayAt("LootPickup", pp.Position)
						end
					end)
				end
			end)
		end
	end
end

function AudioService:Init()
	Sounds.Group()
	Sounds.Watch(workspace) -- remaps dead legacy rbxasset sounds created by any service
	Remotes.Event("Horn").OnServerEvent:Connect(onHorn)
	Remotes.Event("SetHorn").OnServerEvent:Connect(onSetHorn)
	ProximityPromptService.PromptButtonHoldBegan:Connect(onHoldBegan)
	ProximityPromptService.PromptTriggered:Connect(onTriggered)
	Players.PlayerRemoving:Connect(function(p)
		hornAt[p] = nil
	end)
end

----------------------------------------------------------------------
-- Tag contract: CollectionService:AddTag(partOrAttachmentOrModel, "SFX:<Key>")
-- -> everyone hears Sounds.Library[Key] there once; the tag is removed after playing.
-- e.g. smashed lamp: AddTag(lamp, "SFX:Smash"); firework: AddTag(part, "SFX:Firework")
----------------------------------------------------------------------
local function playTagged(inst: Instance, key: string, tag: string)
	local where: any = inst
	if inst:IsA("Player") then
		where = rootOf(inst)
	elseif inst:IsA("Model") then
		where = inst.PrimaryPart
			or inst:FindFirstChildWhichIsA("BasePart", true)
			or inst:FindFirstChildWhichIsA("Attachment", true)
	end
	if where and (where:IsA("BasePart") or where:IsA("Attachment")) then
		if key == "NitroBoost" then
			Sounds.PlayAt(key, where)
		else
			local pos = if where:IsA("BasePart") then where.Position else where.WorldPosition
			Sounds.PlayAt(key, pos)
		end
	end
	task.defer(function()
		if inst.Parent then
			CollectionService:RemoveTag(inst, tag)
		end
	end)
end

local function hookTags()
	for key in Sounds.Library do
		local tag = "SFX:" .. key
		for _, inst in CollectionService:GetTagged(tag) do
			playTagged(inst, key, tag)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			playTagged(inst, key, tag)
		end)
	end
end

function AudioService:Start()
	hookTags()
	for _, d in workspace:GetDescendants() do
		if d:IsA("Model") and d.Name:sub(1, 9) == "MapCrate_" then
			onMapCrate(d)
		end
	end
	workspace.DescendantAdded:Connect(onDescendant)

	-- level up: nearby players hear a short chime (the leveler gets the full LevelUp from Sounds.client)
	local ls = Registry.LevelService
	if ls and ls.LevelChanged and ls.LevelChanged.Connect then
		ls.LevelChanged:Connect(function(player: Player, newLevel: number, oldLevel: number)
			if (tonumber(newLevel) or 0) > (tonumber(oldLevel) or 0) then
				local root = rootOf(player)
				if root then
					Sounds.PlayAt("Unlock", root, { Volume = 0.4, Pitch = 1.15, MaxDistance = 60 })
				end
			end
		end)
	end

	-- deaths (CombatService.PlayerKilled exists once the weapons PR is merged)
	local cs = Registry.CombatService
	if cs and cs.PlayerKilled and cs.PlayerKilled.Connect then
		cs.PlayerKilled:Connect(function(victim: Player, _killer: Player?, wasCarrying: boolean)
			local root = rootOf(victim)
			if root and wasCarrying then
				Sounds.PlayAt("LootDrop", root.Position)
			end
		end)
	end
end

return AudioService
