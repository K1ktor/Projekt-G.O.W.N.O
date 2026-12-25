-- VipHotelService: the golden elevator in the Meow Palace, the mini-game of the VIP island (Billionaire Bay).
--   * A ticket for the yacht covers one elevator ride. Stand in the elevator in the hotel lobby, it leaves by itself.
--   * It stops at Config.VipHotel.Danger floors: the doors open for Open seconds, run out, grab gold, dodge the
--     traps and be back before the doors shut. Everybody has their own gold, nobody can take yours.
--   * On the way to the next floor the back of the elevator opens to the slide: slide down = your gold becomes crates
--     and flies to your base. Staying = more gold (floors are worth more higher up), more danger.
--   * Shut out of the elevator = down the slide too, but with only LeftKeep of the gold.
--   * Last floor: Lord Meowsworth, the cat who owns the hotel. Bring his crown back = the jackpot crate.
-- There is one real room; what is in it is drawn by the clients (UI/VipHotel). Floors, loot and traps are pure
-- functions of Seed and time (Shared/HotelPlan), so the server checks hits and grabs without sending anything.
--
-- State for clients: ReplicatedStorage.VipHotelState (Configuration) attributes: Phase "Lobby" (Boarding = departure
--   time or 0) | "Ride" | "Open" | "Finish", Level, Floor, Mod, Seed, StartAt, EndsAt (server time), Center, Record.
-- Player attributes: InHotel (also on the character), HotelGold, HotelGrabbed (",3,7," = loot of this floor), HotelCrown,
--   HotelSlide (server time the slide starts, while sliding), HotelWalk / HotelJump (to restore).
-- Remote HotelFx(kind "Hit"|"Left"|"Bank", ...) to the player, "Hit" pushes them (they simulate themselves).
-- API: Refusal(player) -> string?, ForceStart(player) (dev console: free ride, leaves at once)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.HotelPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local VipHotelService = {}

local C = Config.VipHotel
local TICK = 0.1
local LAG = 0.12 -- the server sees players this much in the past
local GRAB_RADIUS = 6.5 -- clients hide loot at 4.5, so what vanished there always counts here
local GOLD = Color3.fromRGB(255, 205, 70)
local GREEN = Color3.fromRGB(90, 230, 110)
local RED = Color3.fromRGB(255, 80, 90)

local g = IslandGame.new("VipHotelService", "🛗", GOLD)

type Rider = {
	Char: Model,
	Tier: any,
	Gold: number,
	Crown: boolean,
	Grabbed: { [number]: boolean },
	SafeUntil: number,
}
type Slider = { Char: Model, StartAt: number }

local state: Configuration
local setBoard: (string) -> ()
local riders: { [Player]: Rider } = {}
local sliders: { [Player]: Slider } = {}
local phase, level, startAt, endsAt, seed = "Lobby", 0, 0, 0, 0
local boarding = 0 -- lobby: departure time, 0 = nobody is in
local route: { any } = {}
local loot: { any } = {}
local record: { Name: string, Gold: number }? = nil
local nextSeed: number? = nil
local rng = Random.new()

local function fx(player: Player, ...: any)
	Remotes.Event("HotelFx"):FireClient(player, ...)
end

local function origin(): Vector3
	return g.zone.Center + Plan.Origin
end
local function suite(): Vector3
	return origin() + Vector3.new(0, Plan.SuiteY, 0)
end
-- height of the feet; pose and body size don't matter
local function feet(hum: Humanoid, root: BasePart): Vector3
	return root.Position - Vector3.new(0, (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight) + root.Size.Y / 2, 0)
end

local function setPhase(name: string, seconds: number)
	phase, startAt = name, g.now()
	endsAt = startAt + seconds
	local stop = route[level]
	state:SetAttribute("Level", level)
	state:SetAttribute("Floor", if stop then stop.Floor else nil)
	state:SetAttribute("Mod", if stop then stop.Mod else nil)
	state:SetAttribute("Seed", seed)
	state:SetAttribute("StartAt", startAt)
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("Boarding", 0)
	state:SetAttribute("Phase", phase) -- last: clients read the rest when this changes
end

local function showGold(player: Player, r: Rider)
	player:SetAttribute("HotelGold", r.Gold)
	local list = {}
	for i in r.Grabbed do
		table.insert(list, i)
	end
	table.sort(list)
	player:SetAttribute("HotelGrabbed", "," .. table.concat(list, ",") .. ",")
end

