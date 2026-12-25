-- ColorCrunchService: "Color Crunch", the Candy Land mini-game. A floor of 64 candy tiles: the game calls a colour,
-- everybody runs to a tile of that colour, and then all other tiles are gone for a moment.
--
-- Idle -> Warn (StartSeconds after somebody steps on the floor; without that a game with an invitation for the whole
--   map comes every PauseMin..Max s, WarnSeconds ahead) -> per round: Mix (new colours, nobody knows the safe one yet)
--   -> Show (the colour is called, Rounds[r].Show s) -> Fall (wrong tiles gone; CheckAfter s in, whoever is not on
--   a safe tile is out) -> next round or Idle.
-- After a game that was played the floor rests for Cooldown s, so prizes can't be farmed without end.
-- Everybody plays for themselves: the prize depends on how many rounds you survived (Config.ColorCrunch.Prizes), so
--   nobody has to push anybody off. Who falls lands in whipped cream under the stage, no damage.
-- A colour is always close enough to walk to from any tile (Shared/ColorCrunchPlan.Roll).
-- The stage (CrunchTile_1..64, CrunchSign) is built by IslandDecor/CandyLandDecor.
--
-- State for clients: ReplicatedStorage.ColorCrunchState (Configuration) attributes, times are server times:
--   Phase "Idle"|"Warn"|"Mix"|"Show"|"Fall", EndsAt (end of this phase), ReadyAt (Idle: from then on stepping on the
--   floor starts a game), Length (s of this phase), Round, Safe (palette index, 0 = not called
--   yet), Grid (one digit per tile), Alive, Center (middle of the floor), MinLevel.
-- Player + character attribute InColorCrunch = true while playing (CombatService: nobody can hit you),
--   player attribute ColorCrunchRounds = rounds survived in this game.
-- API: ForceStart(seconds?, player?) -> boolean (dev console: puts the player on the floor)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.ColorCrunchPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local ColorCrunchService = {}

local C = Config.ColorCrunch
local TICK = 0.1
local PINK = Color3.fromRGB(255, 130, 200)
local GREEN = Color3.fromRGB(90, 230, 110)
local GOLD = Color3.fromRGB(255, 215, 60)
local WHITE = Color3.fromRGB(252, 252, 255)

type Racer = { Survived: number, Char: Model }

local zone: any = nil
local stage: Vector3 -- middle of the floor, on top of the tiles
local state: Configuration
local tiles: { BasePart } = {}
local sign: BasePart? = nil
local signLabels: { TextLabel } = {}
local racers: { [Player]: Racer } = {}
local invitedAt: { [Player]: number } = {}
local grid: { number } = {}
local safe, round = 0, 0
local phase = "Idle"
local endsAt = math.huge
local readyAt = 0 -- the floor rests until then
local signText = ""
local toldAt: { [Player]: number } = {} -- last "you can't play because" on an idle floor
local checked = false

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[ColorCrunchService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, "🍬 " .. text, color or PINK, 5)
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

local function onIsland(player: Player): boolean
	local _, _, root = parts(player)
	if not root then
		return false
	end
	local d = root.Position - zone.Center
	return math.abs(d.X) < zone.HalfX and math.abs(d.Z) < zone.HalfZ and math.abs(d.Y) < 150
end

-- on (or in the air above) the coloured tiles
local function onFloor(root: BasePart): boolean
	local d = root.Position - stage
	return math.abs(d.X) <= Plan.Half and math.abs(d.Z) <= Plan.Half and d.Y > -1 and d.Y < 25
end

local function count(): number
	local n = 0
	for _ in racers do
		n += 1
	end
	return n
end

----------------------------------------------------------------------
-- Stage
----------------------------------------------------------------------
local function paint(shown: boolean)
	for i, tile in tiles do
		tile.Color = C.Palette[grid[i]].Color
		local there = shown or grid[i] == safe
		tile.CanCollide = there
		tile.CanQuery = there
		tile.Transparency = if there then 0 else 1
	end
end

