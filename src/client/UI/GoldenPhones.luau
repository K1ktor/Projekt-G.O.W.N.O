-- GoldenPhones: the hidden golden phones this player still misses (server: GoldenPhoneService).
-- * the phones of the island you are on: float, spin, sparkle, and ring quietly when you are close (the hint)
-- * a card with the counter: for a few seconds after finding one, and the first time you enter an island per visit
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("GoldenPhonePlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)
local MiniGameHud = require(script.Parent.MiniGameHud)

local GoldenPhones = {}

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 200, 40)
local SCREEN = Color3.fromRGB(255, 245, 190)
local DARK = Color3.fromRGB(70, 50, 10)
local MOVE_DISTANCE = 200
local RING_DISTANCE = 50
local RING_EVERY = 3.5
local CARD_SECONDS = 5

type Phone = { Model: Model, At: Vector3, RingAt: number }

local ctx: any
local spots: Instance
local card: any
local folder: Folder
local phones: { [string]: Phone } = {}
local justFound: { [string]: boolean } = {} -- until the snapshot knows about it
local introduced: { [string]: boolean } = {}
local cardToken = 0

local function isFound(id: string): boolean
	local s = ctx.Snapshot
	return justFound[id] == true or (type(s.GoldenPhones) == "table" and s.GoldenPhones[id] == true)
end

local function count(zoneId: string?): number
	local n = 0
	for id, zone in Plan.ZoneOf do
		if (not zoneId or zone == zoneId) and isFound(id) then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------
-- Model
----------------------------------------------------------------------
local function piece(model: Model, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = CFrame.new(offset)
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = model
	return p
end

local function build(at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "GoldenPhone"
	local body = piece(model, Vector3.new(1.5, 2.8, 0.3), Vector3.zero, GOLD, Enum.Material.Metal)
	body.Reflectance = 0.15
	model.PrimaryPart = body
	piece(model, Vector3.new(1.3, 2.4, 0.06), Vector3.new(0, 0, -0.16), SCREEN, Enum.Material.Neon)
	piece(model, Vector3.new(0.5, 0.12, 0.08), Vector3.new(0, 1.08, -0.18), DARK, Enum.Material.SmoothPlastic)
	piece(model, Vector3.new(0.5, 0.5, 0.12), Vector3.new(-0.4, 1, 0.2), DARK, Enum.Material.SmoothPlastic)
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(GOLD, SCREEN)
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	sparkle.LightEmission = 1
	sparkle.Lifetime = NumberRange.new(0.6, 1.1)
	sparkle.Speed = NumberRange.new(1, 2.5)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Rate = 5
	sparkle.Parent = body
	model:PivotTo(CFrame.new(at))
	model.Parent = folder
	return model
end

local function burst(at: Vector3)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.CFrame = CFrame.new(at)
	holder.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(GOLD, SCREEN)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	e.LightEmission = 0.8
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(9, 18)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -25, 0)
	e.Rate = 0
	e.Parent = holder
	e:Emit(if player:GetAttribute("FxQuality") == "Full" then 40 else 15)
	task.delay(1.5, function()
		holder:Destroy()
	end)
end

----------------------------------------------------------------------
-- Card
----------------------------------------------------------------------
local function showCard(title: string, zoneId: string)
	cardToken += 1
	local token = cardToken
	card.Show({
		Title = title,
		Text = ("This island %d/%d   All islands %d/%d"):format(count(zoneId), Plan.CountIn(zoneId), count(), Plan.Total),
		Color = GOLD,
	})
	task.delay(CARD_SECONDS, function()
		if cardToken == token then
			card.Hide()
		end
	end)
end

----------------------------------------------------------------------
-- Keep the phones of this island in sync
----------------------------------------------------------------------
local function refresh()
	local s = ctx.Snapshot
	if not s then
		return
	end
	local zoneId = player:GetAttribute("Zone")
	for id, phone in phones do
		if Plan.ZoneOf[id] ~= zoneId or isFound(id) then
			phone.Model:Destroy()
			phones[id] = nil
		end
	end
	for id, zone in Plan.ZoneOf do
		local at = spots:GetAttribute(id)
		if zone == zoneId and at and not phones[id] and not isFound(id) then
			phones[id] = { Model = build(at), At = at, RingAt = 0 }
		end
	end
	-- new players have enough on their screen
	local learning = type(s.Tutorial) == "table" and s.Tutorial.Id ~= nil
	if next(phones) and not learning and not introduced[zoneId] then
		introduced[zoneId] = true
		showCard("📱 HIDDEN PHONES", zoneId)
	end
end

local function onFound(id: any, cash: any)
	local zoneId = Plan.ZoneOf[id]
	if not zoneId or not ctx.Snapshot then
		return
	end
	justFound[id] = true
	introduced[zoneId] = true
	local at = spots:GetAttribute(id)
	if at then
		burst(at)
	end
	Theme.PlaySound("WinRare", 0.6)
	Theme.PlaySound("Coins", 0.5)
	showCard("📱 FOUND! +$" .. Config.FormatNumber(tonumber(cash) or 0), zoneId)
	refresh()
end

local function animate()
	if not next(phones) then
		return
	end
	local camera = workspace.CurrentCamera
	local from = if camera then camera.CFrame.Position else Vector3.zero
	local t = os.clock()
	for _, phone in phones do
		local d = (phone.At - from).Magnitude
		if d > MOVE_DISTANCE then
			continue
		end
		local shake = 0
		if d < RING_DISTANCE then
			if t >= phone.RingAt then
				phone.RingAt = t + RING_EVERY
				Sounds.PlayAt("GoldenPhoneRing", phone.At)
			end
			-- buzzes while it rings
			if phone.RingAt - t > RING_EVERY - 0.6 then
				shake = math.sin(t * 60) * 0.14
			end
		end
		phone.Model:PivotTo(CFrame.new(phone.At + Vector3.new(0, math.sin(t * 2) * 0.3, 0)) * CFrame.Angles(0, t * 1.5, shake))
	end
end

function GoldenPhones.Init(c: any)
	ctx = c
	if not Config.GoldenPhones.Enabled then
		return
	end
	card = MiniGameHud.Card(ctx, "GoldenPhoneCard")
	folder = Instance.new("Folder")
	folder.Name = "GoldenPhones"
	folder.Parent = workspace
	task.spawn(function()
		spots = ReplicatedStorage:WaitForChild("GoldenPhoneSpots")
		Remotes.Event("GoldenPhoneFound").OnClientEvent:Connect(onFound)
		player:GetAttributeChangedSignal("Zone"):Connect(refresh)
		ctx.SnapshotChanged:Connect(function(s: any)
			-- the dev console can start the hunt over
			for id in justFound do
				if type(s.GoldenPhones) == "table" and s.GoldenPhones[id] then
					justFound[id] = nil
				end
			end
			refresh()
		end)
		RunService.RenderStepped:Connect(animate)
		refresh()
	end)
end

return GoldenPhones
