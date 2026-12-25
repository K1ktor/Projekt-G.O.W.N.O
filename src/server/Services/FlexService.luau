-- FlexService: the Flex Lawn in front of every base (Shared/FlexPlan), where rich players spend what is left:
-- a statue of themselves in three sizes, a money fountain, a private rocket and a rented moon with their face.
-- Looks only. data.Flex = { [itemId] = level } stays through a rebirth. Buying = holding a prompt on the price stand,
-- on purpose not a floor circle: nobody should lose the savings for a rebirth by walking over it.
--
-- The rocket: the server only sets the attributes LaunchAt + Rider on the model and freezes the pilot next to the pad;
-- every client draws the flight and the pilot's camera rides along (FlexLawn.client). InRocket (player attribute, end
-- of the flight) = busy, the character carries InDomainClash = untouchable, like in RebirthService.
-- The moon: workspace attributes FlexMoonId, FlexMoonName, FlexMoonUntil.
-- API (. and :): DevGive(player)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.FlexPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local AvatarModel = require(script.Parent.Parent.AvatarModel)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Models = require(script.Parent.Parent.IslandDecor.FlexLawn)

local FlexService = {}

local GOLD = Color3.fromRGB(255, 200, 61)
local RED = Color3.fromRGB(255, 90, 90)
-- X, Z on the lawn. Things with one level have the stand on their own spot: it goes away when they are bought
local STANDS = { statue = Vector2.new(43.3, -11.5), fountain = Vector2.new(Plan.FountainX, -8), moon = Vector2.new(-29, -9), rocket = Vector2.new(Plan.RocketX, -8) }
local SHIELD = "RocketShield"
local AVATAR_TRIES, AVATAR_WAIT = 3, 20

local g = IslandGame.new("FlexService", "💎", GOLD)
local rng = Random.new()

type Lawn = { Player: Player, CF: CFrame, Folder: Folder, Models: { [string]: Model }, Stands: { [string]: Model }, Hinted: boolean, WishAt: number, ReadyAt: number }
local lawns: { [Player]: Lawn } = {}
local flights: { [Player]: Model } = {} -- the frozen character
local holder: Folder
local rent: Plan.Rent? = nil