local function showSign(text: string, color: Color3)
	if text == signText then
		return
	end
	signText = text
	if sign then
		sign.Color = color
	end
	for _, label in signLabels do
		label.Text = text
		-- dark letters on light colours
		label.TextColor3 = if color.R * 0.3 + color.G * 0.6 + color.B * 0.1 > 0.6 then Color3.fromRGB(50, 30, 60) else WHITE
	end
end

local function restStage()
	for i = 1, Plan.Count do
		grid[i] = ((i - 1) % Plan.Size + (i - 1) // Plan.Size) % 6 + 1
	end
	safe = 0
	paint(true)
end

-- between games the big cube over the stage says how to play
local function idleSign()
	local t = now()
	if phase == "Warn" then
		showSign(("STARTS IN\n%d"):format(math.max(1, math.ceil(endsAt - t))), PINK)
	elseif t < readyAt then
		local left = math.ceil(readyAt - t)
		showSign(("NEXT GAME\n%d:%02d"):format(left // 60, left % 60), WHITE)
	else
		showSign("STEP ON\nTO PLAY", GREEN)
	end
end

local function setPhase(name: string, seconds: number)
	phase = name
	endsAt = now() + seconds
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("ReadyAt", readyAt)
	state:SetAttribute("Length", seconds)
	state:SetAttribute("Round", round)
	state:SetAttribute("Safe", if name == "Show" or name == "Fall" then safe else 0)
	state:SetAttribute("Grid", table.concat(grid))
	state:SetAttribute("Alive", count())
	state:SetAttribute("Phase", name)
end

----------------------------------------------------------------------
-- Prizes
----------------------------------------------------------------------
-- free prize spot closest to the player; they stand around the stage, between the stairs
local function prizeSpot(from: Vector3): Vector3
	local base = zone.Center + Plan.Stage
	local best, bestD = base, math.huge
	for k = 0, 7 do
		local a = math.rad(22.5 + k * 45)
		local p = base + Vector3.new(math.cos(a), 0, math.sin(a)) * Plan.PrizeRadius
		local d = (p - from).Magnitude
		if d < bestD then
			best, bestD = p, d
		end
	end
	return best
end

local function pay(player: Player, survived: number)
	if survived <= 0 or not call("DataService", "Get", player) then
		return
	end
	local fame = survived * C.FamePerRound
	call("LevelService", "AddXP", player, fame, "colorcrunch")
	local prize = Plan.Prize(survived)
	local rounds = ("%d round%s"):format(survived, if survived == 1 then "" else "s")
	if not prize then
		notify(player, ("You survived %s: +%d Fame. Survive %d for a prize!"):format(rounds, fame, C.Prizes[1].Rounds))
		return
	end
	local got = {}
	local cash = 0
	local income = tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0
	if prize.CashSeconds then
		cash = math.max(prize.CashMin, math.floor(income * prize.CashSeconds))
	end
	if prize.Crate then
		local _, _, root = parts(player)
		local at = prizeSpot(if root then root.Position else stage)
		local crate = call("CrateService", "SpawnMapCrate", prize.Crate, at, { FromSky = true, Owner = player, OwnerSeconds = C.OwnerSeconds })
		if crate then
			crate:SetAttribute("NoDrones", true)
			table.insert(got, Config.Crates[prize.Crate].Name .. " next to the stage")
		else -- no room: cash instead
			cash += math.max(10_000, math.floor(income * 120))
		end
	end
	if cash > 0 then
		call("DataService", "AddCash", player, cash)
		table.insert(got, "$" .. Config.FormatNumber(cash))
	end
	notify(player, ("You survived %s: %s +%d Fame!"):format(rounds, table.concat(got, " + "), fame), if survived >= #C.Rounds then GOLD else GREEN)
end

local function remove(player: Player)
	local racer = racers[player]
	racers[player] = nil
	if racer then
		racer.Char:SetAttribute("InColorCrunch", nil)
		player:SetAttribute("InColorCrunch", nil)
	end
end

local function out(player: Player)
	local racer = racers[player]
	if racer then
		remove(player)
		pay(player, racer.Survived)
		state:SetAttribute("Alive", count())
	end
end

----------------------------------------------------------------------
-- Game
----------------------------------------------------------------------
local function idle(played: boolean)
	round = 0
	if played then
		readyAt = now() + C.Cooldown
	end
	restStage()
	setPhase("Idle", math.random(C.PauseMin, C.PauseMax))
end

local function warnAll(seconds: number)
	round = 0
	restStage()
	setPhase("Warn", seconds)
	local t = now()
	for _, player in Players:GetPlayers() do
		if call("MapService", "CanEnter", player, zone.Id) ~= true then
			continue
		end
		-- the island always hears about it, the rest of the map only now and then
		if onIsland(player) or t - (invitedAt[player] or -math.huge) >= C.InviteEvery then
			invitedAt[player] = t
			notify(player, ("COLOR CRUNCH starts on Candy Land in %d seconds! Get on the colour floor!"):format(math.floor(seconds)))
		end
	end
	Sounds.PlayAt("Announce", stage, { MaxDistance = 500 })
end

-- why this player can't play; "" = no message needed
local function refusal(player: Player, char: Model, hum: Humanoid): string?
	if hum.SeatPart then
		return "Get out of your car to play!"
	end
	if char:GetAttribute("Knocked") or player:GetAttribute("InDomainClash") == true or not call("DataService", "Get", player) then
		return ""
	end
	-- nobody can be hit in here, so it must not be a hiding place for thieves
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil then
		return "Bring your loot home first!"
	end
	if call("MapService", "CanEnter", player, zone.Id) == false then
		return ("You need level %d to play!"):format(zone.MinLevel)
	end
	return nil
end

-- somebody who may play stands on the resting floor: start the countdown, quietly for the rest of the map
local function startOnStep()
	local t = now()
	for _, player in Players:GetPlayers() do
		local char, hum, root = parts(player)
		if not char or not hum or not root or not onFloor(root) then
			continue
		end
		local why = refusal(player, char, hum)
		if not why then
			setPhase("Warn", C.StartSeconds)
			Sounds.PlayAt("Announce", stage, { MaxDistance = 500 })
			for _, other in Players:GetPlayers() do
				if onIsland(other) then
					notify(other, ("COLOR CRUNCH starts in %d seconds! Get on the colour floor!"):format(C.StartSeconds))
				end
			end
			return
		elseif why ~= "" and t - (toldAt[player] or -math.huge) > 10 then
			toldAt[player] = t
			notify(player, why)
		end
	end
end

local function mix()
	round += 1
	grid, safe = Plan.Roll(round, math.random)
	paint(true)
	showSign(("ROUND %d"):format(round), WHITE)
	setPhase("Mix", C.MixSeconds)
end

local function begin()
	for _, player in Players:GetPlayers() do
		local char, hum, root = parts(player)
		if not char or not hum or not root or not onFloor(root) then
			continue
		end
		local why = refusal(player, char, hum)
		if why then
			if why ~= "" then
				notify(player, why)
			end
			continue
		end
		racers[player] = { Survived = 0, Char = char }
		char:SetAttribute("InColorCrunch", true)
		player:SetAttribute("InColorCrunch", true)
		player:SetAttribute("ColorCrunchRounds", 0)
	end
	if next(racers) == nil then
		idle(false)
	else
		mix()
	end
end

local function check()
	checked = true
	for player, racer in table.clone(racers) do
		local char, _, root = parts(player)
		local ok = false
		if root and char == racer.Char and onFloor(root) then
			for _, i in Plan.TilesAt(root.Position - stage, C.Slack) do
				ok = ok or grid[i] == safe
			end
		end
		if ok then
			racer.Survived += 1
			player:SetAttribute("ColorCrunchRounds", racer.Survived)
		else
			out(player)
		end
	end
	state:SetAttribute("Alive", count())
end

local function finish()
	local winners = {}
	for player in table.clone(racers) do
		table.insert(winners, player.DisplayName)
		out(player)
	end
	if #winners > 0 then
		Sounds.PlayAt("WinLegendary", stage, { MaxDistance = 400 })
		for _, player in Players:GetPlayers() do
			if onIsland(player) then
				notify(player, ("%s survived all %d rounds!"):format(table.concat(winners, ", "), #C.Rounds), GOLD)
			end
		end
	end
	idle(true)
end

local function step()
	-- left the floor in the middle of a round (jumped off, BASE button, reset, left the game)
	for player, racer in table.clone(racers) do
		local char, _, root = parts(player)
		if char ~= racer.Char or not root or root.Position.Y < stage.Y - 4 or (root.Position - stage).Magnitude > Plan.Half * 2 then
			out(player)
		end
	end
	local t = now()
	if phase == "Fall" and not checked and t >= endsAt - C.FallSeconds + C.CheckAfter then
		check()
	end
	if (phase == "Mix" or phase == "Show") and next(racers) == nil then
		idle(true)
		return
	end
	if phase == "Idle" and t >= readyAt and t < endsAt then
		startOnStep()
	end
	if phase == "Idle" or phase == "Warn" then
		idleSign()
	end
	if t < endsAt then
		return
	end
	if phase == "Idle" then
		warnAll(C.WarnSeconds)
	elseif phase == "Warn" then
		begin()
	elseif phase == "Mix" then
		local color = C.Palette[safe]
		showSign(color.Name, color.Color)
		setPhase("Show", C.Rounds[round].Show)
	elseif phase == "Show" then
		checked = false
		paint(false)
		setPhase("Fall", C.FallSeconds)
	elseif round >= #C.Rounds then
		finish()
	elseif next(racers) == nil then
		idle(true)
	else
		mix()
	end
end
ColorCrunchService._step = step -- for tests/color_crunch_test

-- dev console: a new game after the given seconds, also in the middle of another one (that one pays nothing).
-- The player is put on the floor.
function ColorCrunchService.ForceStart(a: any, b: any, c: any): boolean
	local seconds, player = a, b
	if a == ColorCrunchService then
		seconds, player = b, c
	end
	if not zone then
		return false
	end
	for racer in table.clone(racers) do
		remove(racer)
	end
	readyAt = 0
	warnAll(tonumber(seconds) or 10)
	if player then
		local char, _, root = parts(player)
		if char and root then
			char:PivotTo(CFrame.new(stage + Vector3.new(0, 5, 0)))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	return true
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function buildSign(part: BasePart)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 15
		gui.LightInfluence = 0
		gui.MaxDistance = 400
		gui.Parent = part
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(0.92, 0.86)
		label.Position = UDim2.fromScale(0.04, 0.07)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = ""
		label.Parent = gui
		table.insert(signLabels, label)
	end
end

function ColorCrunchService:Init()
	if not C.Enabled then
		return
	end
	local island = nil
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == C.ZoneId then
			island = z
		end
	end
	local map = workspace:FindFirstChild("Map")
	for i = 1, Plan.Count do
		tiles[i] = map and map:FindFirstChild("CrunchTile_" .. i, true) :: any
	end
	if not island or #tiles < Plan.Count then
		warn("[ColorCrunchService] no Candy Land stage in the map")
		return
	end
	zone = island
	stage = zone.Center + Plan.Stage + Vector3.new(0, Plan.Deck, 0)
	sign = (map :: any):FindFirstChild("CrunchSign", true)
	if sign then
		buildSign(sign)
	end
	state = Instance.new("Configuration")
	state.Name = "ColorCrunchState"
	state:SetAttribute("Center", stage)
	state:SetAttribute("MinLevel", zone.MinLevel)
	restStage()
	setPhase("Idle", C.FirstAfter)
	idleSign()
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		remove(player)
		invitedAt[player] = nil
		toldAt[player] = nil
	end)
end

function ColorCrunchService:Start()
	while zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[ColorCrunchService] step: " .. tostring(err))
		end
	end
end

return ColorCrunchService
