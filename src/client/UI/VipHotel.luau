-- VipHotel: what players see and hear of the golden elevator in the Meow Palace (server: VipHotelService).
-- * lobby: elevator doors, countdown card, beam from the pier to the elevator, price at the front desk
-- * ride: suite doors and the slide hatch follow the phase; while the doors are shut the floor behind them is
--   swapped (Shared/HotelSets). Only people in the ride build floors, nobody else has the parts
-- * floor: traps drawn from Shared/HotelPlan and server time, gold that vanishes when you touch it, push when hit
-- * slide: everybody with HotelSlide is drawn along the slide each frame, like riders of the yacht
-- In the elevator everybody walks equally fast (Config.VipHotel.WalkSpeed).
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("HotelPlan"))
local Sets = require(Shared:WaitForChild("HotelSets"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local VipHotel = {}

local C = Config.VipHotel
local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 205, 70)
local GREEN = Color3.fromRGB(90, 230, 110)
local RED = Color3.fromRGB(255, 80, 90)
local ORANGE = Color3.fromRGB(255, 160, 50)
local TOUCH = 4.5 -- studs; the server accepts a bit more
local DOOR_TIME = 0.7 -- doors start to close this long before they are shut
local HURRY = 4

local ctx: any
local state: Configuration
local card: any
local waypoint: any
local floorModel: Model? = nil
local floorKey = ""
local traps: { any } = {}
local gold: { { Info: any, Model: Model, Taken: boolean } } = {}
local takenHere = 0 -- value picked up here that the server has not confirmed yet
local slowUntil = 0
local lastTick = 0
local lastPhase = ""
local dark: ColorCorrectionEffect? = nil
local wasInside = false
local desk: BasePart? = nil
local doors: { [string]: { Part: BasePart, Home: CFrame } } = {}
local lookAgain: { [string]: number } = {}

local function attr(name: string): any
	return state:GetAttribute(name)
end
local function centre(): Vector3
	return attr("Center") or Vector3.zero
end
local function roomCF(): CFrame
	return CFrame.new(centre() + Plan.Origin + Vector3.new(0, Plan.SuiteY, 0))
end
local function body(): (Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return hum, if root and root:IsA("BasePart") then root else nil
end
local function inside(): boolean
	return player:GetAttribute("InHotel") == true and player:GetAttribute("HotelSlide") == nil
end

----------------------------------------------------------------------
-- Doors: built by the server, moved here
----------------------------------------------------------------------
-- a part of the hotel by name; the map is big, so a missing one (not streamed in) is searched once a second
local function find(name: string): BasePart?
	if os.clock() < (lookAgain[name] or 0) then
		return nil
	end
	lookAgain[name] = os.clock() + 1
	local map = workspace:FindFirstChild("Map")
	local part = map and map:FindFirstChild(name, true)
	return if part and part:IsA("BasePart") then part else nil
end
local function door(name: string): any
	local known = doors[name]
	if known and known.Part:IsDescendantOf(workspace) then
		return known
	end
	local part = find(name)
	if not part then
		return nil
	end
	local home = part:GetAttribute("Home")
	if not home then
		home = part.CFrame
		part:SetAttribute("Home", home)
	end
	doors[name] = { Part = part, Home = home }
	return doors[name]
end
local function moveDoor(name: string, offset: Vector3, open: number)
	local d = door(name)
	if d then
		d.Part.CFrame = d.Home + offset * open
		d.Part.CanCollide = open < 0.5
	end
end

-- 0 = shut, 1 = open; opens and closes inside [from, to]
local function openness(t: number, from: number, to: number): number
	return math.clamp(math.min((t - from) / DOOR_TIME, (to - t) / DOOR_TIME), 0, 1)
end

local function moveDoors()
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - centre()).Magnitude > 420 then
		return
	end
	local phase = attr("Phase")
	local t = Theme.Now() - attr("StartAt")
	local suite, hatch = 0, 0
	if phase == "Open" then
		suite = openness(t, 0, C.Open)
	elseif phase == "Ride" and (attr("Level") or 1) > 1 then
		hatch = openness(t, C.HatchFrom - 0.2, C.HatchTo + 0.4)
	end
	local lobby = if phase == "Lobby" then math.clamp(t / DOOR_TIME, 0, 1) else 0
	local side = Vector3.new(Plan.DoorHalfX - 0.6, 0, 0)
	moveDoor("SuiteDoorL", -side, suite)
	moveDoor("SuiteDoorR", side, suite)
	moveDoor("LobbyDoorL", -side, lobby)
	moveDoor("LobbyDoorR", side, lobby)
	moveDoor("SlideHatch", Vector3.new(0, 9.4, 0), hatch)
end

----------------------------------------------------------------------
-- The floor behind the doors
----------------------------------------------------------------------
local function clearFloor()
	if floorModel then
		floorModel:Destroy()
	end
	floorModel, floorKey = nil, ""
	traps, gold = {}, {}
	takenHere = 0
end

local function buildFloor()
	local id, level, mod, seed = attr("Floor"), attr("Level"), attr("Mod"), attr("Seed")
	local key = ("%s/%d/%d"):format(tostring(id), level, seed)
	if key == floorKey or not Plan.Floors[id] then
		return
	end
	clearFloor()
	floorKey = key
	local cf = roomCF()
	local model = Sets.Build(id, cf)
	for i in Plan.Hazards(id, level, mod, seed, 0) do
		table.insert(traps, Sets.Hazard(id, i, model))
	end
	for _, info in Plan.Loot(id, level, mod, seed) do
		table.insert(gold, { Info = info, Model = Sets.Loot(info, cf, model), Taken = false })
	end
	model.Parent = workspace
	floorModel = model
end

local function drawFloor()
	if not floorModel then
		return
	end
	local id, level = attr("Floor"), attr("Level")
	local now = Theme.Now()
	-- before the doors open the traps wait in their first position
	local t = if attr("Phase") == "Open" then now - attr("StartAt") else 0
	local cf = roomCF()
	for i, h in Plan.Hazards(id, level, attr("Mod"), attr("Seed"), t) do
		if traps[i] then
			traps[i](h, cf, t)
		end
	end
	local spin = CFrame.Angles(0, now * 2 % (math.pi * 2), 0)
	for _, l in gold do
		if not l.Taken then
			local i = l.Info
			l.Model:PivotTo(cf * CFrame.new(i.X, i.Y + 3 + math.sin(now * 3 + i.X) * 0.4, i.Z) * spin)
		end
	end
end

local function grab()
	local hum, root = body()
	if attr("Phase") ~= "Open" or not hum or not root or not inside() then
		return
	end
	local at = root.Position - roomCF().Position
	for _, l in gold do
		local i = l.Info
		if not l.Taken and math.abs(at.Y - 3 - i.Y) < 8 and (i.X - at.X) ^ 2 + (i.Z - at.Z) ^ 2 < TOUCH ^ 2 then
			l.Taken = true
			l.Model:Destroy()
			takenHere += 1
			local big = i.Kind == "Crown" or i.Kind == "Gem"
			Theme.PlaySound(if i.Kind == "Crown" then "WinEpic" elseif big then "WinRare" else "Coins", if big then 0.7 else 0.5, 1 + math.min(takenHere, 9) * 0.06)
			if ctx.Juice then
				ctx.Juice.Pop(if i.Kind == "Crown" then "👑 THE CROWN!" else ("+%d GOLD"):format(i.Value), GOLD)
			end
		end
	end
end

----------------------------------------------------------------------
-- Being hit, walking speed, lights out
----------------------------------------------------------------------
local function onFx(kind: any, amount: any, crates: any, crown: any)
	if kind == "Hit" then
		slowUntil = os.clock() + C.HitSlow
		local hum, root = body()
		if hum and root then -- back towards the elevator
			root.AssemblyLinearVelocity = Vector3.new(0, 32, -38)
		end
		Theme.PlaySound("Hit", 0.8)
		ctx.Effects.Shake(0.4, 2)
		ctx.Effects.Flash(RED, 0.35, 0.35)
		if ctx.Juice and (tonumber(amount) or 0) > 0 then
			ctx.Juice.Pop(("-%d GOLD"):format(amount), RED)
		end
	elseif kind == "Left" or kind == "Bank" then
		local n = tonumber(crates) or 0
		Theme.PlaySound(if kind == "Left" then "Robbed" elseif crown then "DropLegendary" else "WinEpic", 0.7)
		if ctx.Juice then
			local title = if kind == "Left" then "🚪 LEFT BEHIND!" elseif crown then "👑 ROYAL ESCAPE!" else "💰 CASHED OUT!"
			local sub = ("%d gold = %d crate%s"):format(tonumber(amount) or 0, n, if n == 1 then "" else "s")
			ctx.Juice.Banner(title, sub, if kind == "Left" then RED else GOLD, n >= 3)
			if n > 0 then
				ctx.Juice.CoinRain(10 + n * 6)
			end
		end
	end
end

local function rules()
	local now = inside()
	local hum = body()
	if now and hum then
		hum.UseJumpPower = true
		hum.WalkSpeed = if os.clock() < slowUntil then C.WalkSpeed * 0.4 else C.WalkSpeed
		hum.JumpPower = C.JumpPower
	elseif wasInside then
		if hum then
			hum.WalkSpeed = tonumber(player:GetAttribute("HotelWalk")) or hum.WalkSpeed
			hum.JumpPower = tonumber(player:GetAttribute("HotelJump")) or hum.JumpPower
		end
		clearFloor()
	end
	wasInside = now
	local wantDark = now and attr("Phase") == "Open" and attr("Mod") == "Dark"
	if wantDark and not dark then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "HotelDark"
		cc.Brightness = 0
		cc.Parent = Lighting
		Theme.Tween(cc, 0.6, { Brightness = -0.28, TintColor = Color3.fromRGB(140, 150, 230) })
		dark = cc
	elseif not wantDark and dark then
		dark:Destroy()
		dark = nil
	end
end

----------------------------------------------------------------------
-- Slide
----------------------------------------------------------------------
local function drawSliders()
	local now = Theme.Now()
	for _, p in Players:GetPlayers() do
		local from = p:GetAttribute("HotelSlide")
		local char = from and p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and root.Anchored then
			root.CFrame = Plan.SlideCFrame(centre(), math.clamp((now - from) / C.SlideSeconds, 0, 1)) * CFrame.Angles(math.rad(35), 0, 0) -- leaning back
		end
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function goldText(): string
	local n = tonumber(player:GetAttribute("HotelGold")) or 0
	local crates, need = Plan.Crates(n)
	local crown = if player:GetAttribute("HotelCrown") then " 👑" else ""
	return ("💰 %d  📦 %d%s"):format(n, crates, crown) .. (if need then ("  (next at %d)"):format(need) else "")
end

local function countdown(seconds: number)
	local s = math.ceil(seconds)
	if s <= HURRY and s > 0 and s ~= lastTick then
		Theme.PlaySound("Tick", 0.7, 1.6 - s * 0.12)
	end
	lastTick = s
end

local function hudInside(phase: string, left: number)
	local level, total = attr("Level") or 1, #C.Danger
	local floor = Plan.Floors[attr("Floor")]
	local mod = attr("Mod")
	if phase == "Open" and floor then
		local hurry = left <= HURRY
		countdown(left)
		card.Show({
			Title = if hurry then ("🏃 GET BACK! %d"):format(math.ceil(left)) else ("%s %s"):format(floor.Icon, floor.Name),
			Text = if hurry then goldText() elseif Theme.Now() - attr("StartAt") < 3 then (if mod then Plan.Mods[mod].Name .. "  " else "") .. floor.Hint else goldText(),
			Color = if hurry then RED elseif mod then ORANGE else GOLD,
			Left = left / C.Open,
		})
		waypoint:SetTarget(if hurry then roomCF().Position + Vector3.new(0, 6, -8) else nil, "🛗 ELEVATOR")
	elseif phase == "Ride" and floor then
		local t = Theme.Now() - attr("StartAt")
		local nextUp = ("Next: %s %s %s"):format(floor.Icon, floor.Name, string.rep("💀", floor.Danger))
		if level > 1 and t < C.HatchTo + 0.2 then
			local crates = (Plan.Crates(tonumber(player:GetAttribute("HotelGold")) or 0))
			card.Show({ Title = "🟢 SLIDE = CASH OUT!", Text = ("Slide: %d crate%s. Stay: more gold!"):format(crates, if crates == 1 then "" else "s"), Color = GREEN, Left = 1 - t / C.HatchTo })
			waypoint:SetTarget(roomCF().Position + Vector3.new(0, 5, -Plan.CabDepth - 3), "💰 CASH OUT")
		else
			card.Show({ Title = ("🛗 FLOOR %d/%d"):format(level, total), Text = nextUp, Color = GOLD, Left = left / C.Ride })
			waypoint:SetTarget(nil)
		end
	else
		card.Show({ Title = "👑 YOU MADE IT!", Text = goldText(), Color = GOLD })
		waypoint:SetTarget(nil)
	end
end

local function hud()
	local phase = attr("Phase") or "Lobby"
	local left = math.max(0, (attr("EndsAt") or 0) - Theme.Now())
	if inside() then
		hudInside(phase, left)
	elseif player:GetAttribute("VipTrip") == "Island" and player:GetAttribute("VipRide") and player:GetAttribute("HotelSlide") == nil then
		local boarding = attr("Boarding") or 0
		if phase ~= "Lobby" then
			card.Show({ Title = "🛗 BACK IN A MOMENT", Text = ("Riders are on floor %d of %d"):format(attr("Level") or 1, #C.Danger), Color = GOLD })
		elseif boarding > 0 then
			local s = math.max(0, boarding - Theme.Now())
			countdown(s)
			card.Show({ Title = ("🛗 GOING UP IN %d"):format(math.ceil(s)), Text = "Grab gold. Be back before the doors shut!", Color = ORANGE, Left = s / C.Boarding })
		else
			card.Show({ Title = "🛗 YOUR RIDE IS READY", Text = "Step into the golden elevator!", Color = GOLD })
		end
		local _, root = body()
		local target = centre() + Plan.Origin + Vector3.new(0, 5, -12)
		waypoint:SetTarget(if root and (root.Position - target).Magnitude > 22 then target else nil, "🛗 ELEVATOR")
	else
		card.Hide()
		waypoint:SetTarget(nil)
	end
	-- front desk
	if player:GetAttribute("VipTrip") == "Island" and not (desk and desk:IsDescendantOf(workspace)) then
		desk = find("HotelDesk")
	end
	local prompt = desk and desk:FindFirstChild("HotelRidePrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		local fare = player:GetAttribute("VipFare")
		prompt.Enabled = player:GetAttribute("VipTrip") == "Island" and not player:GetAttribute("VipRide") and not player:GetAttribute("InHotel")
		prompt.ActionText = if fare then ("One more ride for %s"):format(Theme.Money(fare)) else "One more ride"
	end
end

local function onPhase()
	local phase = attr("Phase")
	if phase == lastPhase and phase == "Lobby" then
		return
	end
	lastPhase = phase
	if not inside() then
		return
	end
	if phase == "Open" then
		takenHere = 0
		Theme.PlaySound("Unlock", 0.7)
		local mod = attr("Mod")
		if mod and ctx.Juice then
			ctx.Juice.Banner(Plan.Mods[mod].Name, "This floor is worth twice as much!", ORANGE, false, "Announce")
		end
		if attr("Floor") == "penthouse" then
			Theme.PlaySound("RexRoar", 0.6, 1.8)
		end
	elseif phase == "Ride" then
		Theme.PlaySound("CargoLoad", 0.8)
		ctx.Effects.Shake(0.5, 0.6)
	end
end

function VipHotel.Init(c: any)
	ctx = c
	waypoint = Waypoint.new(GOLD)
	card = MiniGameHud.Card(ctx, "VipHotelCard")
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("VipHotelState") :: Configuration
		Remotes.Event("HotelFx").OnClientEvent:Connect(onFx)
		state:GetAttributeChangedSignal("StartAt"):Connect(function()
			task.defer(onPhase) -- all attributes of the new phase are there
		end)
		-- before the camera, so the view of a slider does not shake
		RunService:BindToRenderStep("VipHotel", Enum.RenderPriority.Camera.Value - 1, function()
			drawSliders()
			moveDoors()
			rules()
			if not inside() then
				return
			end
			if attr("Phase") == "Ride" and Theme.Now() - attr("StartAt") > DOOR_TIME then
				buildFloor()
			elseif attr("Phase") == "Open" and not floorModel then
				buildFloor()
			end
			drawFloor()
			grab()
		end)
		while true do
			hud()
			task.wait(0.1)
		end
	end)
end

return VipHotel
