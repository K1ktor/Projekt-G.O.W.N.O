-- HiddenRoomService: hidden rooms on the islands, each opened by its own trick (Shared/HiddenRoomPlan). Nothing marks them.
-- Trick done -> the screen of that player fades (UI/HiddenRooms) -> teleport into the room 2500 studs above the island.
-- First visit pays once (data.HiddenRooms = { [roomId] = true }, survives a rebirth), the full set gives a crate in Missions.
--
-- Nobody can get stuck: the EXIT door has no conditions, BASE, dying and leaving work as everywhere, whoever slips through a wall
-- is put back, and people come out on the nearest free ground in front of the entrance. Loot and cars stay outside.
-- Player attribute InHiddenRoom = room id, worked out from where the character stands (SpecialArea: no hits, no cars inside).
-- API: DevNext(player) -> string (dev console: go to the next entrance, all found = start over)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Kit = require(script.Parent.Parent.IslandDecor.BiomeKit)
local Sets = require(script.Parent.Parent.IslandDecor.HiddenRoomSets)
local Config = require(ReplicatedStorage.Shared.Config)
local GoldenPhonePlan = require(ReplicatedStorage.Shared.GoldenPhonePlan)
local Plan = require(ReplicatedStorage.Shared.HiddenRoomPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local HiddenRoomService = {}

local C = Config.HiddenRooms
local TICK = 0.1
local STREAM_SECONDS = 3
local HOLD_SECONDS = 0.6 -- held in the air after a teleport until the floor is there
local BODY = Vector3.new(3.5, 4.5, 3.5) -- free space a player needs outside
local RESCUE = 300 -- this close to a room but not in it = slipped through a wall
local TOY_REST = 1.2
local VISITORS = { "first one, wow", "it's getting full", "who told them?", "we need a bigger sign", "so much for hidden" }

type Live = {
	Room: Plan.Room,
	Door: CFrame,
	Out: Vector3,
	CFrame: CFrame,
	Model: Model,
	Say: (string, number) -> (), -- at the entrance
	Talk: (string, number) -> (), -- inside
	Visitors: TextLabel?,
	Guests: number,
	ToyAt: number,
	Bag: { string },
	Cracks: { { BasePart } },
}

local g = IslandGame.new("HiddenRoomService", "🚪", Color3.fromRGB(255, 200, 90))
local lives: { [string]: Live } = {}
local progress: { [Player]: { [string]: any } } = {} -- how far everybody is with the tricks
local moving: { [Player]: boolean } = {}
local held: { [Player]: { Root: BasePart, Until: number } } = {}
local was: { [Player]: string } = {} -- room of the last step
local timers: { { At: number, Fn: () -> () } } = {}

local function later(seconds: number, fn: () -> ())
	table.insert(timers, { At = g.now() + seconds, Fn = fn })
end

local function progressOf(player: Player, id: string): any
	local mine = progress[player] or {}
	progress[player] = mine
	mine[id] = mine[id] or {}
	return mine[id]
end

local function forget(player: Player, id: string)
	if progress[player] then
		progress[player][id] = nil
	end
end

----------------------------------------------------------------------
-- Small parts
----------------------------------------------------------------------
local function speaker(part: BasePart?, height: number): (string, number) -> ()
	if not part then
		return function() end
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "RoomTalk"
	gui.Size = UDim2.fromScale(15, height)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Text = ""
	label.Parent = gui
	local token = 0
	return function(text: string, seconds: number)
		token += 1
		local mine = token
		label.Text = text
		gui.Enabled = true
		later(seconds, function()
			if token == mine then
				gui.Enabled = false
			end
		end)
	end
end

local function prompt(part: Instance?, action: string, distance: number, fn: (Player) -> ())
	if not part then
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.Name = "HiddenRoomPrompt"
	p.ActionText = action
	p.ObjectText = ""
	p.HoldDuration = 0
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.Parent = part
	p.Triggered:Connect(fn)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- place in front of the entrance where nothing (a parked car, a prop) is in the way
local function freeSpot(at: Vector3): Vector3
	local skip: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = skip
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = skip
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	return GoldenPhonePlan.Resolve(at, function(p: Vector3): Vector3?
		local hit = workspace:Raycast(p + Vector3.new(0, 8, 0), Vector3.new(0, -9.5, 0), ray)
		if not hit or hit.Position.Y - p.Y > 1.2 or hit.Material == Enum.Material.CrackedLava then
			return nil
		end
		local body = CFrame.new(hit.Position + Vector3.new(0, 0.8 + BODY.Y / 2, 0))
		return if #workspace:GetPartBoundsInBox(body, BODY, overlap) == 0 then hit.Position else nil
	end) or at
end

----------------------------------------------------------------------
-- In and out
----------------------------------------------------------------------
local function foundOf(data: any): { [string]: boolean }
	if type(data.HiddenRooms) ~= "table" then
		data.HiddenRooms = {}
	end
	return data.HiddenRooms
end

local function refusal(player: Player, char: Model, hum: Humanoid): string?
	local seat = hum.SeatPart
	if g.call("DataService", "Get", player) == nil then
		return "Not ready yet, try again!"
	elseif seat and seat.Name ~= "CoffinSeat" then
		return "Get up first, the door is small!"
	elseif g.handsFull(player) then
		return "You found something! But your hands are full, bring the loot home first."
	elseif SpecialArea(char) or g.call("CombatService", "IsKnocked", player) == true then
		return "Not right now!"
	end
	return g.call("HomeService", "BusyReason", player)
end

local function teleport(char: Model, hum: Humanoid, root: BasePart, player: Player, to: CFrame)
	local seat = hum.SeatPart
	local weld = seat and seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy() -- or the seat would come along
	end
	hum.Sit = false
	char:PivotTo(to)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	held[player] = { Root = root, Until = g.now() + HOLD_SECONDS }
end

local function stream(player: Player, at: Vector3)
	pcall(function()
		player:RequestStreamAroundAsync(at, STREAM_SECONDS)
	end)
end

-- first visit only; returns the cash
local function reward(player: Player, room: Plan.Room): number?
	local data = g.call("DataService", "Get", player)
	local found = data and foundOf(data)
	if not found or found[room.Id] then
		return nil
	end
	found[room.Id] = true
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(C.CashMin[room.Zone], math.floor(income * C.CashSeconds))
	g.call("DataService", "AddCash", player, cash)
	g.call("LevelService", "AddXP", player, C.Fame, "HiddenRoom")
	g.call("NewsService", "Report", "room", player)
	if Plan.Count(found) >= Plan.Total and not data.HiddenRoomSet then
		data.HiddenRoomSet = true
		for _, r in C.SetRewards do
			g.call("MissionService", "AddPending", player, "All hidden rooms", r, "HiddenRooms")
		end
		g.notify(player, "ALL HIDDEN ROOMS FOUND! Your prize waits in Missions!")
	end
	g.call("DataService", "QueuePush", player)
	return cash
end

local function enter(player: Player, live: Live)
	local char, hum, root = g.parts(player)
	if moving[player] or not char or not hum or not root then
		return
	end
	forget(player, live.Room.Id)
	local why = refusal(player, char, hum)
	if why then
		g.nag(player, why)
		return
	end
	moving[player] = true
	local remote = Remotes.Event("HiddenRoom")
	remote:FireClient(player, "Go", live.Room.Id)
	Sounds.PlayAt("Whoosh", root.Position, { Pitch = 0.7 })
	stream(player, live.CFrame.Position) -- takes a moment: everything is checked again
	moving[player] = nil
	local char2, hum2, root2 = g.parts(player)
	if char2 ~= char or not hum2 or not root2 or refusal(player, char, hum2) or flatDistance(root2.Position, live.Door.Position) > 45 then
		remote:FireClient(player, "Stay", live.Room.Id)
		return
	end
	live.Guests += 1
	local side = (live.Guests % 5 - 2) * 3
	teleport(char, hum2, root2, player, live.CFrame * CFrame.new(side, 0, 0) * Plan.Spawn)
	player:SetAttribute("InHiddenRoom", live.Room.Id)
	was[player] = live.Room.Id
	if live.Visitors then
		live.Visitors.Text = ("VISITORS TODAY: %d\n(%s)"):format(live.Guests, VISITORS[math.min(#VISITORS, live.Guests)])
	end
	remote:FireClient(player, "In", live.Room.Id, reward(player, live.Room))
end

local function leave(player: Player, live: Live)
	local char, hum, root = g.parts(player)
	if moving[player] or not char or not hum or not root or char:GetAttribute("Ascending") then -- a rebirth finishes first
		return
	end
	moving[player] = true
	local remote = Remotes.Event("HiddenRoom")
	remote:FireClient(player, "Go", live.Room.Id)
	stream(player, live.Out)
	moving[player] = nil
	local char2, hum2, root2 = g.parts(player)
	if char2 == char and hum2 and root2 and Plan.Inside(live.CFrame, root2.Position) then
		local at = HiddenRoomService._freeSpot(live.Out) + Vector3.new(0, 3.5, 0)
		local look = live.Door.Position
		teleport(char, hum2, root2, player, CFrame.lookAt(at, Vector3.new(look.X, at.Y, look.Z)) * CFrame.Angles(0, math.pi, 0))
		player:SetAttribute("InHiddenRoom", nil)
		was[player] = nil
	end
	remote:FireClient(player, "Out", live.Room.Id)
end
HiddenRoomService._freeSpot = freeSpot

----------------------------------------------------------------------
-- Tricks
----------------------------------------------------------------------
local setup: { [string]: (Live, Model) -> () } = {}
local watch: { [string]: (Live, Player, Model, Vector3, number) -> () } = {} -- every TICK for players near the entrance

function setup.Lever(live, model)
	prompt(model:FindFirstChild("Lever"), "Pull", 8, function(player)
		Sounds.PlayAt("Lock", live.Door.Position, { Pitch = 1.4 })
		live.Say("*click*", 2)
		enter(player, live)
	end)
end

function setup.Knock(live, model)
	local K = Plan.Knock
	prompt(model:FindFirstChild("Knock"), "Knock", 10, function(player)
		local p = progressOf(player, live.Room.Id)
		if g.now() - (p.At or -math.huge) > K.Within then
			p.N = 0
		end
		p.N += 1
		p.At = g.now()
		Sounds.PlayAt("CargoLoad", live.Door.Position, { Pitch = 1.3 })
		live.Say(K.Replies[math.min(p.N, K.Count)], 4)
		if p.N >= K.Count then
			enter(player, live)
		end
	end)
end

function setup.Bells(live, model)
	local B = Plan.Bells
	for _, flakes in B.Places do
		prompt(model:FindFirstChild("Bell" .. flakes), "Ring", 5, function(player)
			local p = progressOf(player, live.Room.Id)
			if g.now() - (p.At or -math.huge) > B.Within then
				p.N = 0
			end
			p.At = g.now()
			Sounds.PlayAt("ToyGong", live.Door.Position, { Pitch = 1 + flakes * 0.35, Volume = 0.5, MaxDistance = 80 })
			if B.Order[p.N + 1] == flakes then
				p.N += 1
				live.Say(if p.N >= #B.Order then "Brrr! Come in, quick!" else "Brrr...", 3)
				if p.N >= #B.Order then
					enter(player, live)
				end
			else
				p.N = 0
				live.Say("Too warm! Start over.", 3)
			end
		end)
	end
end

function setup.Jump(live, model)
	for i = 1, Plan.Jump.Count do
		live.Cracks[i] = {}
		for _, part in model:GetChildren() do
			if part.Name == "Crack" .. i then
				table.insert(live.Cracks[i], part)
			end
		end
	end
end

function watch.Dance(live, player, char, at, now)
	if char:GetAttribute("Emote") == nil or flatDistance(at, live.Door.Position) > Plan.Dance.Reach then
		forget(player, live.Room.Id)
		return
	end
	local p = progressOf(player, live.Room.Id)
	if not p.Since then
		p.Since = now
		live.Say("...mrrrp?", 3)
	elseif now - p.Since >= Plan.Dance.Seconds then
		live.Say("PURRRRRR!", 3)
		task.spawn(enter, player, live)
	end
end

function watch.Seat(live, player, char, _, now)
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	if not hum.SeatPart or hum.SeatPart.Name ~= "CoffinSeat" then
		forget(player, live.Room.Id)
		return
	end
	local p = progressOf(player, live.Room.Id)
	if not p.Since then
		p.Since = now
		live.Say("zzz...", Plan.Seat.Seconds)
	elseif now - p.Since >= Plan.Seat.Seconds then
		p.Since = now -- hands full: tells again after a while
		task.spawn(enter, player, live)
	end
end

function watch.Jump(live, player, _, at, _)
	local J = Plan.Jump
	if flatDistance(at, live.Door.Position) > J.Reach then
		forget(player, live.Room.Id)
		return
	end
	local p = progressOf(player, live.Room.Id)
	if not Plan.JumpStep(p, at.Y) then
		return
	end
	p.N = (p.N or 0) + 1
	live.Say(J.Replies[math.min(p.N, J.Count)], 2.5)
	Sounds.PlayAt("IceCrack", live.Door.Position, { Pitch = 0.7 })
	for _, part in live.Cracks[math.min(p.N, J.Count)] or {} do
		part.Transparency = 0
	end
	if p.N >= J.Count then
		later(4, function() -- a fresh cookie for the next one
			for _, list in live.Cracks do
				for _, part in list do
					part.Transparency = 1
				end
			end
		end)
		task.spawn(enter, player, live)
	end
end

function watch.Still(live, player, _, at, now)
	local S = Plan.Still
	if flatDistance(at, live.Door.Position) > S.Reach then
		forget(player, live.Room.Id)
		return
	end
	local p = progressOf(player, live.Room.Id)
	if not p.Since or (at - p.From).Magnitude > S.Move then
		if p.Since and now - p.Since > 1.5 then
			live.Say("CONNECTION LOST", 1.5)
		end
		p.Since, p.From, p.Told = now, at, 0
		return
	end
	local part = (now - p.Since) / S.Seconds
	if part >= 1 then
		live.Say("100%!", 2)
		task.spawn(enter, player, live)
	elseif math.floor(part * 8) > p.Told then
		p.Told = math.floor(part * 8)
		live.Say(("Loading... %d%%"):format(math.min(99, math.floor(part * 132))), 2) -- the last bit always takes the longest
		Sounds.PlayAt("Tick", live.Door.Position)
	end
end

----------------------------------------------------------------------
-- The button inside
----------------------------------------------------------------------
local function lampsOut(live: Live)
	for _, part in live.Model:GetChildren() do
		if part.Name == "Lamp" then
			local light = part:FindFirstChildOfClass("PointLight")
			local color = (part :: BasePart).Color
			if light and light.Enabled then
				light.Enabled = false
				;(part :: BasePart).Color = Color3.fromRGB(40, 40, 50)
				later(TOY_REST * 0.8, function()
					light.Enabled = true
					;(part :: BasePart).Color = color
				end)
			end
		end
	end
end

local function press(live: Live)
	local now = g.now()
	if now < live.ToyAt then
		return
	end
	live.ToyAt = now + TOY_REST
	if #live.Bag == 0 then
		live.Bag = table.clone(live.Room.Lines) -- every line once before any repeats
	end
	live.Talk(table.remove(live.Bag, math.random(#live.Bag)) :: string, 5)
	Sounds.PlayAt(live.Room.Sound, (live.CFrame * CFrame.new(0, 5, -8)).Position)
	live.Model:SetAttribute("Poke", (live.Model:GetAttribute("Poke") or 0) + 1) -- UI/HiddenRooms makes them hop
	if live.Room.Id == "cloud" then
		lampsOut(live)
	end
end

----------------------------------------------------------------------
-- Loop
----------------------------------------------------------------------
local function roomAt(at: Vector3): string?
	for id, live in lives do
		if Plan.Inside(live.CFrame, at) then
			return id
		end
	end
	return nil
end

local function step()
	local now = g.now()
	for i = #timers, 1, -1 do
		if now >= timers[i].At then
			table.remove(timers, i).Fn()
		end
	end
	for player, h in held do
		if now >= h.Until then
			held[player] = nil
			if h.Root.Parent then
				h.Root.Anchored = false
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local char, _, root = g.parts(player)
		if not char or not root then
			was[player] = nil
			player:SetAttribute("InHiddenRoom", nil)
			continue
		end
		local at = root.Position
		local id = roomAt(at)
		local before = was[player]
		if not id and before and (at - lives[before].CFrame.Position).Magnitude < RESCUE then
			root.AssemblyLinearVelocity = Vector3.zero
			char:PivotTo(lives[before].CFrame * Plan.Spawn) -- slipped through a wall
			id = before
		end
		was[player] = id
		if player:GetAttribute("InHiddenRoom") ~= id then
			player:SetAttribute("InHiddenRoom", id)
		end
		if id or moving[player] then
			continue
		end
		for _, live in lives do
			local fn = watch[live.Room.Trick]
			if fn then
				local d = at - live.Door.Position
				if math.abs(d.Y) < 20 and math.abs(d.X) < 30 and math.abs(d.Z) < 30 then
					fn(live, player, char, at, now)
				else
					forget(player, live.Room.Id)
				end
			end
		end
	end
end

local function build()
	local folder = Instance.new("Folder")
	folder.Name = "HiddenRooms"
	folder.Parent = workspace
	local map = workspace:FindFirstChild("Map")
	local doors = map and map:FindFirstChild("HiddenRoomDoors")
	for _, zone in g.call("MapService", "GetZones") or {} do
		for _, room in Plan.List do
			local entrance = doors and doors:FindFirstChild("Door_" .. room.Id)
			if room.Zone ~= zone.Id then
				continue
			elseif not entrance then
				warn("[HiddenRoomService] no entrance for " .. room.Id)
				continue
			end
			local cf = Plan.RoomCFrame(room, zone.Center)
			local model = Sets.Build(room, cf)
			model.Parent = folder
			local live: Live = {
				Room = room,
				Door = Plan.DoorCFrame(room, zone.Center),
				Out = Plan.OutPoint(room, zone.Center),
				CFrame = cf,
				Model = model,
				Say = speaker(entrance:FindFirstChild("Talk"), 3),
				Talk = speaker(model:FindFirstChild("Talk"), 3),
				Guests = 0,
				ToyAt = 0,
				Bag = {},
				Cracks = {},
			}
			lives[room.Id] = live
			local sign = model:FindFirstChild("Visitors")
			if sign then
				Kit.sign(sign :: BasePart, Enum.NormalId.Front, "VISITORS TODAY: 0\n(finally some peace)", Color3.fromRGB(80, 70, 60))
				live.Visitors = sign:FindFirstChild("TextLabel", true) :: TextLabel?
			end
			prompt(model:FindFirstChild("ExitDoor"), "Leave", 11, function(player)
				leave(player, live)
			end)
			prompt(model:FindFirstChild("Toy"), room.Prompt, 11, function()
				press(live)
			end)
			if setup[room.Trick] then
				setup[room.Trick](live, entrance)
			end
		end
	end
end

-- dev console; . and : call styles
function HiddenRoomService.DevNext(a: any, b: any): string
	local player: Player = if a == HiddenRoomService then b else a
	local data = g.call("DataService", "Get", player)
	local char, hum, root = g.parts(player)
	if not data or not char or not hum or not root then
		return "Hidden rooms: not ready yet"
	end
	local found = foundOf(data)
	for _, room in Plan.List do
		local live = lives[room.Id]
		if live and not found[room.Id] then
			stream(player, live.Out)
			teleport(char, hum, root, player, CFrame.new(HiddenRoomService._freeSpot(live.Out) + Vector3.new(0, 3.5, 0)))
			return ("Hidden room %s, trick: %s"):format(room.Id, room.Trick)
		end
	end
	table.clear(found)
	g.call("DataService", "QueuePush", player)
	return "All hidden rooms found, starting over"
end

HiddenRoomService._step = step
HiddenRoomService._build = build
HiddenRoomService._lives = lives

function HiddenRoomService:Init()
	Players.PlayerRemoving:Connect(function(player)
		progress[player] = nil
		moving[player] = nil
		held[player] = nil
		was[player] = nil
	end)
end

function HiddenRoomService:Start()
	if not C.Enabled then
		return
	end
	build()
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[HiddenRoomService] step: " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return HiddenRoomService
