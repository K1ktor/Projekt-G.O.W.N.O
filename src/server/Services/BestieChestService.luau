-- BestieChestService: a chest on the hub that is too heavy for one player. Two players step on the two glowing plates next
-- to it at the same time, hold for Hold seconds, and each of them gets a crate of their own. One chest at a time; it waits
-- until somebody opens it. Numbers and crates: Config.BestieChest. No client code: the label and the plates are server parts.
-- API: ForceChest(player?) -> boolean (dev console: a new chest at once, next to the player). Test: lune run tests/bestie_chest_test
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)
local WorldText = require(ReplicatedStorage.Shared.WorldText)

local BestieChestService = {}

local B = Config.BestieChest
local TICK = 0.25
local PLATE_X = 8 -- studs from the chest to the middle of a plate
local CRATE_GAP = 18 -- free of other crates
local ZONE = "hub"
local PURPLE = Color3.fromRGB(165, 105, 255)
local PINK = Color3.fromRGB(255, 120, 200)
local GREEN = Color3.fromRGB(90, 235, 120)
local GOLD = Color3.fromRGB(255, 205, 70)
local DARK = Color3.fromRGB(70, 40, 120)

local g = IslandGame.new("BestieChestService", "💜", PINK)

type Chest = { Model: Model, At: Vector3, Plates: { BasePart }, Label: TextLabel, Since: number? }
local chest: Chest? = nil
local nextAt = math.huge

