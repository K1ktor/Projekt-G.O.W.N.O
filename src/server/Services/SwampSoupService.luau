-- SwampSoupService: the Grumble Swamp mini-game. Mudrick wants soup and shouts what goes in. Walk over the
-- ingredients to pick them up (CarryMax at a time), walk up to the pot and they fly in.
-- Pot full -> Cook -> everybody who brought something gets a prize for their own number of ingredients -> Nap.
--
-- Everybody cooks the same soup, the recipe grows with the number of players on the island. Only ingredients the
-- soup still needs lie on the island, so nothing you pick up is wrong.
-- Geometry and rules: Shared/SwampSoupPlan, numbers: Config.SwampSoup, pot and Mudrick: IslandDecor/GrumbleSwampDecor.
--
-- State for clients: ReplicatedStorage.SwampSoupState (Configuration) attributes: Phase "Collect"|"Cook"|"Nap",
--   EndsAt (Cook, Nap; server time), Center, Need_<i> / Have_<i> per entry of Plan.Ingredients (Need 0 = not in this soup).
-- workspace.SwampIngredients: one model per ingredient that can be picked up, attribute Kind.
-- Player attribute SoupItems = number of ingredients carried (nil = none).
-- API: ForceReset() (dev console: a new soup at once)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.SwampSoupPlan)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local SwampSoupService = {}

local C = Config.SwampSoup
local TICK = 0.15
local GRAB = 7 -- studs
local EMPTY_SECONDS = 20 -- nobody on the island for so long: the soup starts over
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 170, 60)
local LIME = Color3.fromRGB(200, 255, 90)

local g = IslandGame.new("SwampSoupService", "🍲", LIME)

type Spot = { Kind: number, Position: Vector3, ReadyAt: number, Model: Model? }

local state: Configuration
local folder: Folder
local setBoard: (string) -> ()
local spots: { Spot } = {}
local need: { [number]: number } = {}
local have: { [number]: number } = {}
local carried: { [Player]: { Items: { number }, Model: Model? } } = {}
local given: { [Player]: number } = {}
local phase, phaseEnds, seenAt = "Nap", 0, 0

----------------------------------------------------------------------
-- Ingredients
----------------------------------------------------------------------
local function buildItem(kind: number): Model
	local model = Instance.new("Model")
	model.Name = Plan.Ingredients[kind].Id
	local function part(size: Vector3, offset: Vector3, color: Color3, round: boolean?): Part
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = CFrame.new(offset)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		if round then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Parent = model
		return p
	end
	local V, rgb = Vector3.new, Color3.fromRGB
	local id = Plan.Ingredients[kind].Id
	if id == "shroom" then
		model.PrimaryPart = part(V(1.3, 2.8, 1.3), V(0, 0, 0), rgb(244, 232, 206))
		part(V(4.4, 2.8, 4.4), V(0, 1.8, 0), rgb(255, 80, 70), true)
		part(V(1, 1, 1), V(1, 2.8, -0.6), rgb(255, 255, 255), true)
		part(V(1, 1, 1), V(-1, 2.7, 0.5), rgb(255, 255, 255), true)
	elseif id == "sock" then
		model.PrimaryPart = part(V(1.8, 3.4, 1.8), V(0, 0.8, 0), rgb(240, 240, 235))
		part(V(1.9, 0.7, 1.9), V(0, 1.7, 0), rgb(235, 70, 80))
		part(V(1.9, 0.7, 1.9), V(0, 0.6, 0), rgb(70, 130, 235))
		part(V(1.8, 1.7, 3.4), V(0, -1.2, -0.9), rgb(240, 240, 235), true)
	elseif id == "berry" then
		model.PrimaryPart = part(V(2.4, 2.4, 2.4), V(0, 0, 0), rgb(96, 90, 235), true)
		part(V(2.1, 2.1, 2.1), V(1.6, -0.3, 0.5), rgb(130, 90, 240), true)
		part(V(2.1, 2.1, 2.1), V(-1.2, -0.4, -1), rgb(80, 110, 245), true)
		part(V(2.4, 0.5, 1.3), V(0.3, 1.5, 0), rgb(120, 220, 80), true)
	else
		model.PrimaryPart = part(V(2.1, 3.4, 2.1), V(0, 0.8, 0.6), rgb(150, 92, 52))
		part(V(2.2, 1.7, 3.8), V(0, -1.1, -0.4), rgb(150, 92, 52))
		part(V(2.4, 0.5, 4.1), V(0, -2, -0.4), rgb(52, 40, 34))
		part(V(2.4, 0.7, 2.4), V(0, 2.3, 0.6), rgb(110, 66, 38))
	end
	return model
end

