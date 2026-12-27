-- CrateDroneService: base automation for crates (Wiktor 2026-12-19).
--   * Unboxing Machine (BasePlan "machine" Lv.4+, BasePlan.AutoOpenLevel, midgame): finished pad crates
--     open by themselves in the background (owner toggles it at the machine screen: data.AutoOpenOff) (CrateService.AutoOpenReady: same server roll, no cutscene). What came out is kept in
--     data.UnboxFeed (last FEED_MAX) and shown on the machine's "UnboxFeed" screen in the base.
--   * Crate Drones (BasePlan "cratedrones", endgame, 5 levels, BasePlan.DroneLevels): N drones fly
--     out from the drone hub ("DroneDock"), pick up landed map crates on the islands their level
--     reaches (best crate first: highest Crate Order, then nearest) and bring them into the stash.
-- Drones are server-side anchored models moved with tweens; they never touch players.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local BasePlan = Config.BasePlan

local CrateDroneService = {}

local TICK = 1
local FEED_MAX = 12
local FEED_SHOWN = 6
local CRUISE_UP = 70 -- studs above the higher of start / target while travelling
local PICK_HEIGHT = 4.5

local COL_BOT = Color3.fromRGB(120, 230, 255)

type Drone = {
	Model: Model,
	Root: BasePart,
	Cargo: BasePart?,
	Index: number,
	Busy: boolean,
	Dead: boolean,
}

local drones: { [Player]: { Drone } } = {}
local reserved: { [Model]: Player } = {}
local feedShown: { [Player]: string } = {}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function svc(name: string): any
	return Registry[name]
end

local function call(name: string, fn: string, ...: any): (boolean, any)
	local s = svc(name)
	if not s or type(s[fn]) ~= "function" then
		return false, nil
	end
	return pcall(s[fn], ...)
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	return if ok then data else nil
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent ~= Players then
		return
	end
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function ownedPart(player: Player, name: string): BasePart?
	local ok, plot = call("PlotService", "GetPlot", player)
	if not ok or typeof(plot) ~= "Instance" then
		return nil
	end
	local tycoon = plot:FindFirstChild("Tycoon")
	local owned = tycoon and tycoon:FindFirstChild("Owned")
	local p = owned and owned:FindFirstChild(name, true)
	return if p and p:IsA("BasePart") then p else nil
end

local function rarityOf(infId: string): any
	local inf = Config.Influencers[infId]
	return inf and Config.Rarities[inf.Rarity], inf
end

----------------------------------------------------------------------
-- Unboxing Machine: auto-open + feed screen
----------------------------------------------------------------------
local function autoState(data: any): string
	if not BasePlan.HasAutoOpen(data) then
		return "locked"
	end
	return if data.AutoOpenOff == true then "off" else "on"
end

local renderFeed: (Player, any, boolean?) -> ()

local function ensureToggle(player: Player, screen: BasePart, data: any)
	local prompt = screen:FindFirstChild("AutoOpenToggle") :: ProximityPrompt?
	if not BasePlan.HasAutoOpen(data) then
		if prompt then
			prompt:Destroy()
		end
		return
	end
	if not prompt then
		local pp = Instance.new("ProximityPrompt")
		pp.Name = "AutoOpenToggle"
		pp.ObjectText = "Unboxing Machine"
		pp.HoldDuration = 0
		pp.MaxActivationDistance = 14
		pp.RequiresLineOfSight = false
		pp.Parent = screen
		pp.Triggered:Connect(function(who: Player)
			if who ~= player then
				notify(who, "🔒 This is not your Unboxing Machine!", Color3.fromRGB(255, 80, 80), 2.5)
				return
			end
			local d = getData(player)
			if not d then
				return
			end
			d.AutoOpenOff = not (d.AutoOpenOff == true)
			call("DataService", "Push", player)
			notify(player, if d.AutoOpenOff then "🤖 Auto-open OFF: open your crates yourself" else "🤖 Auto-open ON: crates open by themselves", COL_BOT, 3)
			renderFeed(player, d, true)
		end)
		prompt = pp
	end
	(prompt :: ProximityPrompt).ActionText = if data.AutoOpenOff == true then "Turn Auto-Open ON" else "Turn Auto-Open OFF"
end