----------------------------------------------------------------------
-- Model
----------------------------------------------------------------------
local function build(at: Vector3): Chest
	local model = Instance.new("Model")
	model.Name = "BestieChest"
	-- decoration only: cars drive through it, nobody gets stuck
	local function part(x: number, y: number, z: number, size: Vector3, color: Color3, neon: boolean?): Part
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = CFrame.new(at + Vector3.new(x, y, z))
		p.Color = color
		p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Parent = model
		return p
	end
	local function round(x: number, y: number, height: number, width: number, color: Color3): Part
		local p = part(x, y, 0, Vector3.new(height, width, width), color, true)
		p.Shape = Enum.PartType.Cylinder
		p.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
		return p
	end
	local body = part(0, 1.6, 0, Vector3.new(7, 3.2, 4.4), PURPLE)
	model.PrimaryPart = body
	part(0, 3.8, 0, Vector3.new(7.3, 1.2, 4.7), DARK)
	part(0, 3.15, 0, Vector3.new(7.4, 0.3, 4.8), GOLD, true)
	for _, x in { -2.4, 2.4 } do
		part(x, 2.2, 0, Vector3.new(0.7, 4.5, 4.9), GOLD)
	end
	-- a heart-shaped lock: two squares and a diamond
	for _, z in { -2.5, 2.5 } do
		part(-0.45, 2.75, z, Vector3.new(0.9, 0.9, 0.3), PINK, true)
		part(0.45, 2.75, z, Vector3.new(0.9, 0.9, 0.3), PINK, true)
		part(0, 2.25, z, Vector3.new(1.25, 1.25, 0.28), PINK, true).CFrame *= CFrame.Angles(0, 0, math.pi / 4)
	end
	local plates: { BasePart } = {}
	for i, x in { -PLATE_X, PLATE_X } do
		round(x, 0.1, 0.2, B.Reach * 2 + 0.8, DARK).Material = Enum.Material.SmoothPlastic
		plates[i] = round(x, 0.2, 0.3, B.Reach * 2, PINK)
	end
	round(0, 52, 90, 1.6, PURPLE).Transparency = 0.7

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(230, 66)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	bb.MaxDistance = 200
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	WorldText.Label(bb, WorldText.Priority.Event)
	local function line(y: number, h: number, text: string, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.LuckiestGuy
		l.TextScaled = true
		l.TextColor3 = color
		l.TextStrokeTransparency = 0
		l.Text = text
		l.Parent = bb
		return l
	end
	line(0, 0.55, "BESTIE CHEST", Color3.fromRGB(255, 225, 245))
	local label = line(0.55, 0.45, "", GOLD)
	bb.Parent = body
	model.Parent = workspace
	return { Model = model, At = at, Plates = plates, Label = label }
end

local function remove()
	if chest then
		chest.Model:Destroy()
		chest = nil
	end
	nextAt = g.now() + B.Interval
end

-- a crate spot of the hub with no crate on it; near = the closest one to a player
local function findSpot(near: Vector3?): Vector3?
	local taken: { Vector3 } = {}
	for _, m in g.call("CrateService", "GetActiveCrates") or {} do
		table.insert(taken, m:GetPivot().Position)
	end
	local free: { Vector3 } = {}
	for _, p in g.call("MapService", "GetCrateSpawnPoints") or {} do
		if (g.call("MapService", "GetZoneAt", p) or {}).Id ~= ZONE then
			continue
		end
		local ok = true
		for _, t in taken do
			ok = ok and (t - p).Magnitude >= CRATE_GAP
		end
		if ok then
			table.insert(free, p)
		end
	end
	if near then
		table.sort(free, function(a, b)
			return (a - near).Magnitude < (b - near).Magnitude
		end)
		return free[1]
	end
	return if #free > 0 then free[math.random(#free)] else nil
end

local function drop(near: Vector3?): boolean
	local at = findSpot(near)
	if not at then
		nextAt = g.now() + 10
		return false
	end
	remove()
	chest = build(at)
	-- alone on the server nobody could open it: no message then, the chest is there when a friend comes
	if #Players:GetPlayers() >= 2 then
		for _, player in Players:GetPlayers() do
			Remotes.Event("Notify"):FireClient(player, "💜 A Bestie Chest is on the hub! It takes 2 players to open it. Follow the purple light!", PINK, 5, true)
		end
	end
	return true
end

----------------------------------------------------------------------
-- Opening
----------------------------------------------------------------------
-- first player who stands on the plate with free feet
local function standingOn(plate: BasePart, notThis: Player?): Player?
	for _, player in Players:GetPlayers() do
		local char, hum, root = g.parts(player)
		if player ~= notThis and char and hum and root and not hum.SeatPart and not SpecialArea(char) then
			local d = root.Position - plate.Position
			if Vector3.new(d.X, 0, d.Z).Magnitude <= B.Reach and math.abs(d.Y) < 8
				and g.call("CombatService", "IsKnocked", player) ~= true and g.call("DataService", "Get", player) then
				return player
			end
		end
	end
	return nil
end

local function pickCrate(): string
	local ids, sum = {}, 0
	for id, w in B.Crates do
		table.insert(ids, id)
		sum += w
	end
	table.sort(ids)
	local r = math.random() * sum
	for _, id in ids do
		r -= B.Crates[id]
		if r <= 0 then
			return id
		end
	end
	return ids[1]
end

local function open(c: Chest, pair: { Player })
	remove()
	Sounds.PlayAt("WinRare", c.At)
	for i, player in pair do
		local id = pickCrate()
		local crate = g.call("CrateService", "SpawnMapCrate", id, c.Plates[i].Position, { FromSky = true, Owner = player, OwnerSeconds = B.OwnerSeconds })
		local friend = pair[3 - i].DisplayName
		if crate then
			crate:SetAttribute("NoDrones", true)
			g.notify(player, ("You and %s did it! Grab your %s!"):format(friend, Config.Crates[id].Name), GREEN)
		else
			g.call("DataService", "AddCash", player, Config.Crates[id].Price)
			g.notify(player, ("You and %s did it! $%s for you!"):format(friend, Config.FormatNumber(Config.Crates[id].Price)), GREEN)
		end
		g.call("LevelService", "AddXP", player, B.Fame, "BestieChest")
	end
end

local function step()
	local now = g.now()
	local c = chest
	if not c then
		if now >= nextAt then
			drop()
		end
		return
	end
	local a = standingOn(c.Plates[1])
	local b = standingOn(c.Plates[2], a)
	c.Plates[1].Color = if a then GREEN else PINK
	c.Plates[2].Color = if b then GREEN else PINK
	if a and b then
		c.Since = c.Since or now
		local left = B.Hold - (now - c.Since :: number)
		if left <= 0 then
			open(c, { a, b })
			return
		end
		c.Label.Text = ("HOLD IT! %d"):format(math.ceil(left))
		return
	end
	c.Since = nil
	local one = a or b
	c.Label.Text = if one then "1 / 2  ONE MORE FRIEND!" else "NEEDS 2 PLAYERS"
	if one then
		g.nag(one, "Too heavy for one! Get a friend on the other plate.")
	end
end
BestieChestService._step = step

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
function BestieChestService.ForceChest(a: any, b: any): boolean
	local player: Player? = if a == BestieChestService then b else a
	local root: BasePart? = nil
	if player then
		root = select(3, g.parts(player))
	end
	return drop(if root then root.Position else nil)
end

function BestieChestService:Start()
	if not B.Enabled then
		return
	end
	nextAt = g.now() + B.FirstAfter
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[BestieChestService] step: " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return BestieChestService