local function clearSpot(spot: Spot)
	if spot.Model then
		spot.Model:Destroy()
		spot.Model = nil
	end
end

local function growSpot(spot: Spot)
	local def = Plan.Ingredients[spot.Kind]
	local model = buildItem(spot.Kind)
	model:SetAttribute("Kind", spot.Kind)
	model:PivotTo(CFrame.new(spot.Position + Vector3.new(0, 3.4, 0)))
	-- seen from far away: this is what he wants
	local gui = Instance.new("BillboardGui")
	gui.Name = "Icon"
	gui.Size = UDim2.fromScale(5, 5)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.MaxDistance = 260
	gui.Parent = model.PrimaryPart
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Text = def.Icon
	label.Parent = gui
	model.Parent = folder
	spot.Model = model
end

local function wanted(kind: number): boolean
	return phase == "Collect" and (have[kind] or 0) < (need[kind] or 0)
end

local function dress(player: Player)
	local c = carried[player]
	if c and c.Model then
		c.Model:Destroy()
		c.Model = nil
	end
	if not c or #c.Items == 0 then
		carried[player] = nil
		player:SetAttribute("SoupItems", nil)
		return
	end
	player:SetAttribute("SoupItems", #c.Items)
	local char, _, root = g.parts(player)
	if not char or not root then
		return
	end
	local stack = Instance.new("Model")
	stack.Name = "SoupItems"
	for i, kind in c.Items do
		local item = buildItem(kind)
		item:PivotTo(root.CFrame * CFrame.new(0, 1.6 + i * 3.2, 0.4))
		for _, p in item:GetChildren() do
			if p:IsA("BasePart") then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = root
				weld.Part1 = p
				weld.Parent = p
				p.Anchored = false
			end
		end
		item.Parent = stack
	end
	stack.Parent = char
	c.Model = stack
end

local function drop(player: Player)
	local c = carried[player]
	if c then
		c.Items = {}
		dress(player)
	end
end

----------------------------------------------------------------------
-- The soup
----------------------------------------------------------------------
local function setPhase(name: string, seconds: number)
	phase = name
	phaseEnds = g.now() + seconds
	state:SetAttribute("EndsAt", phaseEnds)
	state:SetAttribute("Phase", name)
end

local function publish()
	for i in Plan.Ingredients do
		state:SetAttribute("Need_" .. i, need[i] or 0)
		state:SetAttribute("Have_" .. i, have[i] or 0)
	end
end

local function board()
	if phase == "Collect" then
		local list = {}
		for i, def in Plan.Ingredients do
			if (need[i] or 0) > 0 then
				table.insert(list, if have[i] >= need[i] then def.Icon .. " ✅" else ("%s %d/%d"):format(def.Icon, have[i], need[i]))
			end
		end
		setBoard("MUDRICK WANTS SOUP!\n" .. table.concat(list, "   ") .. "\nFIND THEM, BRING THEM TO THE POT")
	elseif phase == "Cook" then
		setBoard("THE SOUP IS READY!\nMUDRICK IS EATING...")
	else
		local left = math.ceil(phaseEnds - g.now())
		setBoard(if left > 0 then ("💤 MUDRICK IS ASLEEP\nHUNGRY AGAIN IN %d:%02d"):format(left // 60, left % 60) else "💤 MUDRICK IS ASLEEP")
	end
end

local function newSoup(players: number)
	need = Plan.Recipe(math.max(1, players), math.random)
	have = {}
	given = {}
	for i in Plan.Ingredients do
		have[i] = 0
	end
	setPhase("Collect", 0)
	publish()
	for _, spot in spots do
		spot.ReadyAt = 0
	end
	Sounds.PlayAt("MudrickShout", g.zone.Center + Plan.Mudrick + Vector3.new(0, 35, 0))
end

local function throwIn(player: Player)
	local c = carried[player]
	if not c then
		return
	end
	local count = 0
	for _, kind in c.Items do
		if wanted(kind) then
			have[kind] += 1
			count += 1
		end
	end
	c.Items = {}
	dress(player)
	if count == 0 then
		g.notify(player, "He has enough of that! Look at the board.", ORANGE)
		return
	end
	given[player] = (given[player] or 0) + count
	publish()
	Sounds.PlayAt("SoupSplash", g.zone.Center + Plan.Pot + Vector3.new(0, Plan.PotTop, 0))
	local left = 0
	for i in Plan.Ingredients do
		left += (need[i] or 0) - have[i]
	end
	if left <= 0 then
		setPhase("Cook", C.CookSeconds)
		for other in table.clone(carried) do
			drop(other)
		end
		return
	end
	local nextPrize = nil
	for _, p in C.Prizes do
		nextPrize = nextPrize or (if p.Count > given[player] then p else nil)
	end
	g.notify(player, ("You put in %d! %s"):format(given[player], if nextPrize and nextPrize.Crate then ("%d more for a %s"):format(nextPrize.Count - given[player], Config.Crates[nextPrize.Crate].Name) else "The soup needs " .. left .. " more"), GREEN)
end

local function serve()
	local list = {}
	for player, count in given do
		table.insert(list, { Player = player, Count = count })
	end
	Sounds.PlayAt("MudrickBurp", g.zone.Center + Plan.Mudrick + Vector3.new(0, 35, 0))
	for i, e in list do
		-- in a half circle on the side of the pot where players come from
		local a = math.pi * (1 + i / (#list + 1))
		local at = g.zone.Center + Plan.Pot + Vector3.new(math.cos(a), 0, math.sin(a)) * Plan.PrizeRadius
		local got = g.prize(e.Player, Plan.Prize(e.Count), e.Count, at, C.FamePerItem, "swampsoup", C.OwnerSeconds)
		g.notify(e.Player, ("Mudrick burped out your prize: %s!"):format(got), GREEN)
	end
	given = {}
	setPhase("Nap", C.NapSeconds)
end

----------------------------------------------------------------------
-- Players
----------------------------------------------------------------------
local function stepPlayer(player: Player)
	local char, hum, root = g.parts(player)
	if not char or not hum or not root or not g.onIsland(root.Position) then
		drop(player)
		return
	end
	if phase ~= "Collect" then
		return
	end
	local pos = root.Position
	local c = carried[player]
	local pot = g.zone.Center + Plan.Pot
	if c and (Vector3.new(pos.X, pot.Y, pos.Z) - pot).Magnitude < Plan.Reach then
		if hum.SeatPart then
			g.nag(player, "Get out of the car to throw them in!", ORANGE)
		else
			throwIn(player)
		end
		return
	end
	for _, spot in spots do
		if spot.Model and (pos - spot.Position).Magnitude < GRAB then
			if hum.SeatPart then
				g.nag(player, "Get out of the car to pick it up!", ORANGE)
			elseif g.handsFull(player) then
				g.nag(player, "Your hands are full! Bring your loot home first.", ORANGE)
			elseif g.call("CombatService", "IsKnocked", player) == true or not g.mayPlay(player) then
				return
			elseif c and #c.Items >= C.CarryMax then
				g.nag(player, ("You can carry only %d! Bring them to the pot."):format(C.CarryMax), ORANGE)
			else
				clearSpot(spot)
				spot.ReadyAt = g.now() + C.Respawn
				if not c then
					c = { Items = {}, Model = nil }
					carried[player] = c :: any
				end
				table.insert((c :: any).Items, spot.Kind)
				dress(player)
				Sounds.PlayAt("LootPickup", spot.Position)
			end
			return
		end
	end
end

local function step()
	local t = g.now()
	local visitors = g.visitors()
	if #visitors > 0 then
		seenAt = t
	elseif phase == "Collect" and t - seenAt > EMPTY_SECONDS then
		setPhase("Nap", 0)
	end
	if phase == "Nap" and t >= phaseEnds and #visitors > 0 then
		newSoup(#visitors)
	elseif phase == "Cook" and t >= phaseEnds then
		serve()
	end
	for _, player in Players:GetPlayers() do
		stepPlayer(player)
	end
	for _, spot in spots do
		local want = wanted(spot.Kind)
		if spot.Model and not want then
			clearSpot(spot)
		elseif want and not spot.Model and t >= spot.ReadyAt then
			growSpot(spot)
		end
	end
	board()
end
SwampSoupService._step = step -- for tests/swamp_soup_test

function SwampSoupService.ForceReset(): boolean
	if not g.zone then
		return false
	end
	for player in table.clone(carried) do
		drop(player)
	end
	newSoup(#g.visitors())
	return true
end

function SwampSoupService:Init()
	if not C.Enabled or not g.find(C.ZoneId) then
		return
	end
	setBoard = g.board("SoupBoard")
	state = Instance.new("Configuration")
	state.Name = "SwampSoupState"
	state:SetAttribute("Center", g.zone.Center)
	folder = Instance.new("Folder")
	folder.Name = "SwampIngredients"
	folder.Parent = workspace
	for kind, def in Plan.Ingredients do
		for _, s in def.Spots do
			table.insert(spots, { Kind = kind, Position = g.zone.Center + Vector3.new(s[1], 0, s[2]), ReadyAt = 0, Model = nil })
		end
	end
	setPhase("Nap", 0)
	publish()
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		drop(player)
		given[player] = nil
	end)
end

function SwampSoupService:Start()
	while g.zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[SwampSoupService] step: " .. tostring(err))
		end
	end
end

return SwampSoupService