local function emitter(parent: Instance, name: string, color: ColorSequence, size: number, up: number, spread: number, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Color = color
	e.Size = NumberSequence.new(size, size * 0.6)
	e.Transparency = NumberSequence.new(0, 1)
	e.Lifetime = NumberRange.new(1, 1.6)
	e.Speed = NumberRange.new(up * 0.7, up)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Acceleration = Vector3.new(0, -26, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.LightEmission = 0.4
	e.Rate = rate
	e.Parent = parent
	return e
end

local function prompt(parent: Instance, name: string, action: string, object: string, hold: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText, p.ObjectText = action, object
	p.HoldDuration = hold
	p.MaxActivationDistance = 11
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function flexOf(player: Player): any
	local data = g.call("DataService", "Get", player)
	if not data then
		return nil
	end
	if type(data.Flex) ~= "table" then
		data.Flex = {}
	end
	return data.Flex
end

----------------------------------------------------------------------
-- The statue
----------------------------------------------------------------------
local SKINS = {
	{ Body = Color3.fromRGB(255, 196, 50), Extra = Color3.fromRGB(255, 226, 120), Material = Enum.Material.Metal, Shine = 0.15 },
	{ Body = Color3.fromRGB(150, 225, 255), Extra = Color3.fromRGB(235, 250, 255), Material = Enum.Material.Glass, Shine = 0.25 },
	{ Body = Color3.fromRGB(88, 40, 190), Extra = Color3.fromRGB(255, 90, 190), Material = Enum.Material.Neon, Shine = 0 },
}

local function paint(model: Model, level: number)
	local skin = SKINS[level]
	for _, d in model:GetDescendants() do
		if d:IsA("SurfaceAppearance") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			d.Color = if d.Parent and d.Parent:IsA("Accessory") then skin.Extra else skin.Body
			d.Material = skin.Material
			d.Reflectance = skin.Shine
		elseif d:IsA("SpecialMesh") then
			d.TextureId = ""
			d.VertexColor = Vector3.one
		end
	end
end

-- one fist in the air
local function pose(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			if d.Name == "RightShoulder" then -- R15
				d.C0 *= CFrame.Angles(math.rad(165), 0, math.rad(8))
			elseif d.Name == "Right Shoulder" then -- R6, its joint is turned by 90 degrees
				d.C0 *= CFrame.Angles(0, 0, math.rad(165))
			end
		end
	end
end

-- block figure until the avatar is there (or when it can't be loaded)
local function dummy(cf: CFrame, height: number, level: number): Model
	local m = Instance.new("Model")
	local k = height / 6.8
	local function box(x: number, y: number, sx: number, sy: number, sz: number)
		local p = Instance.new("Part")
		p.Size = Vector3.new(sx, sy, sz) * k
		p.CFrame = cf * CFrame.new(Vector3.new(x, y, 0) * k)
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.Parent = m
	end
	box(-0.5, 1, 0.95, 2, 1)
	box(0.5, 1, 0.95, 2, 1)
	box(0, 3, 2, 2, 1)
	box(0, 4.55, 1.1, 1.1, 1.1)
	box(-1.5, 3, 0.95, 2, 1)
	box(1.5, 4.8, 0.95, 2, 1)
	paint(m, level)
	return m
end

local function putStatue(lawn: Lawn, pedestal: Model, level: number)
	local spot = pedestal:FindFirstChild("StatueSpot") :: BasePart
	local tall = Models.Statues[level].Tall
	local stand = dummy(spot.CFrame, tall, level)
	stand.Name = "Avatar"
	stand.Parent = pedestal
	if level == 3 then
		emitter(spot, "Stars", ColorSequence.new(Color3.fromRGB(190, 140, 255), Color3.fromRGB(80, 220, 255)), 1.6, 34, 30, 8)
	end
	task.spawn(function()
		for try = 1, AVATAR_TRIES do
			local avatar = AvatarModel.Load(lawn.Player.UserId)
			if not pedestal.Parent then -- sold up to the next size, or the player left
				if avatar then
					avatar:Destroy()
				end
				return
			end
			if avatar then
				avatar.Name = "Avatar"
				AvatarModel.Stand(avatar, spot.CFrame, tall)
				paint(avatar, level)
				pose(avatar)
				stand:Destroy()
				avatar.Parent = pedestal
				return
			end
			if try < AVATAR_TRIES then
				task.wait(AVATAR_WAIT)
			end
		end
	end)
end

----------------------------------------------------------------------
-- The fountain
----------------------------------------------------------------------
local function wish(lawn: Lawn, jet: BasePart, text: TextLabel)
	local now = os.clock()
	if now < lawn.WishAt + Plan.WishRest then
		return
	end
	lawn.WishAt = now
	text.Text = Plan.Wishes[rng:NextInteger(1, #Plan.Wishes)]
	for _, e in jet:GetChildren() do
		if e:IsA("ParticleEmitter") then
			e:Emit(45)
		end
	end
	Sounds.PlayAt("Coins", jet)
	Sounds.PlayAt("SoupSplash", jet)
	task.delay(Plan.WishRest - 1, function()
		if lawn.WishAt == now then
			text.Text = ""
		end
	end)
end

local function startFountain(lawn: Lawn, model: Model)
	local jet = model:FindFirstChild("Jet") :: BasePart
	emitter(jet, "Bills", ColorSequence.new(Color3.fromRGB(90, 240, 130)), 1.5, 26, 22, 14)
	emitter(jet, "Coins", ColorSequence.new(GOLD), 1.1, 30, 16, 8)
	local bb = Instance.new("BillboardGui")
	bb.Name = "WishText"
	bb.Size = UDim2.fromScale(24, 5)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 11, 0)
	bb.MaxDistance = 110
	bb.LightInfluence = 0
	bb.Parent = jet
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = ""
	l.TextColor3 = Color3.fromRGB(255, 235, 150)
	l.TextStrokeTransparency = 0
	l.Parent = bb
	-- everybody may wish. On the basin rim, away from the price stands
	local rim = Instance.new("Attachment")
	rim.Position = Vector3.new(0, -8.5, -10)
	rim.Parent = jet
	prompt(rim, "FlexWish", "Make a wish", "Money Fountain", 0).Triggered:Connect(function()
		wish(lawn, jet, l)
	end)
end

----------------------------------------------------------------------
-- The rocket
----------------------------------------------------------------------
local function release(player: Player, char: Model)
	if flights[player] ~= char then
		return
	end
	flights[player] = nil
	player:SetAttribute("InRocket", nil)
	char:SetAttribute("InDomainClash", nil)
	local ff = char:FindFirstChild(SHIELD)
	if ff then
		ff:Destroy()
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
end

local function launch(lawn: Lawn, rocket: Model)
	local player = lawn.Player
	local char, hum, root = g.parts(player)
	if not char or not hum or not root or flights[player] then
		return
	end
	local now = g.now()
	local why = if hum.SeatPart then "Get out of your vehicle first!"
		elseif g.handsFull(player) then "The rocket doesn't take luggage. Empty your hands first!"
		elseif now < lawn.ReadyAt then ("The rocket is cooling down: %d s"):format(math.ceil(lawn.ReadyAt - now))
		else g.call("HomeService", "BusyReason", player)
	if why then
		g.notify(player, why, RED)
		return
	end
	g.call("MountService", "Dismount", player, true)
	local total = Plan.Rocket.Total
	lawn.ReadyAt = now + total + Plan.Rocket.Cooldown
	flights[player] = char
	char:SetAttribute("InDomainClash", true)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	local ff = Instance.new("ForceField")
	ff.Name, ff.Visible = SHIELD, false
	ff.Parent = char
	player:SetAttribute("InRocket", now + total)
	rocket:SetAttribute("Rider", player.UserId)
	rocket:SetAttribute("LaunchAt", now)
	local died = hum.Died:Connect(function()
		release(player, char)
	end)
	task.delay(total, function()
		died:Disconnect()
		release(player, char)
	end)
end

local function startRocket(lawn: Lawn, model: Model)
	model:SetAttribute("HomeCF", Models.RocketHome(lawn.CF))
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	-- the prompt hangs on the pad: the rocket flies away
	local pad = lawn.Models.pad
	local at = Instance.new("Attachment")
	at.Parent = pad:FindFirstChildWhichIsA("BasePart")
	at.WorldCFrame = lawn.CF * CFrame.new(Plan.RocketX, 5, -10)
	prompt(at, "FlexLaunch", "LAUNCH", "Private Rocket", 0.6).Triggered:Connect(function(who: Player)
		if who == lawn.Player then
			launch(lawn, model)
		end
	end)
end

----------------------------------------------------------------------
-- The lawn
----------------------------------------------------------------------
local function label(stand: Model, title: string, price: string)
	local panel = stand:FindFirstChild("Panel")
	local sg = panel and panel:FindFirstChildOfClass("SurfaceGui")
	if sg then
		(sg:FindFirstChild("Title") :: TextLabel).Text = title;
		(sg:FindFirstChild("Price") :: TextLabel).Text = price
	end
end

local function money(n: number): string
	return "$" .. Config.FormatNumber(n)
end

local buy: (Lawn, string) -> ()

local function refreshStand(lawn: Lawn, id: string)
	local nextLevel = Plan.Next(flexOf(lawn.Player), id)
	local stand = lawn.Stands[id]
	if not nextLevel then
		if stand then
			stand:Destroy()
			lawn.Stands[id] = nil
		end
		return
	end
	if not stand then
		stand = Models.Stand(lawn.CF, STANDS[id].X, STANDS[id].Y, if id == "statue" then "#FFC83D" elseif id == "fountain" then "#3BE07A" else "#FF5AA8"):Done(lawn.Folder)
		lawn.Stands[id] = stand
		prompt(stand:FindFirstChild("Panel") :: Instance, "FlexBuy", "Buy", "", 1).Triggered:Connect(function(who: Player)
			if who == lawn.Player then
				buy(lawn, id)
			end
		end)
	end
	label(stand, Plan.ById[id].Emoji .. " " .. nextLevel.Name, money(nextLevel.Price))
	local p = (stand:FindFirstChild("Panel") :: Instance):FindFirstChild("FlexBuy") :: ProximityPrompt
	p.ObjectText = nextLevel.Name
	p.ActionText = "Buy " .. money(nextLevel.Price)
end

local function buildItem(lawn: Lawn, id: string, level: number)
	local old = lawn.Models[id]
	if old then
		old:Destroy()
	end
	local nick = lawn.Player.DisplayName
	if id == "statue" then
		lawn.Models[id] = Models.Pedestal(lawn.CF, level, nick):Done(lawn.Folder)
		putStatue(lawn, lawn.Models[id], level)
	elseif id == "fountain" then
		lawn.Models[id] = Models.Fountain(lawn.CF):Done(lawn.Folder)
		startFountain(lawn, lawn.Models[id])
	elseif id == "rocket" then
		lawn.Models.pad = Models.RocketPad(lawn.CF):Done(lawn.Folder)
		local b = Models.Rocket(lawn.CF, nick)
		lawn.Models[id] = b.Model
		startRocket(lawn, b.Model) -- before it is parented: clients find it complete
		b:Done(lawn.Folder)
	end
end

local ITEM_X = { statue = Plan.StatueX, fountain = Plan.FountainX, rocket = Plan.RocketX }
local function celebrate(lawn: Lawn, id: string)
	local p = Instance.new("Part")
	p.Name = "Confetti"
	p.Size = Vector3.one
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CFrame = lawn.CF * CFrame.new(ITEM_X[id], 6, -6)
	p.Parent = lawn.Folder
	for _, c in { GOLD, Color3.fromRGB(255, 90, 170), Color3.fromRGB(60, 220, 255) } do
		local e = emitter(p, "Burst", ColorSequence.new(c), 2.2, 70, 50, 0)
		e.Enabled = false
		task.defer(e.Emit, e, 60)
	end
	Sounds.PlayAt("Firework", p, { MaxDistance = 400 })
	Sounds.PlayAt("WinLegendary", p, { MaxDistance = 300 })
	task.delay(4, p.Destroy, p)
end

local function finish(lawn: Lawn, id: string, level: number)
	buildItem(lawn, id, level)
	refreshStand(lawn, id)
	celebrate(lawn, id)
end

function buy(lawn: Lawn, id: string)
	local player = lawn.Player
	local flex = flexOf(player)
	local nextLevel, level = Plan.Next(flex, id)
	if not flex or not nextLevel then
		return
	end
	if g.call("DataService", "SpendCash", player, nextLevel.Price) ~= true then
		local cash = g.call("DataService", "Get", player).Cash
		g.notify(player, ("Not rich enough yet! You need %s more."):format(money(nextLevel.Price - cash)), RED)
		Sounds.PlayAt("Denied", lawn.Stands[id]:FindFirstChild("Panel"))
		return
	end
	flex[id] = level
	g.call("DataService", "QueuePush", player)
	finish(lawn, id, level)
	Remotes.Event("Announce"):FireAllClients(("%s %s %s"):format(Plan.ById[id].Emoji, player.DisplayName, nextLevel.News), GOLD)
	g.call("NewsService", "Report", "flex", player)
end

----------------------------------------------------------------------
-- The moon
----------------------------------------------------------------------
local function refreshMoonStand(lawn: Lawn)
	local stand = lawn.Stands.moon
	local price = Plan.MoonPrice(rent, lawn.Player.UserId, g.now())
	local owner = if rent then rent.Name else nil
	label(stand, if owner then ("🌙 %s owns the moon"):format(owner) else "🌙 Your Face on the Moon", if price then money(price) .. " / 10 MIN" else "TAKEN")
	local p = (stand:FindFirstChild("Panel") :: Instance):FindFirstChild("FlexMoon") :: ProximityPrompt
	p.ObjectText = "The Moon (10 min)"
	p.ActionText = if price then "Rent " .. money(price) else "Taken"
end

local function rentMoon(lawn: Lawn)
	local player = lawn.Player
	local now = g.now()
	local price, why = Plan.MoonPrice(rent, player.UserId, now)
	if not price then
		g.notify(player, why :: string, RED)
		return
	end
	if g.call("DataService", "SpendCash", player, price) ~= true then
		local data = g.call("DataService", "Get", player)
		g.notify(player, ("The moon is not cheap. You need %s more."):format(money(price - (data and data.Cash or 0))), RED)
		return
	end
	local before = if rent and rent.UserId ~= player.UserId then rent else nil
	rent = { UserId = player.UserId, Name = player.DisplayName, Paid = price, Since = now }
	workspace:SetAttribute("FlexMoonName", player.DisplayName)
	workspace:SetAttribute("FlexMoonUntil", now + Plan.Moon.Seconds)
	workspace:SetAttribute("FlexMoonId", player.UserId)
	Remotes.Event("Announce"):FireAllClients(
		if before then ("🌙 %s kicked %s off THE MOON for %s!"):format(player.DisplayName, before.Name, money(price))
			else ("🌙 %s rented THE MOON! Look up!"):format(player.DisplayName),
		GOLD
	)
	Sounds.PlayAt("Firework", lawn.Stands.moon:FindFirstChild("Panel"), { MaxDistance = 300 })
	g.call("NewsService", "Report", "moon", player)
	for _, l in lawns do
		refreshMoonStand(l)
	end
end

----------------------------------------------------------------------
-- Joining and leaving
----------------------------------------------------------------------
local function clear(player: Player)
	local lawn = lawns[player]
	lawns[player] = nil
	flights[player] = nil
	if lawn then
		lawn.Folder:Destroy()
	end
end

local function open(player: Player)
	local index = g.call("PlotService", "GetPlotIndex", player)
	local plot = index and g.call("MapService", "GetPlotCFrame", index)
	local flex = flexOf(player)
	if not plot or not flex or lawns[player] then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "Lawn" .. index
	folder:SetAttribute("OwnerUserId", player.UserId) -- HideOwnStealPrompts: whose prompts these are
	local lawn: Lawn = { Player = player, CF = Plan.LawnCFrame(plot), Folder = folder, Models = {}, Stands = {}, Hinted = false, WishAt = -math.huge, ReadyAt = 0 }
	lawns[player] = lawn
	folder.Parent = holder
	Models.Lawn(lawn.CF, player.DisplayName):Done(folder)
	Models.Telescope(lawn.CF):Done(folder)
	lawn.Stands.moon = Models.Stand(lawn.CF, STANDS.moon.X, STANDS.moon.Y, "#37D6FF"):Done(folder)
	prompt(lawn.Stands.moon:FindFirstChild("Panel") :: Instance, "FlexMoon", "Rent", "The Moon", 1).Triggered:Connect(function(who: Player)
		if who == player then
			rentMoon(lawn)
		end
	end)
	refreshMoonStand(lawn)
	for _, item in Plan.Items do
		local have = math.clamp(math.floor(tonumber(flex[item.Id]) or 0), 0, #item.Levels)
		if have > 0 then
			buildItem(lawn, item.Id, have)
		end
		refreshStand(lawn, item.Id)
	end
end

local function hint(lawn: Lawn)
	local data = g.call("DataService", "Get", lawn.Player)
	if lawn.Hinted or not data or data.Cash < Plan.HintCash or next(flexOf(lawn.Player)) then
		return
	end
	lawn.Hinted = true
	g.notify(lawn.Player, "Too much cash? The FLEX LAWN in front of your base sells a GOLDEN STATUE of you!")
end

-- dev console: everything for free, on the spot
function FlexService.DevGive(...: any): boolean
	local args = { ... }
	local player = if args[1] == FlexService then args[2] else args[1]
	local lawn, flex = lawns[player], flexOf(player)
	if not lawn or not flex then
		return false
	end
	for _, item in Plan.Items do
		flex[item.Id] = #item.Levels
		finish(lawn, item.Id, #item.Levels)
	end
	lawn.ReadyAt = 0
	return true
end

function FlexService._step()
	if rent and g.now() >= rent.Since + Plan.Moon.Seconds then
		rent = nil
		workspace:SetAttribute("FlexMoonId", nil)
	end
	for _, lawn in lawns do
		refreshMoonStand(lawn)
		hint(lawn)
	end
end

function FlexService:Init()
	holder = Instance.new("Folder")
	holder.Name = "FlexLawns" -- outside of workspace.Map: DetailCuller must not hide parts of a flying rocket
	holder.Parent = workspace
	Players.PlayerRemoving:Connect(clear)
end

function FlexService:Start()
	Registry.PlotService.PlotAssigned:Connect(open)
	for _, player in Players:GetPlayers() do
		task.spawn(open, player)
	end
	while true do
		task.wait(5)
		FlexService._step()
	end
end

return FlexService