local function clearAttributes(player: Player, char: Model)
	for _, name in { "InHotel", "HotelGold", "HotelGrabbed", "HotelCrown", "HotelSlide" } do
		player:SetAttribute(name, nil)
	end
	if char.Parent then
		char:SetAttribute("InHotel", nil)
	end
end

----------------------------------------------------------------------
-- Leaving: gold -> crates -> base
----------------------------------------------------------------------
local function pay(player: Player, r: Rider, gold: number, data: any): { string }
	local ids = {}
	for _ = 1, (Plan.Crates(gold)) do
		table.insert(ids, g.call("VipFerryService", "RollCrate", r.Tier))
	end
	if r.Crown then
		table.insert(ids, r.Tier.Jackpot)
	end
	if data and #ids > 0 then
		g.call("VipFerryService", "SendCrates", player, data, ids)
	end
	return ids
end

local function crateNames(ids: { string }): string
	local count: { [string]: number }, order = {}, {}
	for _, id in ids do
		if not count[id] then
			table.insert(order, id)
		end
		count[id] = (count[id] or 0) + 1
	end
	local out = {}
	for _, id in order do
		local name = if Config.Crates[id] then Config.Crates[id].Name else id
		table.insert(out, if count[id] > 1 then ("%dx %s"):format(count[id], name) else name)
	end
	return table.concat(out, ", ")
end

local function tellRiders(except: Player, text: string, color: Color3)
	for player in riders do
		if player ~= except then
			g.notify(player, text, color)
		end
	end
end