local function feedKey(feed: { any }, data: any): string
	local parts = { autoState(data) }
	for i = 1, math.min(#feed, FEED_SHOWN) do
		local e = feed[i]
		table.insert(parts, tostring(e.Id) .. ":" .. tostring(e.At))
	end
	return table.concat(parts, "|")
end

renderFeed = function(player: Player, data: any, force: boolean?)
	local screen = ownedPart(player, "UnboxFeed")
	if not screen then
		feedShown[player] = nil
		return
	end
	local feed = if type(data.UnboxFeed) == "table" then data.UnboxFeed else {}
	ensureToggle(player, screen, data)
	local key = feedKey(feed, data)
	local gui = screen:FindFirstChild("FeedGui") :: SurfaceGui?
	if gui and not force and feedShown[player] == key then
		return
	end
	feedShown[player] = key
	if gui then
		gui:Destroy()
	end
	local sg = Instance.new("SurfaceGui")
	sg.Name = "FeedGui"
	sg.Face = Enum.NormalId.Back -- BaseBuilder FRONT (faces the circle side)
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Brightness = 1.5
	sg.Parent = screen
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(10, 8, 20)
	bg.BorderSizePixel = 0
	bg.Parent = sg
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0.01, 0)
	list.Parent = bg
	local function line(order: number, text: string, color: Color3, h: number)
		local l = Instance.new("TextLabel")
		l.LayoutOrder = order
		l.Size = UDim2.fromScale(1, h)
		l.BackgroundTransparency = 1
		l.Text = text
		l.TextColor3 = color
		l.TextScaled = true
		l.Font = Enum.Font.FredokaOne
		l.TextStrokeTransparency = 0.5
		l.Parent = bg
	end
	line(0, "🤖 AUTO-UNBOXED", Color3.fromRGB(255, 205, 60), 0.14)
	local st = autoState(data)
	if st == "locked" then
		line(1, string.format("🔒 Auto-open unlocks at Machine Lv.%d", BasePlan.AutoOpenLevel), Color3.fromRGB(180, 190, 220), 0.1)
	elseif st == "on" then
		line(1, "AUTO-OPEN: ON  (press E to switch off)", Color3.fromRGB(90, 255, 125), 0.1)
	else
		line(1, "AUTO-OPEN: OFF  (press E to switch on)", Color3.fromRGB(255, 90, 90), 0.1)
	end
	if #feed == 0 then
		return
	end
	for i = 1, math.min(#feed, FEED_SHOWN) do
		local e = feed[i]
		local rarity, inf = rarityOf(e.Id)
		local mut = if type(e.Mutation) == "string" and e.Mutation ~= "Normal" then e.Mutation .. " " else ""
		local txt = string.format("%s%s%s (%s)", if e.IsNew then "🆕 " else "", mut, inf and inf.Name or tostring(e.Id), rarity and rarity.Name or "?")
		line(i + 1, txt, rarity and rarity.Color or Color3.new(1, 1, 1), 0.12)
	end
end

local function autoOpen(player: Player, data: any)
	if not BasePlan.HasAutoOpen(data) or data.AutoOpenOff == true then
		return
	end
	local ok, opened = call("CrateService", "AutoOpenReady", player)
	if not ok or type(opened) ~= "table" or #opened == 0 then
		return
	end
	if type(data.UnboxFeed) ~= "table" then
		data.UnboxFeed = {}
	end
	local now = os.time()
	local best, bestOrder = nil, -1
	for _, o in opened do
		table.insert(data.UnboxFeed, 1, { Id = o.Id, Mutation = o.Mutation, CrateId = o.CrateId, IsNew = o.IsNew, At = now })
		local r = rarityOf(o.Id)
		local order = r and r.Order or 0
		if order > bestOrder then
			best, bestOrder = o, order
		end
	end
	while #data.UnboxFeed > FEED_MAX do
		table.remove(data.UnboxFeed)
	end
	renderFeed(player, data, true)
	local screen = ownedPart(player, "UnboxFeed")
	if screen then
		Sounds.PlayAt("Unlock", screen.Position)
	end
	if best then
		local rarity, inf = rarityOf(best.Id)
		local more = if #opened > 1 then string.format(" (+%d more)", #opened - 1) else ""
		notify(
			player,
			string.format("🤖 Unboxing Machine opened %s%s%s!", if best.IsNew then "NEW " else "", inf and inf.Name or "an influencer", more),
			rarity and rarity.Color or COL_BOT,
			4
		)
	end
end

----------------------------------------------------------------------
-- Crate Drones
----------------------------------------------------------------------
local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function droneModel(player: Player, index: number, cf: CFrame): (Model, BasePart)
	local m = Instance.new("Model")
	m.Name = "CrateDrone_" .. player.UserId .. "_" .. index
	local function mk(name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		if shape then
			p.Shape = shape
		end
		p.CFrame = cf * offset
		p.Color = color
		p.Material = mat
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.Parent = m
		return p
	end
	local root = mk("Body", Vector3.new(2.6, 0.8, 2.6), CFrame.new(), Color3.fromRGB(38, 34, 60), Enum.Material.SmoothPlastic)
	root.Anchored = true
	m.PrimaryPart = root
	local eye = mk("Eye", Vector3.new(0.7, 0.7, 0.7), CFrame.new(0, -0.1, -1.3), Color3.fromRGB(0, 220, 255), Enum.Material.Neon, Enum.PartType.Ball)
	weld(root, eye)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(0, 220, 255)
	light.Range = 10
	light.Brightness = 1
	light.Parent = eye
	for _, q in { { -1.9, -1.9 }, { 1.9, -1.9 }, { -1.9, 1.9 }, { 1.9, 1.9 } } do
		local arm = mk("Arm", Vector3.new(0.3, 0.25, 2.4), CFrame.lookAt(Vector3.zero, Vector3.new(q[1], 0, q[2])) * CFrame.new(0, 0, -1.2), Color3.fromRGB(78, 82, 104), Enum.Material.Metal)
		weld(root, arm)
		local rotor = mk("Rotor", Vector3.new(0.12, 2.2, 2.2), CFrame.new(q[1], 0.35, q[2]) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(255, 60, 200), Enum.Material.Neon, Enum.PartType.Cylinder)
		rotor.Transparency = 0.45
		weld(root, rotor)
	end
	local strip = mk("Strip", Vector3.new(2.7, 0.15, 2.7), CFrame.new(0, -0.35, 0), Color3.fromRGB(0, 220, 255), Enum.Material.Neon)
	weld(root, strip)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 24)
	bb.StudsOffset = Vector3.new(0, 2, 0)
	bb.MaxDistance = 35
	WorldText.Label(bb, WorldText.Priority.Ambient)
	bb.LightInfluence = 0
	bb.Parent = root
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "🚁 " .. player.DisplayName
	t.TextColor3 = COL_BOT
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextStrokeTransparency = 0.4
	t.Parent = bb
	return m, root
end

local function dockCFrame(player: Player, index: number): CFrame?
	local dock = ownedPart(player, "DroneDock")
	if dock then
		local a = (index - 1) / 5 * 2 * math.pi
		local r = if index == 1 then 0 else 2.6
		local top = dock.CFrame * CFrame.new(0, dock.Size.Y / 2 + 1.2, 0)
		return top * CFrame.new(math.cos(a) * r, (index - 1) * 0.9, math.sin(a) * r)
	end
	local ok, plot = call("PlotService", "GetPlot", player)
	if ok and typeof(plot) == "Instance" and plot:IsA("Model") then
		return plot:GetPivot() * CFrame.new((index - 3) * 4, 30, 0)
	end
	return nil
end

local function flyTo(d: Drone, target: Vector3, speed: number): boolean
	if d.Dead or not d.Root.Parent then
		return false
	end
	local from = d.Root.Position
	local dist = (target - from).Magnitude
	if dist < 0.5 then
		return true
	end
	local look = Vector3.new(target.X, from.Y, target.Z)
	local goal = if (look - from).Magnitude > 1 then CFrame.lookAt(target, target + (look - from).Unit) else CFrame.new(target) * d.Root.CFrame.Rotation
	local tw = TweenService:Create(d.Root, TweenInfo.new(math.max(0.3, dist / speed), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = goal })
	tw:Play()
	tw.Completed:Wait()
	return not d.Dead and d.Root.Parent ~= nil
end

-- up, across at cruise height, down
local function travel(d: Drone, target: Vector3, speed: number): boolean
	local from = d.Root.Position
	local cruise = math.max(from.Y, target.Y) + CRUISE_UP
	return flyTo(d, Vector3.new(from.X, cruise, from.Z), speed * 0.8)
		and flyTo(d, Vector3.new(target.X, cruise, target.Z), speed)
		and flyTo(d, target, speed * 0.8)
end

local function zoneAllowed(info: any, pos: Vector3): boolean
	local ok, zone = call("MapService", "GetZoneAt", pos)
	if not ok or type(zone) ~= "table" then
		return false
	end
	for _, id in info.Zones do
		if id == zone.Id then
			return true
		end
	end
	return false
end

local function pickTarget(player: Player, info: any, from: Vector3): any?
	local ok, list = call("CrateService", "ListMapCrates")
	if not ok or type(list) ~= "table" then
		return nil
	end
	local best, bestScore = nil, -math.huge
	for _, c in list do
		local owner = reserved[c.Model]
		if (owner == nil or owner.Parent ~= Players) and zoneAllowed(info, c.Position) then
			local crate = Config.Crates[c.CrateId]
			local order = crate and crate.Order or 0
			-- better crate always wins, distance only breaks ties within the same crate tier
			local score = order * 100000 - (c.Position - from).Magnitude
			if score > bestScore then
				best, bestScore = c, score
			end
		end
	end
	return best
end

local function setCargo(d: Drone, crateId: string?)
	if d.Cargo then
		d.Cargo:Destroy()
		d.Cargo = nil
	end
	if not crateId then
		return
	end
	local crate = Config.Crates[crateId]
	local box = Instance.new("Part")
	box.Name = "Cargo"
	box.Size = Vector3.new(1.8, 1.8, 1.8)
	box.CFrame = d.Root.CFrame * CFrame.new(0, -1.6, 0)
	box.Color = crate and crate.Color or Color3.fromRGB(255, 200, 40)
	box.Material = Enum.Material.Neon
	box.Anchored = false
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Massless = true
	box.Parent = d.Model
	weld(d.Root, box)
	d.Cargo = box
end

local function runSortie(player: Player, d: Drone)
	d.Busy = true
	local ok, err = pcall(function()
		local data = getData(player)
		local info = data and BasePlan.DroneInfo(data)
		if not info then
			return
		end
		local okSpace, space = call("CrateService", "FreeBaseSpace", player)
		local inFlight = 0
		for _, other in drones[player] or {} do
			if other ~= d and other.Cargo then
				inFlight += 1
			end
		end
		if not okSpace or type(space) ~= "number" or space - inFlight <= 0 then
			return
		end
		local target = pickTarget(player, info, d.Root.Position)
		if not target then
			return
		end
		reserved[target.Model] = player
		local arrived = travel(d, target.Position + Vector3.new(0, PICK_HEIGHT, 0), info.Speed)
		reserved[target.Model] = nil
		if not arrived then
			return
		end
		local okClaim, crateId = call("CrateService", "ClaimMapCrate", target.Model)
		if okClaim and type(crateId) == "string" then
			setCargo(d, crateId)
			Sounds.PlayAt("CratePickup", d.Root.Position)
		end
		local home = dockCFrame(player, d.Index)
		if not home then
			return
		end
		if not travel(d, home.Position, info.Speed) then
			return
		end
		d.Root.CFrame = home
		if d.Cargo and okClaim and type(crateId) == "string" then
			setCargo(d, nil)
			local okD, n = call("CrateService", "DeliverToBase", player, { { CrateId = crateId } })
			local crate = Config.Crates[crateId]
			if okD and n == 1 then
				Sounds.PlayAt("CargoUnload", d.Root.Position)
				notify(player, string.format("🚁 Your drone brought a %s!", crate and crate.Name or "crate"), COL_BOT, 3)
			else
				notify(player, "🚁 Crate stash FULL! Your drones are waiting.", Color3.fromRGB(255, 185, 45), 4)
			end
		end
	end)
	if not ok then
		warn("[CrateDroneService] sortie failed: " .. tostring(err))
	end
	d.Busy = false
end

local function removeDrone(d: Drone)
	d.Dead = true
	if d.Model.Parent then
		d.Model:Destroy()
	end
end

local function clearDrones(player: Player)
	local list = drones[player]
	if list then
		for _, d in list do
			removeDrone(d)
		end
	end
	drones[player] = nil
	for m, p in reserved do
		if p == player then
			reserved[m] = nil
		end
	end
end

local function syncDrones(player: Player, data: any)
	local info = BasePlan.DroneInfo(data)
	local want = if info then info.Count else 0
	local list = drones[player] or {}
	drones[player] = list
	while #list > want do
		removeDrone(table.remove(list) :: Drone)
	end
	if want == 0 then
		drones[player] = nil
		return
	end
	local folder = workspace:FindFirstChild("CrateDrones")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CrateDrones"
		folder.Parent = workspace
	end
	while #list < want do
		local idx = #list + 1
		local home = dockCFrame(player, idx)
		if not home then
			break
		end
		local m, root = droneModel(player, idx, home)
		m.Parent = folder
		table.insert(list, { Model = m, Root = root, Cargo = nil, Index = idx, Busy = false, Dead = false })
	end
	for _, d in list do
		if not d.Busy and not d.Dead then
			-- keep idle drones parked on the dock (the hub is rebuilt when the player rebuilds the base)
			local home = dockCFrame(player, d.Index)
			if home and (d.Root.Position - home.Position).Magnitude > 1 then
				d.Root.CFrame = home
			end
			task.spawn(runSortie, player, d)
		end
	end
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
local function tick()
	for _, player in Players:GetPlayers() do
		local data = getData(player)
		if data then
			local ok, err = pcall(function()
				autoOpen(player, data)
				renderFeed(player, data)
				syncDrones(player, data)
			end)
			if not ok then
				warn("[CrateDroneService] " .. tostring(err))
			end
		end
	end
end

function CrateDroneService:Init() end

function CrateDroneService:Start()
	Players.PlayerRemoving:Connect(function(player)
		clearDrones(player)
		feedShown[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return CrateDroneService