-- how: "Bank" (jumped on the slide), "Left" (shut out)
local function leave(player: Player, r: Rider, how: string)
	riders[player] = nil
	local gold = r.Gold
	if how == "Left" then
		gold = math.floor(gold * C.LeftKeep)
		r.Crown = false
	end
	local floors = if how == "Left" then level - 1 else level
	local ids = pay(player, r, gold, g.call("DataService", "Get", player))
	g.call("LevelService", "AddXP", player, C.FamePerFloor * math.max(1, floors), "hotel")
	fx(player, how, gold, #ids, r.Crown)
	local got = if #ids > 0 then "Flying to your base: " .. crateNames(ids) .. "!" else ("No crate yet, you need %d gold."):format(C.Prizes[1])
	if how == "Left" then
		g.notify(player, ("The doors shut without you! You keep %d gold. %s"):format(gold, got), RED)
		tellRiders(player, player.DisplayName .. " was left behind!", RED)
	else
		g.notify(player, ("%d gold! %s"):format(gold, got), GREEN)
		tellRiders(player, ("%s cashed out with %d gold!"):format(player.DisplayName, gold), GOLD)
		if gold > 0 and (not record or gold > record.Gold) then
			record = { Name = player.DisplayName, Gold = gold }
			state:SetAttribute("Record", ("%s · %d GOLD"):format(player.DisplayName, gold))
		end
	end
	-- one after another, so nobody slides inside somebody else
	local slot = 0
	for _, s in sliders do
		slot = math.max(slot, s.StartAt - g.now() + 0.45)
	end
	local slideAt = g.now() + math.max(0.15, slot)
	sliders[player] = { Char = r.Char, StartAt = slideAt }
	local root = r.Char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		r.Char:PivotTo(Plan.SlideCFrame(g.zone.Center, 0))
	end
	player:SetAttribute("HotelSlide", slideAt)
	player:SetAttribute("HotelGold", nil)
	player:SetAttribute("HotelGrabbed", nil)
	player:SetAttribute("HotelCrown", nil)
end

local function stepSlider(player: Player, s: Slider, t: number)
	local char, _, root = g.parts(player)
	if char ~= s.Char or not root then
		sliders[player] = nil
		clearAttributes(player, s.Char)
		return
	end
	local alpha = (t - s.StartAt) / C.SlideSeconds
	if alpha < 1 then
		root.CFrame = Plan.SlideCFrame(g.zone.Center, alpha) -- clients draw it smoothly
		return
	end
	sliders[player] = nil
	clearAttributes(player, s.Char)
	char:PivotTo(CFrame.new(g.zone.Center + Plan.Pool + Vector3.new(0, 5, -3)) * CFrame.Angles(0, math.rad(-90), 0))
	root.Anchored = false
	root.AssemblyLinearVelocity = Vector3.new(0, 30, 0)
	Sounds.PlayAt("SoupSplash", root.Position)
end

----------------------------------------------------------------------
-- The ride
----------------------------------------------------------------------
local function inLobbyCab(player: Player): boolean
	local _, hum, root = g.parts(player)
	return hum ~= nil and root ~= nil and hum.SeatPart == nil and Plan.InCab(feet(hum, root) - origin(), 0)
end

local function refusal(player: Player): string?
	if g.handsFull(player) then
		return "Your hands are full!"
	end
	if player:GetAttribute("InDomainClash") == true or g.call("CombatService", "IsKnocked", player) == true then
		return "Not right now!"
	end
	return nil
end

local function depart(list: { Player })
	seed = nextSeed or rng:NextInteger(1, 99_999)
	nextSeed = nil
	route = Plan.Route(seed)
	level = 1
	for _, player in list do
		local char, hum, root = g.parts(player)
		local tier = if char and hum and root and not refusal(player) then g.call("VipFerryService", "UseRide", player) else nil
		if char and hum and root and tier then
			riders[player] = { Char = char, Tier = tier, Gold = 0, Crown = false, Grabbed = {}, SafeUntil = 0 }
			g.call("MountService", "Dismount", player) -- before their speed is written down
			player:SetAttribute("HotelWalk", hum.WalkSpeed)
			player:SetAttribute("HotelJump", hum.JumpPower)
			char:SetAttribute("InHotel", true)
			player:SetAttribute("InHotel", true)
			showGold(player, riders[player])
			-- the same place in the same elevator, only higher (and not stuck in the wall that is open in the lobby)
			local pivot = char:GetPivot()
			local z = math.clamp(pivot.Position.Z, origin().Z - Plan.CabDepth + 3, origin().Z - 2)
			char:PivotTo(pivot + Vector3.new(0, Plan.SuiteY, z - pivot.Position.Z))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	boarding = 0
	if next(riders) then
		Sounds.PlayAt("Unlock", origin())
		setPhase("Ride", C.Ride)
	end
end

local function toLobby()
	route, loot, level = {}, {}, 0
	boarding = 0
	setPhase("Lobby", 0)
end

local function openDoors()
	local stop = route[level]
	loot = Plan.Loot(stop.Floor, level, stop.Mod, seed)
	for player, r in riders do
		r.Grabbed = {}
		showGold(player, r)
	end
	setPhase("Open", C.Open)
end

local function shutDoors()
	for player, r in table.clone(riders) do
		local _, hum, root = g.parts(player)
		if not hum or not root or not Plan.InCab(feet(hum, root) - suite(), 1.5) then
			leave(player, r, "Left")
		end
	end
	if level >= #route then
		setPhase("Finish", 3)
	else
		level += 1
		setPhase("Ride", C.Ride)
	end
end

local function hit(player: Player, r: Rider, t: number, at: Vector3)
	r.SafeUntil = t + C.HitSafe
	local lost = math.min(r.Gold, C.HitGold * C.Multiplier[level])
	r.Gold -= lost
	showGold(player, r)
	fx(player, "Hit", lost)
	Sounds.PlayAt("Oof", suite() + at)
end

local function stepRider(player: Player, r: Rider, t: number)
	if player.Parent ~= Players then
		return -- leaving: DataService.Removing settles it
	end
	local char, hum, root = g.parts(player)
	if char ~= r.Char or not hum or not root then
		riders[player] = nil
		clearAttributes(player, r.Char)
		g.notify(player, "You left the elevator and your gold stayed in the hotel.", RED)
		return
	end
	local at = feet(hum, root) - suite()
	-- out of the suite (a glitch or a teleport): the ride is over, like being shut out
	if at.Y < -12 or at.Y > 60 or math.abs(at.X) > 70 or at.Z < -60 or at.Z > 100 then
		leave(player, r, "Left")
		return
	end
	if phase == "Ride" and level > 1 then
		local into = t - startAt
		if into > C.HatchFrom and into < C.HatchTo + LAG and Plan.AtHatch(at) then
			leave(player, r, "Bank")
		end
	elseif phase == "Open" then
		local stop = route[level]
		for i, l in loot do
			if not r.Grabbed[i] and math.abs(at.Y - l.Y) < 9 and (l.X - at.X) ^ 2 + (l.Z - at.Z) ^ 2 < GRAB_RADIUS ^ 2 then
				r.Grabbed[i] = true
				r.Gold += l.Value
				if l.Kind == "Crown" then
					r.Crown = true
					player:SetAttribute("HotelCrown", true)
					g.notify(player, "You have the crown! Back to the elevator!", GOLD)
				end
				showGold(player, r)
			end
		end
		if t > r.SafeUntil and Plan.Hit(stop.Floor, level, stop.Mod, seed, t - startAt - LAG, at.X, at.Y, at.Z, 0.6) then
			hit(player, r, t, at)
		end
	end
end

----------------------------------------------------------------------
-- Lobby
----------------------------------------------------------------------
local function stepLobby(t: number)
	local inside, waiting = {}, 0
	for _, player in Players:GetPlayers() do
		if g.call("VipFerryService", "HasRide", player) == true then
			if inLobbyCab(player) then
				local why = refusal(player)
				if why then
					g.nag(player, why, RED)
				else
					table.insert(inside, player)
				end
			else
				waiting += 1
			end
		elseif not sliders[player] and g.call("VipFerryService", "OnTrip", player) == true and inLobbyCab(player) then
			g.nag(player, "You need a new ride! Ask the butler at the front desk.")
		end
	end
	local before = boarding
	if #inside == 0 then
		boarding = 0
	else
		if boarding == 0 then
			boarding = t + C.Boarding
		end
		if waiting == 0 then
			boarding = math.min(boarding, t + C.BoardingAll)
		end
		if t >= boarding then
			depart(inside)
			return
		end
	end
	if boarding ~= before then
		state:SetAttribute("Boarding", boarding)
	end
end

local function board()
	local best = if record then ("\n🏆 TODAY: %s, %d GOLD"):format(record.Name, record.Gold) else ""
	if phase == "Lobby" then
		if boarding > 0 then
			setBoard(("🛗 GOING UP IN %d!"):format(math.max(1, math.ceil(boarding - g.now()))) .. best)
		else
			setBoard("🛗 STEP INTO THE GOLDEN ELEVATOR!" .. best)
		end
	else
		local n = 0
		for _ in riders do
			n += 1
		end
		setBoard(("🛗 FLOOR %d/%d · %d INSIDE"):format(level, #route, n) .. best)
	end
end

local function step()
	local t = g.now()
	for player, s in table.clone(sliders) do
		stepSlider(player, s, t)
	end
	for player, r in table.clone(riders) do
		stepRider(player, r, t)
	end
	if phase == "Lobby" then
		stepLobby(t)
	elseif not next(riders) then
		toLobby()
	elseif t >= endsAt then
		if phase == "Ride" then
			openDoors()
		elseif phase == "Open" then
			shutDoors()
		else -- Finish: whoever made it to the very end
			for player, r in table.clone(riders) do
				leave(player, r, "Bank")
			end
			toLobby()
		end
	end
	board()
end
VipHotelService._step = step -- for tests/vip_hotel_test
function VipHotelService._seed(n: number)
	nextSeed = n
end

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
-- why other teleports (BASE button, cars) must wait
function VipHotelService.Refusal(a: any, b: any): string?
	local player = if a == VipHotelService then b else a
	if riders[player] then
		return "Not from the elevator! Take the slide to cash out."
	end
	return if sliders[player] then "Wheee! Finish the slide first." else nil
end

function VipHotelService.ForceStart(a: any, b: any): boolean
	local player = if a == VipHotelService then b else a
	local char, _, root = g.parts(player)
	if not g.zone or not char or not root or refusal(player) then
		return false
	end
	-- a ride that is on ends now: the others are paid, this player just starts again
	if riders[player] or sliders[player] then
		riders[player], sliders[player] = nil, nil
		clearAttributes(player, char)
		root.Anchored = false
	end
	if phase ~= "Lobby" then
		for other, r in table.clone(riders) do
			leave(other, r, "Bank")
		end
		toLobby()
	end
	g.call("VipFerryService", "DevVisit", player)
	char:PivotTo(CFrame.new(origin() + Vector3.new(0, 4, -10)) * CFrame.Angles(0, math.rad(180), 0))
	depart({ player })
	return riders[player] ~= nil
end

function VipHotelService:Init()
	if not g.find("vip") then
		return
	end
	setBoard = g.board("HotelBoard")
	state = Instance.new("Configuration")
	state.Name = "VipHotelState"
	state:SetAttribute("Center", g.zone.Center)
	toLobby()
	state.Parent = ReplicatedStorage
	-- leaving the game = shut out: the kept part is saved
	Registry.DataService.Removing:Connect(function(player: Player, data: any)
		local r = riders[player]
		riders[player] = nil
		sliders[player] = nil
		if r then
			r.Crown = false
			pay(player, r, math.floor(r.Gold * C.LeftKeep), data)
		end
	end)
end

function VipHotelService:Start()
	while g.zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[VipHotelService] step: " .. tostring(err))
		end
	end
end

return VipHotelService
